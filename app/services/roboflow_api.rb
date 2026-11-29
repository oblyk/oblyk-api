# frozen_string_literal: true

class RoboflowApi
  attr_accessor :api_key, :end_point

  def initialize(api_key, end_point)
    @api_key = api_key
    @end_point = end_point
  end

  # @param [String] image binary content, sent inline so the picture needs no public URL
  def outline_holds(image)
    request = RestClient::Request.execute(
      method: :post,
      url: @end_point,
      payload: { inputs: { image: { type: "base64", value: Base64.strict_encode64(image) } } }.to_json,
      headers: {
        accept: :json,
        content_type: :json,
        authorization: "Bearer #{@api_key}"
      },
      timeout: 300,
      open_timeout: 30
    )

    return false if request.code != 200

    JSON.parse(request.body)["outputs"].first
  rescue StandardError
    false
  end
end
