# frozen_string_literal: true

module GymLabelPdf
  # Draws the header and the footer of a PDF page, in the boxes computed by Layout.
  #
  # Side parts (left / right squares) show the gym logo ("logo"), the Oblyk logo
  # ("logo_oblyk") or the page QR code ("QrCode").
  # Center parts show the rendered Markdown texts of the page:
  # - header: header_body, vertically centered, with header_options["center"] style;
  # - footer: footer_body (footer_options["center_top"] style) at the top, then the
  #   reference (footer_options["center_bottom"] style) 2mm below.
  # Texts use the default font, like the front (sans-serif), and shrink to fit their box.
  class HeaderFooter
    OBLYK_LOGO = Rails.root.join("vendor/images/gym_labels/logo-oblyk-black.svg")
    FOOTER_PADDING_X = Css.length("2mm")
    REFERENCE_MARGIN_TOP = Css.length("2mm")
    DEFAULT_HEADER_SIZE = "14pt"
    DEFAULT_FOOTER_SIZE = "14pt"
    DEFAULT_REFERENCE_SIZE = "12pt"
    TEXT_ALIGNS = %w[left center right justify].freeze
    # Measured heights and rendered heights differ by rounding: without this margin, a text
    # in a box of its own measured height would be shrunk
    HEIGHT_TOLERANCE = 1.0

    def initialize(pdf, gym_label_template, page, layout, gym_logo: nil)
      @pdf = pdf
      @template = gym_label_template
      @page = page || {}
      @layout = layout
      @gym_logo = gym_logo
    end

    def draw
      draw_header if @layout.header_box
      draw_footer if @layout.footer_box
    end

    private

    def draw_header
      options = @template.header_options
      parts = @layout.header_parts
      draw_sides options, parts

      # The front pads the header center by margin_x on top of the header padding
      margin_x = Css.length(options["margin_x"])
      center = parts[:center]
      text_part @page[:header_body], options["center"], DEFAULT_HEADER_SIZE,
                x: center.x + margin_x, y: center.y, width: center.width - (2 * margin_x), height: center.height, valign: :center
    end

    def draw_footer
      options = @template.footer_options
      parts = @layout.footer_parts
      draw_sides options, parts

      center = parts[:center]
      x = center.x + FOOTER_PADDING_X
      width = center.width - (2 * FOOTER_PADDING_X)
      top_height = 0
      if @page[:footer_body].present?
        top_height = [ text_height(@page[:footer_body], options["center_top"], DEFAULT_FOOTER_SIZE, width) + HEIGHT_TOLERANCE, center.height ].min
        text_part @page[:footer_body], options["center_top"], DEFAULT_FOOTER_SIZE, x: x, y: center.y, width: width, height: top_height
      end

      return if @page[:reference].blank?

      reference_y = center.y - top_height - REFERENCE_MARGIN_TOP
      reference_height = center.height - top_height - REFERENCE_MARGIN_TOP
      text_part @page[:reference], options["center_bottom"], DEFAULT_REFERENCE_SIZE, x: x, y: reference_y, width: width, height: reference_height if reference_height.positive?
    end

    def draw_sides(options, parts)
      %i[left right].each do |side|
        next unless options.dig(side.to_s, "display") && parts[side]

        draw_side options.dig(side.to_s, "type"), parts[side]
      end
    end

    def draw_side(type, box)
      case type
      when "logo" then @gym_logo&.draw(@pdf, box)
      when "logo_oblyk" then @pdf.svg OBLYK_LOGO.read, at: [ box.x, box.y ], width: box.width, height: box.height
      when "QrCode" then QrCode.new(@pdf, @page[:footer_qrcode_url], box, padding: 0).draw
      end
    end

    def text_part(html, style, default_size, x:, y:, width:, height:, valign: :top)
      text = printable(html)
      return if text.blank? || width <= 0 || height <= 0

      @pdf.font(Fonts::DEFAULT) do
        @pdf.text_box "<color rgb='#{Css.color(style&.dig('color'))}'>#{text}</color>",
                      at: [ x, y ],
                      width: width,
                      height: height,
                      size: size(style, default_size),
                      align: align(style),
                      valign: valign,
                      inline_format: true,
                      overflow: :shrink_to_fit
      end
    rescue Prawn::Errors::CannotFit
      # Box narrower than one character: the text is not drawn
      nil
    end

    def text_height(html, style, default_size, width)
      height = 0
      @pdf.font(Fonts::DEFAULT) do
        height = Fonts.height_of(@pdf, printable(html), width: width, size: size(style, default_size))
      end
      height
    rescue Prawn::Errors::CannotFit
      0
    end

    def printable(html)
      text = RichText.to_prawn(html)
      @pdf.font(Fonts::DEFAULT) { text = Emoji.tag(@pdf, Fonts.printable(@pdf, text)) }
      text
    end

    def size(style, default_size)
      Css.length(style&.dig("font_size").presence || default_size)
    end

    def align(style)
      value = style&.dig("text_align").to_s
      TEXT_ALIGNS.include?(value) ? value.to_sym : :left
    end
  end
end
