# frozen_string_literal: true

module GymLabelPdf
  # Draws the visual part of a label, according to the template grade_style:
  # - tag_and_hold:   hold and tag drawing (front: GymRouteTagAndHold)
  # - diagonal_label: 11mm × 14mm rectangle turned by 45° (front: GradeStyleDiagonalLabel)
  # - circle:         14mm disc (front: GradeStyleCircleLabel)
  #
  # Colors are drawn as vertical bands of equal width across the shape, which is used as a
  # clip path. PDF gradients are not used: their position ignores the SVG transforms
  # (prawn-svg), so they come out as one flat color on the tag and hold or rotated shapes.
  # The "all colors" gradient is approximated by thin bands.
  #
  # Drawings are centered in +box+ and scaled down when they do not fit in it.
  class Visual
    MM = Css.length("1mm")
    ALL_COLORS = "#00000000"
    WHITE = "#f2f2f2"
    WHITE_BORDER_COLOR = "#777777"
    RAINBOW_BANDS = 60

    TAG_AND_HOLD_WIDTH = Css.length("50px")
    TAG_AND_HOLD_TOP_PADDING = MM
    DIAGONAL_WIDTH = 11 * MM
    DIAGONAL_HEIGHT = 14 * MM
    CIRCLE_DIAMETER = 14 * MM

    # "All colors" gradients of the front: [color, offset in %]
    RAINBOW_STOPS = [ [ "#ff0000", 0 ], [ "#ffff00", 17 ], [ "#00ff00", 33 ], [ "#00ffff", 50 ], [ "#0000ff", 66 ], [ "#ff00ff", 83 ], [ "#ff0000", 100 ] ].freeze
    HOLD_RAINBOW_STOPS = [ [ "#ff0000", 0 ], [ "#ff7000", 15.5 ], [ "#ffcc00", 32.6 ], [ "#71c837", 51.5 ], [ "#0066ff", 70.8 ], [ "#0044aa", 83.9 ], [ "#892ca0", 100 ] ].freeze

    def initialize(pdf, gym_label_template, gym_route, box)
      @pdf = pdf
      @template = gym_label_template
      @gym_route = gym_route
      @box = box
    end

    def draw
      case @template.grade_style
      when "tag_and_hold" then draw_tag_and_hold
      when "diagonal_label" then draw_diagonal
      when "circle" then draw_circle
      end
    end

    def tag_and_hold_svg
      return if !hold? && !all_colors_hold? && !tag?

      defs = []
      shapes = []
      if hold?
        shapes << colored_path(TagAndHoldPaths::HOLD, TagAndHoldPaths::HOLD_BOX, hold_colors, "hold", defs)
      elsif all_colors_hold?
        all_colors = colored_path(TagAndHoldPaths::ALL_COLORS_HOLD, TagAndHoldPaths::ALL_COLORS_HOLD_BOX, rainbow(HOLD_RAINBOW_STOPS), "hold", defs, stroke: "none")
        shapes << %(<g transform="#{TagAndHoldPaths::ALL_COLORS_HOLD_TRANSFORM}">#{all_colors}</g>)
      end
      if hold? || all_colors_hold?
        shapes << %(<path d="#{TagAndHoldPaths::HOLD_SHADOW}" style="fill:#ffffff;fill-opacity:0.10;stroke:none"/>)
        shapes << %(<path d="#{TagAndHoldPaths::HOLD_LIGHT}" style="fill:#ffffff;fill-opacity:0.40;stroke:none"/>)
      end
      if tag?
        path, box = hold? || all_colors_hold? ? [ TagAndHoldPaths::SMALL_TAG, TagAndHoldPaths::SMALL_TAG_BOX ] : [ TagAndHoldPaths::BIG_TAG, TagAndHoldPaths::BIG_TAG_BOX ]
        shapes << colored_path(path, box, tag_colors, "tag", defs)
      end

      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="#{TagAndHoldPaths::VIEW_BOX}">
          <defs>#{defs.join}</defs>
          <g transform="#{TagAndHoldPaths::GROUP_TRANSFORM}">#{shapes.join}</g>
        </svg>
      SVG
    end

    # Unrotated rectangle: the 45° rotation is done by Prawn
    def diagonal_svg
      colors = shape_colors
      return if colors.empty?

      outline = %(<rect x="0" y="0" width="#{DIAGONAL_WIDTH}" height="#{DIAGONAL_HEIGHT}")
      shape_svg(DIAGONAL_WIDTH, DIAGONAL_HEIGHT, bands([ 0, 0, DIAGONAL_WIDTH, DIAGONAL_HEIGHT ], colors), outline)
    end

    def circle_svg
      colors = shape_colors
      return if colors.empty?

      radius = CIRCLE_DIAMETER / 2.0
      outline = %(<circle cx="#{radius}" cy="#{radius}" r="#{radius}")
      clip = %(<clipPath id="#{id('shape')}">#{outline}/></clipPath>)
      shape_svg(CIRCLE_DIAMETER, CIRCLE_DIAMETER, %(<g clip-path="url(##{id('shape')})">#{bands([ 0, 0, CIRCLE_DIAMETER, CIRCLE_DIAMETER ], colors)}</g>), outline, defs: clip)
    end

    # Disc and diagonal colors: hold colors, or tag colors when the route has no hold color.
    # "All colors" holds give the front rainbow.
    def shape_colors
      return rainbow(RAINBOW_STOPS) if all_colors_hold?

      hold_colors.presence || tag_colors
    end

    # +count+ colors sampled along a gradient defined by [color, offset %] stops
    def rainbow(stops, count = RAINBOW_BANDS)
      Array.new(count) do |index|
        offset = 100.0 * (index + 0.5) / count
        (from_color, from_offset), (to_color, to_offset) = stops.each_cons(2).find { |(_, start), (_, stop)| offset.between?(start, stop) }
        mix(from_color, to_color, (offset - from_offset) / (to_offset - from_offset))
      end
    end

    private

    def draw_tag_and_hold
      svg = tag_and_hold_svg
      return unless svg

      view_box = TagAndHoldPaths::VIEW_BOX.split.map(&:to_f)
      width = TAG_AND_HOLD_WIDTH
      height = width * view_box[3] / view_box[2]
      scale = scale_to_fit(width, height + TAG_AND_HOLD_TOP_PADDING)
      draw_centered svg, width * scale, height * scale, offset_y: TAG_AND_HOLD_TOP_PADDING * scale / 2.0
    end

    def draw_diagonal
      svg = diagonal_svg
      return unless svg

      # Footprint of the rectangle turned by 45°
      footprint = (DIAGONAL_WIDTH + DIAGONAL_HEIGHT) / Math.sqrt(2)
      scale = scale_to_fit(footprint, footprint)
      @pdf.rotate(-45, origin: center) do
        draw_centered svg, DIAGONAL_WIDTH * scale, DIAGONAL_HEIGHT * scale
      end
    end

    def draw_circle
      svg = circle_svg
      return unless svg

      scale = scale_to_fit(CIRCLE_DIAMETER, CIRCLE_DIAMETER)
      draw_centered svg, CIRCLE_DIAMETER * scale, CIRCLE_DIAMETER * scale
    end

    def scale_to_fit(width, height)
      [ 1.0, @box.width / width, @box.height / height ].min
    end

    def center
      [ @box.x + (@box.width / 2.0), @box.y - (@box.height / 2.0) ]
    end

    def draw_centered(svg, width, height, offset_y: 0)
      x, y = center
      @pdf.svg svg, at: [ x - (width / 2.0), y + (height / 2.0) - offset_y ], width: width, height: height
    end

    # +outline+ is an unclosed shape tag ("<circle …"), stroked in grey for white routes
    def shape_svg(width, height, fill, outline, defs: "")
      stroke = shape_colors.include?(WHITE) ? %(#{outline} style="fill:none;stroke:#{WHITE_BORDER_COLOR};stroke-width:#{Css.length('1px')}"/>) : ""

      <<~SVG
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 #{width} #{height}">
          <defs>#{defs}</defs>
          #{fill}#{stroke}
        </svg>
      SVG
    end

    # Path filled with +colors+: a plain fill for one color, bands clipped by the path otherwise
    def colored_path(data, box, colors, name, defs, stroke: white_stroke)
      outline = %(<path d="#{data}" style="fill:none;stroke:#{stroke};stroke-width:0.5px"/>)
      return %(<path d="#{data}" style="fill:#{colors.first};stroke:#{stroke};stroke-width:0.5px"/>) if colors.one?

      defs << %(<clipPath id="#{id(name)}"><path d="#{data}"/></clipPath>)
      %(<g clip-path="url(##{id(name)})">#{bands(box, colors)}</g>#{outline})
    end

    # One rectangle per color, side by side across +box+ ([x, y, width, height]).
    # Each band but the last overlaps the next one a little, so no gap shows between them.
    def bands(box, colors)
      x, y, width, height = box
      band_width = width / colors.size
      colors.each_with_index.map do |color, index|
        overlap = index < colors.size - 1 ? band_width * 0.05 : 0
        %(<rect x="#{x + (index * band_width)}" y="#{y}" width="#{band_width + overlap}" height="#{height}" style="fill:#{color};stroke:none"/>)
      end.join
    end

    # Clip path ids must be unique in the PDF page
    def id(name)
      @id_prefix ||= "v#{SecureRandom.hex(4)}"
      "#{@id_prefix}-#{name}"
    end

    def mix(from, to, ratio)
      from_rgb = from.delete_prefix("#").scan(/../).map(&:hex)
      to_rgb = to.delete_prefix("#").scan(/../).map(&:hex)
      "#%02x%02x%02x" % from_rgb.zip(to_rgb).map { |start, stop| (start + ((stop - start) * ratio)).round }
    end

    def white_stroke
      raw_hold_colors.map(&:downcase).include?(WHITE) ? WHITE_BORDER_COLOR : "none"
    end

    def hold?
      hold_colors.any?
    end

    def all_colors_hold?
      raw_hold_colors.size == 1 && raw_hold_colors.first.casecmp?(ALL_COLORS)
    end

    def tag?
      tag_colors.any?
    end

    def raw_hold_colors
      Array(@gym_route[:hold_colors]).map(&:to_s)
    end

    def hold_colors
      normalize(raw_hold_colors)
    end

    def tag_colors
      normalize(Array(@gym_route[:tag_colors]).map(&:to_s))
    end

    # "#FFCC00" / "#fc0" → "#ffcc00"; the "all colors" value and invalid colors are dropped
    def normalize(colors)
      colors.reject { |color| color.casecmp?(ALL_COLORS) }.filter_map do |color|
        hex = Css.color(color, default: nil)
        "##{hex.downcase}" if hex
      end
    end
  end
end
