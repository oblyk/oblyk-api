# frozen_string_literal: true

require "test_helper"

module GymLabelPdf
  class LayoutTest < ActiveSupport::TestCase
    MM = Css.length("1mm")

    setup do
      @template = gym_label_templates(:one)
      # Content area of 200mm x 280mm; default header / footer of 20mm, gaps of 3mm, labels of 27mm
      @width = 200 * MM
      @height = 280 * MM
    end

    def layout
      Layout.new(@template, width: @width, height: @height)
    end

    def set_layout(**options)
      @template.layout_options = @template.layout_options.merge(options.stringify_keys)
    end

    test "places header at the top and footer at the bottom" do
      assert_in_delta @height, layout.header_box.y
      assert_in_delta 20 * MM, layout.header_box.height
      assert_in_delta 20 * MM, layout.footer_box.y
      assert_in_delta 20 * MM, layout.footer_box.height
      assert_equal Layout::Box.new(x: 0, y: @height, width: @width, height: @height), layout.content_box
    end

    test "has no header nor footer when hidden" do
      @template.header_options = @template.header_options.merge("display" => false)
      @template.footer_options = @template.footer_options.merge("display" => false)

      assert_nil layout.header_box
      assert_nil layout.footer_box
      assert_in_delta @height, layout.labels_area.height
      assert_equal({ left: nil, center: nil, right: nil }, layout.header_parts)
    end

    test "labels area adds a row gap under the header when aligned at start" do
      set_layout align_items: "start"

      assert_in_delta @height - (23 * MM), layout.labels_area.y
      assert_in_delta 237 * MM, layout.labels_area.height
    end

    test "labels area adds a row gap above the footer when aligned at end" do
      set_layout align_items: "end"

      assert_in_delta @height - (20 * MM), layout.labels_area.y
      assert_in_delta 237 * MM, layout.labels_area.height
    end

    test "labels area has no gap when centered" do
      assert_in_delta 240 * MM, layout.labels_area.height
    end

    test "computes columns and label width from label direction" do
      { "one_by_row" => 1, "two_by_row" => 2, "three_by_row" => 3, "four_by_row" => 4, "circular" => 1 }.each do |direction, columns|
        @template.label_direction = direction

        assert_equal columns, layout.columns
        assert_in_delta (@width - ((columns - 1) * 3 * MM)) / columns, layout.label_width
      end
    end

    test "computes label height from arrangement" do
      assert_in_delta 27 * MM, layout.label_height

      @template.label_arrangement = "rectangular_vertical"

      assert_in_delta 47 * MM, layout.label_height
    end

    test "uses default sizes when options are blank" do
      @template.label_options = {}
      @template.layout_options = {}

      assert_in_delta 27 * MM, layout.label_height
      assert_in_delta 3 * MM, layout.row_gap
      assert_in_delta 3 * MM, layout.column_gap

      @template.label_arrangement = "rectangular_vertical"

      assert_in_delta 54 * MM, layout.label_height
    end

    test "computes how many labels fit on a page" do
      # Vertical gaps can shrink to 0: 240 / 27 = 8 rows
      assert_equal 8, layout.rows_per_page
      assert_equal 8, layout.labels_per_page

      @template.label_direction = "three_by_row"

      assert_equal 24, layout.labels_per_page
    end

    test "keeps at least one row when labels are higher than the page" do
      @template.label_options = @template.label_options.deep_merge("rectangular_horizontal" => { "height" => "500mm" })

      assert_equal 1, layout.rows_per_page
    end

    test "aligns the label grid at start, center and end" do
      set_layout align_items: "start"

      assert_in_delta layout.labels_area.y, layout.label_boxes(1).first.y

      set_layout align_items: "end"
      area = layout.labels_area

      assert_in_delta area.y - area.height + (27 * MM), layout.label_boxes(1).first.y

      set_layout align_items: "center"
      area = layout.labels_area

      assert_in_delta area.y - ((area.height - (27 * MM)) / 2.0), layout.label_boxes(1).first.y
    end

    test "fills the grid row by row" do
      @template.label_direction = "two_by_row"
      set_layout align_items: "start"
      boxes = layout.label_boxes(3)
      top = layout.labels_area.y

      assert_equal 3, boxes.size
      assert_in_delta 0, boxes[0].x
      assert_in_delta layout.label_width + (3 * MM), boxes[1].x
      assert_in_delta top, boxes[1].y
      assert_in_delta 0, boxes[2].x
      assert_in_delta top - (30 * MM), boxes[2].y
    end

    test "counts the rows that fit only once the vertical gaps are shrunk" do
      # 9 labels of 26mm: 234mm without gap, 261mm with the 3mm gaps, in 240mm
      @template.label_options = @template.label_options.deep_merge("rectangular_horizontal" => { "height" => "26mm" })

      assert_equal 9, layout.rows_per_page
    end

    test "keeps the vertical gap when the rows fit with it" do
      set_layout align_items: "start"
      boxes = layout.label_boxes(7)

      assert_in_delta 3 * MM, layout.row_gap_for(7)
      assert_in_delta @height - (23 * MM), boxes.first.y
      assert_in_delta 30 * MM, boxes[0].y - boxes[1].y
    end

    test "shrinks the vertical gaps so that the rows stay on the page" do
      set_layout align_items: "start"
      # 8 rows of 27mm = 216mm in 240mm: 24mm for 7 gaps between labels + 1 under the header
      assert_in_delta 3 * MM, layout.row_gap_for(8)

      @template.label_options = @template.label_options.deep_merge("rectangular_horizontal" => { "height" => "29mm" })
      # 8 rows of 29mm = 232mm: 8mm left for 8 gaps
      boxes = layout.label_boxes(8)

      assert_in_delta 1 * MM, layout.row_gap_for(8)
      assert_in_delta @height - (21 * MM), boxes.first.y
      assert_in_delta 30 * MM, boxes[0].y - boxes[1].y
      assert_in_delta 20 * MM, boxes.last.y - (29 * MM), 0.01
    end

    test "shrinks the gaps to 0 at most" do
      @template.label_options = @template.label_options.deep_merge("rectangular_horizontal" => { "height" => "30mm" })

      assert_in_delta 0, layout.row_gap_for(8)
      assert_in_delta 0, layout.row_gap_for(9)
    end

    test "counts no gap next to the header or the footer when labels are centered" do
      set_layout align_items: "center"
      @template.label_options = @template.label_options.deep_merge("rectangular_horizontal" => { "height" => "29mm" })
      # 8 rows of 29mm = 232mm: 8mm left for the 7 gaps between labels
      boxes = layout.label_boxes(8)

      assert_in_delta 8 * MM / 7, layout.row_gap_for(8)
      assert_in_delta @height - (20 * MM), boxes.first.y, 0.01
      assert_in_delta 3 * MM, layout.row_gap_for(1)
    end

    test "returns no box for no label" do
      assert_empty layout.label_boxes(0)
    end

    test "splits header and footer in side squares and center" do
      @template.footer_options = @template.footer_options.merge("margin_x" => "5mm")
      parts = layout.footer_parts

      assert_in_delta 5 * MM, parts[:left].x
      assert_in_delta 20 * MM, parts[:left].width
      assert_in_delta 25 * MM, parts[:center].x
      assert_in_delta 150 * MM, parts[:center].width
      assert_in_delta 175 * MM, parts[:right].x
      assert_in_delta 20 * MM, parts[:right].height
    end

    test "uses the whole width for the center when no side part is displayed" do
      @template.header_options = @template.header_options.deep_merge("left" => { "display" => false }, "right" => { "display" => false })
      parts = layout.header_parts

      assert_nil parts[:left]
      assert_nil parts[:right]
      assert_in_delta @width, parts[:center].width
    end
  end
end
