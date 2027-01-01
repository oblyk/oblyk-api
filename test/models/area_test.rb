# frozen_string_literal: true

require "test_helper"

class AreaTest < ActiveSupport::TestCase
  setup do
    @user = users(:normal_user)
    @area = areas(:foret_de_saou)
    @crag = crags(:rocher_des_aures)
    @crag_orpierre = crags(:orpierre)
  end

  test "area is valid" do
    assert_predicate @area, :valid?
  end

  test "area is invalid without name" do
    @area.name = nil

    assert_not @area.valid?
    assert_includes @area.errors.attribute_names, :name
  end

  test "crag_routes_count returns sum of crags routes count" do
    assert_equal 3, @area.crag_routes_count

    AreaCrag.create!(area: @area, crag: @crag_orpierre)

    assert_equal 4, @area.crag_routes_count
  end

  test "hardest_route returns the crag with the highest max_grade_value" do
    crag_easy = Crag.create!(
      name: "Easy Crag",
      latitude: 45,
      longitude: 5,
      city: "Test City",
      max_grade_value: 10,
      user: @user
    )
    crag_hard = Crag.create!(
      name: "Hard Crag",
      latitude: 45,
      longitude: 5,
      city: "Test City",
      max_grade_value: 50,
      user: @user
    )

    AreaCrag.create!(area: @area, crag: crag_easy)
    AreaCrag.create!(area: @area, crag: crag_hard)

    assert_equal crag_hard, @area.hardest_route
  end

  test "easiest_route returns the crag with the lowest min_grade_value" do
    crag_easy = Crag.create!(
      name: "Easy Crag",
      latitude: 45,
      longitude: 5,
      city: "Test City",
      min_grade_value: 10,
      user: @user
    )
    crag_hard = Crag.create!(
      name: "Hard Crag",
      latitude: 45,
      longitude: 5,
      city: "Test City",
      min_grade_value: 50,
      user: @user
    )

    AreaCrag.create!(area: @area, crag: crag_easy)
    AreaCrag.create!(area: @area, crag: crag_hard)

    assert_equal crag_easy, @area.easiest_route
  end

  test "all_photos returns all photos from crags, sectors and routes" do
    assert_kind_of Array, @area.all_photos
  end
end
