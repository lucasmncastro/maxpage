require "test_helper"

module MaxPage
  class MutesControllerTest < ActionDispatch::IntegrationTest
    include Engine.routes.url_helpers

    setup do
      [Mute, PushSubscription].each(&:delete_all)
      MaxPage.setup do
        vapid_public_key "pub"
        vapid_private_key "priv"
        vapid_subject "mailto:ops@example.com"
        group("Services") { metric("Redis", verify: true) { true } }
        group("Quiet", notify: false) { metric("Batch", verify: true) { true } }
        metric("Loose", verify: true) { true }
      end
      @device = PushSubscription.register!(endpoint: "https://push.example/me", p256dh: "k", auth: "a")
    end

    teardown { MaxPage.setup { } }

    def body(**params) = { endpoint: @device.endpoint }.merge(params)

    test "creates a permanent mute for a group" do
      post mutes_url, params: body(level: "group", target: "Services"), as: :json
      assert_response :created
      mute = @device.mutes.first
      assert_equal ["group", "Services", nil], [mute.level, mute.target, mute.muted_until]
    end

    test "creates a snooze that expires" do
      freeze_time do
        post mutes_url, params: body(level: "all", minutes: 60), as: :json
        assert_response :created
        assert_equal 1.hour.from_now.to_i, @device.mutes.first.muted_until.to_i
      end
    end

    test "muting the same thing twice keeps a single record" do
      2.times { post mutes_url, params: body(level: "metric", target: "|Loose"), as: :json }
      assert_equal 1, @device.mutes.count
    end

    test "lists only active mutes of this device" do
      other = PushSubscription.register!(endpoint: "https://push.example/other", p256dh: "k", auth: "a")
      Mute.create!(push_subscription: other, level: "all")
      Mute.create!(push_subscription: @device, level: "group", target: "Services")
      Mute.create!(push_subscription: @device, level: "all", muted_until: 1.hour.ago)

      get mutes_url(endpoint: @device.endpoint)
      mutes = JSON.parse(response.body)["mutes"]
      assert_equal [["group", "Services"]], mutes.map { |m| [m["level"], m["target"]] }
    end

    test "turns a mute back on" do
      Mute.create!(push_subscription: @device, level: "group", target: "Services")
      delete mutes_url, params: body(level: "group", target: "Services"), as: :json
      assert_response :no_content
      assert_equal 0, @device.mutes.count
    end

    test "rejects an unknown level" do
      post mutes_url, params: body(level: "everything"), as: :json
      assert_response :unprocessable_entity
    end

    test "unknown device is 404" do
      post mutes_url, params: { endpoint: "https://nope", level: "all" }, as: :json
      assert_response :not_found
    end

    test "honours before_action" do
      MaxPage.setup do
        vapid_public_key "pub"; vapid_private_key "priv"; vapid_subject "mailto:a@b.c"
        before_action { head :unauthorized }
      end
      post mutes_url, params: body(level: "all"), as: :json
      assert_response :unauthorized
    end

    test "panel lists groups and metrics, locking the ones off for everyone" do
      get notifications_url
      assert_select "#mute-panel [data-mute-level=group][data-mute-target=Services]:not([disabled])"
      assert_select "#mute-panel [data-mute-level=group][data-mute-target=Quiet][disabled]"
      assert_select "#mute-panel [data-mute-level=metric][data-mute-target='|Loose']"
    end
  end
end
