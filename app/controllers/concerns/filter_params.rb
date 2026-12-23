# frozen_string_literal: true

# Reads the `filters` query param as a list of { "type" => …, "value" => … } hashes.
# Two formats are accepted:
# - Rails notation: filters[0][type]=sector&filters[0][value]=12 (values are always strings)
# - JSON strings: filters[]={"type":"sector","value":12} (values keep their JSON type)
# Malformed filters are ignored.
module FilterParams
  extend ActiveSupport::Concern

  private

  def filter_params
    raw_filters = params.fetch(:filters, [])
    raw_filters = raw_filters.values if raw_filters.is_a?(ActionController::Parameters)

    Array.wrap(raw_filters).filter_map { |raw_filter| parse_filter(raw_filter) }
  end

  def parse_filter(raw_filter)
    return raw_filter.permit(:type, :value).to_h if raw_filter.is_a?(ActionController::Parameters)

    filter = JSON.parse(raw_filter.to_s)
    filter if filter.is_a?(Hash)
  rescue JSON::ParserError
    nil
  end
end
