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

  desc "Check all metrics, record the history and notify (email and/or phone push)"
  task check: :environment do
    config = MaxPage.config

    unless config.email_to.present? || config.push_enabled? || MaxPage::Checker.available?
      puts "ERROR: No notification channel configured. Set email_to in MaxPage.setup (or MAXPAGE_EMAIL_TO) and/or the VAPID keys for push notifications."
      exit 1
    end

    begin
      report = MaxPage::Checker.new.call
      puts MaxPage::Notifier.new(report).call
    rescue => e
      puts "ERROR: #{e.message}"
      puts e.backtrace.first(5).join("\n")
      exit 1
    end

    puts "  Total metrics checked: #{report.metrics.count}"
    puts "  Failed metrics: #{report.failed.count}"
    puts "  History recorded: #{MaxPage::Checker.available? ? 'yes' : 'no (run max_page:install:migrations and db:migrate)'}"
  end
end
