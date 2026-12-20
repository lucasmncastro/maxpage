module MaxPage
  class Sample < ApplicationRecord
    def value
      value_json.nil? ? nil : JSON.parse(value_json)
    rescue JSON::ParserError
      value_json
    end
  end
end
