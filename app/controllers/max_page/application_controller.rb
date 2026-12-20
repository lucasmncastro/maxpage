module MaxPage
  class ApplicationController < ActionController::Base
    # Every page of the engine honours the `before_action` block set in MaxPage.setup
    # (authentication/authorization), so the notifications panel is as protected as the status page.
    before_action :run_configured_before_action

    protected

    # `Authorization: Bearer <api_token>` on a JSON request, for scripts. Only the controllers
    # that offer JSON opt in with `skip_before_action ..., if: :valid_api_token?`.
    def valid_api_token?
      expected = MaxPage.config.api_token
      return false if expected.blank? || !request.format.json?

      given = request.authorization.to_s.sub(/\ABearer\s+/i, '')
      ActiveSupport::SecurityUtils.secure_compare(given, expected)
    end

    def run_configured_before_action
      block = MaxPage.config.before_action
      instance_eval(&block) if block
    end
  end
end
