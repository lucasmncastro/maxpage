module MaxPage
  # Sends Web Push messages to every subscribed device.
  class PushNotifier
    Result = Struct.new(:sent, :removed, :failed) do
      def total
        sent + removed + failed
      end
    end

    class << self
      # Pushes a summary of the failing metrics. Returns nil when there is nothing to send.
      def notify_failures(failed_metrics, config: MaxPage.config)
        return if failed_metrics.empty?

        names = failed_metrics.map(&:name)
        deliver(
          { title: config.warning_message,
            body: "#{names.size} metric(s) need attention: #{names.first(3).join(', ')}#{' …' if names.size > 3}",
            tag: 'maxpage-status' },
          config: config
        )
      end

      def notify_success(config: MaxPage.config)
        deliver({ title: config.success_message, body: 'All metrics are OK.', tag: 'maxpage-status' }, config: config)
      end

      # payload: { title:, body:, url:, tag: }. `subscriptions` defaults to every device.
      def deliver(payload, subscriptions: PushSubscription.all, config: MaxPage.config)
        raise ArgumentError, 'Web Push is not configured (VAPID keys)' unless config.push_enabled?

        result = Result.new(0, 0, 0)
        message = payload.to_json

        subscriptions.find_each do |subscription|
          begin
            WebPush.payload_send(
              message: message,
              endpoint: subscription.endpoint,
              p256dh: subscription.p256dh,
              auth: subscription.auth,
              ttl: 60 * 60,
              vapid: {
                subject: config.vapid_subject,
                public_key: config.vapid_public_key,
                private_key: config.vapid_private_key
              }
            )
            result.sent += 1
          rescue WebPush::ExpiredSubscription, WebPush::InvalidSubscription
            subscription.destroy
            result.removed += 1
          rescue StandardError => e
            Rails.logger.warn("[MaxPage] push failed: #{e.class}: #{e.message}")
            result.failed += 1
          end
        end

        result
      end
    end
  end
end
