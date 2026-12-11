# frozen_string_literal: true

require "test_helper"

class EmbeddedUserSerializerTest < ActiveSupport::TestCase
  setup do
    @user = users(:normal_user)
    @serialization = JSON.parse(Embedded::UserSerializer.new(@user).serializable_hash.to_json)
  end

  test "It contains the basic attributes" do
    attributes = @serialization["data"]["attributes"]

    assert_equal @user.id, attributes["id"]
    assert_equal @user.slug_name, attributes["slug_name"]
    assert_equal @user.first_name, attributes["first_name"]
    assert_equal @user.full_name, attributes["full_name"]
    assert_equal @user.full_name, attributes["name"]
  end

  test "It does not expose private attributes" do
    attributes = @serialization["data"]["attributes"]

    assert_not attributes.key?("uuid")
    assert_not attributes.key?("email")
  end

  test "It returns avatar and banner attachments" do
    assert_equal @user.attachment_object(@user.avatar), Embedded::UserSerializer.avatar_attachment(@user)
    assert_equal @user.attachment_object(@user.banner), Embedded::UserSerializer.banner_attachment(@user)
  end
end
