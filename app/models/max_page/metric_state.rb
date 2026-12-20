module MaxPage
  # Last known result of a metric, updated by every `rake maxpage:check`.
  class MetricState < ApplicationRecord
    def value
      value_json.nil? ? nil : JSON.parse(value_json)
    rescue JSON::ParserError
      value_json
    end

    def self.encode(value)
      value.as_json.to_json
    end
  end
end
