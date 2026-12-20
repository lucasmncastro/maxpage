module MaxPage
  # Runs every metric once, records what happened (state, incidents, samples)
  # and tells what changed since the last run.
  class Checker
    Report = Struct.new(:metrics, :failed, :notifiable_failed, :newly_failed, :recovered, :reminders, :states, :now, keyword_init: true) do
      def all_ok?
        failed.empty?
      end
    end

    # The history tables exist (the host app ran `max_page:install:migrations` + `db:migrate`).
    def self.available?
      [MetricState, Event, Sample, Delivery].all?(&:table_exists?)
    rescue ActiveRecord::ActiveRecordError
      false
    end

    def initialize(config: MaxPage.config, now: Time.current)
      @config = config
      @now = now
    end

    def call
      metrics = @config.metrics
      metrics.each(&:run)
      failed = metrics.select { |m| m.verify? && !m.ok? }

      report = Report.new(
        metrics: metrics, failed: failed, notifiable_failed: failed.select(&:notify?),
        newly_failed: [], recovered: [], reminders: [], states: {}, now: @now
      )

      if self.class.available?
        metrics.each { |metric| record(metric, report) }
        prune
      end

      report
    end

    # Remember that these metrics were announced, so reminders count from now.
    def self.mark_notified(metrics, now: Time.current)
      return if metrics.empty? || !available?

      MetricState.where(key: metrics.map(&:key)).update_all(last_notified_at: now)
    end

    private

    def record(metric, report)
      ok = !(metric.verify? && !metric.ok?)
      encoded = MetricState.encode(metric.value)

      state = MetricState.find_or_initialize_by(key: metric.key)
      first_time = state.new_record?
      previous_value = state.value_json
      previous_ok = state.ok
      changed = first_time ? !ok : previous_ok != ok

      state.group_name = metric.group&.name
      state.name = metric.name
      state.ok = ok
      state.value_json = encoded
      state.last_checked_at = @now

      if first_time || changed
        state.last_changed_at = @now
        state.last_notified_at = nil
      end

      if changed
        Event.create!(
          metric_key: metric.key, group_name: state.group_name, name: metric.name,
          kind: ok ? 'recovered' : 'failed', value_json: encoded, occurred_at: @now
        )
        (ok ? report.recovered : report.newly_failed) << metric if metric.notify?
      elsif !ok && metric.notify? && reminder_due?(state)
        report.reminders << metric
      end

      if sample_due?(state, first_time || changed || previous_value != encoded)
        Sample.create!(metric_key: metric.key, value_json: encoded, ok: ok, checked_at: @now)
        state.last_sampled_at = @now
      end

      state.save!
      report.states[metric.key] = state
    end

    def reminder_due?(state)
      every = @config.push_reminder_every
      return false unless every

      @now - (state.last_notified_at || state.last_changed_at || @now) >= every.to_i
    end

    def sample_due?(state, value_changed)
      value_changed || state.last_sampled_at.nil? ||
        @now - state.last_sampled_at >= @config.history_sample_every.to_i
    end

    def prune
      limit = @now - @config.history_retention.to_i
      Event.where('occurred_at < ?', limit).delete_all
      Sample.where('checked_at < ?', limit).delete_all
      Delivery.where('sent_at < ?', limit).delete_all
    end
  end
end
