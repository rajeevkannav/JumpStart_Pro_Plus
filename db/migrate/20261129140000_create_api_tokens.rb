class CreateApiTokens < ActiveRecord::Migration[8.1]
  def up
    create_table :api_tokens, if_not_exists: true do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.string :name, null: false
      t.string :token_digest, null: false
      t.datetime :last_used_at
      t.datetime :revoked_at
      t.datetime :expires_at
      t.timestamps
    end

    add_index :api_tokens, :token_digest, unique: true, if_not_exists: true
    add_index :api_tokens, %i[ user_id created_at ], if_not_exists: true
  end

  def down
    drop_table :api_tokens, if_exists: true
  end
end
