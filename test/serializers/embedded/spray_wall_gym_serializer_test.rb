# frozen_string_literal: true

require "test_helper"

class EmbeddedSprayWallGymSerializerTest < ActiveSupport::TestCase
  setup do
    @gym = gyms(:my_gym)
    @gym.app_paths = { "base" => "/gyms/#{@gym.id}/#{@gym.slug_name}" }
    @serializer = Embedded::SprayWallGymSerializer.new(@gym, { params: { include_attachments: { Gym: %i[logo] } } })
    @serialization = JSON.parse(@serializer.serializable_hash.to_json)
  end

  test "It is serialized as a gym" do
    assert_equal "gym", @serialization["data"]["type"]
    assert_equal @gym.id.to_s, @serialization["data"]["id"]
  end

  test "It contains only light attributes" do
    attributes = @serialization["data"]["attributes"]

    assert_equal @gym.id, attributes["id"]
    assert_equal @gym.name, attributes["name"]
    assert_equal @gym.app_path, attributes["app_path"]
    assert_equal %w[app_path attachments id name], attributes.keys.sort
  end

  test "It has no relationships" do
    assert_nil @serialization["data"]["relationships"]
  end

  test "It returns logo attachment" do
    assert @serialization["data"]["attributes"]["attachments"].key?("logo")
    assert_equal @gym.attachment_object(@gym.logo), Embedded::SprayWallGymSerializer.logo_attachment(@gym)
  end
end
