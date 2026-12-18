# frozen_string_literal: true

require "test_helper"

module GymLabelPdf
  class GradeTest < ActiveSupport::TestCase
    setup do
      @pdf = Prawn::Document.new
      Fonts.register @pdf
      @template = gym_label_templates(:one)
      @template.assign_attributes(display_grade: true, display_points: false, font_family: "overpass")
      @box = Layout::Box.new(x: 0, y: 100, width: Css.length("18mm"), height: Css.length("27mm"))
      @route = { grade_to_s: "6a", points: 150, sections: [ { grade: "6a" } ] }.with_indifferent_access
    end

    def grade(route = @route, box = @box)
      Grade.new(@pdf, @template, route, box)
    end

    def texts(fragments)
      fragments.pluck(:text)
    end

    test "writes one grade in the grade font, bold" do
      fragments = grade.fragments

      assert_equal [ "6a" ], texts(fragments)
      assert_equal "lato", fragments.first[:font]
      assert_equal [ :bold ], fragments.first[:styles]
      assert_in_delta 25, fragments.first[:size]
    end

    test "applies the grade text transform" do
      @template.label_options = @template.label_options.deep_merge("grade" => { "text_transform" => "uppercase" })

      assert_equal [ "6A" ], texts(grade.fragments)

      @template.label_options = @template.label_options.deep_merge("grade" => { "text_transform" => "lowercase" })

      assert_equal [ "6a" ], texts(grade({ grade_to_s: "6A", sections: [ { grade: "6A" } ] }.with_indifferent_access).fragments)

      @template.label_options = @template.label_options.deep_merge("grade" => { "text_transform" => "none" })

      assert_equal [ "6A" ], texts(grade({ grade_to_s: "6A", sections: [ { grade: "6A" } ] }.with_indifferent_access).fragments)
    end

    test "reduces the font size of long grades" do
      { "6a" => 1, "6a+" => 1, "6a+b" => 0.7, "6a+/b" => 0.65, "6a+/6b" => 0.65 }.each do |grade_to_s, ratio|
        route = { grade_to_s: grade_to_s, sections: [ { grade: grade_to_s } ] }.with_indifferent_access

        assert_in_delta 25 * ratio, grade(route).grade_size
      end
    end

    test "uses the default size when the grade size is blank" do
      @template.label_options = @template.label_options.deep_merge("grade" => { "font_size" => "" })

      assert_in_delta 25, grade.grade_size
    end

    test "writes one line per section with its pitch number" do
      route = { grade_to_s: "6a, 6c+", sections: [ { grade: "6a" }, { grade: "6c+" } ] }.with_indifferent_access
      fragments = grade(route).fragments

      assert_equal [ "R1#{Prawn::Text::NBSP}", "6a", "\n", "R2#{Prawn::Text::NBSP}", "6c+" ], texts(fragments)
      assert_in_delta Grade::MULTI_SECTIONS_SIZE, fragments[1][:size]
      assert_empty fragments[0][:styles]
    end

    test "writes points in the template font" do
      @template.display_points = true
      fragments = grade.fragments

      assert_equal [ "6a", "\n", "150 Pts" ], texts(fragments)
      assert_equal "overpass", fragments.last[:font]
      assert_equal Grade::SMALL_SIZE, fragments.last[:size]
    end

    test "writes only points when grade is hidden" do
      @template.assign_attributes(display_grade: false, display_points: true)

      assert_equal [ "150 Pts" ], texts(grade.fragments)
    end

    test "writes nothing when grade and points are hidden" do
      @template.display_grade = false

      assert_empty grade.fragments
      grade.draw

      assert_equal 1, @pdf.page_count
    end

    test "keeps the full size when the grade fits" do
      assert_in_delta 25, grade.fitted_fragments.first[:size]
    end

    test "scales the grade down until it fits without wrapping" do
      narrow = Layout::Box.new(x: 0, y: 100, width: Css.length("8mm"), height: Css.length("27mm"))
      fitted = grade(@route, narrow).fitted_fragments.first
      width = 0
      @pdf.font(fitted[:font], style: :bold) { width = @pdf.width_of(fitted[:text], size: fitted[:size]) }

      assert_operator fitted[:size], :<, 25
      assert_operator width, :<=, narrow.width
    end

    test "uses the smallest scale when nothing fits" do
      tiny = Layout::Box.new(x: 0, y: 100, width: 1, height: 1)

      assert_in_delta 25 * Grade::SCALES.last, grade(@route, tiny).fitted_fragments.first[:size]
    end

    test "draws the grade" do
      grade.draw

      assert_includes @pdf.render, "Lato-Bold"
    end

    test "draws nothing in an empty box" do
      calls = []
      @pdf.stub(:formatted_text_box, ->(*, **) { calls << true }) { grade(@route, Layout::Box.new(x: 0, y: 100, width: 0, height: 50)).draw }

      assert_empty calls
    end

    test "draws nothing when Prawn cannot fit the grade" do
      @pdf.stub(:formatted_text_box, ->(*, **) { raise Prawn::Errors::CannotFit }) { assert_nil grade.draw }
    end
  end
end
