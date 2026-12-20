module MaxPage
  class StatusMailer < ApplicationMailer
    default from: -> { MaxPage.config.email_from }

    # Report for one page (the main page by default): only its metrics that have problems
    # and were not silenced with `notify: false`.
    def status_report(page_name = nil)
      config = MaxPage.config
      page = config.find_page(page_name) || config.default_page

      failing = ->(metric) { metric.verify? && !metric.ok? && metric.notify? }
      failed_metrics = page.selected_metrics.select(&failing)

      # Group failed metrics by their group
      failed_metrics_without_group = page.loose_metrics.select(&failing)
      failed_groups = page.selected_groups.select do |group|
        group.metrics.any?(&failing)
      end.map do |group|
        { name: group.name, metrics: group.metrics.select(&failing) }
      end

      # Determine overall status
      all_ok = failed_metrics.empty?
      status_message = all_ok ? config.success_message : config.warning_message

      @title = page.title
      @status_message = status_message
      @all_ok = all_ok
      @failed_metrics = failed_metrics_without_group
      @failed_groups = failed_groups

      mail(
        to: page.email_to,
        subject: "[MaxPage] #{@title || 'Status Report'} - #{status_message}"
      )
    end
  end
end
