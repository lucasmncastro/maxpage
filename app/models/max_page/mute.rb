module MaxPage
  # A device (push subscription) that does not want some notifications.
  class Mute < ApplicationRecord
    LEVELS = %w[all group metric].freeze

    belongs_to :push_subscription, class_name: 'MaxPage::PushSubscription'

    validates :level, inclusion: { in: LEVELS }
    validate :target_matches_level

    scope :active, ->(now = Time.current) { where('muted_until IS NULL OR muted_until > ?', now) }

    # The host app may not have run the migration yet: then nothing is muted.
    def self.available?
      table_exists?
    rescue ActiveRecord::ActiveRecordError
      false
    end

    def target_matches_level
      case level
      when 'group' then errors.add(:target, :blank) if target.nil? # '' is allowed: metrics without a group
      when 'metric' then errors.add(:target, :blank) if target.blank?
      end
    end

    def covers?(metric)
      case level
      when 'all' then true
      when 'group' then target.to_s == metric.group&.name.to_s
      when 'metric' then target == metric.key
      else false
      end
    end
  end
end
