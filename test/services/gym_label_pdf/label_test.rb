# frozen_string_literal: true

require "test_helper"

module GymLabelPdf
  class LabelTest < ActiveSupport::TestCase
    MM = Css.length("1mm")

    setup do
      @pdf = Prawn::Document.new
      Fonts.register @pdf
      @template = gym_label_templates(:one)
      @template.assign_attributes(
        grade_style: "tag_and_hold",
        qr_code_position: "in_label",
        display_grade: true,
        display_name: true,
        border_style: { "border-color" => "#BEBEBE", "border-width" => "1mm", "border-style" => "solid", "border-radius" => "3mm" }
      )
      # 100mm x 29mm label: 27mm inside a 1mm border
      @box = Layout::Box.new(x: 0, y: 500, width: 100 * MM, height: 29 * MM)
      @route = { name: "Voie", grade_to_s: "6a", sections: [ { "grade" => "6a" } ] }
    end

    def label(route = @route, **options)
      Label.new(@pdf, @template, route, @box, **options)
    end

    def assert_box(expected, box)
      assert_equal expected.map { |value| value.round(2) }, [ box.x, box.y, box.width, box.height ].map { |value| (value / MM).round(2) }
    end

    test "splits a horizontal label in visual, grade, information and qr code" do
      parts = label.parts

      assert_box [ 1, 500 / MM - 1, 16, 27 ], parts[:visual]
      assert_box [ 17, 500 / MM - 1, 18, 27 ], parts[:grade]
      assert_box [ 35, 500 / MM - 1, 37, 27 ], parts[:information]
      assert_box [ 72, 500 / MM - 1, 27, 27 ], parts[:qr_code]
    end

    test "gives the room of hidden visual and qr code to the other parts" do
      @template.assign_attributes(grade_style: "none", qr_code_position: "footer")
      parts = label.parts

      assert_nil parts[:visual]
      assert_nil parts[:qr_code]
      assert_box [ 1, 500 / MM - 1, 18, 27 ], parts[:grade]
      assert_box [ 19, 500 / MM - 1, 80, 27 ], parts[:information]
    end

    test "splits a vertical label in information on top and grade row at the bottom" do
      @template.label_arrangement = "rectangular_vertical"
      @template.label_options = @template.label_options.deep_merge("rectangular_vertical" => { "top" => { "height" => "17mm" } })
      parts = label.parts
      top = (500 / MM) - 1

      assert_box [ 1, top, 98, 17 ], parts[:information]
      assert_box [ 1, top - 17, 16, 10 ], parts[:visual]
      assert_box [ 17, top - 17, 18, 10 ], parts[:grade]
      assert_box [ 89, top - 17, 10, 10 ], parts[:qr_code]
    end

    test "uses default widths when options are blank" do
      @template.label_options = {}
      parts = label.parts

      assert_in_delta 16 * MM, parts[:visual].width
      assert_in_delta 18 * MM, parts[:grade].width
      assert_in_delta 27 * MM, parts[:qr_code].width
    end

    test "does not inset parts without border" do
      @template.border_style = @template.border_style.merge("border-style" => "none")

      assert_in_delta 0, label.parts[:visual].x
    end

    test "draws grade, information and border" do
      @template.border_style = @template.border_style.merge("border-style" => "dashed")
      label(@route.with_indifferent_access).draw
      pdf = @pdf.render

      assert_includes pdf, "Lato-Bold"
      assert_includes pdf, "0.7451 0.7451 0.7451 SCN"
      assert_match(/\[[\d.]+ [\d.]+\] 0(\.0)? d/, pdf)
    end

    test "draws the visual and the qr code in their parts" do
      route = @route.merge(hold_colors: [ "#ff0000" ], tag_colors: [ "#0000ff" ], short_app_path: "https://oblyk.org/gr/1-1")
      svgs = []
      rectangles = []
      @pdf.stub(:svg, ->(_svg, at:, **) { svgs << at }) do
        @pdf.stub(:rectangle, ->(point, *) { rectangles << point }) { label(route).draw }
      end

      parts = label.parts

      assert_equal 1, svgs.size
      assert_operator svgs.first[0], :>=, parts[:visual].x
      assert_operator svgs.first[0], :<, parts[:grade].x
      assert_operator rectangles.size, :>, 10
      assert(rectangles.all? { |x, _y| x >= parts[:qr_code].x })
    end

    test "does not draw visual nor qr code when hidden" do
      @template.assign_attributes(grade_style: "none", qr_code_position: "none")
      route = @route.merge(hold_colors: [ "#ff0000" ], short_app_path: "https://oblyk.org/gr/1-1")
      svgs = []
      @pdf.stub(:svg, ->(*, **) { svgs << true }) { label(route).draw }

      assert_empty svgs
      assert_not_includes @pdf.render, "0.0 0.0 0.0 scn"
    end

    test "draws construction lines only when asked" do
      label.draw

      assert_not_includes @pdf.render, "0.0 0.0 1.0 SCN"

      pdf = Prawn::Document.new
      Fonts.register pdf
      Label.new(pdf, @template, @route, @box, construction_line: true).draw

      assert_includes pdf.render, "0.0 0.0 1.0 SCN"
    end

    test "draws an empty label without route" do
      Label.new(@pdf, @template, nil, @box).draw

      assert_includes @pdf.render, "0.7451 0.7451 0.7451 SCN"
    end
  end
end
