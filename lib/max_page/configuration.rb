module MaxPage
  class Configuration
    attr_reader :metrics, :groups

    def initialize
      @groups = []
      @metrics = []
      @success_message = "It's all right!"
      @warning_message = "Something is wrong!"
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
    def metric(name, description: nil, verify: nil, &block)
      metric = Metric.new
      metric.name = name
      metric.description = description
      metric.verify = verify
      metric.block = block

      if @current_group
        metric.group = @current_group
        @current_group.metrics << metric
      end

      @metrics << metric
    end

    def group(name=nil, &block)
      group = Group.new
      group.name = name
      group.metrics = []

      @current_group = group
      instance_eval(&block)
      @current_group = nil

      @groups << group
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
  end
end
