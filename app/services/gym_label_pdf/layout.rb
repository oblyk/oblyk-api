# frozen_string_literal: true

module GymLabelPdf
  # Computes, in points, where the header, the footer and each label go on a page.
  #
  # Coordinates are those of the Prawn content area (inside the page margins):
  # origin at the bottom left, +y+ is the TOP edge of a box.
  #
  # Reproduces the CSS layout of the front print page:
  # - header at the top, footer at the bottom, labels in between;
  # - header gets a +row_gap+ bottom margin when labels are aligned at the start,
  #   footer gets a +row_gap+ top margin when they are aligned at the end;
  # - labels fill a grid of 1 to 4 columns, row by row, and the grid is aligned
  #   at the start, the center or the end of the remaining space;
  # - +row_gap+ is a maximum: when the rows do not fit with it, the vertical gaps (between labels
  #   and next to the header / footer) shrink, down to 0, so that the labels stay on the page.
  class Layout
    Box = Data.define(:x, :y, :width, :height)

    COLUMNS = {
      "one_by_row" => 1,
      "two_by_row" => 2,
      "three_by_row" => 3,
      "four_by_row" => 4
    }.freeze

    DEFAULT_GAP = "3mm"
    DEFAULT_LABEL_HEIGHT = "27mm"

    attr_reader :width, :height

    def initialize(gym_label_template, width:, height:)
      @template = gym_label_template
      @width = width
      @height = height
    end

    def content_box
      Box.new(x: 0, y: height, width: width, height: height)
    end

    def header_box
      return unless header_options["display"]

      Box.new(x: 0, y: height, width: width, height: header_height)
    end

    def footer_box
      return unless footer_options["display"]

      Box.new(x: 0, y: footer_height, width: width, height: footer_height)
    end

    # Header / footer side parts (logo or QR code), squares as wide as the header / footer is high.
    # Returns { left:, center:, right: } boxes, left and right are nil when no side part is displayed.
    def header_parts
      side_parts header_box, header_options
    end

    def footer_parts
      side_parts footer_box, footer_options
    end

    # Area left for the labels, with a vertical gap of +gap+ next to the header / footer
    def labels_area(gap = row_gap)
      top = height - header_height - (align_items == "start" && header_box ? gap : 0)
      bottom = footer_height + (align_items == "end" && footer_box ? gap : 0)
      Box.new(x: 0, y: top, width: width, height: [ top - bottom, 0 ].max)
    end

    def columns
      COLUMNS.fetch(@template.label_direction, 1)
    end

    def label_width
      (width - ((columns - 1) * column_gap)) / columns
    end

    def label_height
      if @template.label_arrangement == "rectangular_vertical"
        Css.length(vertical_options.dig("top", "height").presence || DEFAULT_LABEL_HEIGHT) +
          Css.length(vertical_options.dig("bottom", "height").presence || DEFAULT_LABEL_HEIGHT)
      else
        Css.length(label_options.dig("rectangular_horizontal", "height").presence || DEFAULT_LABEL_HEIGHT)
      end
    end

    # Rows that fit once the vertical gaps are shrunk to 0
    def rows_per_page
      [ ((available_height + TOLERANCE) / label_height).floor, 1 ].max
    end

    def labels_per_page
      rows_per_page * columns
    end

    # Boxes of +count+ labels laid out on one page (count <= labels_per_page)
    def label_boxes(count)
      return [] unless count.positive?

      rows = (count.to_f / columns).ceil
      gap = row_gap_for(rows)
      block_height = (rows * label_height) + ((rows - 1) * gap)
      area = labels_area(gap)
      top = case align_items
            when "start" then area.y
            when "end" then area.y - area.height + block_height
            else area.y - ((area.height - block_height) / 2.0)
            end

      Array.new(count) do |index|
        row, column = index.divmod(columns)
        Box.new(
          x: column * (label_width + column_gap),
          y: top - (row * (label_height + gap)),
          width: label_width,
          height: label_height
        )
      end
    end

    def row_gap
      Css.length(layout_options["row_gap"].presence || DEFAULT_GAP)
    end

    def column_gap
      Css.length(layout_options["column_gap"].presence || DEFAULT_GAP)
    end

    # Vertical gap used for +rows+ rows: +row_gap+, or less when +rows+ rows do not fit with it
    def row_gap_for(rows)
      gaps = rows - 1 + (edge_gap? ? 1 : 0)
      return row_gap unless gaps.positive?

      free_height = available_height - (rows * label_height)
      (free_height / gaps).clamp(0, row_gap)
    end

    private

    # Rounding margin, in points, so that labels exactly as high as the page still fit
    TOLERANCE = 0.01

    # Height between the header and the footer
    def available_height
      height - header_height - footer_height
    end

    # Whether a vertical gap separates the labels from the header (aligned at start) or the footer (at end)
    def edge_gap?
      (align_items == "start" && header_box.present?) || (align_items == "end" && footer_box.present?)
    end

    def side_parts(box, options)
      return { left: nil, center: nil, right: nil } unless box

      margin_x = Css.length(options["margin_x"])
      inner_x = box.x + margin_x
      inner_width = box.width - (2 * margin_x)
      with_sides = options.dig("left", "display") || options.dig("right", "display")
      side = with_sides ? [ box.height, inner_width / 2.0 ].min : 0

      {
        left: with_sides ? Box.new(x: inner_x, y: box.y, width: side, height: box.height) : nil,
        center: Box.new(x: inner_x + side, y: box.y, width: inner_width - (2 * side), height: box.height),
        right: with_sides ? Box.new(x: inner_x + inner_width - side, y: box.y, width: side, height: box.height) : nil
      }
    end

    def header_height
      header_options["display"] ? Css.length(header_options["height"]) : 0
    end

    def footer_height
      footer_options["display"] ? Css.length(footer_options["height"]) : 0
    end

    def align_items
      layout_options["align_items"].presence || "start"
    end

    def header_options
      @template.header_options || {}
    end

    def footer_options
      @template.footer_options || {}
    end

    def layout_options
      @template.layout_options || {}
    end

    def label_options
      @template.label_options || {}
    end

    def vertical_options
      label_options["rectangular_vertical"] || {}
    end
  end
end
