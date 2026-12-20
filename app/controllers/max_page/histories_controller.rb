module MaxPage
  # What happened in the last days: failures and recoveries, with filters.
  class HistoriesController < ApplicationController
    layout 'max_page/application'

    skip_before_action :run_configured_before_action, if: :valid_api_token?

    DAYS = [1, 3, 7, 14, 30, 90].freeze
    LIMIT = 500

    def index
      @title = [@page.title, 'History'].compact.join(' · ')
      @available = Checker.available?
      return render_unavailable unless @available

      @days = DAYS.include?(params[:days].to_i) ? params[:days].to_i : 7
      @group = params[:group].presence
      @metric_key = params[:metric].presence
      @kind = Event::KINDS.include?(params[:kind]) ? params[:kind] : nil

      page_keys = @page.default? ? nil : @page.keys
      events = Event.where('occurred_at >= ?', @days.days.ago)
      events = events.where(metric_key: page_keys) if page_keys
      events = events.where(group_name: @group == '-' ? nil : @group) if @group
      events = events.where(metric_key: @metric_key) if @metric_key
      events = events.where(kind: @kind) if @kind
      @events = events.order(occurred_at: :desc, id: :desc).limit(LIMIT)

      states = MetricState.order(:group_name, :name)
      states = states.where(key: page_keys) if page_keys
      @failing = states.where(ok: false).order(:last_changed_at)
      @metric_options = states
      @group_options = states.distinct.pluck(:group_name)

      if @metric_key
        @samples = Sample.where(metric_key: @metric_key).where('checked_at >= ?', @days.days.ago)
                         .order(checked_at: :desc).limit(200)
      end

      respond_to do |format|
        format.html
        format.json do
          render json: {
            days: @days,
            failing: @failing.map { |s| state_json(s) },
            events: @events.map { |e| event_json(e) },
            samples: (@samples || []).map { |s| { checked_at: s.checked_at, value: s.value, ok: s.ok } }
          }
        end
      end
    end

    private

    def render_unavailable
      respond_to do |format|
        format.html { render :index }
        format.json { render json: { error: 'History is not set up. Run max_page:install:migrations and db:migrate.' }, status: :service_unavailable }
      end
    end

    def event_json(event)
      { at: event.occurred_at, kind: event.kind, key: event.metric_key, group: event.group_name, name: event.name, value: event.value }
    end

    def state_json(state)
      { key: state.key, group: state.group_name, name: state.name, value: state.value, failing_since: state.last_changed_at }
    end
  end
end
