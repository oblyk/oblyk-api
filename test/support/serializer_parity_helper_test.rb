# frozen_string_literal: true

require "test_helper"
require "support/serializer_parity_helper"

class SerializerParityHelperTest < ActiveSupport::TestCase
  include SerializerParityHelper

  FakeSerializer = Struct.new(:flat_hash)

  test "accepts identical values, added keys and renamed keys" do
    legacy = { id: 1, creator: { id: 2 }, routes: [ { creator: nil } ] }
    current = { id: 1, type: :word, user: { id: 2, name: "Jean" }, routes: [ { user: nil } ] }

    assert_serializer_parity legacy, FakeSerializer.new(current), renamed: { creator: :user }
  end

  test "reports missing keys, different values and different list sizes" do
    legacy = { id: 1, photo: { id: 2, name: "a" }, routes: [ 1, 2 ] }
    current = { id: "1", photo: { id: 2 }, routes: [ 1 ] }

    error = assert_raises(Minitest::Assertion) { assert_serializer_parity legacy, FakeSerializer.new(current) }

    assert_includes error.message, 'id: 1 became "1"'
    assert_includes error.message, "photo.name: missing"
    assert_includes error.message, "routes: [1, 2] became [1]"
  end
end
