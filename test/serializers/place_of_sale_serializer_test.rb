# frozen_string_literal: true

require "test_helper"

class PlaceOfSaleSerializerTest < ActiveSupport::TestCase
  setup do
    @place_of_sale = place_of_sales(:one)
  end

  test "It contains the basic attributes" do
    attributes = JSON.parse(PlaceOfSaleSerializer.new(@place_of_sale).serializable_hash.to_json)["data"]["attributes"]

    %w[id name url description latitude longitude code_country country postal_code city region address guide_book_paper_id].each do |attribute|
      expected = @place_of_sale.public_send(attribute).as_json

      expected.nil? ? assert_nil(attributes[attribute]) : assert_equal(expected, attributes[attribute])
    end

    assert_equal @place_of_sale.created_at.as_json, attributes["history"]["created_at"]
  end

  test "It includes user if specified" do
    serialization = PlaceOfSaleSerializer.new(@place_of_sale, { include: [ :user ] }).serializable_hash

    assert_equal @place_of_sale.user.uuid, serialization[:included].first[:attributes][:uuid]
  end
end
