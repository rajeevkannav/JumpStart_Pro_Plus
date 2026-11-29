# Empties every table of the test database, so the Playwright specs
# (test/e2e) start clean and leave nothing behind that would break Minitest's
# fixture loading. Run by test/e2e/global-setup.ts and global-teardown.ts
# through `bin/rails runner -e test`; refuses any other environment.
abort "script/e2e_reset.rb runs in the test environment only" unless Rails.env.test?

connection = ActiveRecord::Base.connection
internal = [ ActiveRecord::Base.schema_migrations_table_name, ActiveRecord::Base.internal_metadata_table_name ]
connection.truncate_tables(*(connection.tables - internal))
