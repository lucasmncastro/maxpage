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

    # One email per page that has a recipient (the main page uses `email_to`).
    def email
      @config.all_pages.flat_map { |page| email_for(page) }
    end

    def email_for(page)
      return [] if page.email_to.blank?

      label = page.default? ? '' : " [#{page.name}]"
      failed = @report.notifiable_failed.select { |metric| page.includes?(metric) }
      send_on = @config.email_send_on
      return ["Email sending is disabled (email_send_on: :never)#{label}"] if send_on == :never

      worth = send_on == :always || failed.any?
      return ["✓ All metrics are OK. No email sent (email_send_on: :only_failures)#{label}"] unless worth

      channel = page.default? ? 'email' : "email:#{page.name}"
      every = @config.email_every
      if every && Checker.available? && Delivery.recent?(channel, every, now: @now)
        return ["Email skipped: one was sent less than #{every.inspect} ago (email_every)#{label}"]
      end

      MaxPage::StatusMailer.status_report(page.default? ? nil : page.name).deliver_now
      Delivery.create!(channel: channel, sent_at: @now) if Checker.available?

      status = failed.empty? ? @config.success_message : @config.warning_message
      lines = ["✓ Status report email sent to #{page.email_to}#{label}", "  Status: #{status}"]
      lines << "  Failed metrics: #{failed.count}" if failed.any?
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

    # The page this device subscribed to (nil if it was removed from the configuration).
    def page_of(subscription)
      @config.find_page(subscription.page)
    end

    def in_page(metrics, subscription)
      page = page_of(subscription)
      page ? metrics.select { |metric| page.includes?(metric) } : []
    end

    # What happened on this device's page and it did not mute.
    def visible(metrics, subscription)
      mutes = @mutes[subscription.id] || []
      in_page(metrics, subscription).reject { |metric| mutes.any? { |mute| mute.covers?(metric) } }
    end

    def tag_for(subscription)
      page = page_of(subscription)
      page.nil? || page.default? ? 'maxpage-status' : "maxpage-status-#{page.name}"
    end

    def snoozed?(subscription)
      (@mutes[subscription.id] || []).any? { |mute| mute.level == 'all' }
    end

    def push_every_run(send_on)
      return ['✓ All metrics are OK. No push sent (push_send_on: :only_failures)'] unless worth_sending?(send_on)

      result = PushNotifier.deliver_each(PushSubscription.all, config: @config) do |subscription|
        next nil if snoozed?(subscription) || page_of(subscription).nil?

        if in_page(@report.notifiable_failed, subscription).any?
          failing = visible(@report.notifiable_failed, subscription)
          next nil if failing.empty? # everything that is failing here is muted on this device

          { title: @config.warning_message, body: "Needs attention: #{PushNotifier.describe(failing)}", tag: tag_for(subscription) }
        elsif send_on == :always
          { title: @config.success_message, body: 'All metrics are OK.', tag: tag_for(subscription) }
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

        { title: still_failing ? @config.warning_message : @config.success_message, body: parts.join(' · '), tag: tag_for(subscription) }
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
