# frozen_string_literal: true

require "test_helper"

module GymLabelPdf
  class DocumentTest < ActiveSupport::TestCase
    BORDER_COLOR = "0.7451 0.7451 0.7451 SCN"

    setup do
      @gym = gyms(:my_gym)
      @template = gym_label_templates(:one)
      @template.border_style = { "border-color" => "#BEBEBE", "border-width" => "0.3mm", "border-style" => "solid", "border-radius" => "3mm" }
    end

    def routes(count)
      Array.new(count) { |index| { id: index, name: "Voie #{index}", grade_to_s: "6a" } }
    end

    def render(pages: [ { routes: routes(2) } ], **options)
      Document.new(gym: @gym, gym_label_template: @template, pages: pages, **options).render
    end

    def page_count(pdf)
      pdf.scan(%r{/Type /Page\b}).size
    end

    def media_box(pdf)
      pdf[%r{/MediaBox \[([^\]]+)\]}, 1].split.map(&:to_f)
    end

    def embedded_fonts(pdf)
      pdf.scan(%r{/BaseFont /\h{6}\+([\w-]+)}).flatten.uniq.sort
    end

    test "renders a PDF with the template page format and direction" do
      pdf = render

      assert pdf.start_with?("%PDF")
      assert_equal 1, page_count(pdf)
      assert_equal [ 0, 0, 595.28, 841.89 ], media_box(pdf)
    end

    test "renders landscape pages" do
      @template.page_direction = "landscape"

      assert_equal [ 0, 0, 841.89, 595.28 ], media_box(render)
    end

    test "uses the page setup params when the template is free" do
      @template.page_format = "free"
      @template.page_direction = "free"
      document = Document.new(gym: @gym, gym_label_template: @template, pages: [], page_format: "A5", page_direction: "landscape")

      assert_equal "A5", document.page_format
      assert_equal "landscape", document.page_direction
    end

    test "ignores the page setup params when the template is not free" do
      document = Document.new(gym: @gym, gym_label_template: @template, pages: [], page_format: "A3", page_direction: "landscape")

      assert_equal "A4", document.page_format
      assert_equal "portrait", document.page_direction
    end

    test "raises when a free page setup is missing or invalid" do
      @template.page_format = "free"

      error = assert_raises(Document::InvalidPageSetup) { render }
      assert_equal "page_format", error.message
      assert_raises(Document::InvalidPageSetup) { render(page_format: "B4") }

      @template.page_format = "A4"
      @template.page_direction = "free"

      error = assert_raises(Document::InvalidPageSetup) { render }
      assert_equal "page_direction", error.message
    end

    test "renders one PDF page per built page" do
      pdf = render(pages: [ { routes: routes(1) }, { routes: routes(1) } ])

      assert_equal 2, page_count(pdf)
    end

    test "continues a built page on a new PDF page when labels do not fit" do
      # A4 portrait, 10mm margins, 20mm header and footer, 27mm labels: 8 labels per page
      pdf = render(pages: [ { routes: routes(9) } ])

      assert_equal 2, page_count(pdf)
    end

    test "draws the header and footer of the built page on each PDF page" do
      drawn = []
      fake = Object.new
      fake.define_singleton_method(:draw) { nil }
      new_header_footer = lambda do |_pdf, _template, page, _layout, gym_logo:|
        drawn << [ page[:reference], gym_logo ]
        fake
      end
      HeaderFooter.stub(:new, new_header_footer) do
        render(pages: [ { reference: "A", routes: routes(9) }, { reference: "B", routes: routes(1) } ])
      end

      assert_equal %w[A A B], drawn.map(&:first)
      assert_kind_of GymLogo, drawn.first[1]
      assert_same drawn.first[1], drawn.last[1]
    end

    test "renders narrow labels whose information part has no room" do
      # A4 with 3 or 4 labels per row: visual + grade + QR code are wider than the label
      @template.assign_attributes(grade_style: "tag_and_hold", qr_code_position: "in_label", display_name: true, display_grade: true, display_openers: true, display_opened_at: true)
      pages = PagesBuilder.new(gym: @gym, gym_label_template: @template, preview_routes_set: "simple", reference: "[Réf]").pages

      %w[three_by_row four_by_row].each do |label_direction|
        @template.label_direction = label_direction

        assert render(pages: pages).start_with?("%PDF")
      end
    end

    test "renders a blank page for a built page without routes" do
      assert_equal 1, page_count(render(pages: [ { routes: [] } ]))
    end

    test "embeds the template fonts used by the labels" do
      @template.assign_attributes(display_grade: true, display_name: true, display_description: true)
      @template.label_options = @template.label_options.deep_merge("grade" => { "font_family" => "unbounded" }, "information" => { "font_family" => "raleway" })
      route = { name: "Dalle à Léa 🧗", description: "<p>Une <em>description</em></p>", grade_to_s: "7a+", sections: [ { grade: "7a+" } ] }

      assert_equal %w[Raleway-Bold Raleway-Italic Unbounded-Bold], embedded_fonts(render(pages: [ { routes: [ route ] } ]))
    end

    test "sets the PDF title" do
      @template.name = "Modèle à étiquettes"

      assert_includes render, "/Title <feff#{'Modèle à étiquettes'.encode('UTF-16BE').unpack1('H*')}>"
    end

    test "draws construction lines only when asked" do
      assert_not_includes render, "0.0 0.0 1.0 SCN"
      assert_includes render(construction_line: true), "0.0 0.0 1.0 SCN"
    end

    test "draws label borders with the template style" do
      assert_includes render, BORDER_COLOR

      @template.border_style = @template.border_style.merge("border-style" => "dashed")

      assert_match(/\[[\d.]+ [\d.]+\] 0(\.0)? d/, render)
    end

    def label_style_colors
      colors = []
      fake = Object.new
      fake.define_singleton_method(:draw) { nil }
      Label.stub(:new, ->(*, construction_line:, style_colors:) { colors << style_colors && fake }) { render }
      colors
    end

    test "passes the gym active climbing style colors to the labels" do
      @template.display_climbing_style = true
      gym_climbing_styles(:two).update!(deactivated_at: 1.day.ago)
      GymClimbingStyle.create!(gym: @gym, style: "finger", climbing_type: "bouldering", color: "")
      colors = label_style_colors

      assert_equal 2, colors.size
      assert_equal({ %w[bouldering boulder] => "#ff0000" }, colors.first)
      assert_same colors.first, colors.last
    end

    test "loads no climbing style colors when styles are hidden" do
      @template.display_climbing_style = false

      assert_equal [ {} ] * 2, label_style_colors
    end

    test "does not draw label borders when disabled" do
      @template.border_style = @template.border_style.merge("border-style" => "none")

      assert_not_includes render, BORDER_COLOR

      @template.border_style = { "border-width" => "0mm" }

      assert_not_includes render, BORDER_COLOR
    end
  end
end
