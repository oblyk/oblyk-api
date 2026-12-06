# frozen_string_literal: true

require "test_helper"

class CragTest < ActiveSupport::TestCase
  setup do
    @crag = crags(:rocher_des_aures)
  end

  test "crag is valid" do
    assert_predicate @crag, :valid?
  end

  test "crag is invalid without name" do
    @crag.name = nil

    assert_predicate @crag, :invalid?
    assert_includes @crag.errors[:name], "is_mandatory"
  end

  test "crag is invalid without latitude" do
    @crag.latitude = nil

    assert_predicate @crag, :invalid?
  end

  test "crag is invalid without longitude" do
    @crag.longitude = nil

    assert_predicate @crag, :invalid?
  end

  test "crag is invalid without city" do
    @crag.city = nil

    assert_predicate @crag, :invalid?
  end

  test "crag is invalid with wrong rain value" do
    @crag.rain = "invalid_rain"

    assert_predicate @crag, :invalid?
  end

  test "crag is valid with correct rain value" do
    @crag.rain = Rain::LIST.first

    assert_predicate @crag, :valid?
  end

  test "crag is invalid with wrong sun value" do
    @crag.sun = "invalid_sun"

    assert_predicate @crag, :invalid?
  end

  test "crag is valid with correct sun value" do
    @crag.sun = Sun::LIST.first

    assert_predicate @crag, :valid?
  end

  test "crag is invalid with wrong rock value" do
    @crag.rocks = [ "invalid_rock" ]

    assert_predicate @crag, :invalid?
  end

  test "crag is valid with correct rock value" do
    @crag.rocks = [ Rock::LIST.first ]

    assert_predicate @crag, :valid?
  end

  test "crag is invalid with out of range latitude" do
    @crag.latitude = 91

    assert_predicate @crag, :invalid?
    @crag.latitude = -91

    assert_predicate @crag, :invalid?
  end

  test "crag is invalid with out of range longitude" do
    @crag.longitude = 181

    assert_predicate @crag, :invalid?
    @crag.longitude = -181

    assert_predicate @crag, :invalid?
  end

  test "location returns latitude and longitude" do
    assert_equal [ @crag.latitude, @crag.longitude ], @crag.location
  end

  test "rich_name returns name and city" do
    assert_equal "#{@crag.name} (#{@crag.city})", @crag.rich_name
  end

  test "app_path returns correct path" do
    assert_equal "/crags/#{@crag.id}/#{@crag.slug_name}", @crag.app_path
  end

  test "climbing_key returns correct string" do
    @crag.sport_climbing = true
    @crag.multi_pitch = false
    @crag.trad_climbing = false
    @crag.aid_climbing = false
    @crag.bouldering = false
    @crag.deep_water = false
    @crag.via_ferrata = false

    assert_equal "10000", @crag.climbing_key

    @crag.bouldering = true

    assert_equal "10100", @crag.climbing_key

    @crag.sport_climbing = false
    @crag.multi_pitch = true
    @crag.bouldering = false

    assert_equal "01000", @crag.climbing_key

    @crag.multi_pitch = false
    @crag.trad_climbing = true

    assert_equal "01000", @crag.climbing_key

    @crag.trad_climbing = false
    @crag.aid_climbing = true

    assert_equal "01000", @crag.climbing_key

    @crag.aid_climbing = false
    @crag.deep_water = true

    assert_equal "00010", @crag.climbing_key

    @crag.deep_water = false
    @crag.via_ferrata = true

    assert_equal "00001", @crag.climbing_key
  end

  test "all_photos_count returns sum of photos" do
    assert_equal 0, @crag.all_photos_count

    @crag.photos_count = 5

    assert_equal 5, @crag.all_photos_count
  end

  test "all_videos_count returns sum of videos" do
    assert_equal 0, @crag.all_videos_count

    @crag.videos_count = 3

    assert_equal 3, @crag.all_videos_count
  end

  test "summary_to_json returns correct keys" do
    summary = @crag.summary_to_json

    assert_equal @crag.id, summary[:id]
    assert_equal @crag.name, summary[:name]
    assert_equal @crag.slug_name, summary[:slug_name]
    assert_equal @crag.city, summary[:city]
    assert_includes summary.keys, :sport_climbing
    assert_includes summary.keys, :bouldering
  end

  test "detail_to_json returns summary merged with more keys" do
    detail = @crag.detail_to_json

    assert_equal @crag.id, detail[:id]
    assert_includes detail.keys, :comment_count
    assert_includes detail.keys, :link_count
    assert_includes detail.keys, :all_photos_count
    assert_includes detail.keys, :all_videos_count
  end

  test "to_geo_json returns geojson format" do
    geo_json = @crag.to_geo_json

    assert_equal "Feature", geo_json[:type]
    assert_equal "Point", geo_json[:geometry][:type]
    assert_equal [ @crag.longitude.to_f, @crag.latitude.to_f, 0.0 ], geo_json[:geometry][:coordinates]
    assert_equal @crag.name, geo_json[:properties][:name]
  end

  test "to_geo_json with minimalistic option" do
    geo_json = @crag.to_geo_json(minimalistic: true)

    assert_equal "Feature", geo_json[:type]
    assert_nil geo_json[:properties][:sport_climbing]
  end

  test "update_climbing_type! updates climbing types based on routes" do
    route = CragRoute.new(
      name: "Test Route",
      crag: @crag,
      climbing_type: "sport_climbing",
      sections: [ { grade: "6a", grade_value: 10 } ]
    )
    route.save!

    @crag.sport_climbing = false
    @crag.save!

    @crag.update_climbing_type!
    @crag.reload

    assert @crag.sport_climbing
    assert_not @crag.bouldering

    CragRoute.create!(
      name: "Test Bolt",
      crag: @crag,
      climbing_type: "bouldering",
      sections: [ { grade: "7a", grade_value: 15 } ]
    )

    @crag.update_climbing_type!
    @crag.reload

    assert @crag.sport_climbing
    assert @crag.bouldering
  end

  test "climbing_types lists true climbing types in front display order" do
    crag = Crag.new(via_ferrata: true, bouldering: true, sport_climbing: true, deep_water: false, multi_pitch: nil)

    assert_equal %w[sport_climbing bouldering via_ferrata], crag.climbing_types

    %i[sport_climbing bouldering multi_pitch trad_climbing aid_climbing deep_water via_ferrata].each { |attr| crag[attr] = true }

    assert_equal %w[sport_climbing bouldering multi_pitch trad_climbing aid_climbing deep_water via_ferrata], crag.climbing_types
    assert_empty Crag.new.climbing_types
  end

  test "seasons lists true seasons in front display order" do
    crag = Crag.new(spring: true, summer: true, winter: false, autumn: nil)

    assert_equal %w[summer spring], crag.seasons

    crag.assign_attributes(autumn: true, winter: true)

    assert_equal %w[summer autumn winter spring], crag.seasons
    assert_empty Crag.new.seasons
  end

  test "orientations lists true orientations in front display order" do
    crag = Crag.new(north_west: true, north: true, south: true, east: false)

    assert_equal %w[north south north_west], crag.orientations

    Orientation::LIST.each { |orientation| crag[orientation] = true }

    assert_equal %w[north north_east east south_east south south_west west north_west], crag.orientations
    assert_empty Crag.new.orientations
  end

  test "summary_to_json exposes computed lists along original booleans" do
    json = @crag.summary_to_json

    assert_equal @crag.climbing_types, json[:climbing_types]
    assert_equal @crag.seasons, json[:seasons]
    assert_equal @crag.orientations, json[:orientations]
    # Les booléens d'origine restent exposés (le front les renvoie dans ses formulaires)
    assert(%i[sport_climbing summer north].all? { |key| json.key?(key) })
  end

  test "detail_to_json exposes computed lists" do
    json = @crag.detail_to_json

    assert_equal @crag.climbing_types, json[:climbing_types]
    assert_equal @crag.seasons, json[:seasons]
    assert_equal @crag.orientations, json[:orientations]
  end

  test "to_geo_json exposes climbing_types only when not minimalistic" do
    assert_equal @crag.climbing_types, @crag.to_geo_json[:properties][:climbing_types]
    assert_not @crag.to_geo_json(minimalistic: true)[:properties].key?(:climbing_types)
  end

  test "route_figures exposes app_path of min and max routes and their crag" do
    figures = @crag.route_figures

    %i[min max].each do |bound|
      crag_route_json = figures[:grade][bound][:crag_route]
      crag_route = CragRoute.find(crag_route_json[:id])

      assert_equal crag_route.app_path, crag_route_json[:app_path]
      assert_equal @crag.app_path, crag_route_json[:crag][:app_path]
    end
  end
end
