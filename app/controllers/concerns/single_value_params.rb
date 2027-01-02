# frozen_string_literal: true

# Pagination and distance params are converted to numbers by the controllers, so they must be single values.
# Anything else, as the JSON:API style (page[size]=10), is a bad request.
module SingleValueParams
  extend ActiveSupport::Concern

  SINGLE_VALUE_PARAMS = %i[page per_page page_limit distance dist].freeze
  SINGLE_VALUE_TYPES = [ NilClass, String, Numeric ].freeze

  private

  def verify_single_value_params
    invalid_param = SINGLE_VALUE_PARAMS.find { |key| SINGLE_VALUE_TYPES.none? { |type| params[key].is_a?(type) } }
    return unless invalid_param

    render json: {
      error: "`#{invalid_param}` must be a single value (e.g. #{invalid_param}=1)",
      code_error: "invalid_parameter"
    }, status: :bad_request
  end
end
