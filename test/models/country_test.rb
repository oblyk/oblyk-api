# frozen_string_literal: true

require "test_helper"

class CountryTest < ActiveSupport::TestCase
  setup do
    @country = countries(:france)
  end

  test "country is valid" do
    assert_predicate @country, :valid?
  end

  test "has_many departments" do
    assert_operator @country.departments.count, :>=, 1
    assert_includes @country.departments, departments(:drome)
  end

  test "has_many crags" do
    assert_operator @country.crags.count, :>=, 1
    assert_includes @country.crags, crags(:rocher_des_aures)
  end

  test "route_figures returns figures for the country" do
    figures = @country.route_figures

    assert_kind_of Hash, figures
    assert_includes figures.keys, :route_count
    assert_includes figures.keys, :grade
  end
end
