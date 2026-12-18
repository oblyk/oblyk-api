# frozen_string_literal: true

module GymLabelPdf
  # Converts the CSS-like values stored in GymLabelTemplate options ("27mm", "14pt",
  # "10mm 10mm 10mm 10mm", "#BEBEBE"…) into values Prawn understands.
  module Css
    PT_BY_UNIT = {
      "mm" => 72 / 25.4,
      "cm" => 72 / 2.54,
      "in" => 72.0,
      "pt" => 1.0,
      "px" => 0.75
    }.freeze

    module_function

    # "27mm" => 76.54 (points). Unitless values are read as px, like CSS.
    # Unknown or blank values return +default+.
    def length(value, default: 0.0)
      return value.to_f if value.is_a?(Numeric)

      match = value.to_s.strip.match(/\A(-?\d+(?:\.\d+)?)\s*(mm|cm|in|pt|px)?\z/i)
      return default unless match

      match[1].to_f * PT_BY_UNIT.fetch((match[2] || "px").downcase)
    end

    # CSS box shorthand ("10mm", "10mm 5mm", "1mm 2mm 3mm", "1mm 2mm 3mm 4mm")
    # => { top:, right:, bottom:, left: } in points.
    def box(value, default: 0.0)
      values = value.to_s.split.map { |part| length(part, default: default) }
      values = [ default ] if values.empty?
      top, right, bottom, left = case values.size
                                 when 1 then [ values[0] ] * 4
                                 when 2 then [ values[0], values[1], values[0], values[1] ]
                                 when 3 then [ values[0], values[1], values[2], values[1] ]
                                 else values.first(4)
                                 end
      { top: top, right: right, bottom: bottom, left: left }
    end

    # "#BEBEBE" / "#bbb" / "#BEBEBEFF" => "BEBEBE" (Prawn hex color, alpha dropped).
    # Returns +default+ for anything else.
    def color(value, default: "000000")
      hex = value.to_s.strip.delete_prefix("#")
      return default unless hex.match?(/\A(\h{3}|\h{6}|\h{8})\z/)

      hex = hex.chars.map { |char| char * 2 }.join if hex.size == 3
      hex[0, 6].upcase
    end
  end
end
