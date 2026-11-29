require "test_helper"

module ApplicationCable
  class ConnectionTest < ActionCable::Connection::TestCase
    test "connects with a valid session cookie" do
      session = users(:one).sessions.create!(user_agent: "test", ip_address: "127.0.0.1")
      cookies.signed[:session_id] = session.id

      connect
      assert_equal users(:one), connection.current_user
    end

    test "rejects a connection without a session" do
      assert_reject_connection { connect }
    end

    test "rejects a connection with an unknown session" do
      cookies.signed[:session_id] = 0
      assert_reject_connection { connect }
    end
  end
end
