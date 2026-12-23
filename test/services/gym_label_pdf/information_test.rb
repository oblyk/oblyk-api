# frozen_string_literal: true

require "test_helper"

module GymLabelPdf
  class InformationTest < ActiveSupport::TestCase
    setup do
      @pdf = Prawn::Document.new
      Fonts.register @pdf
      @template = gym_label_templates(:one)
      @template.assign_attributes(
        display_name: true,
        display_description: true,
        display_opened_at: true,
        display_openers: true,
        display_anchor: true
      )
      @box = Layout::Box.new(x: 0, y: 500, width: Css.length("120mm"), height: Css.length("60mm"))
      @route = {
        name: "Dalle à Léa",
        description: "<p>Une <strong>belle</strong> voie</p>\n",
        opened_at: Date.new(2026, 12, 18),
        openers: [ { name: "Simon" }, { name: "Léa" }, { name: "Pierre" } ],
        anchor_number: 3
      }.with_indifferent_access
    end

    def information(route = @route, box = @box, **options)
      Information.new(@pdf, @template, route, box, **options)
    end

    def block_texts(route = @route)
      information(route).blocks.map(&:text)
    end

    test "builds the displayed blocks in order" do
      blocks = information.blocks

      assert_equal [ "Dalle à Léa", "Une <b>belle</b> voie", "18/12/2026 Simon, Léa et Pierre", "Relais n°3" ], blocks.map(&:text)
      assert_equal [ [ :bold ], [ :italic ], [], [] ], blocks.map(&:styles)
      assert_equal [ true, false, true, true ], blocks.map(&:single_line)
      assert_equal 0, blocks.first.margin_top
    end

    test "uses the information font size, smaller for openers" do
      @template.label_options = @template.label_options.deep_merge("information" => { "font_size" => "10pt" })

      assert_equal [ 10, 10, 9, 10 ], information.blocks.map { |block| block.size.round(2) }
    end

    test "uses the default size when the information size is blank" do
      @template.label_options = @template.label_options.deep_merge("information" => { "font_size" => "" })

      assert_in_delta 14, information.blocks.first.size
    end

    test "hides blocks that are not displayed" do
      @template.assign_attributes(display_name: false, display_description: false, display_opened_at: false, display_anchor: false)

      assert_equal [ "Simon, Léa et Pierre" ], block_texts
      assert_equal 0, information.blocks.first.margin_top

      @template.display_openers = false

      assert_empty block_texts
    end

    test "skips empty values" do
      route = { name: "", description: nil, opened_at: nil, openers: [], anchor_number: nil }.with_indifferent_access

      assert_empty block_texts(route)
    end

    test "writes the opening date alone" do
      @template.display_openers = false

      assert_includes block_texts, "18/12/2026"
    end

    test "reads opening dates given as strings" do
      @template.display_openers = false

      assert_includes block_texts(@route.merge(opened_at: "2026-01-05")), "05/01/2026"
      assert_not block_texts(@route.merge(opened_at: "not a date")).any? { |text| text.match?(%r{\d{2}/\d{2}/\d{4}}) }
    end

    test "joins openers names" do
      assert_equal "", information(@route.merge(openers: [])).openers_to_s
      assert_equal "Simon", information(@route.merge(openers: [ { name: "Simon" } ])).openers_to_s
      assert_equal "Simon et Léa", information(@route.merge(openers: [ { name: "Simon" }, { name: "Léa" } ])).openers_to_s
      assert_equal "Simon, Léa et Pierre", information.openers_to_s
    end

    test "draws the blocks in the information font" do
      @template.label_options = @template.label_options.deep_merge("information" => { "font_family" => "roboto_serif" })
      information.draw

      pdf = @pdf.render

      assert_includes pdf, "RobotoSerif-Bold"
      assert_includes pdf, "RobotoSerif-Italic"
      assert_includes pdf, "RobotoSerif-Regular"
    end

    test "draws nothing more than what fits in the box" do
      small = Layout::Box.new(x: 0, y: 500, width: Css.length("120mm"), height: Css.length("6mm"))
      calls = []
      @pdf.stub(:text_box, ->(text, **) { calls << text }) { information(@route, small).draw }

      assert_equal [ "Dalle à Léa" ], calls
    end

    test "shortens single line texts with an ellipsis" do
      narrow = Layout::Box.new(x: 0, y: 500, width: Css.length("25mm"), height: Css.length("60mm"))
      calls = []
      route = @route.merge(name: "Un nom de voie beaucoup trop long & large")
      @pdf.stub(:text_box, ->(text, **) { calls << text }) { information(route, narrow).draw }

      assert calls.first.end_with?("…")
      assert_operator calls.first.length, :<, route[:name].length
      assert_not_includes calls.first, "& "
    end

    test "escapes single line texts" do
      calls = []
      @pdf.stub(:text_box, ->(text, **) { calls << text }) { information(@route.merge(name: "A & B")).draw }

      assert_equal "A &amp; B", calls.first
    end

    test "aligns blocks at start, center and end" do
      tops = %w[start center end].map do |align|
        top = nil
        @pdf.stub(:text_box, ->(_text, at:, **) { top ||= at[1] }) { information(@route, @box, vertical_align: align).draw }
        top
      end

      assert_in_delta @box.y, tops[0]
      assert_operator tops[1], :<, tops[0]
      assert_operator tops[2], :<, tops[1]
    end

    def with_styles(styles = [ %w[boulder technical], %w[finger] ])
      @route.merge(climbing_type: "bouldering", sections: styles.map { |section_styles| { grade: "6a", styles: section_styles } })
    end

    test "adds the climbing styles of every section" do
      @template.display_climbing_style = true
      block = information(with_styles).blocks.last

      assert_kind_of Information::StylesBlock, block
      assert_equal %w[boulder technical finger], block.climbing_styles
      assert_equal Information::LINE_MARGIN, block.margin_top
    end

    test "skips climbing styles when hidden, empty or unknown" do
      @template.display_climbing_style = false

      assert_not(information(with_styles).blocks.any?(Information::StylesBlock))

      @template.display_climbing_style = true

      assert_not(information(with_styles([ [], nil ])).blocks.any?(Information::StylesBlock))
      assert_not(information(with_styles([ [ "unknown" ] ])).blocks.any?(Information::StylesBlock))
      assert_equal [ "boulder" ], information(with_styles([ %w[unknown boulder] ])).blocks.last.climbing_styles
    end

    test "draws an icon colored by the gym and a translated label for each climbing style" do
      @template.display_climbing_style = true
      svgs = []
      texts = []
      colors = { [ "bouldering", "boulder" ] => "#ff0000" }
      @pdf.stub(:svg, ->(svg, at:, width:, height:) { svgs << [ svg, width, height ] }) do
        @pdf.stub(:text_box, ->(text, **) { texts << text }) do
          information(with_styles, @box, style_colors: colors).draw
        end
      end

      assert_equal 3, svgs.size
      assert_includes svgs[0][0], ClimbingStyleIcons::PATHS["boulder"]
      assert_includes svgs[0][0], "fill:#ff0000"
      assert_includes svgs[1][0], "fill:#{Information::STYLE_DEFAULT_COLOR}"
      assert_equal [ Information::STYLE_ICON_SIZE ] * 2, svgs[0][1..]
      assert_equal %w[Bloc Technique À\ doigt], texts.last(3)
    end

    test "translates climbing style labels in the current locale" do
      @template.display_climbing_style = true
      texts = []
      I18n.with_locale(:en) do
        @pdf.stub(:svg, ->(*, **) { }) do
          @pdf.stub(:text_box, ->(text, **) { texts << text }) { information(with_styles).draw }
        end
      end

      assert_equal %w[Boulder Technical Finger], texts.last(3)
    end

    test "drops the climbing styles that do not fit in the width" do
      @template.display_climbing_style = true
      narrow = Layout::Box.new(x: 0, y: 500, width: Css.length("30mm"), height: Css.length("60mm"))
      svgs = []
      @pdf.stub(:svg, ->(*, **) { svgs << true }) { information(with_styles, narrow).draw }

      assert_operator svgs.size, :<, 3
    end

    test "renders climbing style icons in the PDF" do
      @template.display_climbing_style = true
      information(with_styles).draw

      assert @pdf.render.start_with?("%PDF")
    end

    test "draws nothing in a box narrower than one character" do
      tiny = Layout::Box.new(x: 0, y: 500, width: 2, height: Css.length("60mm"))
      calls = []
      @pdf.stub(:text_box, ->(text, **) { calls << text }) { information(@route, tiny).draw }

      assert_empty calls
    end

    test "drops a block whose words cannot fit in the width" do
      @pdf.stub(:height_of_formatted, ->(*, **) { raise Prawn::Errors::CannotFit }) do
        assert_empty(information.send(:fitting_blocks).reject { |block, _height| block.single_line })
      end
    end

    test "skips a block that Prawn cannot lay out" do
      @pdf.stub(:text_box, ->(*, **) { raise Prawn::Errors::CannotFit }) { assert_nothing_raised { information.draw } }
    end

    test "draws whole emoji of the name and the description with every label font" do
      route = { name: "Micron 🧗‍♀️", description: "<p>Voie ❤️‍🔥</p>" }.with_indifferent_access

      GymLabelFont::FONTS.each_key do |ref|
        @template.label_options = @template.label_options.deep_merge("information" => { "font_family" => ref.to_s })
        drawn = []
        draw_text = ->(text, _options) { drawn << text }
        # Just high enough for the name and one line of description
        small_box = Layout::Box.new(x: 0, y: 500, width: 176, height: 60)
        @pdf.stub(:draw_text!, draw_text) { information(route, small_box).draw }

        assert_includes drawn, "🧗‍♀️", ref
        assert_includes drawn, "❤️‍🔥", ref
      end
    end

    test "does not cut an emoji when shortening a name" do
      route = { name: "👨‍👩‍👧" * 60 }.with_indifferent_access
      drawn = []
      draw_text = ->(text, _options) { drawn << text }
      @pdf.stub(:draw_text!, draw_text) { information(route).draw }

      assert_equal [ "👨‍👩‍👧" ], drawn.first.grapheme_clusters.uniq
      assert_equal "…", drawn.last
    end
  end
end
