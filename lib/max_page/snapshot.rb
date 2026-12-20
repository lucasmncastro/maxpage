module MaxPage
  # The status as plain data, for the JSON endpoint. By default it reads what the last
  # `rake maxpage:check` recorded (cheap to poll); `live: true` runs the metrics now.
  class Snapshot
    def initialize(config: MaxPage.config, page: nil, live: false)
      @config = config
      @page = page || config.default_page
      @live = live || !Checker.available?
    end

    def live?
      @live
    end

    def as_json(*)
      metrics = @page.selected_metrics
      metrics.each(&:run) if live?
      states = live? ? {} : MetricState.where(key: metrics.map(&:key)).index_by(&:key)

      entries = metrics.map { |metric| entry(metric, states[metric.key]) }
      checked = entries.map { |e| e[:checked_at] }.compact.max

      {
        status: entries.all? { |e| e[:ok] != false } ? 'ok' : 'warning',
        message: entries.all? { |e| e[:ok] != false } ? @config.success_message : @config.warning_message,
        page: @page.name,
        title: @page.title,
        source: live? ? 'live' : 'recorded',
        checked_at: checked,
        failing: entries.count { |e| e[:ok] == false },
        metrics: entries
      }
    end

    private

    def entry(metric, state)
      base = {
        key: metric.key, name: metric.name, group: metric.group&.name,
        description: metric.description, verify: metric.verify, notify: metric.notify?
      }

      if live?
        ok = !(metric.verify? && !metric.ok?)
        base.merge(value: metric.value.as_json, ok: ok, changed_at: nil, checked_at: Time.current)
      elsif state
        base.merge(value: state.value, ok: state.ok, changed_at: state.last_changed_at, checked_at: state.last_checked_at)
      else
        # Not checked yet: `ok` is unknown.
        base.merge(value: nil, ok: nil, changed_at: nil, checked_at: nil)
      end
    end
  end
end
