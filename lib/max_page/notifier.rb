module MaxPage
  # Decides, from a Checker::Report, what to send on each channel (email, push)
  # and sends it. Returns lines describing what happened.
  class Notifier
    def initialize(report, config: MaxPage.config)
      @report = report
      @config = config
      @now = report.now
    end

    def call
      lines = []
      lines.concat(email) if @config.email_to.present?
      lines.concat(push) if @config.push_enabled?
      lines
    end

    private

    def worth_sending?(send_on)
      case send_on
      when :always then true
      when :never then false
      else @report.notifiable_failed.any? # :only_failures (default)
      end
    end

    def email
      send_on = @config.email_send_on
      return ['Email sending is disabled (email_send_on: :never)'] if send_on == :never
      return ['✓ All metrics are OK. No email sent (email_send_on: :only_failures)'] unless worth_sending?(send_on)

      every = @config.email_every
      if every && Checker.available? && Delivery.recent?('email', every, now: @now)
        return ["Email skipped: one was sent less than #{every.inspect} ago (email_every)"]
      end

      MaxPage::StatusMailer.status_report.deliver_now
      Delivery.create!(channel: 'email', sent_at: @now) if Checker.available?

      status = @report.notifiable_failed.empty? ? @config.success_message : @config.warning_message
      lines = ["✓ Status report email sent to #{@config.email_to}", "  Status: #{status}"]
      lines << "  Failed metrics: #{@report.notifiable_failed.count}" if @report.notifiable_failed.any?
      lines
    end

    def push
      send_on = @config.push_send_on
      return ['Push sending is disabled (push_send_on: :never)'] if send_on == :never

      @mutes = Mute.available? ? Mute.active(@now).group_by(&:push_subscription_id) : {}

      if @config.push_mode == :on_change
        return push_on_change if Checker.available?

        warn_line = '! push_mode :on_change needs the history tables (bin/rails max_page:install:migrations); sending on every run instead.'
        return [warn_line] + push_every_run(send_on)
      end

      push_every_run(send_on)
    end

    # What this device did not mute.
    def visible(metrics, subscription)
      mutes = @mutes[subscription.id] || []
      metrics.reject { |metric| mutes.any? { |mute| mute.covers?(metric) } }
    end

    def snoozed?(subscription)
      (@mutes[subscription.id] || []).any? { |mute| mute.level == 'all' }
    end

    def push_every_run(send_on)
      return ['✓ All metrics are OK. No push sent (push_send_on: :only_failures)'] unless worth_sending?(send_on)

      failing_somewhere = @report.notifiable_failed.any?
      result = PushNotifier.deliver_each(PushSubscription.all, config: @config) do |subscription|
        next nil if snoozed?(subscription)

        if failing_somewhere
          failing = visible(@report.notifiable_failed, subscription)
          next nil if failing.empty? # everything that is failing is muted on this device

          { title: @config.warning_message, body: "Needs attention: #{PushNotifier.describe(failing)}", tag: 'maxpage-status' }
        else
          { title: @config.success_message, body: 'All metrics are OK.', tag: 'maxpage-status' }
        end
      end
      [push_line(result)]
    end

    def push_on_change
      announced = @report.newly_failed + @report.recovered + @report.reminders
      return ['✓ No changes since the last run. No push sent (push_mode: :on_change)'] if announced.empty?

      result = PushNotifier.deliver_each(PushSubscription.all, config: @config) do |subscription|
        next nil if snoozed?(subscription)

        new_failures = visible(@report.newly_failed, subscription)
        recovered = visible(@report.recovered, subscription)
        reminders = visible(@report.reminders, subscription)
        next nil if (new_failures + recovered + reminders).empty?

        parts = []
        parts << "New: #{PushNotifier.describe(new_failures)}" if new_failures.any?
        parts << "Recovered: #{PushNotifier.describe(recovered)}" if recovered.any?
        parts << "Still failing: #{PushNotifier.describe(reminders)}" if reminders.any?
        still_failing = visible(@report.notifiable_failed, subscription).any?

        { title: still_failing ? @config.warning_message : @config.success_message, body: parts.join(' · '), tag: 'maxpage-status' }
      end

      Checker.mark_notified(@report.newly_failed + @report.reminders, now: @now)
      [push_line(result)]
    end

    def push_line(result)
      line = "✓ Push notification: #{result.sent} sent, #{result.removed} expired removed, #{result.failed} failed"
      line += ", #{result.skipped} muted" if result.skipped.to_i > 0
      line
    end
  end
end
