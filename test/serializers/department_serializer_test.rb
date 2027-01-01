# frozen_string_literal: true

require "test_helper"

class DepartmentSerializerTest < ActiveSupport::TestCase
  setup do
    @department = departments(:drome)
  end

  test "details are only returned when asked for the department" do
    detail_keys = %i[towns guide_book_papers figures]

    assert_empty detail_keys & DepartmentSerializer.new(@department).flat_hash.keys
    assert_empty detail_keys & DepartmentSerializer.new(@department, params: { with_details: [ :Crag ] }).flat_hash.keys

    json = DepartmentSerializer.new(@department, include: [ :country ], params: { with_details: [ :Department ] }).flat_hash

    assert_equal detail_keys, detail_keys & json.keys
    assert_equal countries(:france).name, json[:country][:name]
  end
end
