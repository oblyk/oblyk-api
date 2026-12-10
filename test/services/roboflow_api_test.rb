# frozen_string_literal: true

require "test_helper"

class RoboflowApiTest < ActiveSupport::TestCase
  FakeResponse = Struct.new(:code, :body)

  setup do
    @image = File.binread(file_fixture("image.jpg"))
    @roboflow = RoboflowApi.new("my-api-key", "https://serverless.roboflow.com/my-workflow")
  end

  test "outline_holds sends base64 image and returns first output" do
    output = { "contours_json" => [ { "vertices" => [] } ] }
    response = FakeResponse.new(200, { outputs: [ output, { "other" => true } ] }.to_json)
    request_args = nil
    execute = lambda do |args|
      request_args = args
      response
    end

    result = RestClient::Request.stub(:execute, execute) { @roboflow.outline_holds(@image) }

    assert_equal output, result
    assert_equal :post, request_args[:method]
    assert_equal "https://serverless.roboflow.com/my-workflow", request_args[:url]
    assert_equal "Bearer my-api-key", request_args[:headers][:authorization]
    assert_equal :json, request_args[:headers][:content_type]
    assert_equal 300, request_args[:timeout]

    payload = JSON.parse(request_args[:payload])

    assert_equal "base64", payload["inputs"]["image"]["type"]
    assert_equal @image, Base64.strict_decode64(payload["inputs"]["image"]["value"])
  end

  test "outline_holds reports its progress as a single tile" do
    response = FakeResponse.new(200, { outputs: [ { "contours_json" => [] } ] }.to_json)
    events = []

    RestClient::Request.stub(:execute, response) do
      @roboflow.outline_holds(@image, on_tiles: ->(count) { events << [ :tiles, count ] }, on_tile_done: -> { events << :done })
    end

    assert_equal [ [ :tiles, 1 ], :done ], events
  end

  test "outline_holds does not report a done tile when roboflow fails" do
    events = []
    raise_error = ->(_args) { raise RestClient::InternalServerError }

    result = RestClient::Request.stub(:execute, raise_error) do
      @roboflow.outline_holds(@image, on_tiles: ->(_count) { events << :tiles }, on_tile_done: -> { events << :done })
    end

    assert_not result
    assert_equal [ :tiles ], events
  end

  test "outline_holds does not swallow progress callback errors" do
    response = FakeResponse.new(200, { outputs: [ {} ] }.to_json)

    assert_raises(ActiveRecord::StatementInvalid) do
      RestClient::Request.stub(:execute, response) do
        @roboflow.outline_holds(@image, on_tile_done: -> { raise ActiveRecord::StatementInvalid })
      end
    end
  end

  test "outline_holds returns false when response code is not 200" do
    response = FakeResponse.new(202, { outputs: [ {} ] }.to_json)

    result = RestClient::Request.stub(:execute, response) { @roboflow.outline_holds(@image) }

    assert_not result
  end

  test "outline_holds returns false on http error" do
    raise_error = ->(_args) { raise RestClient::InternalServerError }

    result = RestClient::Request.stub(:execute, raise_error) { @roboflow.outline_holds(@image) }

    assert_not result
  end

  test "outline_holds returns false on timeout" do
    raise_timeout = ->(_args) { raise RestClient::Exceptions::ReadTimeout }

    result = RestClient::Request.stub(:execute, raise_timeout) { @roboflow.outline_holds(@image) }

    assert_not result
  end

  test "outline_holds returns false on invalid json" do
    response = FakeResponse.new(200, "not json")

    result = RestClient::Request.stub(:execute, response) { @roboflow.outline_holds(@image) }

    assert_not result
  end
end
