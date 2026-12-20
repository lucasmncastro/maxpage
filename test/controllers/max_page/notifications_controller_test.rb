require "test_helper"

module MaxPage
  class NotificationsControllerTest < ActionDispatch::IntegrationTest
    include Engine.routes.url_helpers

    setup do
      PushSubscription.delete_all
      MaxPage.setup do
        vapid_public_key "BPublicKey"
        vapid_private_key "private"
        vapid_subject "mailto:ops@example.com"
        metric("Health", verify: true) { true }
      end
    end

    teardown { MaxPage.setup { } }

    test "panel shows the subscribe controls when push is configured" do
      get notifications_url
      assert_response :success
      assert_select "#push-panel[data-vapid-public-key=BPublicKey]"
      assert_select "#push-subscribe"
    end

    test "panel explains how to configure push when keys are missing" do
      MaxPage.setup { }
      get notifications_url
      assert_response :success
      assert_select ".alert-warning", text: /not configured/
      assert_select "#push-panel", count: 0
    end

    test "status page links to the panel only when push is configured" do
      get metrics_index_url
      assert_select "a[href$='/notifications']"

      MaxPage.setup { metric("Health", verify: true) { true } }
      get metrics_index_url
      assert_select "a[href$='/notifications']", count: 0
    end

    test "serves the service worker as javascript" do
      get service_worker_notifications_url
      assert_response :success
      assert_match %r{javascript}, response.media_type
      assert_includes response.body, "showNotification"
    end

    test "serves a web manifest" do
      get manifest_notifications_url
      assert_response :success
      assert_equal "standalone", JSON.parse(response.body)["display"]
    end

    test "panel honours the configured before_action" do
      MaxPage.setup do
        before_action { head :unauthorized }
      end
      get notifications_url
      assert_response :unauthorized
    end
  end
end
