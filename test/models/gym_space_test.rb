# frozen_string_literal: true

require "test_helper"

class GymSpaceTest < ActiveSupport::TestCase
  setup do
    @gym_space = gym_spaces(:my_gym_boulder_space)
  end

  test "gym_space is valid" do
    assert_predicate @gym_space, :valid?
  end

  test "gym_space is invalid without name" do
    @gym_space.name = nil

    assert_not @gym_space.valid?
  end

  test "gym_space is invalid with incorrect climbing_type" do
    @gym_space.climbing_type = "invalid_type"

    assert_not @gym_space.valid?
  end

  test "gym_space app_path returns correct path" do
    assert_equal "/gyms/#{@gym_space.gym_id}/#{@gym_space.gym.slug_name}/spaces/#{@gym_space.id}/#{@gym_space.slug_name}", @gym_space.app_path
  end

  test "gym_space summary_to_json returns correct keys" do
    summary = @gym_space.summary_to_json

    assert_equal @gym_space.id, summary[:id]
    assert_equal @gym_space.name, summary[:name]
    assert_includes summary.keys, :gym
  end

  test "picture_attachment_object returns the plan for a 2d_picture space" do
    @gym_space.representation_type = "2d_picture"

    assert_equal({ attached: false, attachment_type: "GymSpace_plan", variant_path: nil }, @gym_space.picture_attachment_object)

    @gym_space.plan.attach(io: Rails.root.join("test/fixtures/files/image.jpg").open, filename: "image.jpg", content_type: "image/jpeg")
    picture = @gym_space.picture_attachment_object

    assert_equal @gym_space.attachment_object(@gym_space.plan), picture
    assert picture[:attached]
    assert_equal "GymSpace_plan", picture[:attachment_type]
    assert_includes picture[:variant_path], "/cdn-cgi/image/:variant/#{@gym_space.plan.blob.key}"
  end

  test "picture_attachment_object returns the 3d picture for a 3d space" do
    @gym_space.representation_type = "3d"
    @gym_space.plan.attach(io: Rails.root.join("test/fixtures/files/image.jpg").open, filename: "image.jpg", content_type: "image/jpeg")

    assert_equal({ attached: false, attachment_type: "GymSpace_three_d_picture", variant_path: nil }, @gym_space.picture_attachment_object)

    @gym_space.three_d_picture.attach(io: Rails.root.join("test/fixtures/files/image.jpg").open, filename: "image.jpg", content_type: "image/jpeg")
    picture = @gym_space.picture_attachment_object

    assert_equal @gym_space.attachment_object(@gym_space.three_d_picture), picture
    assert picture[:attached]
    assert_equal "GymSpace_three_d_picture", picture[:attachment_type]
  end

  test "picture_attachment_object keeps the attachment structure for other representation types" do
    @gym_space.representation_type = "svg"
    @gym_space.plan.attach(io: Rails.root.join("test/fixtures/files/image.jpg").open, filename: "image.jpg", content_type: "image/jpeg")

    assert_equal({ attached: false, attachment_type: "GymSpace_picture", variant_path: nil }, @gym_space.picture_attachment_object)
  end

  test "summary_to_json exposes the picture attachment" do
    @gym_space.representation_type = "2d_picture"
    @gym_space.plan.attach(io: Rails.root.join("test/fixtures/files/image.jpg").open, filename: "image.jpg", content_type: "image/jpeg")

    assert_equal @gym_space.picture_attachment_object, @gym_space.summary_to_json[:attachments][:picture]
    assert_equal @gym_space.representation_type, @gym_space.summary_to_json[:representation_type]
  end

  test "summary_to_json exposes the gym admin path" do
    gym = @gym_space.gym
    gym.set_app_paths
    gym.save!
    gym_json = @gym_space.reload.summary_to_json[:gym]

    assert_equal "/gyms/#{gym.id}/#{gym.slug_name}/admins", gym_json[:admin_app_path]
    assert_equal gym.app_path, gym_json[:app_path]
  end
end
