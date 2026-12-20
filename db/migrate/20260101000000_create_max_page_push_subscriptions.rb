class CreateMaxPagePushSubscriptions < ActiveRecord::Migration[5.0]
  def change
    create_table :max_page_push_subscriptions do |t|
      t.text :endpoint, null: false
      t.string :p256dh, null: false
      t.string :auth, null: false
      t.string :user_agent
      # Reserved for per-team pages: which page the device subscribed to.
      t.string :page, null: false, default: 'default'

      t.timestamps
    end

    add_index :max_page_push_subscriptions, :endpoint, unique: true, length: 255
  end
end
