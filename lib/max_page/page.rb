module MaxPage
  # A view of the metrics for one team: its own URL, notifications, email and access rules.
  # The default page (the engine root) shows everything.
  class Page
    SLUG = /\A[A-Za-z0-9_-]+\z/
    DEFAULT = 'default'.freeze

    attr_reader :name

    def initialize(name, config)
      @name = name.to_s
      @config = config
      @group_names = []
      @metric_names = []
    end

    def default?
      name == DEFAULT
    end

    # ---- DSL (inside `page :name do ... end`) --------------------------------

    def title(title=nil)
      return @title || (default? ? @config.title : name.humanize) if title.nil?

      @title = title
    end

    # Groups that belong to this page (all of their metrics).
    def groups(*names)
      @group_names = names.flatten.map(&:to_s)
    end

    # Individual metrics, by name (useful for metrics that are outside any group).
    def metrics(*names)
      @metric_names = names.flatten.map(&:to_s)
    end

    def email_to(email=nil)
      return (default? ? @config.email_to : (@email_to || ENV["MAXPAGE_EMAIL_TO_#{name.upcase.tr('-', '_')}"])) if email.nil?

      @email_to = email
    end

    # Runs after the global before_action, in the controller scope.
    def before_action(&block)
      return @before_action if block.nil?

      @before_action = block
    end

    def api_token(token=nil)
      return (@api_token || @config.api_token) if token.nil?

      @api_token = token
    end

    # ---- selection ---------------------------------------------------------

    def includes?(metric)
      return true if default?

      (metric.group && @group_names.include?(metric.group.name.to_s)) || @metric_names.include?(metric.name.to_s)
    end

    def selected_metrics
      @config.metrics.select { |metric| includes?(metric) }
    end

    def selected_groups
      return @config.groups if default?

      @config.groups.select { |group| @group_names.include?(group.name.to_s) }
    end

    # Metrics shown outside of a group card: the ungrouped ones, or picked one by one.
    def loose_metrics
      selected_metrics.reject { |metric| metric.group && (default? || @group_names.include?(metric.group.name.to_s)) }
    end

    def keys
      selected_metrics.map(&:key)
    end
  end
end
