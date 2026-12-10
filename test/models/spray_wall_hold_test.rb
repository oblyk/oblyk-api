# frozen_string_literal: true

require "test_helper"

class SprayWallHoldTest < ActiveSupport::TestCase
  include ActionCable::TestHelper

  # Carré 0.1 x 0.1 décrit dans le sens horaire (aire signée négative)
  CLOCKWISE_SQUARE = [ [ 0.1, 0.1 ], [ 0.1, 0.2 ], [ 0.2, 0.2 ], [ 0.2, 0.1 ] ].freeze
  # Même carré dans le sens anti-horaire (aire signée positive)
  COUNTER_CLOCKWISE_SQUARE = [ [ 0.1, 0.1 ], [ 0.2, 0.1 ], [ 0.2, 0.2 ], [ 0.1, 0.2 ] ].freeze

  setup do
    @spray_wall = spray_walls(:my_spray_wall)
    @hold = spray_wall_holds(:hold_one)
  end

  def build_hold(points)
    SprayWallHold.new(spray_wall: @spray_wall, points: points)
  end

  def broadcasting
    "spray_wall_#{@spray_wall.id}.spray_wall_hold"
  end

  test "fixture is valid" do
    assert_predicate @hold, :valid?
  end

  # normalize_points

  test "points are clamped between 0 and 1" do
    hold = build_hold([ [ -0.5, 0.1 ], [ 0.1, 1.5 ], [ 2, 2 ], [ 0.9, -1 ] ])
    hold.valid?

    hold.points.flatten.each { |value| assert value.between?(0, 1) }
  end

  test "points are rounded to 4 decimals" do
    hold = build_hold([ [ 0.123456, 0.1 ], [ 0.1, 0.2 ], [ 0.2, 0.2 ], [ 0.2, 0.1 ] ])
    hold.valid?

    assert_in_delta(0.1235, hold.points.flatten.find { |v| v.to_s.start_with?("0.123") })
  end

  test "string coordinates are converted to floats" do
    hold = build_hold(CLOCKWISE_SQUARE.map { |x, y| [ x.to_s, y.to_s ] })

    assert_predicate hold, :valid?
    assert_equal CLOCKWISE_SQUARE, hold.points
  end

  test "consecutive duplicate points and closing point are removed" do
    hold = build_hold([ [ 0.1, 0.1 ], [ 0.1, 0.1 ], [ 0.1, 0.2 ], [ 0.2, 0.2 ], [ 0.2, 0.1 ], [ 0.1, 0.1 ] ])

    assert_predicate hold, :valid?
    assert_equal CLOCKWISE_SQUARE, hold.points
  end

  test "clockwise points keep their order" do
    hold = build_hold(CLOCKWISE_SQUARE.map(&:dup))
    hold.valid?

    assert_equal CLOCKWISE_SQUARE, hold.points
  end

  test "counter clockwise points are reversed" do
    hold = build_hold(COUNTER_CLOCKWISE_SQUARE.map(&:dup))
    hold.valid?

    assert_equal COUNTER_CLOCKWISE_SQUARE.reverse, hold.points
  end

  # compute_geometry

  test "geometry of a square" do
    hold = build_hold(CLOCKWISE_SQUARE.map(&:dup))
    hold.valid?

    assert_in_delta 0.01, hold.area
    assert_in_delta 0.15, hold.cx
    assert_in_delta 0.15, hold.cy
    assert_in_delta 0.1, hold.min_x
    assert_in_delta 0.2, hold.max_x
    assert_in_delta 0.1, hold.min_y
    assert_in_delta 0.2, hold.max_y
  end

  test "geometry is the same whatever the orientation" do
    clockwise = build_hold(CLOCKWISE_SQUARE.map(&:dup)).tap(&:valid?)
    counter_clockwise = build_hold(COUNTER_CLOCKWISE_SQUARE.map(&:dup)).tap(&:valid?)

    %i[area cx cy min_x max_x min_y max_y].each do |attribute|
      assert_in_delta clockwise.send(attribute), counter_clockwise.send(attribute)
    end
  end

  test "centroid of a triangle" do
    hold = build_hold([ [ 0.0, 0.0 ], [ 0.6, 0.0 ], [ 0.0, 0.3 ] ])
    hold.valid?

    assert_in_delta 0.09, hold.area
    assert_in_delta 0.2, hold.cx
    assert_in_delta 0.1, hold.cy
  end

  # validations

  test "invalid with less than 3 points" do
    hold = build_hold([ [ 0.1, 0.1 ], [ 0.2, 0.2 ] ])

    assert_not hold.valid?
    assert_includes hold.errors[:points], "must_be_between_3_and_100_points"
  end

  test "invalid with more than 100 points" do
    circle = (0...101).map { |i| [ 0.5 + 0.4 * Math.cos(-i * 2 * Math::PI / 101), 0.5 + 0.4 * Math.sin(-i * 2 * Math::PI / 101) ] }
    hold = build_hold(circle)

    assert_not hold.valid?
    assert_includes hold.errors[:points], "must_be_between_3_and_100_points"
  end

  test "valid with 100 points" do
    circle = (0...100).map { |i| [ 0.5 + 0.4 * Math.cos(-i * 2 * Math::PI / 100), 0.5 + 0.4 * Math.sin(-i * 2 * Math::PI / 100) ] }

    assert_predicate build_hold(circle), :valid?
  end

  test "invalid when points is not an array" do
    hold = build_hold("not an array")

    assert_not hold.valid?
    assert_includes hold.errors[:points], "must_be_between_3_and_100_points"
  end

  test "invalid when points is nil" do
    hold = build_hold(nil)

    assert_not hold.valid?
    assert_includes hold.errors[:points], "must_be_between_3_and_100_points"
  end

  test "invalid when area is too small" do
    hold = build_hold([ [ 0.5, 0.5 ], [ 0.5001, 0.5 ], [ 0.5, 0.5001 ] ])

    assert_not hold.valid?
    assert_includes hold.errors[:points], "must_be_larger"
  end

  test "invalid when points are collinear" do
    hold = build_hold([ [ 0.1, 0.1 ], [ 0.2, 0.2 ], [ 0.3, 0.3 ] ])

    assert_not hold.valid?
    assert_includes hold.errors[:points], "must_be_larger"
  end

  test "invalid when contour is self intersecting" do
    bowtie = [ [ 0.1, 0.1 ], [ 0.3, 0.3 ], [ 0.3, 0.1 ], [ 0.1, 0.3 ] ]
    hold = build_hold(bowtie)

    assert_not hold.valid?
    assert_includes hold.errors[:points], "must_not_have_self_intersecting_contour"
  end

  test "concave polygon is valid" do
    arrow = [ [ 0.1, 0.1 ], [ 0.2, 0.3 ], [ 0.3, 0.1 ], [ 0.2, 0.2 ] ]

    assert_predicate build_hold(arrow), :valid?
  end

  # persistence & callbacks

  test "create increments spray_wall_holds_count" do
    assert_difference -> { @spray_wall.reload.spray_wall_holds_count }, 1 do
      build_hold(CLOCKWISE_SQUARE.map(&:dup)).save!
    end
  end

  test "source defaults to manual" do
    hold = build_hold(CLOCKWISE_SQUARE.map(&:dup))
    hold.save!

    assert_equal "manual", hold.source
    assert hold.active
  end

  test "broadcast on save" do
    assert_broadcasts(broadcasting, 1) do
      build_hold(CLOCKWISE_SQUARE.map(&:dup)).save!
    end
  end

  test "broadcast_collection sends all holds in one message" do
    holds = [ @hold, spray_wall_holds(:hold_two) ]

    assert_broadcasts(broadcasting, 1) do
      SprayWallHold.broadcast_collection(@spray_wall.id, holds)
    end
    data = ActiveSupport::JSON.decode(broadcasts(broadcasting).last)["data"]

    assert_equal holds.map { |hold| hold.id.to_s }, data.pluck("id")
  end

  test "broadcast_collection sends nothing without holds" do
    assert_no_broadcasts(broadcasting) do
      SprayWallHold.broadcast_collection(@spray_wall.id, [])
    end
  end

  test "broadcast destroy action on destroy" do
    hold = build_hold(CLOCKWISE_SQUARE.map(&:dup))
    hold.save!

    assert_broadcast_on(broadcasting, { action: "destroy", id: hold.id }) do
      hold.destroy
    end
  end

  test "used_in_routes?" do
    assert_predicate @hold, :used_in_routes?
    assert_not build_hold(CLOCKWISE_SQUARE.map(&:dup)).tap(&:save!).used_in_routes?
  end

  test "can not destroy a hold used by a route" do
    assert_no_difference [ "SprayWallHold.count", "SprayWallRouteHold.count" ] do
      assert_not @hold.destroy
    end
    assert_includes @hold.errors[:base], "used_in_routes"
  end

  test "can not destroy a hold used by a route even when inactive" do
    @hold.update!(active: false)

    assert_not @hold.destroy
  end

  test "can destroy a hold once its routes are destroyed" do
    spray_wall_routes(:route_one).destroy

    assert_difference "SprayWallHold.count", -1 do
      assert @hold.destroy
    end
  end

  test "deactivate a hold used by a route" do
    assert_broadcasts(broadcasting, 1) do
      @hold.update!(active: false)
    end
    assert_not @hold.reload.active
    assert_equal CLOCKWISE_SQUARE, @hold.points
  end

  test "update points of a hold used by a route" do
    @hold.update!(points: [ [ 0.1, 0.1 ], [ 0.1, 0.25 ], [ 0.25, 0.25 ], [ 0.25, 0.1 ] ])

    assert_in_delta 0.0225, @hold.reload.area
  end

  test "default scope orders by area desc" do
    assert_equal spray_wall_holds(:hold_three), @spray_wall.spray_wall_holds.first
  end

  test "active and inactive scopes" do
    spray_wall_holds(:hold_two).update_column :active, false

    assert_not_includes @spray_wall.spray_wall_holds.active, spray_wall_holds(:hold_two)
    assert_equal [ spray_wall_holds(:hold_two) ], @spray_wall.spray_wall_holds.inactive.to_a
  end

  test "app_path" do
    assert_equal "/gyms/#{@spray_wall.gym_id}/spray-walls/#{@spray_wall.id}/spray-wall-holds/#{@hold.id}", @hold.app_path
  end
end
