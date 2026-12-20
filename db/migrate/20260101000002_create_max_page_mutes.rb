class CreateMaxPageMutes < ActiveRecord::Migration[5.0]
  def change
    # Per-device silencing: everything (snooze), a group or a single metric.
    create_table :max_page_mutes do |t|
      t.integer :push_subscription_id, null: false
      t.string :level, null: false # all | group | metric
      t.string :target, limit: 255 # group name ('' = no group) or metric key; nil for "all"
      t.datetime :muted_until # nil = until turned back on

      t.timestamps
    end
    add_index :max_page_mutes, :push_subscription_id
  end
end
