module MaxPage
  # The panel where people subscribe their phone to status notifications.
  class NotificationsController < ApplicationController
    layout 'max_page/application'

    # The service worker is a plain script served on a GET; it holds nothing sensitive.
    skip_after_action :verify_same_origin_request, only: :service_worker, raise: false

    def index
      @title = [@page.title, 'Notifications'].compact.join(' · ')
      @push_enabled = MaxPage.config.push_enabled?
      @devices_count = PushSubscription.for_page(@page.name).count if @push_enabled
      @mutes_enabled = Mute.available?
      @groups = @page.selected_groups
      @metrics_without_group = @page.loose_metrics
    end

    def service_worker
      response.headers['Cache-Control'] = 'no-cache'
      render template: 'max_page/notifications/service_worker', formats: [:js], layout: false,
             content_type: 'application/javascript'
    end

    def manifest
      render json: {
        name: @page.title || 'MaxPage',
        short_name: @page.title || 'MaxPage',
        start_url: root_path,
        scope: root_path.end_with?('/') ? root_path : "#{root_path}/",
        display: 'standalone',
        background_color: '#f6f8fa',
        theme_color: '#198754',
        icons: [{ src: icon_notifications_path(format: :svg), sizes: 'any', type: 'image/svg+xml' }]
      }, content_type: 'application/manifest+json'
    end

    def icon
      render plain: <<~SVG, content_type: 'image/svg+xml'
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100"><rect width="100" height="100" rx="22" fill="#198754"/><text x="50" y="68" font-size="56" text-anchor="middle">🐶</text></svg>
      SVG
    end
  end
end
