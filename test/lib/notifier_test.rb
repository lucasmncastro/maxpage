require "test_helper"

module MaxPage
  class NotifierTest < ActiveSupport::TestCase
    setup do
      [MetricState, Event, Sample, Delivery, PushSubscription].each(&:delete_all)
      ActionMailer::Base.deliveries.clear
      @healthy = true
      @pushes = []
      pushes = @pushes
      @original = WebPush.method(:payload_send)
      WebPush.define_singleton_method(:payload_send) { |**args| pushes << JSON.parse(args[:message]) }
    end

    teardown do
      WebPush.define_singleton_method(:payload_send, @original)
      MaxPage.setup { }
    end

    def configure(&extra)
      healthy = -> { @healthy }
      MaxPage.setup do
        email_to "ops@example.com"
        vapid_public_key "pub"
        vapid_private_key "priv"
        vapid_subject "mailto:ops@example.com"
        metric("Redis", verify: true) { healthy.call }
        instance_eval(&extra) if extra
      end
      PushSubscription.register!(endpoint: "https://push.example/1", p256dh: "k", auth: "a")
    end

    def tick(at)
      report = Checker.new(now: at).call
      Notifier.new(report).call
    end

    test "push on_change sends when something starts failing, not on every run" do
      configure { push_mode :on_change }
      tick(Time.utc(2026, 1, 1, 10))
      assert_empty @pushes

      @healthy = false
      tick(Time.utc(2026, 1, 1, 11))
      assert_equal 1, @pushes.size
      assert_includes @pushes.last["body"], "New: Redis"

      tick(Time.utc(2026, 1, 1, 12))
      assert_equal 1, @pushes.size, "no repeat while it keeps failing"
    end

    test "push on_change announces recovery and reminders" do
      configure { push_mode :on_change; push_reminder_every 3.hours }
      @healthy = false
      tick(Time.utc(2026, 1, 1, 10))
      tick(Time.utc(2026, 1, 1, 12))
      assert_equal 1, @pushes.size

      tick(Time.utc(2026, 1, 1, 13, 1))
      assert_includes @pushes.last["body"], "Still failing: Redis"

      @healthy = true
      tick(Time.utc(2026, 1, 1, 14))
      assert_includes @pushes.last["body"], "Recovered: Redis"
      assert_equal "It's all right!", @pushes.last["title"]
    end

    test "push on_change ignores metrics with notify: false" do
      configure { push_mode :on_change; metric("Noisy", verify: true, notify: false) { false } }
      tick(Time.utc(2026, 1, 1, 10))
      tick(Time.utc(2026, 1, 1, 11))
      assert_empty @pushes
    end

    test "push every_run keeps the old behaviour" do
      configure
      @healthy = false
      tick(Time.utc(2026, 1, 1, 10))
      tick(Time.utc(2026, 1, 1, 11))
      assert_equal 2, @pushes.size
    end

    test "email_every limits the email to once per period while push keeps its own pace" do
      configure { email_every 24.hours }
      @healthy = false
      tick(Time.utc(2026, 1, 1, 8))
      tick(Time.utc(2026, 1, 1, 9))
      tick(Time.utc(2026, 1, 1, 10))
      assert_equal 1, ActionMailer::Base.deliveries.size
      assert_equal 3, @pushes.size

      tick(Time.utc(2026, 1, 2, 8, 1))
      assert_equal 2, ActionMailer::Base.deliveries.size
    end

    test "email is limited to once a day by default" do
      configure
      @healthy = false
      tick(Time.utc(2026, 1, 1, 8))
      tick(Time.utc(2026, 1, 1, 9))
      assert_equal 1, ActionMailer::Base.deliveries.size
    end

    test "email_every false emails on every run" do
      configure { email_every false }
      @healthy = false
      tick(Time.utc(2026, 1, 1, 8))
      tick(Time.utc(2026, 1, 1, 9))
      assert_equal 2, ActionMailer::Base.deliveries.size
    end

    test "email does not include metrics with notify: false" do
      configure { metric("Noisy", verify: true, notify: false) { false } }
      @healthy = true
      tick(Time.utc(2026, 1, 1, 8))
      assert_empty ActionMailer::Base.deliveries
    end

    test "describe lists a few names and summarises many by group" do
      metrics = 5.times.map { |i| Metric.new.tap { |m| m.name = "M#{i}"; m.group = Group.new.tap { |g| g.name = i < 3 ? "A" : "B" } } }
      assert_equal "M0, M1", PushNotifier.describe(metrics.first(2))
      assert_equal "5 metrics (A: 3, B: 2)", PushNotifier.describe(metrics)
    end
  end
end
