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
    assert_equal "/gyms/#{@spray_wall.gym_id}/ma-salle/spray-walls/#{@spray_wall.id}?spray_wall_route=#{@route_one.id}", @route_one.app_path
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

  # foot holds authorizations

  test "foot holds authorizations default to false" do
    route = SprayWallRoute.new

    assert_not route.authorize_little_foot_holds
    assert_not route.authorize_volume_foot_holds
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
    @route_one.level_index = 10

    assert_not @route_one.valid?
    assert_predicate @route_one.errors[:level_index], :any?
    assert_nil @route_one.level_color
    assert_nil @route_one.level_length
  end

  test "invalid when level_index is negative" do
    @route_one.level_index = -1

    assert_not @route_one.valid?
    assert_predicate @route_one.errors[:level_index], :any?
  end

  test "invalid when gym has no spray wall level" do
    @gym_level.destroy!
    route = SprayWallRoute.find(@route_one.id)
    route.level_index = 1

    assert_not route.valid?
    assert_predicate route.errors[:level_index], :any?
  end

  test "invalid when spray wall level has no levels" do
    @gym_level.update!(levels: nil)
    route = SprayWallRoute.find(@route_one.id)
    route.level_index = 1

    assert_not route.valid?
    assert_predicate route.errors[:level_index], :any?
  end

  test "sub_level does not fail when gym has no spray wall level" do
    @gym_level.destroy!
    route = SprayWallRoute.find(@route_one.id)
    route.update!(level_index: nil, sub_level: 2)

    assert_nil route.sub_level_max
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

  # definition lock

  def add_other_user_ascent(route, ascent_status: "sent")
    user = route.user == users(:other_user) ? users(:normal_user) : users(:other_user)
    AscentSprayWallRoute.create!(spray_wall_route: route, user: user, ascent_status: ascent_status, released_at: Date.current)
    SprayWallRoute.find(route.id)
  end

  def holds_payload(route)
    route.spray_wall_route_holds.map { |route_hold| { spray_wall_hold_id: route_hold.spray_wall_hold_id, hold_type: route_hold.hold_type, hold_usage: route_hold.hold_usage } }
  end

  test "can not add a hold to a route sent by other users" do
    route = add_other_user_ascent(@route_two)
    route.spray_wall_route_holds_attributes = holds_payload(route) + [ { spray_wall_hold_id: spray_wall_holds(:hold_one).id } ]

    assert_not route.valid?
    assert_includes route.errors[:base], "locked_by_other_users_ascents"
  end

  test "can not remove a hold from a route sent by other users" do
    route = add_other_user_ascent(@route_one)
    route.spray_wall_route_holds_attributes = holds_payload(route).first(1)

    assert_not route.valid?
    assert_includes route.errors[:base], "locked_by_other_users_ascents"
  end

  test "can not change a hold type of a route sent by other users" do
    route = add_other_user_ascent(@route_two)
    route.spray_wall_route_holds_attributes = [ { spray_wall_hold_id: spray_wall_holds(:hold_three).id, hold_type: "start" } ]

    assert_not route.valid?
    assert_includes route.errors[:base], "locked_by_other_users_ascents"
  end

  test "can not change a hold usage of a route sent by other users" do
    route = add_other_user_ascent(@route_two)
    route.spray_wall_route_holds_attributes = [ { spray_wall_hold_id: spray_wall_holds(:hold_three).id, hold_type: "middle", hold_usage: "foot" } ]

    assert_not route.valid?
    assert_includes route.errors[:base], "locked_by_other_users_ascents"
  end

  test "can not change foot holds authorizations or circus of a route sent by other users" do
    add_other_user_ascent(@route_one)

    { authorize_little_foot_holds: false, authorize_volume_foot_holds: true, circus: true }.each do |attribute, value|
      route = SprayWallRoute.find(@route_one.id)
      route.public_send("#{attribute}=", value)

      assert_not route.valid?, attribute
      assert_includes route.errors[:base], "locked_by_other_users_ascents"
    end
  end

  test "can change details of a route sent by other users" do
    route = add_other_user_ascent(@route_one)
    route.assign_attributes(name: "Renommé", comment: "Nouveau commentaire", styles: %w[dynamic], level_index: 1)

    assert_predicate route, :valid?
  end

  test "can send the same holds of a route sent by other users" do
    route = add_other_user_ascent(@route_one)
    route.spray_wall_route_holds_attributes = holds_payload(route)

    assert_predicate route, :valid?
  end

  test "projects of other users do not lock the route definition" do
    route = add_other_user_ascent(@route_two, ascent_status: "project")
    route.circus = false
    route.spray_wall_route_holds_attributes = [ { spray_wall_hold_id: spray_wall_holds(:hold_one).id } ]

    assert_predicate route, :valid?
  end

  test "own ascents do not lock the route definition" do
    route = SprayWallRoute.find(@route_one.id) # only normal_user own ascent
    route.authorize_volume_foot_holds = true
    route.spray_wall_route_holds_attributes = holds_payload(route).first(1)

    assert_predicate route, :valid?
  end

  # variants

  def new_variant(parent, spray_wall: @spray_wall)
    SprayWallRoute.new(spray_wall: spray_wall, user: users(:other_user), name: "Variante", spray_wall_route_parent: parent)
  end

  test "can create a variant of a route of the same spray wall" do
    variant = new_variant(@route_one)

    assert_difference -> { @route_one.reload.spray_wall_route_variants_count }, 1 do
      variant.save!
    end
    assert_equal @route_one, variant.spray_wall_route_parent
    assert_includes @route_one.spray_wall_route_variants, variant
  end

  test "can create a variant of a variant" do
    variant = new_variant(@route_one)
    variant.save!
    sub_variant = new_variant(variant)
    sub_variant.circus = true

    assert_predicate sub_variant, :valid?
  end

  test "can not create a variant of a route of another spray wall" do
    other_wall_route = SprayWallRoute.create!(spray_wall: spray_walls(:draft_spray_wall), user: users(:other_user), name: "Ailleurs")
    variant = new_variant(other_wall_route)

    assert_not variant.valid?
    assert_predicate variant.errors[:spray_wall_route_parent_id], :any?
  end

  test "can not create a variant of a non-existent route" do
    variant = SprayWallRoute.new(spray_wall: @spray_wall, user: users(:other_user), spray_wall_route_parent_id: 0)

    assert_not variant.valid?
    assert_predicate variant.errors[:spray_wall_route_parent_id], :any?
  end

  test "can not set a parent on an existing route" do
    @route_two.spray_wall_route_parent = @route_one

    assert_not @route_two.valid?
    assert_includes @route_two.errors[:spray_wall_route_parent_id], "can_not_be_changed"
  end

  test "can not change or remove the parent of a variant" do
    variant = new_variant(@route_one)
    variant.save!

    variant.spray_wall_route_parent = @route_two

    assert_not variant.valid?
    assert_includes variant.errors[:spray_wall_route_parent_id], "can_not_be_changed"

    variant = SprayWallRoute.find(variant.id)
    variant.spray_wall_route_parent_id = nil

    assert_not variant.valid?
    assert_includes variant.errors[:spray_wall_route_parent_id], "can_not_be_changed"
  end

  test "can not create a cycle between variants" do
    variant = new_variant(@route_one)
    variant.save!

    @route_one.spray_wall_route_parent = variant

    assert_not @route_one.valid?

    variant.spray_wall_route_parent = variant

    assert_not variant.valid?
  end

  test "can update a variant giving the same parent" do
    variant = new_variant(@route_one)
    variant.save!
    variant = SprayWallRoute.find(variant.id)
    variant.assign_attributes(name: "Renommée", spray_wall_route_parent_id: @route_one.id.to_s)

    assert_predicate variant, :valid?
  end

  test "destroying a parent nullifies its variants" do
    variant = new_variant(@route_two)
    variant.save!
    @route_two.destroy!

    assert_nil variant.reload.spray_wall_route_parent_id
  end

  test "destroying a variant decrements the parent variants count" do
    variant = new_variant(@route_one)
    variant.save!

    assert_difference -> { @route_one.reload.spray_wall_route_variants_count }, -1 do
      variant.destroy!
    end
  end

  # variant notification

  test "creating a variant notifies the parent author" do
    variant = new_variant(@route_one) # other_user, variant of a normal_user route

    assert_difference -> { users(:normal_user).notifications.where(notification_type: "new_spray_wall_route_variant").count }, 1 do
      variant.save!
    end
    notification = Notification.find_by(notifiable: variant)

    assert_equal users(:other_user).first_name, notification.name
    assert_equal variant.app_path, notification.app_path
  end

  test "creating a variant of his own route does not notify" do
    variant = new_variant(@route_two) # other_user, variant of his own route

    assert_no_difference("Notification.count") { variant.save! }
  end

  test "creating a route that is not a variant does not notify" do
    assert_no_difference("Notification.count") do
      SprayWallRoute.create!(spray_wall: @spray_wall, user: users(:other_user), name: "Nouveau")
    end
  end

  test "destroying a variant destroys its notification" do
    variant = new_variant(@route_one)
    variant.save!

    assert_difference("Notification.count", -1) { variant.destroy! }
  end

  # identical variants

  # Variant of route_two (hold_three middle, circus, no foot holds authorized) with the same definition
  def identical_variant
    variant = new_variant(@route_two)
    variant.assign_attributes(circus: @route_two.circus)
    variant.spray_wall_route_holds_attributes = holds_payload(@route_two)
    variant
  end

  test "can not create a variant identical to its parent" do
    variant = identical_variant

    assert_not variant.valid?
    assert_includes variant.errors[:base], "identical_to_parent"
  end

  test "a variant without holds is identical to a parent without holds" do
    parent = SprayWallRoute.create!(spray_wall: @spray_wall, user: users(:normal_user), name: "Vide")
    variant = new_variant(parent)

    assert_not variant.valid?
    assert_includes variant.errors[:base], "identical_to_parent"
  end

  test "can create a variant with an extra hold" do
    variant = identical_variant
    variant.spray_wall_route_holds_attributes = holds_payload(@route_two) + [ { spray_wall_hold_id: spray_wall_holds(:hold_one).id, hold_type: "start" } ]

    assert_predicate variant, :valid?
  end

  test "can create a variant with a different hold type" do
    variant = identical_variant
    variant.spray_wall_route_holds_attributes = [ { spray_wall_hold_id: spray_wall_holds(:hold_three).id, hold_type: "top" } ]

    assert_predicate variant, :valid?
  end

  test "can create a variant with a different hold usage" do
    variant = identical_variant
    variant.spray_wall_route_holds_attributes = [ { spray_wall_hold_id: spray_wall_holds(:hold_three).id, hold_type: "middle", hold_usage: "foot" } ]

    assert_predicate variant, :valid?
  end

  test "a variant relying on hold defaults is identical to a parent with default holds" do
    variant = new_variant(@route_two)
    variant.assign_attributes(circus: @route_two.circus)
    variant.spray_wall_route_holds_attributes = [ { spray_wall_hold_id: spray_wall_holds(:hold_three).id } ]

    assert_not variant.valid?
    assert_includes variant.errors[:base], "identical_to_parent"
  end

  test "can create a variant with different foot holds authorizations or circus" do
    variant = identical_variant
    variant.authorize_little_foot_holds = true

    assert_predicate variant, :valid?

    variant = identical_variant
    variant.authorize_volume_foot_holds = true

    assert_predicate variant, :valid?

    variant = identical_variant
    variant.circus = false

    assert_predicate variant, :valid?
  end

  test "can not update a variant to make it identical to its parent" do
    variant = identical_variant
    variant.authorize_little_foot_holds = true
    variant.save!

    variant = SprayWallRoute.find(variant.id)
    variant.authorize_little_foot_holds = false

    assert_not variant.valid?
    assert_includes variant.errors[:base], "identical_to_parent"
  end

  test "can update details of a variant" do
    variant = identical_variant
    variant.authorize_little_foot_holds = true
    variant.save!

    variant = SprayWallRoute.find(variant.id)
    variant.assign_attributes(name: "Renommée", styles: %w[dynamic])

    assert_predicate variant, :valid?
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
        { spray_wall_hold_id: spray_wall_holds(:hold_one).id, hold_type: "middle", hold_usage: "foot" },
        { spray_wall_hold_id: spray_wall_holds(:hold_three).id, hold_type: "top" }
      ]
    )

    assert_equal [ spray_wall_holds(:hold_one).id, spray_wall_holds(:hold_three).id ].sort, hold_ids(@route_one)
    start_record.reload

    assert_equal "middle", start_record.hold_type, "existing record must be updated, not recreated"
    assert_equal "foot", start_record.hold_usage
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
