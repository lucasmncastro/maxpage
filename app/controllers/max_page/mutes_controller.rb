module MaxPage
  # What each device does not want to be notified about (JSON, used by the panel).
  # The device is identified by its own push endpoint, like the "send a test" button.
  class MutesController < ApplicationController
    before_action :require_push_enabled
    before_action :find_subscription

    def index
      render json: { mutes: @subscription.mutes.active.map { |mute| mute_json(mute) } }
    end

    # { endpoint:, level: all|group|metric, target:, minutes: (optional: snooze) }
    def create
      @subscription.mutes.where(level: params[:level].to_s, target: target_param).delete_all
      mute = @subscription.mutes.build(
        level: params[:level].to_s,
        target: target_param,
        muted_until: params[:minutes].present? ? params[:minutes].to_i.minutes.from_now : nil
      )

      if mute.save
        render json: mute_json(mute), status: :created
      else
        render json: { error: mute.errors.full_messages.to_sentence }, status: :unprocessable_entity
      end
    end

    def destroy
      @subscription.mutes.where(level: params[:level].to_s, target: target_param).delete_all
      head :no_content
    end

    private

    def target_param
      params[:level].to_s == 'all' ? nil : params[:target].to_s
    end

    def require_push_enabled
      head :service_unavailable unless MaxPage.config.push_enabled? && Mute.available?
    end

    def find_subscription
      @subscription = PushSubscription.find_by(endpoint: params[:endpoint].to_s)
      head :not_found unless @subscription
    end

    def mute_json(mute)
      { level: mute.level, target: mute.target, until: mute.muted_until }
    end
  end
end
