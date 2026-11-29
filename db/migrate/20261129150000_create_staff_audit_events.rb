class CreateStaffAuditEvents < ActiveRecord::Migration[8.1]
  def up
    create_table :staff_audit_events, if_not_exists: true do |t|
      t.references :staff_user, null: false, foreign_key: { to_table: :users }, index: true
      t.string :action, null: false
      t.string :target_type
      t.bigint :target_id
      t.jsonb :metadata, null: false, default: {}
      t.string :ip_address
      t.datetime :created_at, null: false
    end

    add_index :staff_audit_events, %i[ created_at id ], if_not_exists: true
    add_index :staff_audit_events, %i[ action created_at ], if_not_exists: true
    add_index :staff_audit_events, %i[ target_type target_id ], if_not_exists: true
  end

  def down
    drop_table :staff_audit_events, if_exists: true
  end
end
