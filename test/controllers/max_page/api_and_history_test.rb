require "test_helper"

module MaxPage
  class ApiAndHistoryTest < ActionDispatch::IntegrationTest
    include Engine.routes.url_helpers

    setup do
      [MetricState, Event, Sample].each(&:delete_all)
      MaxPage.setup do
        metric("Users", verify: { min: 1 }) { 5 }
        group("Services") { metric("Redis", verify: true, notify: false) { false } }
      end
    end

    teardown { MaxPage.setup { } }

    test "metrics.json serves the recorded state without running the metrics" do
      Checker.new.call
      MaxPage.config.metrics.each { |m| m.block = -> { raise "must not run" } }

      get metrics_url(format: :json)
      assert_response :success
      json = JSON.parse(response.body)

      assert_equal "recorded", json["source"]
      assert_equal "warning", json["status"]
      assert_equal 1, json["failing"]
      redis = json["metrics"].find { |m| m["name"] == "Redis" }
      assert_equal false, redis["ok"]
      assert_equal false, redis["notify"]
      assert_equal "Services", redis["group"]
    end

    test "metrics.json?live=1 runs the metrics now" do
      get metrics_url(format: :json, live: 1)
      assert_equal "live", JSON.parse(response.body)["source"]
    end

    test "metrics.json reports unknown state before the first check" do
      get metrics_url(format: :json)
      assert_nil JSON.parse(response.body)["metrics"].first["ok"]
    end

    test "a bearer token opens the JSON even behind before_action" do
      MaxPage.setup do
        api_token "s3cret"
        before_action { head :unauthorized }
        metric("Users") { 1 }
      end

      get metrics_url(format: :json)
      assert_response :unauthorized

      get metrics_url(format: :json), headers: { "Authorization" => "Bearer s3cret" }
      assert_response :success

      get metrics_url(format: :json), headers: { "Authorization" => "Bearer wrong" }
      assert_response :unauthorized

      get metrics_url, headers: { "Authorization" => "Bearer s3cret" }
      assert_response :unauthorized, "the token is for JSON only"
    end

    test "history lists events and filters them" do
      Event.create!(metric_key: "|Users", name: "Users", kind: "failed", occurred_at: 1.hour.ago)
      Event.create!(metric_key: "Services|Redis", group_name: "Services", name: "Redis", kind: "failed", occurred_at: 2.hours.ago)
      Event.create!(metric_key: "Services|Redis", group_name: "Services", name: "Redis", kind: "recovered", occurred_at: 1.hour.ago)
      Event.create!(metric_key: "|Users", name: "Users", kind: "failed", occurred_at: 40.days.ago)

      get history_url
      assert_response :success
      assert_select "tbody tr", 3

      get history_url(group: "Services")
      assert_select "tbody tr", 2

      get history_url(kind: "recovered")
      assert_select "tbody tr", 1

      get history_url(group: "-")
      assert_select "tbody tr", 1

      get history_url(days: 90)
      assert_select "tbody tr", 4
    end

    test "history shows recorded values when a metric is chosen" do
      Checker.new.call
      get history_url(metric: "|Users")
      assert_select "div.card-header", text: /Recorded values/
    end

    test "history as json" do
      Event.create!(metric_key: "|Users", name: "Users", kind: "failed", occurred_at: 1.hour.ago)
      get history_url(format: :json)
      assert_equal 1, JSON.parse(response.body)["events"].size
    end

    test "history honours before_action" do
      MaxPage.setup { before_action { head :unauthorized } }
      get history_url
      assert_response :unauthorized
    end
  end
end
