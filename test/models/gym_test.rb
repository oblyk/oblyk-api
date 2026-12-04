# frozen_string_literal: true

require "test_helper"

class GymTest < ActiveSupport::TestCase
  setup do
    @gym = gyms(:my_gym)
    @gym.historize_app_paths!
  end

  test "gym is valid" do
    assert_predicate @gym, :valid?
  end

  test "gym is invalid without name" do
    @gym.name = nil

    assert_not @gym.valid?
  end

  test "gym is invalid without latitude" do
    @gym.latitude = nil

    assert_not @gym.valid?
  end

  test "gym is invalid without longitude" do
    @gym.longitude = nil

    assert_not @gym.valid?
  end

  test "gym is invalid without address" do
    @gym.address = nil

    assert_not @gym.valid?
  end

  test "gym is invalid without country" do
    @gym.country = nil

    assert_not @gym.valid?
  end

  test "gym is invalid without city" do
    @gym.city = nil

    assert_not @gym.valid?
  end

  test "gym location returns latitude and longitude" do
    assert_equal [ 45.0, 5.0 ], @gym.location
  end

  test "gym app_path returns correct path" do
    assert_equal "/gyms/#{@gym.id}/#{@gym.slug_name}", @gym.app_path
  end

  test "gym summary_to_json returns correct keys" do
    summary = @gym.summary_to_json

    assert_equal @gym.id, summary[:id]
    assert_equal @gym.name, summary[:name]
    assert_includes summary.keys, :attachments
  end

  test "administered_by? is false without user" do
    assert_not @gym.administered_by?(nil)
  end

  test "administered_by? is true for a gym administrator" do
    assert @gym.administered_by?(users(:gym_route_setter_user))
  end

  test "administered_by? is false for a non administrator" do
    assert_not @gym.administered_by?(users(:normal_user))
  end

  test "administrator_has_role?" do
    assert @gym.administrator_has_role?(users(:gym_route_setter_user), GymRole::MANAGE_OPENING)
    assert_not @gym.administrator_has_role?(users(:lulu), GymRole::MANAGE_OPENING)
    assert_not @gym.administrator_has_role?(users(:normal_user), GymRole::MANAGE_OPENING)
    assert_not @gym.administrator_has_role?(nil, GymRole::MANAGE_OPENING)
  end

  test "init_gym_levels creates spray_wall level" do
    @gym.gym_levels.where(climbing_type: Climb::SPRAY_WALL).destroy_all

    assert_difference -> { @gym.gym_levels.where(climbing_type: Climb::SPRAY_WALL).count }, 1 do
      @gym.init_gym_levels
    end
  end

  test "init_gym_levels does not duplicate spray_wall level" do
    assert_no_difference -> { @gym.gym_levels.where(climbing_type: Climb::SPRAY_WALL).count } do
      @gym.init_gym_levels
    end
  end

  test "detail_to_json includes active spray walls only" do
    json_spray_walls = @gym.detail_to_json[:active_spray_walls]

    assert_equal [ spray_walls(:my_spray_wall).id ], json_spray_walls.pluck(:id)
    assert_equal spray_walls(:my_spray_wall).app_path, json_spray_walls.first[:app_path]
  end

  test "subscribed_plan? is true only for free trial and full package" do
    gym = gyms(:my_gym)

    assert_predicate gym, :subscribed_plan?
    gym.plan = "free_trial"

    assert_predicate gym, :subscribed_plan?
    gym.plan = "free"

    assert_not gym.subscribed_plan?
    gym.plan = nil

    assert_not gym.subscribed_plan?
  end
end
