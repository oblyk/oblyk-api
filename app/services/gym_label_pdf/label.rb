# frozen_string_literal: true

module GymLabelPdf
  # Draws one route label in a box computed by Layout.
  #
  # Like the front label, the box is split into parts (see #parts):
  # - rectangular_horizontal: [visual][grade][information……][qr code]
  # - rectangular_vertical:   [information……………………………]
  #                           [visual][grade]………………[qr code]
  class Label
    DEFAULT_VISUAL_WIDTH = "16mm"
    DEFAULT_GRADE_WIDTH = "18mm"
    DEFAULT_HEIGHT = "27mm"
    CONSTRUCTION_LINE_COLOR = "0000FF"

    def initialize(pdf, gym_label_template, gym_route, box, construction_line: false, style_colors: {})
      @pdf = pdf
      @style_colors = style_colors
      @template = gym_label_template
      @gym_route = (gym_route || {}).with_indifferent_access
      @box = box
      @construction_line = construction_line
    end

    def draw
      Visual.new(@pdf, @template, @gym_route, parts[:visual]).draw if parts[:visual]
      QrCode.new(@pdf, @gym_route[:short_app_path], parts[:qr_code]).draw if parts[:qr_code]
      Grade.new(@pdf, @template, @gym_route, parts[:grade]).draw
      Information.new(@pdf, @template, @gym_route, parts[:information], vertical_align: information_vertical_align, style_colors: @style_colors).draw
      draw_border
      draw_construction_lines if @construction_line
    end

    # { visual:, grade:, information:, qr_code: } boxes; visual and qr_code are nil when not displayed
    def parts
      @parts ||= vertical? ? vertical_parts : horizontal_parts
    end

    private

    def vertical?
      @template.label_arrangement == "rectangular_vertical"
    end

    def horizontal_parts
      inner = inner_box
      qr_size = qr_code? ? [ Css.length(@template.label_options&.dig("rectangular_horizontal", "height").presence || DEFAULT_HEIGHT), inner.width / 3.0 ].min : 0
      grade_row = grade_row_parts(Layout::Box.new(x: inner.x, y: inner.y, width: inner.width - qr_size, height: inner.height))
      information_x = grade_row[:grade].x + grade_row[:grade].width

      grade_row.merge(
        # Visual + grade + QR code can be wider than a narrow label (3 or 4 by row): no room left for information
        information: Layout::Box.new(x: information_x, y: inner.y, width: [ inner.x + inner.width - qr_size - information_x, 0 ].max, height: inner.height),
        qr_code: qr_code? ? Layout::Box.new(x: inner.x + inner.width - qr_size, y: inner.y, width: qr_size, height: inner.height) : nil
      )
    end

    def vertical_parts
      inner = inner_box
      top_height = [ Css.length(vertical_options.dig("top", "height").presence || DEFAULT_HEIGHT), inner.height ].min
      bottom = Layout::Box.new(x: inner.x, y: inner.y - top_height, width: inner.width, height: inner.height - top_height)
      qr_size = qr_code? ? [ bottom.height, inner.width / 3.0 ].min : 0
      grade_row = grade_row_parts(Layout::Box.new(x: bottom.x, y: bottom.y, width: bottom.width - qr_size, height: bottom.height))

      grade_row.merge(
        information: Layout::Box.new(x: inner.x, y: inner.y, width: inner.width, height: top_height),
        qr_code: qr_code? ? Layout::Box.new(x: bottom.x + bottom.width - qr_size, y: bottom.y, width: qr_size, height: bottom.height) : nil
      )
    end

    # Visual and grade parts side by side from the left of +row+
    def grade_row_parts(row)
      visual_width = visual? ? [ Css.length(label_options.dig("visual", "width").presence || DEFAULT_VISUAL_WIDTH), row.width ].min : 0
      grade_width = [ Css.length(label_options.dig("grade", "width").presence || DEFAULT_GRADE_WIDTH), row.width - visual_width ].min
      {
        visual: visual? ? Layout::Box.new(x: row.x, y: row.y, width: visual_width, height: row.height) : nil,
        grade: Layout::Box.new(x: row.x + visual_width, y: row.y, width: grade_width, height: row.height)
      }
    end

    # Label box without its border
    def inner_box
      inset = border? ? border_width : 0
      Layout::Box.new(x: @box.x + inset, y: @box.y - inset, width: @box.width - (2 * inset), height: @box.height - (2 * inset))
    end

    def visual?
      @template.grade_style.present? && @template.grade_style != "none"
    end

    def qr_code?
      @template.qr_code_position == "in_label"
    end

    def information_vertical_align
      vertical? ? vertical_options.dig("top", "vertical_align").presence || "center" : "center"
    end

    def border?
      border_style["border-style"] != "none" && border_width.positive?
    end

    def border_width
      Css.length(border_style["border-width"])
    end

    def draw_border
      return unless border?

      radius = [ Css.length(border_style["border-radius"]), @box.height / 2.0, @box.width / 2.0 ].min
      @pdf.save_graphics_state do
        @pdf.line_width = border_width
        @pdf.stroke_color = Css.color(border_style["border-color"])
        @pdf.dash(border_width * 3, space: border_width * 2) if border_style["border-style"] == "dashed"
        # Stroke inside the label box, like a CSS border
        @pdf.stroke_rounded_rectangle [ @box.x + (border_width / 2.0), @box.y - (border_width / 2.0) ], @box.width - border_width, @box.height - border_width, radius
      end
    end

    def draw_construction_lines
      @pdf.save_graphics_state do
        @pdf.line_width = 0.5
        @pdf.stroke_color = CONSTRUCTION_LINE_COLOR
        parts.values.compact.each do |part|
          @pdf.stroke_rectangle [ part.x, part.y ], part.width, part.height
        end
      end
    end

    def border_style
      @template.border_style || {}
    end

    def label_options
      @template.label_options || {}
    end

    def vertical_options
      label_options["rectangular_vertical"] || {}
    end
  end
end
