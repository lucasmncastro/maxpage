class CreateMaxPagePushSubscriptions < ActiveRecord::Migration[5.0]
  def change
    create_table :max_page_push_subscriptions do |t|
      t.text :endpoint, null: false
      t.string :p256dh, null: false
      t.string :auth, null: false
      t.string :user_agent

      t.timestamps
    end

    add_index :max_page_push_subscriptions, :endpoint, unique: true, length: 255
  end
end
