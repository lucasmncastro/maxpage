require "active_support"
require "active_support/core_ext/numeric/time"
require "active_support/core_ext/object/blank"
require "active_support/core_ext/object/json"
require "active_support/core_ext/string/inflections"
require "web-push"
require "max_page/version"
require "max_page/engine"
require "max_page/configuration"
require "max_page/metric"
require "max_page/group"
require "max_page/page"
require "max_page/push_notifier"
require "max_page/checker"
require "max_page/notifier"
require "max_page/snapshot"

module MaxPage
  class << self
    def setup(&block)
      @config = Configuration.new
      config.instance_eval &block
    end

    def config
      @config ||= Configuration.new
    end
  end
end
