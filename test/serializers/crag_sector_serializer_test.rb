# frozen_string_literal: true

require "test_helper"

class CragSectorSerializerTest < ActiveSupport::TestCase
  setup do
    @crag_sector = crag_sectors(:sector_one)
    @serializer = CragSectorSerializer.new(@crag_sector)
    @serialization = JSON.parse(@serializer.serializable_hash.to_json)
  end

  test "It contains the basic attributes" do
    attributes = @serialization["data"]["attributes"]

    assert_equal @crag_sector.id, attributes["id"]
    assert_equal @crag_sector.name, attributes["name"]
  end

  test "It contains the crag_app_path attribute" do
    assert_equal @crag_sector.crag_app_path, @serialization["data"]["attributes"]["crag_app_path"]
  end

  test "It contains the routes figures" do
    assert_equal({ "count" => @crag_sector.crag_routes_count, "grade" => {
      "min_value" => @crag_sector.min_grade_value,
      "max_value" => @crag_sector.max_grade_value,
      "max_text" => @crag_sector.max_grade_text,
      "min_text" => @crag_sector.min_grade_text
    } }, @serialization["data"]["attributes"]["routes_figures"])
  end

  test "It contains the photo only if specified" do
    assert_not @serialization["data"]["attributes"].key?("photo")

    photo = CragSectorSerializer.new(@crag_sector, { params: { with_photo: true } }).serializable_hash[:data][:attributes][:photo]

    assert_equal "CragSector_picture", photo[:attachments][:picture][:attachment_type]
  end

  test "It contains the details only if specified" do
    detail_keys = %i[versions_count photo_count history]

    assert_empty detail_keys & CragSectorSerializer.new(@crag_sector).flat_hash.keys
    assert_empty detail_keys - CragSectorSerializer.new(@crag_sector, params: { with_details: [ :CragSector ] }).flat_hash.keys
  end
end
