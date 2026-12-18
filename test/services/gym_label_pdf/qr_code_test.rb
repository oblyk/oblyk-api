# frozen_string_literal: true

require "test_helper"

module GymLabelPdf
  class QrCodeTest < ActiveSupport::TestCase
    MM = Css.length("1mm")
    URL = "https://oblyk.org/gr/1-42"

    setup do
      @pdf = Prawn::Document.new
      @box = Layout::Box.new(x: 100, y: 500, width: 40 * MM, height: 27 * MM)
    end

    def rectangles(content = URL, box = @box)
      calls = []
      @pdf.stub(:rectangle, ->(point, width, height) { calls << [ point, width, height ] }) { QrCode.new(@pdf, content, box).draw }
      calls
    end

    test "is a square as high as the box minus the padding" do
      assert_in_delta (27 - 2.8) * MM, QrCode.new(@pdf, URL, @box).size
    end

    test "draws one rectangle per run of dark modules, centered in the box" do
      modules = RQRCode::QRCode.new(URL, level: :l).modules
      cell = QrCode.new(@pdf, URL, @box).size / modules.size
      calls = rectangles

      assert_in_delta modules.flatten.count(true) * cell, calls.sum { |_point, width, _height| width }, 0.001
      assert_operator calls.size, :<, modules.flatten.count(true)

      left = calls.map { |point, _w, _h| point[0] }.min
      top = calls.map { |point, _w, _h| point[1] }.max

      assert_in_delta @box.x + ((@box.width - QrCode.new(@pdf, URL, @box).size) / 2.0), left, 0.001
      assert_in_delta @box.y - QrCode::PADDING, top, 0.001
    end

    test "draws nothing without content or room" do
      assert_empty rectangles(nil)
      assert_empty rectangles("")
      assert_empty rectangles(URL, Layout::Box.new(x: 0, y: 0, width: 2 * MM, height: 2 * MM))
    end

    test "fills in black and restores the fill color" do
      @pdf.fill_color "FF0000"
      QrCode.new(@pdf, URL, @box).draw

      assert_equal "FF0000", @pdf.fill_color
      assert_includes @pdf.render, "0.0 0.0 0.0 scn"
    end
  end
end
