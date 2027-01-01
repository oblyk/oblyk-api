# frozen_string_literal: true

require "test_helper"

class RockBarSerializerTest < ActiveSupport::TestCase
  setup do
    @rock_bar = rock_bars(:rock_bar_two)
    @serialization = JSON.parse(RockBarSerializer.new(@rock_bar).serializable_hash.to_json)
  end

  test "It contains the basic attributes" do
    attributes = @serialization["data"]["attributes"]

    %w[id app_path polyline crag_sector_id].each do |attribute|
      assert_equal @rock_bar.public_send(attribute), attributes[attribute]
    end
    assert_equal @rock_bar.created_at.as_json, attributes["history"]["created_at"]
  end

  test "It contains relationships" do
    assert_equal @rock_bar.crag_id.to_s, @serialization["data"]["relationships"]["crag"]["data"]["id"]
    assert_equal @rock_bar.crag_sector_id.to_s, @serialization["data"]["relationships"]["crag_sector"]["data"]["id"]
  end
end
