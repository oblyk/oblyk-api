# frozen_string_literal: true

module GymLabelPdf
  # Draws a QR code as vector squares, centered in +box+ with a padding (front: .qrcode, 1.4mm).
  class QrCode
    PADDING = Css.length("1.4mm")
    COLOR = "000000"

    def initialize(pdf, content, box, padding: PADDING)
      @pdf = pdf
      @content = content
      @box = box
      @padding = padding
    end

    def draw
      return if @content.blank? || size <= 0

      modules = RQRCode::QRCode.new(@content.to_s, level: :l).modules
      cell = size / modules.size
      left = @box.x + ((@box.width - size) / 2.0)
      top = @box.y - ((@box.height - size) / 2.0)

      @pdf.save_graphics_state do
        @pdf.fill_color COLOR
        modules.each_with_index do |row, row_index|
          dark_runs(row).each do |column, length|
            # A hair higher than the cell so that rows do not show white lines between them
            @pdf.rectangle [ left + (column * cell), top - (row_index * cell) ], length * cell, cell + 0.05
          end
        end
        @pdf.fill
      end
    end

    def size
      [ @box.width, @box.height ].min - (2 * @padding)
    end

    private

    # [[first column, length], …] of the consecutive dark modules of a row
    def dark_runs(row)
      runs = []
      row.each_with_index do |dark, column|
        next unless dark

        if runs.any? && runs.last.sum == column
          runs.last[1] += 1
        else
          runs << [ column, 1 ]
        end
      end
      runs
    end
  end
end
