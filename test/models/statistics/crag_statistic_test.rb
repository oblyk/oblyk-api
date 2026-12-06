# frozen_string_literal: true

require "test_helper"

module Statistics
  class CragStatisticTest < ActiveSupport::TestCase
    setup do
      @crag = crags(:rocher_des_aures)
      @statistic = Statistics::CragStatistic.new
      @statistic.crags = Crag.where(id: @crag.id)
    end

    test "crag_routes returns routes of the given crags" do
      assert_equal @crag.crag_routes.pluck(:id).sort, @statistic.crag_routes.pluck(:id).sort
    end

    test "crag_with_levels counts routes by max grade value" do
      levels = @statistic.crag_with_levels["crag-#{@crag.id}"][:levels]
      expected = @crag.crag_routes.where("max_grade_value > 0").group(:max_grade_value).count.transform_values { |count| { count: count } }

      assert_equal expected, levels
    end

    test "crag_with_levels ignores routes without grade" do
      crag_routes(:route_one).update_column(:max_grade_value, 0)
      levels = @statistic.crag_with_levels["crag-#{@crag.id}"][:levels]

      assert_not_includes levels.keys, 0
      assert_equal @crag.crag_routes.where("max_grade_value > 0").count, levels.values.sum { |level| level[:count] }
    end

    test "crag_with_levels exposes the CragSerializer output with an integer id" do
      crag_json = @statistic.crag_with_levels["crag-#{@crag.id}"][:crag]

      assert_equal @crag.id, crag_json[:id]
      assert_equal @crag.app_path, crag_json[:app_path]
      assert_equal @crag.climbing_types, crag_json[:climbing_types]
      assert_equal @crag.seasons, crag_json[:seasons]
      assert_equal @crag.orientations, crag_json[:orientations]
      assert_equal @crag.name, crag_json[:name]
      assert_equal @crag.latitude, crag_json[:latitude]
      assert crag_json[:approaches].key?(:min_time)
      assert(%i[sport_climbing summer north].all? { |key| crag_json.key?(key) })
    end

    test "crag_with_levels keeps the crags order" do
      orpierre = crags(:orpierre)
      @statistic.crags = Crag.where(id: [ @crag.id, orpierre.id ]).order(id: :desc)

      expected_keys = [ @crag.id, orpierre.id ].sort.reverse.map { |id| "crag-#{id}" }

      assert_equal expected_keys, @statistic.crag_with_levels.keys
    end

    test "crag_with_levels does not query routes crag by crag" do
      @statistic.crags = Crag.where(id: [ @crag.id, crags(:orpierre).id ])
      queries = []
      callback = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?("crag_routes") }
      ActiveSupport::Notifications.subscribed(callback, "sql.active_record") { @statistic.crag_with_levels }

      assert_equal 1, queries.size
    end
  end
end
