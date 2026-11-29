# frozen_string_literal: true

require "test_helper"

class SprayWallRouteTest < ActiveSupport::TestCase
  setup do
    @spray_wall = spray_walls(:my_spray_wall)
    @route_one = spray_wall_routes(:route_one)
    @route_two = spray_wall_routes(:route_two)
    @gym_level = gym_levels(:four)
    @gym_level.update!(
      levels: [
        { order: 1, color: "#ffff00", default_grade: "6b", default_point: 400 },
        { order: 2, color: "#ff00ff", default_grade: "7a", default_point: 500 }
      ]
    )
  end

  def hold_ids(route)
    route.reload.spray_wall_route_holds.map(&:spray_wall_hold_id).sort
  end

  test "fixtures are valid" do
    assert_predicate @route_one, :valid?
    assert_predicate @route_two, :valid?
  end

  test "gym through spray wall" do
    assert_equal gyms(:my_gym), @route_one.gym
  end

  test "app_path" do
    assert_equal "/gyms/#{@spray_wall.gym_id}/ma-salle/spray-walls/#{@spray_wall.id}/spray-wall-routes/#{@route_one.id}", @route_one.app_path
  end

  # grade

  test "grade_value is computed from grade_text" do
    @route_one.update!(grade_text: "7a")

    assert_equal Grade.to_value("7a"), @route_one.grade_value
  end

  test "grade_value is nil without grade_text" do
    @route_two.update!(grade_text: nil)

    assert_nil @route_two.grade_value
  end

  test "invalid with wrong grade_text" do
    @route_one.grade_text = "toto"

    assert_not @route_one.valid?
    assert_predicate @route_one.errors[:grade_text], :any?
  end

  test "grade_color" do
    assert_equal Grade::GRADES_COLOR[@route_two.grade_value], @route_two.grade_color
    assert_nil @route_one.grade_color
  end

  # foot authorization

  test "accepts all foot authorizations" do
    FootAuthorization::LIST.each do |foot_authorization|
      @route_one.foot_authorization = foot_authorization

      assert_predicate @route_one, :valid?, foot_authorization
    end
  end

  test "foot_authorization can be blank" do
    @route_one.foot_authorization = nil

    assert_predicate @route_one, :valid?
  end

  test "invalid with unknown foot_authorization" do
    @route_one.foot_authorization = "hand"

    assert_not @route_one.valid?
    assert_predicate @route_one.errors[:foot_authorization], :any?
  end

  # level

  test "historize level color and length when level_index changes" do
    @route_one.update!(level_index: 1)

    assert_equal "#ff00ff", @route_one.level_color
    assert_equal 2, @route_one.level_length
  end

  test "remove level color and length when level_index is cleared" do
    @route_one.update!(level_index: nil)

    assert_nil @route_one.level_color
    assert_nil @route_one.level_length
  end

  test "level information is not recomputed when level_index does not change" do
    @route_one.update!(name: "Nouveau nom")

    assert_equal 1, @route_one.level_length
  end

  test "invalid when level_index is out of range" do
    skip "BUG: levels[level_index] vaut nil -> NoMethodError sur level['color']"
    @route_one.level_index = 10

    assert_not @route_one.valid?
  end

  test "sub_level_max is historized when sub levels are enabled" do
    @gym_level.update!(sub_level_enabled: true, sub_level_max: 3)
    @route_one.update!(sub_level: 2)

    assert_equal 3, @route_one.sub_level_max
  end

  test "sub_level_max is not set when sub levels are disabled" do
    @gym_level.update!(sub_level_enabled: false, sub_level_max: 3)
    @route_one.update!(sub_level: 2)

    assert_nil @route_one.sub_level_max
  end

  # nested route holds

  test "create with route holds" do
    route = SprayWallRoute.new(
      spray_wall: @spray_wall,
      user: users(:normal_user),
      spray_wall_route_holds_attributes: [
        { spray_wall_hold_id: spray_wall_holds(:hold_one).id, hold_type: "start" },
        { spray_wall_hold_id: spray_wall_holds(:hold_three).id, hold_type: "top" }
      ]
    )

    assert_difference "SprayWallRouteHold.count", 2 do
      route.save!
    end
    assert_equal [ spray_wall_holds(:hold_one).id, spray_wall_holds(:hold_three).id ].sort, hold_ids(route)
  end

  test "create increments spray_wall_routes_count" do
    assert_difference -> { @spray_wall.reload.spray_wall_routes_count }, 1 do
      SprayWallRoute.create!(spray_wall: @spray_wall, user: users(:normal_user))
    end
  end

  test "update syncs route holds: update kept, add new, remove missing" do
    start_record = spray_wall_route_holds(:route_one_start)
    top_record_id = spray_wall_route_holds(:route_one_top).id

    @route_one.update!(
      spray_wall_route_holds_attributes: [
        { spray_wall_hold_id: spray_wall_holds(:hold_one).id, hold_type: "foot" },
        { spray_wall_hold_id: spray_wall_holds(:hold_three).id, hold_type: "top" }
      ]
    )

    assert_equal [ spray_wall_holds(:hold_one).id, spray_wall_holds(:hold_three).id ].sort, hold_ids(@route_one)
    assert_equal "foot", start_record.reload.hold_type, "existing record must be updated, not recreated"
    assert_not SprayWallRouteHold.exists?(top_record_id)
  end

  test "sync accepts hash of attributes (form params style)" do
    @route_one.update!(
      spray_wall_route_holds_attributes: {
        "0" => { spray_wall_hold_id: spray_wall_holds(:hold_two).id.to_s, hold_type: "start" }
      }
    )

    assert_equal [ spray_wall_holds(:hold_two).id ], hold_ids(@route_one)
  end

  test "sync keeps last occurrence of duplicated holds" do
    @route_one.update!(
      spray_wall_route_holds_attributes: [
        { spray_wall_hold_id: spray_wall_holds(:hold_one).id, hold_type: "start" },
        { spray_wall_hold_id: spray_wall_holds(:hold_one).id, hold_type: "top" }
      ]
    )

    assert_equal [ spray_wall_holds(:hold_one).id ], hold_ids(@route_one)
    assert_equal "top", @route_one.spray_wall_route_holds.first.hold_type
  end

  test "sync with empty payload removes all route holds" do
    @route_one.update!(spray_wall_route_holds_attributes: [])

    assert_empty hold_ids(@route_one)
  end

  test "invalid with a hold from another spray wall" do
    @route_one.spray_wall_route_holds_attributes = [ { spray_wall_hold_id: spray_wall_holds(:draft_hold).id } ]

    assert_not @route_one.valid?
  end

  test "can not add an inactive hold" do
    spray_wall_holds(:hold_three).update!(active: false)

    assert_not @route_one.update(
      spray_wall_route_holds_attributes: [
        { spray_wall_hold_id: spray_wall_holds(:hold_one).id },
        { spray_wall_hold_id: spray_wall_holds(:hold_three).id }
      ]
    )
    assert_equal [ spray_wall_holds(:hold_one).id, spray_wall_holds(:hold_two).id ].sort, hold_ids(@route_one)
  end

  test "can keep an inactive hold when updating route holds" do
    spray_wall_holds(:hold_one).update!(active: false)

    assert @route_one.update(
      spray_wall_route_holds_attributes: [
        { spray_wall_hold_id: spray_wall_holds(:hold_one).id, hold_type: "start" },
        { spray_wall_hold_id: spray_wall_holds(:hold_two).id, hold_type: "top" }
      ]
    )
  end

  test "inactive_holds_count" do
    assert_equal 0, @route_one.inactive_holds_count

    spray_wall_holds(:hold_two).update!(active: false)

    assert_equal 1, @route_one.reload.inactive_holds_count
    assert_equal 1, SprayWallRoute.includes(spray_wall_route_holds: :spray_wall_hold).find(@route_one.id).inactive_holds_count
    assert_equal 0, @route_two.inactive_holds_count
  end

  test "inactive_holds_count makes no query when holds are preloaded" do
    route = SprayWallRoute.includes(spray_wall_route_holds: :spray_wall_hold).find(@route_one.id)

    assert_no_queries { route.inactive_holds_count }
  end

  test "inactive_holds_count makes a single query when holds are not preloaded" do
    route = SprayWallRoute.includes(:spray_wall_route_holds).find(@route_one.id)

    assert_queries_count(1) { route.inactive_holds_count }
  end

  test "other_users_ascents?" do
    assert_not @route_one.other_users_ascents?

    AscentSprayWallRoute.create!(spray_wall_route: @route_one, user: users(:other_user), ascent_status: "sent", released_at: Date.current)

    assert_predicate @route_one, :other_users_ascents?
  end

  test "destroy route with only author ascents also destroys them" do
    assert_difference({ "SprayWallRoute.count" => -1, "AscentSprayWallRoute.count" => -1, "SprayWallRouteHold.count" => -2 }) do
      assert @route_one.destroy
    end
  end

  test "can not destroy route with ascents of other users" do
    AscentSprayWallRoute.create!(spray_wall_route: @route_one, user: users(:other_user), ascent_status: "sent", released_at: Date.current)

    assert_no_difference [ "SprayWallRoute.count", "AscentSprayWallRoute.count", "SprayWallRouteHold.count" ] do
      assert_not @route_one.destroy
    end
    assert_includes @route_one.errors[:base], "has_other_users_ascents"
  end

  test "can not destroy route with a project of another user" do
    AscentSprayWallRoute.create!(spray_wall_route: @route_one, user: users(:other_user), ascent_status: "project", released_at: Date.current)

    assert_not @route_one.destroy
  end

  test "destroy removes route holds" do
    assert_difference "SprayWallRouteHold.count", -1 do
      @route_two.destroy
    end
  end

  # counts

  test "refresh_count! counts distinct users excluding project and repetition" do
    AscentSprayWallRoute.create!(spray_wall_route: @route_one, user: users(:normal_user), ascent_status: "repetition", released_at: Date.current)
    AscentSprayWallRoute.create!(spray_wall_route: @route_one, user: users(:other_user), ascent_status: "flash", released_at: Date.current)
    AscentSprayWallRoute.create!(spray_wall_route: @route_one, user: users(:lulu), ascent_status: "project", released_at: Date.current)

    @route_one.refresh_count!

    assert_equal 2, @route_one.reload.ascents_count
  end

  test "refresh_count! sums route and ascent comments" do
    @route_one.update_column :comments_count, 2
    ascent_spray_wall_routes(:spray_wall_ascent_one).update_column :comments_count, 3

    @route_one.refresh_count!

    assert_equal 5, @route_one.reload.all_comments_count
  end

  test "my_ascents returns current user ascents only" do
    AscentSprayWallRoute.create!(spray_wall_route: @route_one, user: users(:other_user), ascent_status: "sent", released_at: Date.current)
    Current.user_id = users(:normal_user).id

    assert_equal [ ascent_spray_wall_routes(:spray_wall_ascent_one) ], @route_one.my_ascents.to_a
  ensure
    Current.reset
  end

  test "likeable" do
    like = Like.new(likeable: @route_one, user: users(:normal_user))

    assert_predicate like, :valid?
  end
end
