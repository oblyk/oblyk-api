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
      Emoji.register pdf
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

    # Removes the characters that cannot be drawn, instead of printing empty boxes. An emoji sequence
    # without image is reduced to its first emoji.
    def printable(pdf, text)
      text.to_s.each_grapheme_cluster.map do |cluster|
        next cluster if Emoji.image?(cluster)
        next cluster[0] if Emoji.emoji?(pdf, cluster)

        cluster.each_char.select { |char| char.match?(/\s/) || pdf.font.glyph_present?(char) }.join
      end.join
    end

    # Width of a single line plain text, emoji included (Prawn's width_of only uses the current font)
    def width_of(pdf, text, size:, style: :normal)
      emoji, others = text.each_grapheme_cluster.partition { |cluster| Emoji.emoji?(pdf, cluster) }
      width = pdf.width_of(others.join, size: size, style: style)
      return width if emoji.empty?

      pdf.font(Emoji::FONT) { width += pdf.width_of(emoji.join, size: size, style: style) }
      width
    end

    # Height of a Prawn inline format text (Prawn's height_of measures the tags as text)
    def height_of(pdf, text, **options)
      fragments = pdf.text_formatter.format(text)
      # With emoji the final gap can be negative, and the text would not fit in its own height
      [ true, false ].map { |final_gap| pdf.height_of_formatted(fragments, options.merge(final_gap: final_gap)) }.max
    end

    # Height of a single line, emoji included
    def line_height(pdf, text, size)
      height = pdf.font.height_at(size)
      return height unless Emoji.any?(pdf, text)

      # Prawn needs room for the highest ascender + the lowest descender of the line
      metrics = [ pdf.font.family, Emoji::FONT ].map do |font|
        ascender = descender = nil
        pdf.font(font, size: size) { ascender, descender = pdf.font.ascender, pdf.font.descender }
        [ ascender, descender ]
      end
      [ height, metrics.transpose.sum(&:max) ].max
    end
  end
end
