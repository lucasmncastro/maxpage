class CreateMaxPageHistory < ActiveRecord::Migration[5.0]
  def change
    # Last known state of each metric.
    create_table :max_page_metric_states do |t|
      t.string :key, null: false, limit: 255
      t.string :group_name
      t.string :name, null: false
      t.boolean :ok, null: false, default: true
      t.text :value_json
      t.datetime :last_changed_at
      t.datetime :last_checked_at
      t.datetime :last_notified_at
      t.datetime :last_sampled_at

      t.timestamps
    end
    add_index :max_page_metric_states, :key, unique: true

    # Failures and recoveries (the incident timeline).
    create_table :max_page_events do |t|
      t.string :metric_key, null: false, limit: 255
      t.string :group_name
      t.string :name, null: false
      t.string :kind, null: false # failed | recovered
      t.text :value_json
      t.datetime :occurred_at, null: false
    end
    add_index :max_page_events, :occurred_at
    add_index :max_page_events, :metric_key

    # Values over time (bounded: only when the value changes or once per hour).
    create_table :max_page_samples do |t|
      t.string :metric_key, null: false, limit: 255
      t.text :value_json
      t.boolean :ok, null: false, default: true
      t.datetime :checked_at, null: false
    end
    add_index :max_page_samples, [:metric_key, :checked_at]

    # When each channel last notified (for `email_every`).
    create_table :max_page_deliveries do |t|
      t.string :channel, null: false
      t.datetime :sent_at, null: false
    end
    add_index :max_page_deliveries, [:channel, :sent_at]
  end
end
