# frozen_string_literal: true

require "test_helper"

class EmbeddedGymSpaceSerializerTest < ActiveSupport::TestCase
  setup do
    @gym_space = gym_spaces(:my_gym_boulder_space)
    @serializer = Embedded::GymSpaceSerializer.new(@gym_space)
    @serialization = JSON.parse(@serializer.serializable_hash.to_json)
  end

  test "It contains the basic attributes" do
    attributes = @serialization["data"]["attributes"]

    assert_equal @gym_space.id, attributes["id"]
    assert_equal @gym_space.name, attributes["name"]
    assert_equal @gym_space.climbing_type, attributes["climbing_type"]
  end

  test "It contains the relationships" do
    relationships = @serialization["data"]["relationships"]

    assert_not_nil relationships["gym_sectors"]
  end

  test "It includes the picture attachment when requested" do
    @gym_space.representation_type = "2d_picture"
    @gym_space.plan.attach(io: Rails.root.join("test/fixtures/files/image.jpg").open, filename: "image.jpg", content_type: "image/jpeg")
    serializer = Embedded::GymSpaceSerializer.new(@gym_space, params: { include_attachments: { GymSpace: [ :picture ] } })
    attachments = JSON.parse(serializer.serializable_hash.to_json)["data"]["attributes"]["attachments"]

    assert_equal @gym_space.picture_attachment_object.as_json, attachments["picture"]
  end
end
