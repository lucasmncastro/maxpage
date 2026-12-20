namespace :maxpage do
  desc "Generate the VAPID keys used to send push notifications to phones"
  task :vapid_keys do
    require "web-push"
    key = WebPush.generate_key

    puts "Add these to config/initializers/maxpage.rb (or to your environment):"
    puts
    puts "  MaxPage.setup do"
    puts "    vapid_public_key  '#{key.public_key}'"
    puts "    vapid_private_key '#{key.private_key}'"
    puts "    vapid_subject     'mailto:you@example.com'"
    puts "  end"
    puts
    puts "or:"
    puts "  MAXPAGE_VAPID_PUBLIC_KEY=#{key.public_key}"
    puts "  MAXPAGE_VAPID_PRIVATE_KEY=#{key.private_key}"
    puts "  MAXPAGE_VAPID_SUBJECT=mailto:you@example.com"
    puts
    puts "Keep the private key secret. Changing the keys later invalidates every subscribed phone."
  end

  desc "Check all metrics and send the status report (email and/or phone push)"
  task check: :environment do
    config = MaxPage.config

    email_configured = config.email_to.present?
    push_configured = config.push_enabled?

    unless email_configured || push_configured
      puts "ERROR: No notification channel configured. Set email_to in MaxPage.setup (or MAXPAGE_EMAIL_TO) and/or the VAPID keys for push notifications."
      exit 1
    end

    # Execute all metrics
    all_metrics = config.metrics
    all_metrics.each(&:run)

    # Filter only metrics with problems
    failed_metrics = all_metrics.select { |m| m.verify? && !m.ok? }
    all_ok = failed_metrics.empty?
    status_message = all_ok ? config.success_message : config.warning_message

    # Decides if a channel should notify, based on its `*_send_on` setting.
    should_notify = lambda do |send_on|
      case send_on
      when :always then true
      when :never then false
      else !all_ok # :only_failures (default)
      end
    end

    if email_configured
      send_on = config.email_send_on

      if should_notify.call(send_on)
        begin
          MaxPage::StatusMailer.status_report.deliver_now
          puts "✓ Status report email sent to #{config.email_to}"
          puts "  Status: #{status_message}"
          puts "  Failed metrics: #{failed_metrics.count}" if !all_ok
        rescue => e
          puts "ERROR: Failed to send email: #{e.message}"
          puts e.backtrace.first(5).join("\n")
          exit 1
        end
      elsif send_on == :never
        puts "Email sending is disabled (email_send_on: :never)"
      elsif all_ok && send_on == :only_failures
        puts "✓ All metrics are OK. No email sent (email_send_on: :only_failures)"
      end
    end

    if push_configured
      send_on = config.push_send_on

      if should_notify.call(send_on)
        begin
          result = all_ok ? MaxPage::PushNotifier.notify_success : MaxPage::PushNotifier.notify_failures(failed_metrics)
          puts "✓ Push notification: #{result.sent} sent, #{result.removed} expired removed, #{result.failed} failed"
        rescue => e
          puts "ERROR: Failed to send push notification: #{e.message}"
          exit 1
        end
      elsif send_on == :never
        puts "Push sending is disabled (push_send_on: :never)"
      else
        puts "✓ All metrics are OK. No push sent (push_send_on: :only_failures)"
      end
    end

    puts "  Total metrics checked: #{all_metrics.count}"
    puts "  Failed metrics: #{failed_metrics.count}"
  end
end
