module MaxPage
  # JSON endpoints used by the panel's JavaScript.
  class SubscriptionsController < ApplicationController
    before_action :require_push_enabled

    def create
      PushSubscription.register!(
        endpoint: params[:endpoint].to_s,
        p256dh: params.dig(:keys, :p256dh).to_s,
        auth: params.dig(:keys, :auth).to_s,
        user_agent: request.user_agent.to_s.first(255),
        page: @page.name
      )
      head :created
    rescue ActiveRecord::RecordInvalid => e
      render json: { error: e.message }, status: :unprocessable_entity
    end

    def destroy
      PushSubscription.where(endpoint: params[:endpoint].to_s).destroy_all
      head :no_content
    end

    # Sends a test notification to the device that asked for it.
    def ping
      subscription = PushSubscription.where(endpoint: params[:endpoint].to_s)
      return head :not_found unless subscription.exists?

      result = PushNotifier.deliver(
        { title: @page.title || 'MaxPage', body: 'Test notification: your phone is subscribed. 🐶', tag: 'maxpage-test' },
        subscriptions: subscription
      )
      render json: { sent: result.sent, removed: result.removed, failed: result.failed }
    end

    private

    def require_push_enabled
      head :service_unavailable unless MaxPage.config.push_enabled?
    end
  end
end
