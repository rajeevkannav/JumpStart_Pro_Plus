class CreateConnectedAccounts < ActiveRecord::Migration[8.1]
  def up
    create_table :connected_accounts, if_not_exists: true do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.string :provider, null: false
      t.string :uid, null: false
      t.string :email
      t.timestamps
    end

    add_index :connected_accounts, %i[ provider uid ], unique: true, if_not_exists: true
    add_index :connected_accounts, %i[ user_id provider ], unique: true, if_not_exists: true

    # Users who signed up with GitHub or Google have no password.
    change_column_null :users, :password_digest, true
  end

  def down
    drop_table :connected_accounts, if_exists: true
  end
end
