require "test_helper"

class DatabaseStatsTest < ActiveSupport::TestCase
  test "reports a positive database size" do
    assert_operator DatabaseStats.size_bytes, :>, 0
  end

  test "lists at most five tables, largest first" do
    tables = DatabaseStats.largest_tables

    assert_operator tables.size, :<=, 5
    assert_not_empty tables
    assert_equal tables.map(&:bytes).sort.reverse, tables.map(&:bytes)
    assert tables.all? { |table| table.name.present? }
  end

  test "the warning threshold defaults to 400 MB and reads DATABASE_SIZE_WARN_MB" do
    assert_equal 400, DatabaseStats.warn_threshold_mb({})
    assert_equal 250, DatabaseStats.warn_threshold_mb("DATABASE_SIZE_WARN_MB" => "250")
    assert_equal 250 * 1024 * 1024, DatabaseStats.warn_threshold_bytes("DATABASE_SIZE_WARN_MB" => " 250 ")
  end

  test "an invalid threshold falls back to the default" do
    [ "", "abc", "0", "-5", "12.5" ].each do |value|
      assert_equal 400, DatabaseStats.warn_threshold_mb("DATABASE_SIZE_WARN_MB" => value), value.inspect
    end
  end
end
