module MaxPage
  class ApplicationController < ActionController::Base
    # Which page (team) is being served; unknown pages are a 404.
    before_action :resolve_page

    # Every page of the engine honours the `before_action` block set in MaxPage.setup
    # (authentication/authorization), then the one of the page itself, so the
    # notifications panel is as protected as the status page.
    before_action :run_configured_before_action

    protected

    # Links generated inside a team page stay inside it.
    def default_url_options
      super.merge(page: (@page && !@page.default?) ? @page.name : nil)
    end

    def resolve_page
      @page = MaxPage.config.find_page(params[:page])
      head :not_found unless @page
    end

    def run_configured_before_action
      [MaxPage.config.before_action, (@page.before_action unless @page.default?)].compact.each do |block|
        instance_eval(&block)
        break if performed?
      end
    end

    # `Authorization: Bearer <api_token>` on a JSON request, for scripts. Only the controllers
    # that offer JSON opt in with `skip_before_action ..., if: :valid_api_token?`.
    def valid_api_token?
      expected = @page.api_token
      return false if expected.blank? || !request.format.json?

      given = request.authorization.to_s.sub(/\ABearer\s+/i, '')
      ActiveSupport::SecurityUtils.secure_compare(given, expected)
    end
  end
end
