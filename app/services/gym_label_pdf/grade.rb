# frozen_string_literal: true

module GymLabelPdf
  # Draws the grade part of a label: one grade per section (prefixed by R1, R2…
  # for multi-pitch routes) and the points, vertically centered in +box+.
  class Grade
    # Grade font size ratio by grade_to_s length, like the front "nd-characters-N" classes
    SIZE_RATIO_BY_LENGTH = { 4 => 0.7 }.freeze
    LONG_GRADE_RATIO = 0.65
    MULTI_SECTIONS_SIZE = 15
    SMALL_SIZE = 10
    DEFAULT_SIZE = "25pt"
    # Fragments with their own size are not shrunk by Prawn's shrink_to_fit: sizes are scaled down by these steps
    SCALES = 20.downto(4).map { |step| step / 20.0 }.freeze

    def initialize(pdf, gym_label_template, gym_route, box)
      @pdf = pdf
      @template = gym_label_template
      @gym_route = gym_route
      @box = box
    end

    def draw
      return if fragments.empty? || !@box.width.positive? || !@box.height.positive?

      @pdf.formatted_text_box(fitted_fragments, at: [ @box.x, @box.y ], width: @box.width, height: @box.height, valign: :center, overflow: :truncate)
    rescue Prawn::Errors::CannotFit
      # Box narrower than one character, even at the smallest scale: the grade is not drawn
      nil
    end

    # Fragments with the biggest scale for which every line fits in the box without wrapping
    def fitted_fragments
      SCALES.each do |scale|
        scaled = scaled_fragments(scale)
        return scaled if fits?(scaled)
      end
      scaled_fragments(SCALES.last)
    end

    def fragments
      @fragments ||= begin
        lines = []
        lines += grade_lines if @template.display_grade
        lines << [ fragment("#{@gym_route[:points]} Pts", SMALL_SIZE, Fonts.family(@template.font_family)) ] if @template.display_points
        lines.each_with_index.flat_map do |line, index|
          index < lines.size - 1 ? line + [ fragment("\n", line.last[:size], line.last[:font]) ] : line
        end
      end
    end

    def grade_size
      return MULTI_SECTIONS_SIZE if grades.size > 1

      length = @gym_route[:grade_to_s].to_s.length
      ratio = length >= 5 ? LONG_GRADE_RATIO : SIZE_RATIO_BY_LENGTH.fetch(length, 1)
      Css.length(grade_options["font_size"].presence || DEFAULT_SIZE) * ratio
    end

    private

    def grade_lines
      grades.each_with_index.map do |grade, index|
        line = []
        line << fragment("R#{index + 1}#{Prawn::Text::NBSP}", SMALL_SIZE, grade_family, []) if grades.size > 1
        line << fragment(transform(grade), grade_size, grade_family)
      end
    end

    def grades
      @grades ||= Array(@gym_route[:sections]).filter_map { |section| section[:grade].presence }
    end

    def transform(grade)
      case grade_options["text_transform"]
      when "uppercase" then grade.upcase
      when "lowercase" then grade.downcase
      else grade
      end
    end

    def scaled_fragments(scale)
      fragments.map { |fragment| fragment.merge(size: fragment[:size] * scale) }
    end

    # Every line fits in the width (so nothing wraps) and all lines fit in the height
    def fits?(scaled)
      lines_fit_width?(scaled) &&
        Prawn::Text::Formatted::Box.new(scaled, document: @pdf, at: [ @box.x, @box.y ], width: @box.width, height: @box.height)
                                   .render(dry_run: true)
                                   .empty?
    end

    def lines_fit_width?(scaled)
      scaled.slice_after { |fragment| fragment[:text] == "\n" }.all? do |line|
        line.sum { |fragment| fragment_width(fragment) } <= @box.width
      end
    end

    def fragment_width(fragment)
      return 0 if fragment[:text] == "\n"

      style = fragment[:styles].include?(:bold) ? :bold : :normal
      width = 0
      @pdf.font(fragment[:font]) { width = Fonts.width_of(@pdf, fragment[:text], size: fragment[:size], style: style) }
      width
    end

    def fragment(text, size, font, styles = [ :bold ])
      @pdf.font(font) { text = Fonts.printable(@pdf, text) }
      { text: text, size: size, font: font, styles: styles }
    end

    def grade_family
      Fonts.family(grade_options["font_family"])
    end

    def grade_options
      @template.label_options&.dig("grade") || {}
    end
  end
end
