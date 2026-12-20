module MaxPage
  class MetricsController < ApplicationController
    layout 'max_page/application'

    skip_before_action :run_configured_before_action, if: :valid_api_token?

    def index
      respond_to do |format|
        format.html { load_page }
        format.json { render json: Snapshot.new(live: params[:live].present?) }
      end
    end

    private

    def load_page
      @title = MaxPage.config.title
      @metrics = MaxPage.config.metrics
      @metrics.each &:run
      @alright = @metrics.map(&:ok?).all? true
      if @alright
        @message = MaxPage.config.success_message
      else
        @message = MaxPage.config.warning_message
      end
      @metrics_without_group = @metrics.reject(&:group)
      @groups = MaxPage.config.groups
      @push_enabled = MaxPage.config.push_enabled?
      @history_enabled = Checker.available?
    end
  end
end
