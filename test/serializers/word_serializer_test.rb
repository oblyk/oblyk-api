# frozen_string_literal: true

require "test_helper"

class WordSerializerTest < ActiveSupport::TestCase
  setup do
    @word = words(:with_fingers)
    @serialization = JSON.parse(WordSerializer.new(@word).serializable_hash.to_json)
  end

  test "It contains the basic attributes" do
    attributes = @serialization["data"]["attributes"]

    assert_equal @word.id, attributes["id"]
    assert_equal @word.name, attributes["name"]
    assert_equal @word.app_path, attributes["app_path"]
    assert_equal @word.definition, attributes["definition"]
    assert attributes.key?("slug_name")
  end

  test "It contains the history attribute" do
    history = @serialization["data"]["attributes"]["history"]

    assert_equal @word.created_at.as_json, history["created_at"]
    assert_equal @word.updated_at.as_json, history["updated_at"]
  end

  test "It contains neither the user nor versions_count by default" do
    assert_not @serialization.key?("included")
    assert_not @serialization["data"]["attributes"].key?("versions_count")
  end

  test "It contains versions_count if specified" do
    serializer = WordSerializer.new(@word, { params: { with_versions_count: true } })
    attributes = JSON.parse(serializer.serializable_hash.to_json)["data"]["attributes"]

    assert_equal @word.versions.count, attributes["versions_count"]
  end

  test "It includes the public information of the user only if specified" do
    user = users(:normal_user)
    @word.update!(user: user)
    serialization = JSON.parse(WordSerializer.new(@word, { include: [ :user ] }).serializable_hash.to_json)
    attributes = serialization["included"].find { |included| included["type"] == "user" }["attributes"]

    assert_equal user.uuid, attributes["uuid"]
    assert_equal user.full_name, attributes["full_name"]
    assert_not attributes.key?("email")
    assert_not attributes.key?("ws_token")
  end
end
