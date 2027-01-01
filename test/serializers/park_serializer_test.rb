# frozen_string_literal: true

require "test_helper"

class ParkSerializerTest < ActiveSupport::TestCase
  setup do
    @park = parks(:park_one)
  end

  test "It contains the basic attributes" do
    attributes = JSON.parse(ParkSerializer.new(@park).serializable_hash.to_json)["data"]["attributes"]

    %w[id app_path description latitude longitude elevation].each do |attribute|
      assert_equal @park.public_send(attribute).as_json, attributes[attribute]
    end
    assert_equal @park.updated_at.as_json, attributes["history"]["updated_at"]
    assert_empty attributes["attachments"]
  end

  test "It contains the static map if specified" do
    serializer = ParkSerializer.new(@park, { params: { include_attachments: { Park: [ :static_map ] } } })

    assert_equal "Park_static_map", serializer.serializable_hash[:data][:attributes][:attachments][:static_map][:attachment_type]
  end
end
