# frozen_string_literal: true

require "test_helper"

class SprayWallTest < ActiveSupport::TestCase
  include ActionCable::TestHelper

  setup do
    @gym = gyms(:my_gym)
    @spray_wall = spray_walls(:my_spray_wall)
  end

  test "fixture is valid" do
    assert_predicate @spray_wall, :valid?
  end

  test "valid with a sector of the gym" do
    assert_equal @gym, @spray_wall.gym_sector.gym_space.gym
    assert_predicate @spray_wall, :valid?
  end

  test "invalid with a sector of another gym" do
    other_gym_space = GymSpace.new(gym: Gym.new)
    @spray_wall.gym_sector = GymSector.new(gym_space: other_gym_space)

    assert_not @spray_wall.valid?
    assert_includes @spray_wall.errors[:gym_sector_id], "must_belong_to_gym"
  end

  test "valid without sector" do
    @spray_wall.gym_sector = nil

    assert_predicate @spray_wall, :valid?
  end

  test "invalid with a nonexistent sector id" do
    @spray_wall.gym_sector_id = "NaN" # cast to 0 by ActiveRecord

    assert_not @spray_wall.valid?
    assert_includes @spray_wall.errors[:gym_sector_id], "must_belong_to_gym"
  end

  def picture_attachable
    { io: File.open(file_fixture("image.jpg")), filename: "image.jpg", content_type: "image/jpeg" }
  end

  test "picture is mandatory on create" do
    spray_wall = SprayWall.new(gym: @gym, name: "Sans photo")

    assert_not spray_wall.valid?
    assert_includes spray_wall.errors[:picture], "is_mandatory"
  end

  test "picture is not checked on update" do
    assert_not_predicate @spray_wall.picture, :attached?
    assert_predicate @spray_wall, :valid?
  end

  test "set_number increments number per gym on create" do
    spray_wall = SprayWall.create!(gym: @gym, name: "Nouveau", picture: picture_attachable)

    assert_equal 4, spray_wall.number
  end

  test "title uses name when present" do
    assert_equal "Spray wall du fond", @spray_wall.title
  end

  test "title falls back to number when name is blank" do
    @spray_wall.name = nil

    assert_equal "Spray Wall #1", @spray_wall.title
  end

  test "app_path and admin_app_path" do
    assert_equal "/gyms/#{@gym.id}/ma-salle/spray-walls/#{@spray_wall.id}", @spray_wall.app_path
    assert_equal "/gyms/#{@gym.id}/ma-salle/admins/spray-walls/#{@spray_wall.id}", @spray_wall.admin_app_path
  end

  test "publish! and unpublish! toggle draft" do
    spray_wall = spray_walls(:draft_spray_wall)

    spray_wall.publish!

    assert_not spray_wall.reload.draft

    spray_wall.unpublish!

    assert spray_wall.reload.draft
  end

  test "active scope returns published and unarchived spray walls only" do
    active = @gym.spray_walls.active

    assert_includes active, @spray_wall
    assert_not_includes active, spray_walls(:draft_spray_wall)
    assert_not_includes active, spray_walls(:archived_spray_wall)
  end

  test "unpublished scope returns drafts" do
    assert_equal [ spray_walls(:draft_spray_wall) ], @gym.spray_walls.unpublished.to_a
  end

  test "published scope returns non draft spray walls" do
    published = @gym.spray_walls.published

    assert_includes published, @spray_wall
    assert_not_includes published, spray_walls(:draft_spray_wall)
  end

  test "gym active_spray_walls association" do
    assert_equal [ @spray_wall ], @gym.active_spray_walls.to_a
  end

  test "picture_url is nil without picture" do
    assert_nil @spray_wall.picture_url
  end

  test "set_picture_dimension! does nothing without picture" do
    @spray_wall.set_picture_dimension!

    assert_equal 800, @spray_wall.reload.picture_height
  end

  test "set_picture_dimension! stores picture dimensions" do
    path = file_fixture("image.jpg")
    spray_wall = SprayWall.create!(gym: @gym, picture: { io: File.open(path), filename: "image.jpg", content_type: "image/jpeg" })
    image = Vips::Image.new_from_file(path.to_s)

    spray_wall.set_picture_dimension!
    spray_wall.reload

    assert_equal image.height, spray_wall.picture_height
    assert_equal image.width, spray_wall.picture_width
    assert_not_nil spray_wall.picture_url
  end

  test "picture can be changed when spray wall has no holds" do
    spray_wall = spray_walls(:archived_spray_wall)

    assert spray_wall.update(picture: { io: File.open(file_fixture("image.jpg")), filename: "image.jpg", content_type: "image/jpeg" })
    assert_predicate spray_wall.reload.picture, :attached?
  end

  test "picture can not be changed when spray wall has holds" do
    assert_not @spray_wall.update(picture: { io: File.open(file_fixture("image.jpg")), filename: "image.jpg", content_type: "image/jpeg" })
    assert_includes @spray_wall.errors[:picture], "locked_by_holds"
    assert_not @spray_wall.reload.picture.attached?
  end

  test "other attributes can be changed when spray wall has holds" do
    assert @spray_wall.update(name: "Nouveau nom")
  end

  test "broadcast sends spray wall and pipelines to editor channel" do
    assert_broadcasts(SprayWallEditorChannel.broadcasting_for(@spray_wall), 1) do
      @spray_wall.broadcast
    end
  end

  test "can not destroy spray wall with ascents of other users than route authors" do
    AscentSprayWallRoute.create!(spray_wall_route: spray_wall_routes(:route_one), user: users(:other_user), ascent_status: "sent", released_at: Date.current)

    assert_no_difference [ "SprayWall.count", "SprayWallRoute.count", "SprayWallHold.count", "AscentSprayWallRoute.count" ] do
      assert_not @spray_wall.destroy
    end
    assert_includes @spray_wall.errors[:base], "has_other_users_ascents"
  end

  test "destroy removes holds, routes and pipelines" do
    assert_difference(
      {
        "SprayWallHold.count" => -3,
        "SprayWallRoute.count" => -2,
        "SprayWallRouteHold.count" => -3,
        "SprayWallPipeline.count" => -1,
        "AscentSprayWallRoute.count" => -1
      }
    ) do
      @spray_wall.destroy
    end
  end
end
