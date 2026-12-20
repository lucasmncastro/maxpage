module MaxPage
  # A browser/phone that asked to receive status notifications (Web Push).
  class PushSubscription < ApplicationRecord
    has_many :mutes, class_name: 'MaxPage::Mute', dependent: :delete_all

    validates :endpoint, :p256dh, :auth, presence: true
    validates :endpoint, uniqueness: true

    scope :for_page, ->(page = 'default') { where(page: page) }

    # Same device subscribing twice only refreshes its keys.
    def self.register!(endpoint:, p256dh:, auth:, user_agent: nil, page: 'default')
      subscription = find_or_initialize_by(endpoint: endpoint)
      subscription.update!(p256dh: p256dh, auth: auth, user_agent: user_agent, page: page)
      subscription
    end
  end
end
