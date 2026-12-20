module MaxPage
  # Sends Web Push messages to every subscribed device.
  class PushNotifier
    Result = Struct.new(:sent, :removed, :failed, :skipped) do
      def total
        sent + removed + failed + skipped.to_i
      end
    end

    class << self
      # Pushes a summary of the failing metrics. Returns nil when there is nothing to send.
      def notify_failures(failed_metrics, config: MaxPage.config)
        return if failed_metrics.empty?

        deliver(
          { title: config.warning_message, body: "Needs attention: #{describe(failed_metrics)}", tag: 'maxpage-status' },
          config: config
        )
      end

      # Short text for a notification: the names when few, otherwise a count per group.
      def describe(metrics)
        names = metrics.map(&:name)
        return names.join(', ') if names.size <= 3

        per_group = metrics.group_by { |m| m.group&.name || 'Other' }.map { |group, list| "#{group}: #{list.size}" }
        "#{names.size} metrics (#{per_group.join(', ')})"
      end

      def notify_success(config: MaxPage.config)
        deliver({ title: config.success_message, body: 'All metrics are OK.', tag: 'maxpage-status' }, config: config)
      end

      # payload: { title:, body:, url:, tag: }. `subscriptions` defaults to every device.
      def deliver(payload, subscriptions: PushSubscription.all, config: MaxPage.config)
        deliver_each(subscriptions, config: config) { payload }
      end

      # Builds the payload per device: the block gets the subscription and returns
      # the payload, or nil to skip that device (e.g. it muted everything that happened).
      def deliver_each(subscriptions, config: MaxPage.config)
        raise ArgumentError, 'Web Push is not configured (VAPID keys)' unless config.push_enabled?

        result = Result.new(0, 0, 0, 0)

        subscriptions.find_each do |subscription|
          payload = yield(subscription)
          if payload.nil?
            result.skipped += 1
            next
          end

          begin
            WebPush.payload_send(
              message: payload.to_json,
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
