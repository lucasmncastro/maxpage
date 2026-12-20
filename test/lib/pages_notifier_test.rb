require "test_helper"

module MaxPage
  class PagesNotifierTest < ActiveSupport::TestCase
    setup do
      [MetricState, Event, Sample, Delivery, Mute, PushSubscription].each(&:delete_all)
      ActionMailer::Base.deliveries.clear
      @pushes = Hash.new { |h, k| h[k] = [] }
      pushes = @pushes
      @original = WebPush.method(:payload_send)
      WebPush.define_singleton_method(:payload_send) { |**args| pushes[args[:endpoint]] << JSON.parse(args[:message]) }

      MaxPage.setup do
        vapid_public_key "pub"
        vapid_private_key "priv"
        vapid_subject "mailto:ops@example.com"
        email_to "all@example.com"

        group("Redis") { metric("Redis is up", verify: true) { false } }
        group("Billing") { metric("Invoices late", verify: true) { false } }

        page :infra, groups: ["Redis"], email_to: "infra@example.com"
        page :money, groups: ["Billing"]
      end

      @admin = PushSubscription.register!(endpoint: "https://push.example/admin", p256dh: "k", auth: "a")
      @infra = PushSubscription.register!(endpoint: "https://push.example/infra", p256dh: "k", auth: "a", page: "infra")
      @money = PushSubscription.register!(endpoint: "https://push.example/money", p256dh: "k", auth: "a", page: "money")
    end

    teardown do
      WebPush.define_singleton_method(:payload_send, @original)
      MaxPage.setup { }
    end

    def tick(at = Time.utc(2026, 1, 1, 10))
      Notifier.new(Checker.new(now: at).call).call
    end

    test "each device only hears about its own page" do
      tick
      assert_equal "Needs attention: Redis is up, Invoices late", @pushes[@admin.endpoint].first["body"]
      assert_equal "Needs attention: Redis is up", @pushes[@infra.endpoint].first["body"]
      assert_equal "Needs attention: Invoices late", @pushes[@money.endpoint].first["body"]
    end

    test "notifications are tagged per page so they do not replace each other" do
      tick
      assert_equal "maxpage-status", @pushes[@admin.endpoint].first["tag"]
      assert_equal "maxpage-status-infra", @pushes[@infra.endpoint].first["tag"]
    end

    test "a page with nothing failing is not notified, even if other pages fail" do
      MaxPage.setup do
        vapid_public_key "pub"; vapid_private_key "priv"; vapid_subject "mailto:ops@example.com"
        group("Redis") { metric("Redis is up", verify: true) { true } }
        group("Billing") { metric("Invoices late", verify: true) { false } }
        page :infra, groups: ["Redis"]
        page :money, groups: ["Billing"]
      end
      tick
      assert_empty @pushes[@infra.endpoint]
      assert_equal 1, @pushes[@money.endpoint].size
    end

    test "on_change is per page too" do
      MaxPage.setup do
        vapid_public_key "pub"; vapid_private_key "priv"; vapid_subject "mailto:ops@example.com"
        push_mode :on_change
        group("Redis") { metric("Redis is up", verify: true) { $redis_ok } }
        group("Billing") { metric("Invoices late", verify: true) { true } }
        page :infra, groups: ["Redis"]
        page :money, groups: ["Billing"]
      end
      $redis_ok = true
      tick(Time.utc(2026, 1, 1, 10))
      $redis_ok = false
      tick(Time.utc(2026, 1, 1, 11))

      assert_equal 1, @pushes[@infra.endpoint].size
      assert_equal 1, @pushes[@admin.endpoint].size
      assert_empty @pushes[@money.endpoint]
    ensure
      $redis_ok = nil
    end

    test "each page with a recipient gets its own email, with only its metrics" do
      tick
      mails = ActionMailer::Base.deliveries
      assert_equal %w[all@example.com infra@example.com], mails.flat_map(&:to).sort

      infra = mails.find { |m| m.to == ["infra@example.com"] }
      assert_includes infra.body.to_s, "Redis is up"
      assert_not_includes infra.body.to_s, "Invoices late"

      main = mails.find { |m| m.to == ["all@example.com"] }
      assert_includes main.body.to_s, "Invoices late"
    end

    test "the email limit is counted per page" do
      tick(Time.utc(2026, 1, 1, 8))
      tick(Time.utc(2026, 1, 1, 9))
      assert_equal 2, ActionMailer::Base.deliveries.size
      assert_equal %w[email email:infra], Delivery.order(:channel).pluck(:channel)
    end

    test "a device whose page was removed from the configuration is skipped" do
      MaxPage.setup do
        vapid_public_key "pub"; vapid_private_key "priv"; vapid_subject "mailto:ops@example.com"
        metric("Redis is up", verify: true) { false }
      end
      tick
      assert_equal 1, @pushes[@admin.endpoint].size
      assert_empty @pushes[@infra.endpoint]
    end

    test "mutes and pages combine" do
      Mute.create!(push_subscription: @admin, level: "group", target: "Billing")
      tick
      assert_equal "Needs attention: Redis is up", @pushes[@admin.endpoint].first["body"]
    end
  end
end
