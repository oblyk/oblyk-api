# frozen_string_literal: true

require "test_helper"

class TownTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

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

  test "around returns a hash with crags and gyms" do
    json = @town.around(20)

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

  test "around exposes crags with levels through CragSerializer" do
    crag = crags(:rocher_des_aures)
    # Beaufort est à une trentaine de kilomètres du Rocher des Aures
    json = towns(:beaufort).around(50)
    crag_data = json[:crags][:crag_with_levels]["crag-#{crag.id}"]

    assert_not_nil crag_data, "Le Rocher des Aures doit être dans le rayon de la ville"
    assert_equal crag.id, crag_data[:crag][:id]
    assert_equal crag.app_path, crag_data[:crag][:app_path]
    assert_equal crag.climbing_types, crag_data[:crag][:climbing_types]
    assert_equal crag.seasons, crag_data[:crag][:seasons]
    assert_equal crag.orientations, crag_data[:crag][:orientations]
    assert_operator crag_data[:levels].size, :>, 0
  end

  test "stored_around returns the version stored for the default distance" do
    TownJsonObject.create!(town: @town, dist: 10, json_object: { dist: 10 }, version_date: 1.day.from_now)

    assert_equal town_json_objects(:valence_json), @town.stored_around
    assert_nil towns(:beaufort).stored_around
  end

  test "stored_around does not sort, large json_object would exhaust the MySQL sort buffer" do
    assert_no_queries_match(/ORDER BY/i) { assert_not_nil @town.stored_around }
  end

  test "historize! stores a version that is up to date" do
    @town.historize!

    assert_not_predicate Town.find(@town.id).stored_around, :outdated?
  end

  test "historize! keeps the previous version readable while the new one is computed" do
    previous = @town.stored_around
    updated_at = @town.reload.updated_at
    compute = lambda do |_dist|
      assert_equal updated_at, Town.find(@town.id).updated_at
      assert_equal previous, @town.stored_around
      { dist: 30 }
    end

    @town.stub(:around, compute) { @town.historize! }

    assert_equal({ "dist" => 30 }, @town.stored_around.json_object)
  end

  test "historize_later enqueues only one job per town" do
    Rails.stub(:cache, ActiveSupport::Cache::MemoryStore.new) do
      assert_enqueued_jobs(1, only: HistorizeTownJob) { 2.times { @town.historize_later } }
      assert_enqueued_jobs(1, only: HistorizeTownJob) { towns(:beaufort).historize_later }
    end
  end
end
