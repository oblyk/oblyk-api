# frozen_string_literal: true

require "test_helper"

class AscentSprayWallRouteTest < ActiveSupport::TestCase
  setup do
    @ascent = ascent_spray_wall_routes(:spray_wall_ascent_one)
    @route_one = spray_wall_routes(:route_one)
    @route_two = spray_wall_routes(:route_two)
    @gym_level = gym_levels(:four)
  end

  def new_ascent(attributes = {})
    AscentSprayWallRoute.new(
      {
        spray_wall_route: @route_two,
        user: users(:normal_user),
        ascent_status: "sent",
        released_at: Date.current
      }.merge(attributes)
    )
  end

  test "fixture is valid" do
    assert_predicate @ascent, :valid?
  end

  test "invalid without released_at" do
    assert_not new_ascent(released_at: nil).valid?
  end

  test "invalid with unknown ascent_status" do
    assert_not new_ascent(ascent_status: "unknown").valid?
  end

  test "historize climbing_type and gym from route" do
    ascent = new_ascent(gym: nil)
    ascent.save!

    assert_equal Climb::SPRAY_WALL, ascent.climbing_type
    assert_equal gyms(:my_gym), ascent.gym
  end

  test "historize grade from min_grade_text" do
    ascent = new_ascent(min_grade_text: "6b+")
    ascent.save!

    assert_equal "6b+", ascent.max_grade_text
    assert_equal Grade.to_value("6b+"), ascent.min_grade_value
    assert_equal Grade.to_value("6b+"), ascent.max_grade_value
  end

  test "historize gym level information" do
    ascent = new_ascent(gym_grade_level: 0)
    ascent.save!

    assert_equal "#ffff00", ascent.gym_grade_level_color
    assert_equal 1, ascent.gym_grade_level_length
    assert_nil ascent.gym_grade_sub_level_max
  end

  test "historize sub level max when enabled" do
    @gym_level.update!(sub_level_enabled: true, sub_level_max: 4)
    ascent = new_ascent(gym_grade_level: 0, gym_grade_sub_level: 2)
    ascent.save!

    assert_equal 4, ascent.gym_grade_sub_level_max
  end

  test "invalid when gym_grade_level is out of range" do
    ascent = new_ascent(gym_grade_level: 10)

    assert_not ascent.valid?
    assert_predicate ascent.errors[:gym_grade_level], :any?
    assert_nil ascent.gym_grade_level_color
  end

  test "invalid when gym_grade_level is negative" do
    ascent = new_ascent(gym_grade_level: -1)

    assert_not ascent.valid?
    assert_predicate ascent.errors[:gym_grade_level], :any?
  end

  test "invalid when gym_grade_level becomes out of range after a valid level" do
    ascent = new_ascent(gym_grade_level: 0)
    ascent.save!
    ascent.gym_grade_level = 10

    assert_not ascent.valid?
    assert_predicate ascent.errors[:gym_grade_level], :any?
  end

  test "invalid when gym has no spray wall level" do
    @gym_level.destroy!
    ascent = new_ascent(gym_grade_level: 0)

    assert_not ascent.valid?
    assert_predicate ascent.errors[:gym_grade_level], :any?
  end

  test "invalid when spray wall level has no levels" do
    @gym_level.update!(levels: nil)
    ascent = new_ascent(gym_grade_level: 0)

    assert_not ascent.valid?
    assert_predicate ascent.errors[:gym_grade_level], :any?
  end

  test "valid without gym_grade_level when gym has no spray wall level" do
    @gym_level.destroy!

    assert_predicate new_ascent, :valid?
  end

  test "save and destroy refresh route ascents_count" do
    ascent = new_ascent

    assert_difference -> { @route_two.reload.ascents_count }, 1 do
      ascent.save!
    end
    assert_difference -> { @route_two.reload.ascents_count }, -1 do
      ascent.destroy
    end
  end

  test "project does not count in route ascents_count" do
    assert_no_difference -> { @route_two.reload.ascents_count } do
      new_ascent(ascent_status: "project").save!
    end
  end

  test "user has many ascent_spray_wall_routes" do
    assert_includes users(:normal_user).ascent_spray_wall_routes, @ascent
  end

  test "commentary_public! moves comment to a public Comment" do
    @ascent.update!(comment: "Super bloc")

    assert_difference "Comment.count", 1 do
      @ascent.commentary_public!
    end
    assert_equal "Super bloc", @ascent.reload.ascent_comment.body
    assert_nil @ascent.comment
  end

  test "commentary_public! does nothing without comment" do
    assert_no_difference "Comment.count" do
      @ascent.commentary_public!
    end
  end

  test "destroy removes ascent comment" do
    @ascent.update!(comment: "Super bloc")
    @ascent.commentary_public!

    assert_difference "Comment.count", -1 do
      @ascent.destroy
    end
  end
end
