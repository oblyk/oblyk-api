# frozen_string_literal: true

require "test_helper"

class SprayWallPipelineChannelTest < ActionCable::Channel::TestCase
  setup do
    @spray_wall = spray_walls(:my_spray_wall)
    @stream = "spray_wall_#{@spray_wall.id}.spray_wall_pipeline"
  end

  test "gym administrator subscribes to spray wall pipeline stream" do
    stub_connection current_user: users(:gym_route_setter_user)
    subscribe spray_wall_id: @spray_wall.id

    assert_predicate subscription, :confirmed?
    assert_has_stream @stream
  end

  test "rejects gym administrator without manage_opening role" do
    stub_connection current_user: users(:lulu)
    subscribe spray_wall_id: @spray_wall.id

    assert_predicate subscription, :rejected?
  end

  test "rejects super admin gym administrator without manage_opening role" do
    stub_connection current_user: users(:super_admin_user)
    subscribe spray_wall_id: @spray_wall.id

    assert_predicate subscription, :rejected?
  end

  test "rejects user who is not gym administrator" do
    stub_connection current_user: users(:normal_user)
    subscribe spray_wall_id: @spray_wall.id

    assert_predicate subscription, :rejected?
    assert_no_streams
  end

  test "rejects without current user" do
    stub_connection current_user: nil
    subscribe spray_wall_id: @spray_wall.id

    assert_predicate subscription, :rejected?
  end

  test "rejects unknown spray wall" do
    stub_connection current_user: users(:gym_route_setter_user)
    subscribe spray_wall_id: 0

    assert_predicate subscription, :rejected?
  end

  test "unsubscribed stops all streams" do
    stub_connection current_user: users(:gym_route_setter_user)
    subscribe spray_wall_id: @spray_wall.id
    unsubscribe

    assert_no_streams
  end
end
