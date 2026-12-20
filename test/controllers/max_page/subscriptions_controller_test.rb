require "test_helper"

module MaxPage
  class SubscriptionsControllerTest < ActionDispatch::IntegrationTest
    include Engine.routes.url_helpers

    setup do
      PushSubscription.delete_all
      MaxPage.setup do
        vapid_public_key "pub"
        vapid_private_key "priv"
        vapid_subject "mailto:ops@example.com"
      end
    end

    teardown { MaxPage.setup { } }

    def subscription_params(endpoint = "https://push.example/1")
      { endpoint: endpoint, keys: { p256dh: "key", auth: "secret" } }
    end

    test "creates a subscription" do
      assert_difference -> { PushSubscription.count }, 1 do
        post subscriptions_url, params: subscription_params, as: :json
      end
      assert_response :created
    end

    test "rejects an incomplete subscription" do
      post subscriptions_url, params: { endpoint: "https://push.example/1" }, as: :json
      assert_response :unprocessable_entity
    end

    test "removes a subscription" do
      PushSubscription.register!(endpoint: "https://push.example/1", p256dh: "k", auth: "a")
      assert_difference -> { PushSubscription.count }, -1 do
        delete subscriptions_url, params: { endpoint: "https://push.example/1" }, as: :json
      end
      assert_response :no_content
    end

    test "test endpoint returns 404 for an unknown device" do
      post ping_subscriptions_url, params: { endpoint: "https://nope" }, as: :json
      assert_response :not_found
    end

    test "test endpoint pushes only to the requesting device" do
      PushSubscription.register!(endpoint: "https://push.example/1", p256dh: "k", auth: "a")
      PushSubscription.register!(endpoint: "https://push.example/2", p256dh: "k", auth: "a")
      endpoints = []
      original = WebPush.method(:payload_send)
      WebPush.define_singleton_method(:payload_send) { |**args| endpoints << args[:endpoint] }

      post ping_subscriptions_url, params: { endpoint: "https://push.example/1" }, as: :json

      assert_response :success
      assert_equal ["https://push.example/1"], endpoints
      assert_equal 1, JSON.parse(response.body)["sent"]
    ensure
      WebPush.define_singleton_method(:payload_send, original)
    end

    test "is unavailable when push is not configured" do
      MaxPage.setup { }
      post subscriptions_url, params: subscription_params, as: :json
      assert_response :service_unavailable
    end

    test "honours the configured before_action" do
      MaxPage.setup do
        vapid_public_key "pub"
        vapid_private_key "priv"
        vapid_subject "mailto:ops@example.com"
        before_action { head :unauthorized }
      end
      post subscriptions_url, params: subscription_params, as: :json
      assert_response :unauthorized
    end
  end
end
