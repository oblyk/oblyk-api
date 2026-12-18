# frozen_string_literal: true

require "test_helper"

module GymLabelPdf
  class CssTest < ActiveSupport::TestCase
    test "converts lengths to points" do
      assert_in_delta 72.0, Css.length("25.4mm")
      assert_in_delta 72.0, Css.length("2.54cm")
      assert_in_delta 72.0, Css.length("1in")
      assert_in_delta 14.0, Css.length("14pt")
      assert_in_delta 7.5, Css.length("10px")
      assert_in_delta 7.5, Css.length("10")
      assert_in_delta 3.0, Css.length(3)
      assert_in_delta 2.835, Css.length(" 1 MM "), 0.001
    end

    test "returns the default for invalid lengths" do
      assert_in_delta 0.0, Css.length(nil)
      assert_in_delta 0.0, Css.length("")
      assert_in_delta 5.0, Css.length("auto", default: 5.0)
      assert_in_delta 5.0, Css.length("calc(1mm + 2mm)", default: 5.0)
    end

    test "expands box shorthand" do
      mm = Css.length("1mm")

      assert_equal [ mm ] * 4, Css.box("1mm").values
      assert_equal [ mm, 2 * mm, mm, 2 * mm ].map { |v| v.round(3) }, Css.box("1mm 2mm").values.map { |v| v.round(3) }
      assert_equal [ mm, 2 * mm, 3 * mm, 2 * mm ].map { |v| v.round(3) }, Css.box("1mm 2mm 3mm").values.map { |v| v.round(3) }
      assert_equal [ mm, 2 * mm, 3 * mm, 4 * mm ].map { |v| v.round(3) }, Css.box("1mm 2mm 3mm 4mm").values.map { |v| v.round(3) }
      assert_equal %i[top right bottom left], Css.box("1mm").keys
    end

    test "uses the default for an empty box" do
      assert_equal [ 4.0 ] * 4, Css.box(nil, default: 4.0).values
    end

    test "converts hex colors" do
      assert_equal "BEBEBE", Css.color("#bebebe")
      assert_equal "AABBCC", Css.color("#abc")
      assert_equal "FF0000", Css.color("#FF000080")
      assert_equal "000000", Css.color("red")
      assert_equal "123456", Css.color(nil, default: "123456")
    end
  end
end
