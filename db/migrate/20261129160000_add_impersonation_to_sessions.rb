# Sessions started by a staff member to act as another user (see
# Staff::ImpersonationsController). Both columns are nil for ordinary
# sign-ins.
class AddImpersonationToSessions < ActiveRecord::Migration[8.1]
  def up
    unless column_exists?(:sessions, :impersonator_id)
      add_reference :sessions, :impersonator, null: true, index: true,
        foreign_key: { to_table: :users, on_delete: :cascade }
    end
    add_column :sessions, :impersonation_expires_at, :datetime, if_not_exists: true
  end

  def down
    remove_reference :sessions, :impersonator, foreign_key: { to_table: :users }, if_exists: true
    remove_column :sessions, :impersonation_expires_at, if_exists: true
  end
end
