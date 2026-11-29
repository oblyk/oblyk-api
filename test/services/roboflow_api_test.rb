# frozen_string_literal: true

require "test_helper"

class RoboflowApiTest < ActiveSupport::TestCase
  FakeResponse = Struct.new(:code, :body)

  setup do
    @image = File.binread(file_fixture("image.jpg"))
  end

  test "outline_holds sends base64 image and returns first output" do
    output = { "contours_json" => [ { "vertices" => [] } ] }
    response = FakeResponse.new(200, { outputs: [ output, { "other" => true } ] }.to_json)
    request_args = nil
    execute = lambda do |args|
      request_args = args
      response
    end

    result = RestClient::Request.stub(:execute, execute) { RoboflowApi.outline_holds(@image) }

    assert_equal output, result
    assert_equal :post, request_args[:method]
    assert_equal RoboflowApi::ROBOFLOW_OUTLINE_END_POINT, request_args[:url]
    assert_equal "Bearer #{RoboflowApi::ROBOFLOW_API_KEY}", request_args[:headers][:authorization]
    assert_equal :json, request_args[:headers][:content_type]
    assert_equal 300, request_args[:timeout]

    payload = JSON.parse(request_args[:payload])

    assert_equal "base64", payload["inputs"]["image"]["type"]
    assert_equal @image, Base64.strict_decode64(payload["inputs"]["image"]["value"])
  end

  test "outline_holds returns false when response code is not 200" do
    response = FakeResponse.new(202, { outputs: [ {} ] }.to_json)

    result = RestClient::Request.stub(:execute, response) { RoboflowApi.outline_holds(@image) }

    assert_not result
  end

  test "outline_holds returns false on http error" do
    raise_error = ->(_args) { raise RestClient::InternalServerError }

    result = RestClient::Request.stub(:execute, raise_error) { RoboflowApi.outline_holds(@image) }

    assert_not result
  end

  test "outline_holds returns false on timeout" do
    raise_timeout = ->(_args) { raise RestClient::Exceptions::ReadTimeout }

    result = RestClient::Request.stub(:execute, raise_timeout) { RoboflowApi.outline_holds(@image) }

    assert_not result
  end

  test "outline_holds returns false on invalid json" do
    response = FakeResponse.new(200, "not json")

    result = RestClient::Request.stub(:execute, response) { RoboflowApi.outline_holds(@image) }

    assert_not result
  end
end
