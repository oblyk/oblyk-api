# frozen_string_literal: true

require "test_helper"

class GymRouteTest < ActiveSupport::TestCase
  setup do
    @gym_route = gym_routes(:gym_route_one)
  end

  test "gym_route is valid" do
    assert_predicate @gym_route, :valid?
  end

  test "gym_route is invalid without opened_at" do
    @gym_route.opened_at = nil

    assert_not @gym_route.valid?
  end

  test "gym_route is invalid with wrong climbing_type" do
    @gym_route.climbing_type = "wrong_type"

    assert_not @gym_route.valid?
  end

  test "calculated_point returns points if set" do
    @gym_route.points = 500

    assert_equal 500, @gym_route.calculated_point
  end

  test "grade_to_s returns grade text" do
    assert_equal "6a", @gym_route.grade_to_s
  end

  test "mounted? returns true if dismounted_at is nil" do
    @gym_route.dismounted_at = nil

    assert_predicate @gym_route, :mounted?
    assert_not @gym_route.dismounted?
  end

  test "dismount! sets dismounted_at" do
    assert_nil @gym_route.dismounted_at
    @gym_route.dismount!

    assert_not_nil @gym_route.dismounted_at
    assert_predicate @gym_route, :dismounted?
  end

  test "mount! unsets dismounted_at" do
    @gym_route.dismounted_at = Time.current

    assert_predicate @gym_route, :dismounted?
    @gym_route.mount!

    assert_nil @gym_route.dismounted_at
    assert_predicate @gym_route, :mounted?
  end

  test "summary_to_json returns a hash" do
    summary = @gym_route.summary_to_json

    assert_kind_of Hash, summary
    assert_equal @gym_route.id, summary[:id]
  end

  test "summary_to_json exposes the gym_space app_path" do
    gym_space = @gym_route.gym_space

    assert_equal gym_space.app_path, @gym_route.summary_to_json[:gym_space][:app_path]
    assert_equal "/gyms/#{gym_space.gym_id}/#{gym_space.gym.slug_name}/spaces/#{gym_space.id}/#{gym_space.slug_name}", @gym_route.summary_to_json[:gym_space][:app_path]
  end

  test "detail_to_json returns a hash" do
    detail = @gym_route.detail_to_json

    assert_kind_of Hash, detail
    assert_equal @gym_route.id, detail[:id]
  end

  test "styles returns an array of styles" do
    @gym_route.sections = [ { "grade" => "6a", "styles" => [ "style1" ] } ]

    assert_equal [ "style1" ], @gym_route.styles
  end
  test "update_form_ascents! updates ascents_count" do
    AscentGymRoute.create!(
      user: users(:normal_user),
      gym: gyms(:my_gym),
      gym_route: @gym_route,
      ascent_status: "sent",
      climbing_type: "bouldering",
      sections: [ { "grade" => "6a", "grade_value" => 32 } ],
      released_at: Date.current
    )

    @gym_route.update_form_ascents!
    @gym_route.reload

    assert_equal 1, @gym_route.ascents_count
  end

  test "calculated_point with point_by_grade" do
    gym = gyms(:my_gym)
    gym.update!(boulder_ranking: "point_by_grade")
    @gym_route.update!(min_grade_value: 32) # 6a

    assert_predicate @gym_route.calculated_point, :positive?
  end

  test "has_styles is true when at least one section has a style" do
    route = GymRoute.new(sections: [ { "grade" => "6a", "styles" => [] }, { "grade" => "6b", "styles" => [ "dyno" ] } ])

    assert route.has_styles
  end

  test "has_styles is false without any style" do
    assert_not GymRoute.new(sections: [ { "grade" => "6a", "styles" => [] }, { "grade" => "6b" } ]).has_styles
    assert_not GymRoute.new(sections: [ { "grade" => "6a", "styles" => nil } ]).has_styles
    assert_not GymRoute.new(sections: []).has_styles
    assert_not GymRoute.new(sections: nil).has_styles
  end

  test "has_styles reads sections assigned with symbol keys" do
    # Rails convertit les clés de la colonne JSON en texte dès l'assignation
    assert GymRoute.new(sections: [ { styles: [ "crimp" ] } ]).has_styles
  end

  test "has_styles is false when sections column is not loaded" do
    route = GymRoute.select(:id).find(@gym_route.id)

    assert_not route.has_styles
  end

  test "summary_to_json and tree_summary expose has_styles" do
    @gym_route.sections = [ { "grade" => "6a", "styles" => [ "slab" ] } ]

    assert @gym_route.summary_to_json[:has_styles]
    assert @gym_route.tree_summary[:has_styles]
    assert_equal @gym_route.sections, @gym_route.summary_to_json[:sections]
  end

  test "route_app_path points to the route page without domain" do
    gym = @gym_route.gym
    gym_space = @gym_route.gym_sector.gym_space
    expected_path = "/gyms/#{gym.id}/#{gym.slug_name}/spaces/#{gym_space.id}/#{gym_space.slug_name}/routes/#{@gym_route.id}"

    assert_equal expected_path, @gym_route.route_app_path
    assert_equal expected_path, @gym_route.summary_to_json[:route_app_path]
  end

  test "level_index_in keeps level_index when the color matches" do
    @gym_route.assign_attributes(level_index: 1, level_length: 3, level_color: "#2CA02C")

    assert_equal 1, @gym_route.level_index_in(%w[#ffcc00 #2ca02c #0055d4])
  end

  test "level_index_in keeps level_index when several levels have the same color" do
    @gym_route.assign_attributes(level_index: 1, level_length: 2, level_color: "#ffcc00")

    assert_equal 1, @gym_route.level_index_in(%w[#ffcc00 #ffcc00])
  end

  test "level_index_in finds the level by color when levels have shifted" do
    @gym_route.assign_attributes(level_index: 2, level_length: 3, level_color: "#2ca02c")

    assert_equal 1, @gym_route.level_index_in(%w[#ffcc00 #2ca02c])
  end

  test "level_index_in keeps level_index when only the color of the level has changed" do
    @gym_route.assign_attributes(level_index: 1, level_length: 2, level_color: "#00ff00")

    assert_equal 1, @gym_route.level_index_in(%w[#ffcc00 #2ca02c])
  end

  test "level_index_in is nil when the level no longer exists" do
    @gym_route.assign_attributes(level_index: 1, level_length: 3, level_color: "#1a1a1a")

    assert_nil @gym_route.level_index_in(%w[#ffcc00 #2ca02c])
    assert_nil @gym_route.level_index_in([])
  end

  test "level_index_in is nil without level_index" do
    @gym_route.assign_attributes(level_index: nil, level_color: "#ffcc00")

    assert_nil @gym_route.level_index_in(%w[#ffcc00])
  end

  test "level_index_in uses level_index when the route has no color" do
    @gym_route.assign_attributes(level_index: 1, level_length: nil, level_color: nil)

    assert_equal 1, @gym_route.level_index_in(%w[#ffcc00 #2ca02c])
    assert_nil @gym_route.level_index_in(%w[#ffcc00])
  end
end
