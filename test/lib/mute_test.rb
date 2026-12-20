require "test_helper"

module MaxPage
  class MuteTest < ActiveSupport::TestCase
    setup do
      [MetricState, Event, Sample, Delivery, Mute, PushSubscription].each(&:delete_all)
      ActionMailer::Base.deliveries.clear
      @pushes = Hash.new { |h, k| h[k] = [] }
      pushes = @pushes
      @original = WebPush.method(:payload_send)
      WebPush.define_singleton_method(:payload_send) { |**args| pushes[args[:endpoint]] << JSON.parse(args[:message]) }

      @phone = PushSubscription.register!(endpoint: "https://push.example/phone", p256dh: "k", auth: "a")
      @laptop = PushSubscription.register!(endpoint: "https://push.example/laptop", p256dh: "k", auth: "a")
    end

    teardown do
      WebPush.define_singleton_method(:payload_send, @original)
      MaxPage.setup { }
    end

    def configure(&extra)
      MaxPage.setup do
        vapid_public_key "pub"
        vapid_private_key "priv"
        vapid_subject "mailto:ops@example.com"
        email_to "ops@example.com"
        group("Services") { metric("Redis", verify: true) { false } }
        group("Batch") { metric("Late jobs", verify: true) { false } }
        metric("Loose", verify: true) { false }
        instance_eval(&extra) if extra
      end
    end

    def tick(at = Time.utc(2026, 1, 1, 10))
      Notifier.new(Checker.new(now: at).call).call
    end

    test "covers? by level" do
      configure
      redis, late, loose = MaxPage.config.metrics

      group = Mute.new(level: "group", target: "Services")
      assert group.covers?(redis)
      assert_not group.covers?(late)
      assert_not group.covers?(loose)

      assert Mute.new(level: "group", target: "").covers?(loose), "empty target means metrics without group"
      assert Mute.new(level: "metric", target: late.key).covers?(late)
      assert_not Mute.new(level: "metric", target: late.key).covers?(redis)
      assert Mute.new(level: "all").covers?(redis)
    end

    test "active ignores expired snoozes" do
      Mute.create!(push_subscription: @phone, level: "all", muted_until: 1.hour.ago)
      Mute.create!(push_subscription: @phone, level: "group", target: "A", muted_until: 1.hour.from_now)
      Mute.create!(push_subscription: @phone, level: "group", target: "B")
      assert_equal 2, Mute.active.count
    end

    test "each device gets only what it did not mute" do
      configure
      Mute.create!(push_subscription: @phone, level: "group", target: "Services")
      Mute.create!(push_subscription: @phone, level: "metric", target: "|Loose")
      tick

      assert_equal "Needs attention: Late jobs", @pushes[@phone.endpoint].first["body"]
      assert_includes @pushes[@laptop.endpoint].first["body"], "Redis"
      assert_includes @pushes[@laptop.endpoint].first["body"], "Late jobs"
    end

    test "a snoozed device receives nothing, and receives again after it expires" do
      configure
      Mute.create!(push_subscription: @phone, level: "all", muted_until: Time.utc(2026, 1, 1, 12))

      tick(Time.utc(2026, 1, 1, 10))
      assert_empty @pushes[@phone.endpoint]
      assert_equal 1, @pushes[@laptop.endpoint].size

      tick(Time.utc(2026, 1, 1, 13))
      assert_equal 1, @pushes[@phone.endpoint].size
    end

    test "a device that muted everything that is failing is skipped" do
      configure { push_mode :on_change }
      Mute.create!(push_subscription: @phone, level: "group", target: "Services")
      Mute.create!(push_subscription: @phone, level: "group", target: "Batch")
      Mute.create!(push_subscription: @phone, level: "group", target: "")

      lines = tick
      assert_empty @pushes[@phone.endpoint]
      assert_equal 1, @pushes[@laptop.endpoint].size
      assert_match(/1 muted/, lines.join)
    end

    test "muting is per device in on_change mode too" do
      configure { push_mode :on_change }
      Mute.create!(push_subscription: @phone, level: "group", target: "Batch")
      tick

      assert_not_includes @pushes[@phone.endpoint].first["body"], "Late jobs"
      assert_includes @pushes[@laptop.endpoint].first["body"], "Late jobs"
    end

    test "muting a device does not affect the email" do
      configure
      Mute.create!(push_subscription: @phone, level: "all")
      tick
      assert_equal 1, ActionMailer::Base.deliveries.size
    end

    test "removing a device removes its mutes" do
      Mute.create!(push_subscription: @phone, level: "all")
      assert_difference -> { Mute.count }, -1 do
        @phone.destroy
      end
    end
  end
end
