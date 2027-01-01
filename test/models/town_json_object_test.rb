# frozen_string_literal: true

require "test_helper"

class TownJsonObjectTest < ActiveSupport::TestCase
  setup do
    @town_json_object = town_json_objects(:valence_json)
  end

  test "town_json_object is valid" do
    assert_predicate @town_json_object, :valid?
  end

  test "town_json_object belongs to town" do
    assert_equal towns(:valence), @town_json_object.town
  end

  test "town_json_object is outdated when the town has changed since" do
    @town_json_object.version_date = Time.zone.parse("2027-01-01 10:00:00")
    @town_json_object.town.updated_at = Time.zone.parse("2027-01-01 10:00:00.9")

    assert_not_predicate @town_json_object, :outdated?

    @town_json_object.town.updated_at = Time.zone.parse("2027-01-01 10:00:01")

    assert_predicate @town_json_object, :outdated?
  end
end
