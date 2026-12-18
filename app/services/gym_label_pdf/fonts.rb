# frozen_string_literal: true

module GymLabelPdf
  # Embeds the GymLabelFont fonts in the PDF.
  #
  # Static TTF files (Google Fonts, OFL licence) live in vendor/fonts/gym_labels/<ref>/
  # as regular.ttf, bold.ttf, italic.ttf and bold_italic.ttf. A missing style falls
  # back on the closest one (bold_italic → bold → regular, italic → regular).
  module Fonts
    DIRECTORY = Rails.root.join("vendor/fonts/gym_labels")
    DEFAULT = "lato"
    STYLES = {
      normal: %w[regular],
      bold: %w[bold regular],
      italic: %w[italic regular],
      bold_italic: %w[bold_italic bold italic regular]
    }.freeze

    module_function

    def register(pdf)
      GymLabelFont::FONTS.each_key do |ref|
        files = files_for(ref)
        pdf.font_families.update(ref.to_s => files) if files
      end
      pdf.font DEFAULT
    end

    # { normal: "…/regular.ttf", bold: …, italic: …, bold_italic: … } or nil when the font is not installed
    def files_for(ref)
      return unless DIRECTORY.join(ref.to_s, "regular.ttf").exist?

      STYLES.transform_values do |candidates|
        candidates.map { |name| DIRECTORY.join(ref.to_s, "#{name}.ttf") }.find(&:exist?).to_s
      end
    end

    # Registered family for a template font ref, DEFAULT when unknown
    def family(ref)
      GymLabelFont::FONTS.key?(ref.to_s.to_sym) && files_for(ref) ? ref.to_s : DEFAULT
    end

    # Extra space between lines so that a line is +line_height+ × size high, like CSS line-height.
    # GymLabelFont line heights are either a ratio ("1.2") or "inherit" (font default).
    def leading(pdf, ref, size)
      ratio = Float(GymLabelFont::FONTS.dig(ref.to_s.to_sym, :line_height), exception: false)
      return 0 unless ratio

      [ (ratio * size) - pdf.font.height_at(size), 0 ].max
    end

    # Removes the characters the current font cannot draw (emoji…), instead of printing empty boxes
    def printable(pdf, text)
      text.to_s.each_char.select { |char| char.match?(/\s/) || pdf.font.glyph_present?(char) }.join
    end
  end
end
