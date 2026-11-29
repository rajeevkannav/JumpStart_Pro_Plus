# Read-only size figures for the primary PostgreSQL database, used by the
# staff dashboard and DatabaseSizeWatchdogJob. Neon's free tier stores at
# most 512 MB, so staff are warned well before that (DATABASE_SIZE_WARN_MB).
module DatabaseStats
  DEFAULT_WARN_MB = 400
  LARGEST_TABLES_LIMIT = 5

  Table = Data.define(:name, :bytes)

  module_function

  # Total size of the current database, in bytes.
  def size_bytes
    connection.select_value("SELECT pg_database_size(current_database())").to_i
  end

  # The five largest tables in the app's schema, including their indexes
  # and TOAST data, largest first.
  def largest_tables
    rows = connection.select_rows(<<~SQL.squish)
      SELECT c.relname, pg_total_relation_size(c.oid)
      FROM pg_class c
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE c.relkind IN ('r', 'p') AND n.nspname = current_schema()
      ORDER BY pg_total_relation_size(c.oid) DESC, c.relname
      LIMIT 5
    SQL
    rows.map { |name, bytes| Table.new(name: name, bytes: bytes.to_i) }
  end

  # The warning threshold in MB, from DATABASE_SIZE_WARN_MB (a positive
  # whole number), else DEFAULT_WARN_MB.
  def warn_threshold_mb(env = ENV)
    value = Integer(env["DATABASE_SIZE_WARN_MB"].to_s.strip, 10)
    value.positive? ? value : DEFAULT_WARN_MB
  rescue ArgumentError
    DEFAULT_WARN_MB
  end

  def warn_threshold_bytes(env = ENV)
    warn_threshold_mb(env) * 1.megabyte
  end

  def connection
    ActiveRecord::Base.connection
  end
end
