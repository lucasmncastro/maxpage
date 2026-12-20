module MaxPage
  class MetricsController < ApplicationController
    layout 'max_page/application'

    skip_before_action :run_configured_before_action, if: :valid_api_token?

    def index
      respond_to do |format|
        format.html { load_page }
        format.json { render json: Snapshot.new(page: @page, live: params[:live].present?) }
      end
    end

    private

    def load_page
      @title = @page.title
      @metrics = @page.selected_metrics
      @metrics.each &:run
      @alright = @metrics.map(&:ok?).all? true
      if @alright
        @message = MaxPage.config.success_message
      else
        @message = MaxPage.config.warning_message
      end
      @metrics_without_group = @page.loose_metrics
      @groups = @page.selected_groups
      @other_pages = @page.default? ? MaxPage.config.pages : []
      @push_enabled = MaxPage.config.push_enabled?
      @history_enabled = Checker.available?
    end
  end
end
