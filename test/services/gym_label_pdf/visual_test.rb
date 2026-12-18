# frozen_string_literal: true

require "test_helper"

module GymLabelPdf
  class VisualTest < ActiveSupport::TestCase
    MM = Css.length("1mm")

    setup do
      @pdf = Prawn::Document.new
      @template = gym_label_templates(:one)
      @template.grade_style = "tag_and_hold"
      @box = Layout::Box.new(x: 0, y: 500, width: 16 * MM, height: 27 * MM)
    end

    def visual(hold_colors: [ "#FFCC00" ], tag_colors: [ "#ffcc00" ], box: @box)
      Visual.new(@pdf, @template, { hold_colors: hold_colors, tag_colors: tag_colors }.with_indifferent_access, box)
    end

    # [[at, width, height], …] of the SVG drawn
    def drawn_svgs(visual)
      calls = []
      @pdf.stub(:svg, ->(svg, at:, width:, height:) { calls << [ svg, at, width, height ] }) { visual.draw }
      calls
    end

    def fills(svg)
      svg.scan(/fill:(#\h{6})/).flatten
    end

    test "draws the hold and the small tag with their colors" do
      svg = visual(hold_colors: [ "#FFCC00" ], tag_colors: [ "#0055d4" ]).tag_and_hold_svg

      assert_includes svg, TagAndHoldPaths::HOLD
      assert_includes svg, TagAndHoldPaths::SMALL_TAG
      assert_not_includes svg, TagAndHoldPaths::BIG_TAG
      assert_includes svg, TagAndHoldPaths::HOLD_SHADOW
      assert_equal %w[#ffcc00 #ffffff #ffffff #0055d4], fills(svg)
      assert_not_includes svg, "clipPath"
    end

    test "draws one band per color clipped by the shape" do
      svg = visual(hold_colors: %w[#ff0000 #000000], tag_colors: %w[#0055d4 #ab37c8]).tag_and_hold_svg

      assert_equal 2, svg.scan("<clipPath").size
      assert_equal %w[#ff0000 #000000 #ffffff #ffffff #0055d4 #ab37c8], fills(svg)
      assert_equal 4, svg.scan("<rect").size
    end

    test "draws the big tag alone when the route has no hold color" do
      svg = visual(hold_colors: [], tag_colors: [ "#ff7000" ]).tag_and_hold_svg

      assert_includes svg, TagAndHoldPaths::BIG_TAG
      assert_not_includes svg, TagAndHoldPaths::HOLD
      assert_not_includes svg, TagAndHoldPaths::HOLD_SHADOW
    end

    test "draws the hold alone when the route has no tag color" do
      svg = visual(tag_colors: []).tag_and_hold_svg

      assert_includes svg, TagAndHoldPaths::HOLD
      assert_not_includes svg, TagAndHoldPaths::SMALL_TAG
    end

    test "draws the all colors hold with rainbow bands" do
      svg = visual(hold_colors: [ "#00000000" ], tag_colors: [ "#00ff00" ]).tag_and_hold_svg

      assert_includes svg, TagAndHoldPaths::ALL_COLORS_HOLD
      assert_includes svg, TagAndHoldPaths::ALL_COLORS_HOLD_TRANSFORM
      assert_includes svg, TagAndHoldPaths::SMALL_TAG
      assert_equal Visual::RAINBOW_BANDS, svg.scan("<rect").size
    end

    test "outlines white routes in grey" do
      assert_includes visual(hold_colors: [ "#F2F2F2" ]).tag_and_hold_svg, "stroke:#777777"
      assert_not_includes visual.tag_and_hold_svg, "stroke:#777777"
    end

    test "draws nothing without any color" do
      assert_nil visual(hold_colors: [], tag_colors: []).tag_and_hold_svg
      assert_empty drawn_svgs(visual(hold_colors: [], tag_colors: []))
    end

    test "ignores invalid colors" do
      assert_nil visual(hold_colors: [ "red" ], tag_colors: [ nil ]).tag_and_hold_svg
    end

    test "draws the tag and hold centered at 50px wide" do
      (_svg, at, width, height) = drawn_svgs(visual).first

      assert_in_delta Css.length("50px"), width
      assert_in_delta width * 31.464937 / 29.999996, height
      assert_in_delta (@box.width - width) / 2.0, at[0]
    end

    test "scales the drawing down to fit a small box" do
      small = Layout::Box.new(x: 0, y: 500, width: 5 * MM, height: 27 * MM)
      (_svg, _at, width, _height) = drawn_svgs(visual(box: small)).first

      assert_in_delta 5 * MM, width
    end

    test "uses hold colors, then tag colors, for shapes" do
      assert_equal [ "#ff0000" ], visual(hold_colors: [ "#ff0000" ], tag_colors: [ "#0000ff" ]).shape_colors
      assert_equal [ "#0000ff" ], visual(hold_colors: [], tag_colors: [ "#0000ff" ]).shape_colors
      assert_equal Visual::RAINBOW_BANDS, visual(hold_colors: [ "#00000000" ]).shape_colors.size
    end

    test "samples the rainbow along its stops" do
      colors = visual.rainbow([ [ "#000000", 0 ], [ "#ffffff", 100 ] ], 2)

      assert_equal %w[#404040 #bfbfbf], colors
    end

    test "draws a circle with bands clipped by the circle" do
      @template.grade_style = "circle"
      v = visual(hold_colors: %w[#ff0000 #0000ff])
      svg = v.circle_svg

      assert_includes svg, "<circle"
      assert_includes svg, "<clipPath"
      assert_equal %w[#ff0000 #0000ff], fills(svg)

      (_svg, _at, width, height) = drawn_svgs(v).first

      assert_in_delta 14 * MM, width
      assert_in_delta 14 * MM, height
    end

    test "draws a white circle with a grey outline" do
      assert_includes visual(hold_colors: [ "#f2f2f2" ]).circle_svg, "stroke:#777777"
    end

    test "draws a diagonal label turned by 45 degrees" do
      @template.grade_style = "diagonal_label"
      v = visual(hold_colors: %w[#ff0000 #0000ff])

      assert_equal %w[#ff0000 #0000ff], fills(v.diagonal_svg)

      rotations = []
      drawn = nil
      @pdf.stub(:rotate, ->(angle, origin:, &block) { rotations << [ angle, origin ] && block.call }) { drawn = drawn_svgs(v) }

      assert_equal [ -45 ], rotations.map(&:first)
      assert_in_delta @box.width / 2.0, rotations.first[1][0]
      # The 45° footprint ((11 + 14) / √2 mm) is wider than the 16mm box: the drawing is scaled down
      assert_in_delta 11 * MM * 16 / (25 / Math.sqrt(2)), drawn.first[2], 0.01
    end

    test "draws no shape without any color" do
      @template.grade_style = "circle"

      assert_nil visual(hold_colors: [], tag_colors: []).circle_svg
      assert_nil visual(hold_colors: [], tag_colors: []).diagonal_svg
      assert_empty drawn_svgs(visual(hold_colors: [], tag_colors: []))

      @template.grade_style = "diagonal_label"

      assert_empty drawn_svgs(visual(hold_colors: [], tag_colors: []))
    end

    test "draws nothing for grade style none" do
      @template.grade_style = "none"

      assert_empty drawn_svgs(visual)
    end

    test "renders the drawings in the PDF" do
      %w[tag_and_hold diagonal_label circle].each do |style|
        @template.grade_style = style
        visual(hold_colors: %w[#ff0000 #00ff00], tag_colors: [ "#0000ff" ]).draw
      end

      assert @pdf.render.start_with?("%PDF")
    end
  end
end
