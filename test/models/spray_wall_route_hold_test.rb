# frozen_string_literal: true

require "test_helper"

class SprayWallRouteHoldTest < ActiveSupport::TestCase
  setup do
    @route = spray_wall_routes(:route_two)
    @hold = spray_wall_holds(:hold_one)
  end

  test "fixture is valid" do
    assert_predicate spray_wall_route_holds(:route_one_start), :valid?
  end

  test "hold_type defaults to middle" do
    route_hold = SprayWallRouteHold.new(spray_wall_route: @route, spray_wall_hold: @hold)

    assert_predicate route_hold, :valid?
    assert_equal "middle", route_hold.hold_type
  end

  test "accepts all hold types" do
    %w[start middle top].each do |hold_type|
      assert_predicate SprayWallRouteHold.new(spray_wall_route: @route, spray_wall_hold: @hold, hold_type: hold_type), :valid?
    end
  end

  test "invalid with unknown hold_type" do
    route_hold = SprayWallRouteHold.new(spray_wall_route: @route, spray_wall_hold: @hold, hold_type: "hand")

    assert_not route_hold.valid?
    assert_predicate route_hold.errors[:hold_type], :any?
  end

  test "foot is no longer a hold_type" do
    route_hold = SprayWallRouteHold.new(spray_wall_route: @route, spray_wall_hold: @hold, hold_type: "foot")

    assert_not route_hold.valid?
    assert_predicate route_hold.errors[:hold_type], :any?
  end

  test "hold_usage defaults to hand_or_foot" do
    route_hold = SprayWallRouteHold.new(spray_wall_route: @route, spray_wall_hold: @hold)

    assert_predicate route_hold, :valid?
    assert_equal "hand_or_foot", route_hold.hold_usage
  end

  test "defaults are restored on validation when nil is assigned" do
    route_hold = SprayWallRouteHold.new(spray_wall_route: @route, spray_wall_hold: @hold, hold_type: nil, hold_usage: nil)

    assert_predicate route_hold, :valid?
    assert_equal "middle", route_hold.hold_type
    assert_equal "hand_or_foot", route_hold.hold_usage
  end

  test "accepts all hold usages" do
    %w[hand hand_or_foot foot].each do |hold_usage|
      assert_predicate SprayWallRouteHold.new(spray_wall_route: @route, spray_wall_hold: @hold, hold_usage: hold_usage), :valid?
    end
  end

  test "invalid with unknown hold_usage" do
    route_hold = SprayWallRouteHold.new(spray_wall_route: @route, spray_wall_hold: @hold, hold_usage: "knee")

    assert_not route_hold.valid?
    assert_predicate route_hold.errors[:hold_usage], :any?
  end

  test "accepts a start hold used only as a foot" do
    assert_predicate SprayWallRouteHold.new(spray_wall_route: @route, spray_wall_hold: @hold, hold_type: "start", hold_usage: "foot"), :valid?
  end

  test "hold is unique per route" do
    route_hold = SprayWallRouteHold.new(spray_wall_route: spray_wall_routes(:route_one), spray_wall_hold: @hold)

    assert_not route_hold.valid?
    assert_predicate route_hold.errors[:spray_wall_hold_id], :any?
  end

  test "same hold can be used in several routes" do
    assert_predicate SprayWallRouteHold.new(spray_wall_route: @route, spray_wall_hold: @hold), :valid?
  end

  test "invalid on create with an inactive hold" do
    @hold.update!(active: false)
    route_hold = SprayWallRouteHold.new(spray_wall_route: @route, spray_wall_hold: @hold)

    assert_not route_hold.valid?
    assert_includes route_hold.errors[:spray_wall_hold_id], "inactive_hold"
  end

  test "existing route hold stays valid when its hold is deactivated" do
    route_hold = spray_wall_route_holds(:route_one_start)
    route_hold.spray_wall_hold.update!(active: false)
    route_hold.hold_usage = "foot"

    assert_predicate route_hold, :valid?
    assert route_hold.save
  end

  test "invalid with a hold from another spray wall" do
    route_hold = SprayWallRouteHold.new(spray_wall_route: @route, spray_wall_hold: spray_wall_holds(:draft_hold))

    assert_not route_hold.valid?
    assert_includes route_hold.errors[:spray_wall_hold_id], "must_belong_to_route_spray_wall"
  end

  test "create increments hold spray_wall_route_holds_count" do
    assert_difference -> { @hold.reload.spray_wall_route_holds_count }, 1 do
      SprayWallRouteHold.create!(spray_wall_route: @route, spray_wall_hold: @hold)
    end
  end

  test "destroy decrements hold spray_wall_route_holds_count" do
    assert_difference -> { @hold.reload.spray_wall_route_holds_count }, -1 do
      spray_wall_route_holds(:route_one_start).destroy
    end
  end
end
