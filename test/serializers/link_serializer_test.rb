# frozen_string_literal: true

require "test_helper"
require "support/serializer_parity_helper"

class LinkSerializerTest < ActiveSupport::TestCase
  include SerializerParityHelper

  test "It contains the same data as the legacy JSON" do
    link = links(:link_1)
    current = LinkSerializer.new(link, include: [ :user ]).flat_hash

    assert_empty parity_differences(link.detail_to_json.as_json, current.as_json, {})
  end
end
