module MaxPage
  class Configuration
    attr_reader :metrics, :groups, :pages

    def initialize
      @groups = []
      @pages = []
      @metrics = []
      @success_message = "It's all right!"
      @warning_message = "Something is wrong!"
      @email_every = 24.hours
    end

    # Same method to set and get the title.
    def title(title=nil)
      return @title if title.nil?

      @title = title
    end

    # Same method to set and get the before_action block.
    def before_action(&block)
      return @before_action if block.nil?

      @before_action ||= block
    end

    # Same method to set and get the title.
    def success_message(message=nil)
      return @success_message if message.nil?

      @success_message = message
    end

    # Same method to set and get the title.
    def warning_message(message=nil)
      return @warning_message if message.nil?

      @warning_message = message
    end

    # Add a metric.
    def metric(name, description: nil, verify: nil, notify: true, &block)
      metric = Metric.new
      metric.name = name
      metric.description = description
      metric.verify = verify
      metric.block = block
      metric.notify = notify

      if @current_group
        metric.group = @current_group
        @current_group.metrics << metric
      end

      @metrics << metric
    end

    def group(name=nil, notify: true, &block)
      group = Group.new
      group.name = name
      group.notify = notify
      group.metrics = []

      @current_group = group
      instance_eval(&block)
      @current_group = nil

      @groups << group
    end

    # A page for a team: `page :infra, title: 'Infra', groups: ['Redis'], email_to: 'infra@example.com'`,
    # or with a block that uses the same options as methods (plus `before_action`).
    def page(name, title: nil, groups: nil, metrics: nil, email_to: nil, &block)
      slug = name.to_s
      raise ArgumentError, "Invalid page name #{slug.inspect}: use letters, digits, - and _" unless slug.match?(Page::SLUG)
      raise ArgumentError, "#{slug.inspect} is reserved for the main page" if slug == Page::DEFAULT
      raise ArgumentError, "Page #{slug.inspect} is already defined" if @pages.any? { |p| p.name == slug }

      page = Page.new(slug, self)
      page.title(title) if title
      page.groups(*groups) if groups
      page.metrics(*metrics) if metrics
      page.email_to(email_to) if email_to
      page.instance_eval(&block) if block

      @pages << page
      page
    end

    # The main page: every metric.
    def default_page
      @default_page ||= Page.new(Page::DEFAULT, self)
    end

    def all_pages
      [default_page] + @pages
    end

    def find_page(name)
      return default_page if name.blank? || name.to_s == Page::DEFAULT

      @pages.find { |page| page.name == name.to_s }
    end

    # Same method to set and get the email recipient.
    def email_to(email=nil)
      return @email_to || ENV['MAXPAGE_EMAIL_TO'] if email.nil?

      @email_to = email
    end

    # Same method to set and get the email sender.
    def email_from(email=nil)
      return @email_from || ENV['MAXPAGE_EMAIL_FROM'] || 'noreply@maxpage.local' if email.nil?

      @email_from = email
    end

    # Same method to set and get when to send email.
    # Options: :always, :only_failures, :never
    def email_send_on(symbol=nil)
      return @email_send_on || :only_failures if symbol.nil?

      @email_send_on = symbol
    end

    # Web Push (phone notifications). Generate the keys with `rake maxpage:vapid_keys`.
    def vapid_public_key(key=nil)
      return @vapid_public_key || ENV['MAXPAGE_VAPID_PUBLIC_KEY'] if key.nil?

      @vapid_public_key = key
    end

    def vapid_private_key(key=nil)
      return @vapid_private_key || ENV['MAXPAGE_VAPID_PRIVATE_KEY'] if key.nil?

      @vapid_private_key = key
    end

    # Contact for the push services: a "mailto:" or "https://" URL.
    def vapid_subject(subject=nil)
      if subject.nil?
        return @vapid_subject || ENV['MAXPAGE_VAPID_SUBJECT'] || (email_to ? "mailto:#{email_to}" : nil)
      end

      @vapid_subject = subject
    end

    def push_enabled?
      vapid_public_key.present? && vapid_private_key.present? && vapid_subject.present?
    end

    # When to push from `rake maxpage:check`: :always, :only_failures or :never.
    def push_send_on(symbol=nil)
      return @push_send_on || :only_failures if symbol.nil?

      @push_send_on = symbol
    end

    # How often the email may be sent, however often `rake maxpage:check` runs. Default: 24.hours.
    # Use `email_every false` to send on every run. Needs the history tables (without them
    # there is nothing to remember the last email with, so it is sent on every run).
    def email_every(duration=nil)
      return @email_every = duration if !duration.nil?

      value = @email_every
      return nil if value == false || value.to_i.zero?

      value
    end

    # :every_run (default) pushes on every run that has failures;
    # :on_change pushes only when a metric starts failing or recovers (needs the history tables).
    def push_mode(mode=nil)
      return @push_mode || :every_run if mode.nil?

      @push_mode = mode
    end

    # With push_mode :on_change, remind about metrics that keep failing (e.g. 6.hours). Nil: never.
    def push_reminder_every(duration=nil)
      return @push_reminder_every if duration.nil?

      @push_reminder_every = duration
    end

    # How long events and samples are kept.
    def history_retention(duration=nil)
      return @history_retention || 30.days if duration.nil?

      @history_retention = duration
    end

    # A value is sampled when it changes, or at least this often.
    def history_sample_every(duration=nil)
      return @history_sample_every || 1.hour if duration.nil?

      @history_sample_every = duration
    end

    # Lets scripts read the JSON endpoints with `Authorization: Bearer <token>`,
    # instead of going through `before_action`.
    def api_token(token=nil)
      return @api_token || ENV['MAXPAGE_API_TOKEN'] if token.nil?

      @api_token = token
    end
  end
end
