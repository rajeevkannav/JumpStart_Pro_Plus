# App-wide "What's New" announcements written by staff, plus when each user
# last looked at the feed (drives the unread dot in the app shell).
class CreateAnnouncements < ActiveRecord::Migration[8.1]
  def change
    create_table :announcements, if_not_exists: true do |t|
      t.string :title, null: false
      t.text :body, null: false
      t.string :kind, null: false, default: "new"
      t.datetime :published_at
      t.timestamps
    end
    add_index :announcements, :published_at, if_not_exists: true

    add_column :users, :announcements_read_at, :datetime, if_not_exists: true
  end
end
