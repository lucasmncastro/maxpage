require "test_helper"

module MaxPage
  class PageTest < ActiveSupport::TestCase
    teardown { MaxPage.setup { } }

    def configure(&extra)
      MaxPage.setup do
        metric("Loose") { 1 }
        metric("Standalone", verify: true) { true }
        group("Redis") { metric("Up", verify: true) { true } }
        group("Batch") { metric("Late", verify: true) { true } }
        instance_eval(&extra) if extra
      end
    end

    test "the default page has every metric and group" do
      configure
      page = MaxPage.config.default_page
      assert page.default?
      assert_equal 4, page.selected_metrics.size
      assert_equal %w[Redis Batch], page.selected_groups.map(&:name)
      assert_equal %w[Loose Standalone], page.loose_metrics.map(&:name)
    end

    test "a team page selects groups and individual metrics" do
      configure { page(:infra, title: "Infra", groups: ["Redis"], metrics: ["Standalone"]) }
      page = MaxPage.config.find_page("infra")

      assert_equal %w[Standalone Up], page.selected_metrics.map(&:name).sort
      assert_equal ["Redis"], page.selected_groups.map(&:name)
      assert_equal ["Standalone"], page.loose_metrics.map(&:name)
      assert_equal "Infra", page.title
    end

    test "a metric inside a group that is not selected shows as a loose metric when picked by name" do
      configure { page(:ops) { metrics "Late" } }
      page = MaxPage.config.find_page(:ops)
      assert_equal ["Late"], page.loose_metrics.map(&:name)
      assert_empty page.selected_groups
    end

    test "block form accepts the same options plus before_action" do
      configure do
        page :infra do
          title "Infra team"
          groups "Redis"
          email_to "infra@example.com"
          before_action { :guard }
        end
      end
      page = MaxPage.config.find_page("infra")
      assert_equal "Infra team", page.title
      assert_equal "infra@example.com", page.email_to
      assert page.before_action
    end

    test "the default page email is the global one, a team without email has none" do
      configure { email_to "all@example.com"; page(:infra, groups: ["Redis"]) }
      assert_equal "all@example.com", MaxPage.config.default_page.email_to
      assert_nil MaxPage.config.find_page("infra").email_to
    end

    test "title falls back to the name, and to the global title for the default page" do
      configure { title "Acme"; page(:infra_team) }
      assert_equal "Acme", MaxPage.config.default_page.title
      assert_equal "Infra team", MaxPage.config.find_page("infra_team").title
    end

    test "rejects invalid, reserved and duplicated names" do
      assert_raises(ArgumentError) { MaxPage.setup { page "bad name" } }
      assert_raises(ArgumentError) { MaxPage.setup { page "default" } }
      assert_raises(ArgumentError) { MaxPage.setup { page :a; page :a } }
    end

    test "find_page" do
      configure { page :infra }
      assert MaxPage.config.find_page(nil).default?
      assert MaxPage.config.find_page("default").default?
      assert_equal "infra", MaxPage.config.find_page("infra").name
      assert_nil MaxPage.config.find_page("nope")
    end
  end
end
