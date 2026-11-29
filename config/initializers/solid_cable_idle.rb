# Written against solid_cable 4.1.0 (see Gemfile.lock). This patch reads
# Solid Cable's private state (@listener, and the listener's @sync and
# @subscribers), so after any solid_cable update run the guard test:
#   bin/rails test test/lib/solid_cable_idle_guard_test.rb
# If it fails, the patch no longer stops polling and must be updated.
#
# Keep Solid Cable from polling the database while nobody is connected.
#
# Out of the box, Solid Cable starts one listener thread on the first
# WebSocket subscription and then polls solid_cable_messages forever, even
# after every browser has gone. On Railway + Neon that keeps the service and
# the database awake around the clock. This patch stops the listener when the
# last subscriber leaves; the next subscription starts a fresh one.
#
# Broadcasting needs no listener: it only inserts a row, so creating a
# notification while nobody is connected never starts any polling.
require "action_cable/subscription_adapter/solid_cable"

module SolidCableIdleShutdown
  module Adapter
    def initialize(*)
      super
      @idle_lock = Monitor.new
    end

    def subscribe(channel, subscriber, success_callback = nil)
      @idle_lock.synchronize { super(channel, subscriber, success_callback) }
    end

    def unsubscribe(channel, subscriber)
      idle_listener = @idle_lock.synchronize do
        # No listener means nothing is subscribed; don't start one just to leave.
        next unless @listener

        super(channel, subscriber)
        next unless @listener.idle?

        listener, @listener = @listener, nil
        listener
      end

      # Outside the lock: shutdown waits for the polling thread to finish.
      idle_listener&.shutdown
    end

    # True while a listener thread is polling (used by tests and diagnostics).
    def listening?
      @idle_lock.synchronize { !@listener.nil? }
    end
  end

  module Listener
    def idle?
      @sync.synchronize { @subscribers.empty? }
    end
  end
end

ActionCable::SubscriptionAdapter::SolidCable.prepend SolidCableIdleShutdown::Adapter
ActionCable::SubscriptionAdapter::SolidCable::Listener.prepend SolidCableIdleShutdown::Listener
