require "test_helper"

# config/recurring.yml is only read by Solid Queue in production, so check
# here that the data-hygiene tasks are scheduled and every task is valid.
class RecurringTasksConfigTest < ActiveSupport::TestCase
  def production_tasks
    ActiveSupport::ConfigurationFile.parse(Rails.root.join("config/recurring.yml")).fetch("production")
  end

  test "the purge, prune and database watchdog jobs are scheduled in production" do
    classes = production_tasks.values.filter_map { |task| task["class"] }

    assert_includes classes, "PurgeDeletedUsersJob"
    assert_includes classes, "PruneStaleRecordsJob"
    assert_includes classes, "DatabaseSizeWatchdogJob"
  end

  test "every production task is valid" do
    production_tasks.each do |key, options|
      task = SolidQueue::RecurringTask.from_configuration(key, **options.symbolize_keys)
      assert task.valid?, "#{key}: #{task.errors.full_messages.to_sentence}"
    end
  end
end
