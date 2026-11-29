require "test_helper"

# Guard for config/initializers/solid_cable_idle.rb.
#
# That patch was written against solid_cable 4.1.0 and reads private state:
# the adapter's @listener, and the listener's @sync and @subscribers (from
# ActionCable::SubscriptionAdapter::SubscriberMap). If a gem update renames or
# removes any of these, the patch could silently stop shutting the listener
# down and Solid Cable would poll the database around the clock, keeping
# Railway and Neon awake. These tests fail CI instead.
class SolidCableIdleGuardTest < ActiveSupport::TestCase
  class InlineExecutor
    def post
      yield
    end
  end

  FakeServer = Struct.new(:logger, :mutex, :config, :event_loop)

  setup do
    config = ActiveSupport::OrderedOptions.new
    config.cable = {}
    server = FakeServer.new(Rails.logger, Monitor.new, config, InlineExecutor.new)
    @adapter = ActionCable::SubscriptionAdapter::SolidCable.new(server)
  end

  teardown do
    @adapter.shutdown
  end

  # Returns a list of problems with the private state the patch relies on.
  # Empty means the patch can still do its job.
  def internals_problems(adapter)
    problems = []
    unless adapter.instance_variable_defined?(:@listener)
      return [ "adapter has no @listener" ]
    end

    listener = adapter.instance_variable_get(:@listener)
    return [ "@listener is nil after subscribing" ] if listener.nil?

    problems << "listener does not respond to idle?" unless listener.respond_to?(:idle?)

    sync = listener.instance_variable_get(:@sync) if listener.instance_variable_defined?(:@sync)
    problems << "listener has no @sync lock" unless sync.respond_to?(:synchronize)

    subscribers = listener.instance_variable_get(:@subscribers) if listener.instance_variable_defined?(:@subscribers)
    problems << "listener has no @subscribers collection" unless subscribers.respond_to?(:empty?)

    problems << "listener cannot be shut down" unless listener.respond_to?(:shutdown)
    problems
  end

  test "the patch is applied to the Solid Cable adapter and listener" do
    assert_includes ActionCable::SubscriptionAdapter::SolidCable.ancestors, SolidCableIdleShutdown::Adapter
    assert_includes ActionCable::SubscriptionAdapter::SolidCable::Listener.ancestors, SolidCableIdleShutdown::Listener
  end

  test "a subscribed adapter still has the private state the patch reads" do
    subscriber = ->(_message) { }
    @adapter.subscribe("notifications:guard", subscriber)

    assert_empty internals_problems(@adapter),
      "Solid Cable internals changed; update config/initializers/solid_cable_idle.rb"
    assert_not @adapter.instance_variable_get(:@listener).idle?, "a listener with a subscriber is not idle"

    @adapter.unsubscribe("notifications:guard", subscriber)
    assert_not @adapter.listening?, "unsubscribing the last subscriber must stop polling"
  end

  test "the guard reports missing internals" do
    adapter_without_listener = Object.new
    assert_equal [ "adapter has no @listener" ], internals_problems(adapter_without_listener)

    bare_listener = Object.new
    adapter = Object.new
    adapter.instance_variable_set(:@listener, bare_listener)
    problems = internals_problems(adapter)

    assert_includes problems, "listener does not respond to idle?"
    assert_includes problems, "listener has no @sync lock"
    assert_includes problems, "listener has no @subscribers collection"
  end
end
