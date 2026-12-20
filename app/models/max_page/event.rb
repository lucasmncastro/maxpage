module MaxPage
  # A metric that started failing or recovered.
  class Event < ApplicationRecord
    KINDS = %w[failed recovered].freeze

    def value
      value_json.nil? ? nil : JSON.parse(value_json)
    rescue JSON::ParserError
      value_json
    end
  end
end
