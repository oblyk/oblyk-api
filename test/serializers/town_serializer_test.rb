# frozen_string_literal: true

require "test_helper"

class TownSerializerTest < ActiveSupport::TestCase
  setup do
    @town = towns(:valence)
  end

  test "around data is absent by default" do
    json = TownSerializer.new(@town).flat_hash

    assert_equal @town.app_path, json[:app_path]
    assert_not json.key?(:crags)
    assert_not json.key?(:date_version)
  end

  test "around data is read from a computed or a stored version" do
    around = { dist: 30, crags: { crag_count_around: 1 }, gyms: {}, guide_book_papers: [] }

    [ around, around.as_json ].each do |version|
      json = TownSerializer.new(@town, params: { around: version, date_version: Time.current }).flat_hash

      assert_equal 30, json[:dist]
      assert_equal({ crag_count_around: 1 }, json[:crags])
      assert_equal [], json[:guide_book_papers]
      assert json.key?(:date_version)
    end
  end
end
