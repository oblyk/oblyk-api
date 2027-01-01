# frozen_string_literal: true

require "test_helper"

class WordTest < ActiveSupport::TestCase
  test "is valid with name and definition" do
    word = Word.new(name: "Bac", definition: "Une grosse prise")

    assert_predicate word, :valid?
  end

  test "is invalid without name" do
    word = Word.new(definition: "Une grosse prise")

    assert_not word.valid?
    assert_not_empty word.errors[:name]
  end

  test "is invalid without definition" do
    word = Word.new(name: "Bac")

    assert_not word.valid?
    assert_not_empty word.errors[:definition]
  end

  test "generates slug_name before validation" do
    word = Word.new(name: "Grosse Prise", definition: "Définition")
    word.validate

    assert_equal "grosse-prise", word.slug_name
  end

  test "app_path returns the correct path" do
    word = words(:with_fingers)
    word.validate

    assert_equal "/words/#{word.id}/#{word.slug_name}", word.app_path
  end

  test "strips tags from definition before validation" do
    word = Word.new(name: "Tag test", definition: "<p>Définition avec <b>tags</b></p>")
    word.validate

    assert_equal "Définition avec tags", word.definition
  end
end
