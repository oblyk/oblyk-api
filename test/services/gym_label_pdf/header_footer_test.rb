# frozen_string_literal: true

require "test_helper"

module GymLabelPdf
  class HeaderFooterTest < ActiveSupport::TestCase
    MM = Css.length("1mm")

    # Records the drawings of the header / footer instead of rendering them
    class FakeLogo
      attr_reader :boxes

      def initialize
        @boxes = []
      end

      def draw(_pdf, box)
        @boxes << box
      end
    end

    setup do
      @pdf = Prawn::Document.new
      Fonts.register @pdf
      @template = gym_label_templates(:one)
      # Default options: header [oblyk logo | "Ma salle" | (empty)], footer [gym logo | texts | QR code], 20mm high
      @layout = Layout.new(@template, width: 190 * MM, height: 277 * MM)
      @page = {
        header_body: "<p><strong>Ma salle</strong></p>\n",
        footer_body: "<p>Découvre le topo de <strong>Ma salle</strong></p>\n",
        reference: "<p>Secteur <strong>A</strong></p>\n",
        footer_qrcode_url: "https://oblyk.org/grs/1?r[]=1"
      }
      @logo = FakeLogo.new
    end

    def draw(page = @page)
      calls = { text_box: [], svg: [], rectangle: [] }
      @pdf.stub(:text_box, ->(text, **options) { calls[:text_box] << [ text, options ] }) do
        @pdf.stub(:svg, ->(_svg, at:, width:, height:) { calls[:svg] << [ at, width, height ] }) do
          @pdf.stub(:rectangle, ->(point, *) { calls[:rectangle] << point }) do
            HeaderFooter.new(@pdf, @template, page, @layout, gym_logo: @logo).draw
          end
        end
      end
      calls
    end

    test "draws the side parts of header and footer" do
      calls = draw
      header_left = @layout.header_parts[:left]
      footer_parts = @layout.footer_parts

      assert_equal [ [ [ header_left.x, header_left.y ], header_left.width, header_left.height ] ], calls[:svg]
      assert_equal [ footer_parts[:left] ], @logo.boxes
      assert_operator calls[:rectangle].size, :>, 10
      assert(calls[:rectangle].all? { |x, _y| x >= footer_parts[:right].x })
    end

    test "does not draw hidden side parts" do
      @template.header_options = @template.header_options.deep_merge("left" => { "display" => false })
      @template.footer_options = @template.footer_options.deep_merge("left" => { "display" => false }, "right" => { "display" => false })
      calls = draw

      assert_empty calls[:svg]
      assert_empty calls[:rectangle]
      assert_empty @logo.boxes
    end

    test "ignores unknown side part types and missing logo" do
      @template.header_options = @template.header_options.deep_merge("left" => { "type" => "unknown" })
      @template.footer_options = @template.footer_options.deep_merge("right" => { "display" => false })

      assert_nothing_raised do
        @pdf.stub(:svg, ->(*, **) { flunk "unexpected svg" }) do
          HeaderFooter.new(@pdf, @template, @page, @layout).draw
        end
      end
    end

    test "writes the header text vertically centered with its style" do
      @template.header_options = @template.header_options.deep_merge(
        "margin_x" => "5mm",
        "center" => { "font_size" => "18pt", "color" => "#cc0000", "text_align" => "right" }
      )
      text, options = draw[:text_box].first
      center = @layout.header_parts[:center]

      assert_equal "<color rgb='CC0000'><b>Ma salle</b></color>", text
      assert_in_delta 18, options[:size]
      assert_equal :right, options[:align]
      assert_equal :center, options[:valign]
      assert_in_delta center.x + (5 * MM), options[:at][0]
      assert_in_delta center.width - (10 * MM), options[:width]
      assert_equal :shrink_to_fit, options[:overflow]
    end

    test "writes the footer text then the reference below it" do
      texts = draw[:text_box]
      center = @layout.footer_parts[:center]
      (footer_text, footer_options), (reference_text, reference_options) = texts.last(2)

      assert_equal "<color rgb='000000'>Découvre le topo de <b>Ma salle</b></color>", footer_text
      assert_equal "<color rgb='000000'>Secteur <b>A</b></color>", reference_text
      assert_in_delta center.y, footer_options[:at][1]
      assert_in_delta center.x + HeaderFooter::FOOTER_PADDING_X, footer_options[:at][0]
      assert_equal :center, footer_options[:align]
      assert_in_delta 14, footer_options[:size]
      assert_in_delta 12, reference_options[:size]
      assert_in_delta footer_options[:at][1] - footer_options[:height] - HeaderFooter::REFERENCE_MARGIN_TOP, reference_options[:at][1]
    end

    test "writes the reference at the top of the footer without footer text" do
      reference_options = draw(@page.merge(footer_body: "")).dig(:text_box, -1, 1)

      assert_in_delta @layout.footer_parts[:center].y - HeaderFooter::REFERENCE_MARGIN_TOP, reference_options[:at][1]
    end

    test "skips blank texts and texts without room" do
      assert_equal 0, draw(@page.merge(header_body: "", footer_body: nil, reference: "")).fetch(:text_box).size

      @template.footer_options = @template.footer_options.merge("height" => "3mm")
      @layout = Layout.new(@template, width: 190 * MM, height: 277 * MM)
      texts = draw[:text_box].map(&:first)

      assert_not(texts.any? { |text| text.include?("Secteur") })
    end

    test "uses default sizes and alignment when the style is missing" do
      @template.header_options = @template.header_options.merge("center" => {})
      _text, options = draw[:text_box].first

      assert_in_delta 14, options[:size]
      assert_equal :left, options[:align]
    end

    test "draws nothing when header and footer are hidden" do
      @template.header_options = @template.header_options.merge("display" => false)
      @template.footer_options = @template.footer_options.merge("display" => false)
      @layout = Layout.new(@template, width: 190 * MM, height: 277 * MM)

      assert_equal({ text_box: [], svg: [], rectangle: [] }, draw)
    end

    test "renders header and footer in the PDF" do
      @template.footer_options = @template.footer_options.deep_merge("center_top" => { "color" => "#cc0000" })
      HeaderFooter.new(@pdf, @template, @page, @layout).draw

      pdf = @pdf.render

      assert_includes pdf, "Lato-Bold"
      assert_includes pdf, "0.8 0.0 0.0 scn"
    end

    test "skips texts that Prawn cannot lay out" do
      @pdf.stub(:text_box, ->(*, **) { raise Prawn::Errors::CannotFit }) do
        @pdf.stub(:height_of, ->(*, **) { raise Prawn::Errors::CannotFit }) do
          assert_nothing_raised { HeaderFooter.new(@pdf, @template, @page, @layout, gym_logo: @logo).draw }
        end
      end
    end
  end
end
