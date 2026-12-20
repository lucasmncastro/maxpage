module MaxPage
  class ApplicationController < ActionController::Base
    # Every page of the engine honours the `before_action` block set in MaxPage.setup
    # (authentication/authorization), so the notifications panel is as protected as the status page.
    before_action :run_configured_before_action

    protected

    def run_configured_before_action
      block = MaxPage.config.before_action
      instance_eval(&block) if block
    end
  end
end
