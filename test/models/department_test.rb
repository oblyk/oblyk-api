# frozen_string_literal: true

require "test_helper"

class DepartmentTest < ActiveSupport::TestCase
  setup do
    @department = departments(:drome)
  end

  test "department is valid" do
    assert_predicate @department, :valid?
  end

  test "figures counts the crags, crag routes and gyms" do
    figures = @department.figures

    assert_equal @department.crags.count, figures[:crags][:count][:all]
    assert_equal @department.gyms.count, figures[:gyms][:count][:all]
    assert_equal @department.crag_routes.count, figures[:crag_routes][:count][:all]
  end

  test "figures exposes the hardest route with its crag" do
    hardest = @department.figures[:crag_routes][:hardest_sport_climbing]
    crag_route = CragRoute.find(hardest[:id])

    assert_equal @department.crag_routes.where(climbing_type: "sport_climbing").maximum(:max_grade_value), hardest[:grade_gap][:max_grade_value]
    assert_equal crag_route.app_path, hardest[:app_path]
    assert_equal crag_route.crag.name, hardest[:crag][:name]
    assert_equal crag_route.crag.app_path, hardest[:crag][:app_path]
  end

  test "figures has no hardest route without crag" do
    department = Department.create!(name: "Vide", slug_name: "vide", department_number: "99", country: countries(:france))

    assert_nil department.figures[:crag_routes][:hardest_bouldering]
  end

  test "town_list is sorted by name" do
    assert_equal %w[Beaufort Valence], @department.town_list.pluck(:name)
  end

  test "guide_book_papers lists the latest editions once" do
    guide_book = guide_book_papers(:guide_book_2024)
    GuideBookPaperCrag.where(guide_book_paper: guide_book).delete_all
    @department.crags.limit(2).each { |crag| GuideBookPaperCrag.insert!({ crag_id: crag.id, guide_book_paper_id: guide_book.id }) }

    assert_equal 1, @department.guide_book_papers.pluck(:id).count(guide_book.id)

    guide_book.update_column(:next_guide_book_paper_id, GuideBookPaper.where.not(id: guide_book.id).pick(:id))

    assert_not_includes @department.guide_book_papers.pluck(:id), guide_book.id
  end

  test "to_geo_json returns geojson format" do
    geo_json = @department.to_geo_json

    assert_equal "Feature", geo_json[:type]
    assert_equal "Department", geo_json[:properties][:type]
    assert_equal @department.name, geo_json[:properties][:name]
    assert_equal "Polygon", geo_json[:geometry][:type]
    assert_equal @department.geo_polygon, geo_json[:geometry][:coordinates]
  end

  test "belongs_to country" do
    assert_equal countries(:france), @department.country
  end

  test "has_many crags" do
    assert_includes @department.crags, crags(:rocher_des_aures)
  end

  test "route_figures returns figures for the department" do
    figures = @department.route_figures

    assert_kind_of Hash, figures
    assert_includes figures.keys, :route_count
    assert_includes figures.keys, :grade
  end
end
