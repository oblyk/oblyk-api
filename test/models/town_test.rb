# frozen_string_literal: true

require "test_helper"

class TownTest < ActiveSupport::TestCase
  setup do
    @town = towns(:valence)
  end

  test "town is valid" do
    assert_predicate @town, :valid?
  end

  test "default_dist depends on population" do
    @town.population = 5000

    assert_equal 10, @town.default_dist

    @town.population = 15_000

    assert_equal 15, @town.default_dist

    @town.population = 35_000

    assert_equal 20, @town.default_dist

    @town.population = 60_000

    assert_equal 30, @town.default_dist
  end

  test "town has town_json_objects" do
    assert_respond_to @town, :town_json_objects
    assert_includes @town.town_json_objects, town_json_objects(:valence_json)
  end

  test "summary_to_json returns correct structure" do
    json = @town.summary_to_json

    assert_equal @town.id, json[:id]
    assert_equal @town.name, json[:name]
    assert_equal @town.slug_name, json[:slug_name]
    assert_equal @town.latitude.to_f, json[:latitude].to_f
    assert_equal @town.longitude.to_f, json[:longitude].to_f
    assert_equal @town.town_code, json[:town_code]
    assert_equal @town.zipcode, json[:zipcode]
    assert_not_nil json[:department]
  end

  test "detail_to_json returns a hash with crags and gyms" do
    json = @town.detail_to_json(20)

    assert_equal 20, json[:dist]
    assert json.key?(:crags)
    assert json.key?(:gyms)
    assert json.key?(:guide_book_papers)
  end

  test "historize! creates or updates a TownJsonObject" do
    assert_difference "TownJsonObject.count", 0 do
      @town.historize!
    end

    beaufort = towns(:beaufort)
    assert_difference "TownJsonObject.count", 1 do
      beaufort.historize!
    end

    town_json = TownJsonObject.find_by(town: beaufort)

    assert_not_nil town_json
    assert_equal beaufort.default_dist, town_json.dist
  end

  test "detail_to_json exposes crags with levels through CragSerializer" do
    crag = crags(:rocher_des_aures)
    # Beaufort est à une trentaine de kilomètres du Rocher des Aures
    json = towns(:beaufort).detail_to_json(50)
    crag_data = json[:crags][:crag_with_levels]["crag-#{crag.id}"]

    assert_not_nil crag_data, "Le Rocher des Aures doit être dans le rayon de la ville"
    assert_equal crag.id, crag_data[:crag][:id]
    assert_equal crag.app_path, crag_data[:crag][:app_path]
    assert_equal crag.climbing_types, crag_data[:crag][:climbing_types]
    assert_equal crag.seasons, crag_data[:crag][:seasons]
    assert_equal crag.orientations, crag_data[:crag][:orientations]
    assert_operator crag_data[:levels].size, :>, 0
  end
end
