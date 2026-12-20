require "test_helper"

module MaxPage
  class PagesTest < ActionDispatch::IntegrationTest
    include Engine.routes.url_helpers

    setup do
      [MetricState, Event, Sample, Delivery, Mute, PushSubscription].each(&:delete_all)
      MaxPage.setup do
        vapid_public_key "pub"
        vapid_private_key "priv"
        vapid_subject "mailto:ops@example.com"
        api_token "global-token"

        group("Redis") { metric("Redis is up", verify: true) { true } }
        group("Billing") { metric("Invoices late", verify: { max: 0 }) { 2 } }

        page :infra, title: "Infra team", groups: ["Redis"]
        page :money, title: "Money", groups: ["Billing"] do
          api_token "money-token"
        end
      end
    end

    teardown { MaxPage.setup { } }

    test "the main page shows everything and links to the teams" do
      get root_url
      assert_select ".list-group-item", text: /Redis is up/
      assert_select ".list-group-item", text: /Invoices late/
      assert_select "a[href$='/pages/infra']", text: "Infra team"
    end

    test "a team page shows only its groups and its own status" do
      get root_url(page: "infra")
      assert_response :success
      assert_select ".list-group-item", text: /Redis is up/
      assert_select ".list-group-item", text: /Invoices late/, count: 0
      assert_select "h1", text: "It's all right!"
      assert_select "title", text: "Infra team"

      get root_url(page: "money")
      assert_select "h1", text: "Something is wrong!"
    end

    test "unknown page is 404" do
      get root_url(page: "nope")
      assert_response :not_found
      get notifications_url(page: "nope")
      assert_response :not_found
    end

    test "links stay inside the team page" do
      get notifications_url(page: "infra")
      assert_response :success
      assert_select "a[href$='/pages/infra']", text: /Back/
      assert_select "#push-panel[data-subscribe-url$='/pages/infra/subscriptions']"
      assert_select "#push-panel[data-service-worker-url$='/pages/infra/service-worker.js']"
      assert_select "#push-panel[data-scope$='/pages/infra/']"
    end

    test "the mute panel lists only the page's groups" do
      get notifications_url(page: "infra")
      assert_select "#mute-panel [data-mute-target=Redis]"
      assert_select "#mute-panel [data-mute-target=Billing]", count: 0
    end

    test "the manifest and service worker belong to the page" do
      get manifest_notifications_url(page: "infra")
      json = JSON.parse(response.body)
      assert_equal "Infra team", json["name"]
      assert json["start_url"].end_with?("/pages/infra")
      assert json["scope"].end_with?("/pages/infra/")

      get service_worker_notifications_url(page: "infra")
      assert_response :success
    end

    test "global before_action runs first, then the page's" do
      calls = []
      MaxPage.setup do
        before_action { calls << :global }
        page(:infra) { before_action { calls << :page } }
      end

      get root_url(page: "infra")
      assert_equal %i[global page], calls

      calls.clear
      get root_url(page: nil)
      assert_equal [:global], calls
    end

    test "the page's before_action can block access, and the global one stops it earlier" do
      MaxPage.setup do
        metric("X") { 1 }
        page(:infra) { before_action { head :forbidden } }
        page(:other)
      end
      get root_url(page: "infra")
      assert_response :forbidden
      get root_url(page: "other")
      assert_response :success
    end

    test "a device subscribes to the page it is on" do
      post subscriptions_url(page: "infra"), params: { endpoint: "https://push.example/1", keys: { p256dh: "k", auth: "a" } }, as: :json
      assert_response :created
      assert_equal "infra", PushSubscription.last.page

      post subscriptions_url(page: nil), params: { endpoint: "https://push.example/2", keys: { p256dh: "k", auth: "a" } }, as: :json
      assert_equal "default", PushSubscription.find_by(endpoint: "https://push.example/2").page
    end

    test "metrics.json is per page" do
      get metrics_url(page: "infra", format: :json, live: 1), headers: { "Authorization" => "Bearer global-token" }
      json = JSON.parse(response.body)
      assert_equal "infra", json["page"]
      assert_equal ["Redis is up"], json["metrics"].map { |m| m["name"] }
      assert_equal "ok", json["status"]
    end

    test "a page can have its own api token" do
      get metrics_url(page: "money", format: :json), headers: { "Authorization" => "Bearer money-token" }
      assert_response :success

      MaxPage.setup do
        before_action { head :unauthorized }
        api_token "global-token"
        page(:money) { api_token "money-token" }
      end
      get metrics_url(page: "money", format: :json), headers: { "Authorization" => "Bearer global-token" }
      assert_response :unauthorized, "the page token replaces the global one"
    end

    test "history only shows the page's metrics" do
      Event.create!(metric_key: "Redis|Redis is up", group_name: "Redis", name: "Redis is up", kind: "failed", occurred_at: 1.hour.ago)
      Event.create!(metric_key: "Billing|Invoices late", group_name: "Billing", name: "Invoices late", kind: "failed", occurred_at: 1.hour.ago)

      get history_url(page: "infra")
      assert_select "tbody tr", 1
      assert_select "td", text: /Redis is up/

      get history_url(page: nil)
      assert_select "tbody tr", 2
    end
  end
end
