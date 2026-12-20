module MaxPage
  # Records that a channel (e.g. "email") notified, so it can be throttled.
  class Delivery < ApplicationRecord
    def self.recent?(channel, within, now: Time.current)
      where(channel: channel).where('sent_at > ?', now - within.to_i).exists?
    end
  end
end
