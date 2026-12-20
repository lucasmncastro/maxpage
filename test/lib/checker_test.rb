require "test_helper"

module MaxPage
  class CheckerTest < ActiveSupport::TestCase
    setup do
      [MetricState, Event, Sample, Delivery].each(&:delete_all)
      @healthy = true
    end

    teardown { MaxPage.setup { } }

    def configure(&extra)
      healthy = -> { @healthy }
      MaxPage.setup do
        metric("Redis", verify: true) { healthy.call }
        instance_eval(&extra) if extra
      end
    end

    def run_check(at)
      Checker.new(now: at).call
    end

    test "a metric that was never seen failing does not create an event" do
      configure
      report = run_check(Time.utc(2026, 1, 1, 10))
      assert_empty report.newly_failed
      assert_equal 0, Event.count
      assert_equal 1, MetricState.count
    end

    test "detects a new failure once, then a recovery" do
      configure
      run_check(Time.utc(2026, 1, 1, 10))

      @healthy = false
      report = run_check(Time.utc(2026, 1, 1, 11))
      assert_equal ["Redis"], report.newly_failed.map(&:name)

      report = run_check(Time.utc(2026, 1, 1, 12))
      assert_empty report.newly_failed, "still failing is not a new failure"

      @healthy = true
      report = run_check(Time.utc(2026, 1, 1, 13))
      assert_equal ["Redis"], report.recovered.map(&:name)
      assert_equal %w[failed recovered], Event.order(:occurred_at).pluck(:kind)
    end

    test "reminds about a metric that keeps failing, counting from the last notification" do
      configure { push_reminder_every 6.hours }
      @healthy = false
      run_check(Time.utc(2026, 1, 1, 10))
      Checker.mark_notified([MaxPage.config.metrics.first], now: Time.utc(2026, 1, 1, 10))

      assert_empty run_check(Time.utc(2026, 1, 1, 15)).reminders
      assert_equal ["Redis"], run_check(Time.utc(2026, 1, 1, 16, 1)).reminders.map(&:name)
    end

    test "notify: false on a metric still records but never reports" do
      MaxPage.setup { metric("Noisy", verify: true, notify: false) { false } }
      run_check(Time.utc(2026, 1, 1, 10)) # first sight, already failing
      report = run_check(Time.utc(2026, 1, 1, 11))

      assert_equal 1, report.failed.size
      assert_empty report.notifiable_failed
      assert_empty report.newly_failed
      assert_equal 1, Event.where(kind: "failed").count
    end

    test "notify: false on a group applies to its metrics" do
      MaxPage.setup do
        group("Batch", notify: false) { metric("Late jobs", verify: true) { false } }
      end
      assert_empty run_check(Time.utc(2026, 1, 1, 10)).notifiable_failed
    end

    test "samples are recorded on change or once per hour, not on every run" do
      MaxPage.setup { metric("Users") { 42 } }
      run_check(Time.utc(2026, 1, 1, 10, 0))
      run_check(Time.utc(2026, 1, 1, 10, 15))
      run_check(Time.utc(2026, 1, 1, 10, 30))
      assert_equal 1, Sample.count

      run_check(Time.utc(2026, 1, 1, 11, 1))
      assert_equal 2, Sample.count
    end

    test "old events and samples are pruned" do
      MaxPage.setup { history_retention 7.days; metric("Users") { 1 } }
      Event.create!(metric_key: "|Users", name: "Users", kind: "failed", occurred_at: Time.utc(2025, 12, 1))
      Sample.create!(metric_key: "|Users", ok: true, checked_at: Time.utc(2025, 12, 1))

      run_check(Time.utc(2026, 1, 1))
      assert_equal 0, Event.count
      assert_equal 1, Sample.count
    end
  end
end
