require "test_helper"

# Solid Cable must poll only while someone is subscribed, and never more
# often than once a second in production, so Railway and Neon can sleep.
class SolidCableIdleTest < ActiveSupport::TestCase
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

  def listener_thread
    @adapter.instance_variable_get(:@listener).send(:thread)
  end

  test "polls only while someone is subscribed" do
    first = ->(_message) { }
    second = ->(_message) { }

    assert_not @adapter.listening?

    @adapter.subscribe("notifications:a", first)
    @adapter.subscribe("notifications:b", second)
    assert @adapter.listening?
    thread = listener_thread
    assert thread.alive?

    @adapter.unsubscribe("notifications:a", first)
    assert @adapter.listening?, "still listening while one subscriber is left"

    @adapter.unsubscribe("notifications:b", second)
    assert_not @adapter.listening?
    assert_not thread.alive?, "the polling thread stops when the last subscriber leaves"

    @adapter.subscribe("notifications:a", first)
    assert @adapter.listening?, "the next subscriber starts polling again"
    assert listener_thread.alive?
  end

  test "unsubscribing when nobody is subscribed starts no polling" do
    @adapter.unsubscribe("notifications:a", ->(_message) { })
    assert_not @adapter.listening?
  end

  test "production polls at most once a second" do
    production = ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/cable.yml"))["production"]

    assert_equal "solid_cable", production["adapter"]
    interval = production["polling_interval"].to_s
    assert_match(/\A\d+(\.\d+)?\.seconds?\z/, interval)
    assert_operator interval.to_f, :>=, 1
  end
end
