# frozen_string_literal: true

module GymLabelPdf
  # Emoji of the labels. The prawn-emoji gem draws them as color images (Twemoji) when Prawn draws
  # the text, but leaves the layout to Prawn. So emoji are written with the Noto Emoji font, which
  # - contains every character of the emoji sequences (skin tone, gender, flag…), so that Prawn does
  #   not split them between two fonts;
  # - reports the width of the image that will be drawn (see ImageWidths);
  # - draws, in black and white, the emoji that have no image.
  module Emoji
    # Not in GymLabelFont::FONTS: gyms cannot pick it
    FONT = "noto_emoji"
    CLUSTER = /\A#{::Prawn::Emoji.regex}\z/

    # Extends the emoji font: an emoji drawn as an image is as wide as its image
    module ImageWidths
      def compute_width_of(string, options = {})
        images, others = string.each_grapheme_cluster.partition { |cluster| Emoji.image?(cluster) }
        size = options[:size] || self.size
        images.sum { |cluster| ::Prawn::Emoji::Char.new(cluster, size).width } + super(others.join, options)
      end
    end

    module_function

    def register(pdf)
      files = Fonts.files_for(FONT)
      pdf.font_families.update(FONT => files)
      files.each_key { |style| pdf.find_font(FONT, style: style).extend(ImageWidths) }
      pdf.fallback_fonts [ FONT ]
    end

    # Does prawn-emoji have an image for this character (grapheme cluster)?
    def image?(cluster)
      return false if cluster.ascii_only? || !cluster.match?(CLUSTER)

      images.include?(::Prawn::Emoji::Char.new(cluster, 1).codepoint)
    end

    # Is the character (grapheme cluster) written with the emoji font?
    def emoji?(pdf, cluster)
      return true if image?(cluster)
      return false if cluster.match?(/\s/) || pdf.font.glyph_present?(cluster[0])

      present = false
      pdf.font(FONT) { present = pdf.font.glyph_present?(cluster[0]) }
      present
    end

    def any?(pdf, text)
      text.each_grapheme_cluster.any? { |cluster| emoji?(pdf, cluster) }
    end

    # Selects the emoji font for the emoji of a Prawn inline format text
    def tag(pdf, text)
      text.each_grapheme_cluster.chunk_while { |a, b| emoji?(pdf, a) == emoji?(pdf, b) }.map do |clusters|
        emoji?(pdf, clusters.first) ? "<font name='#{FONT}'>#{clusters.join}</font>" : clusters.join
      end.join
    end

    def images
      @images ||= ::Prawn::Emoji::Index.new.codepoints.to_set
    end
  end
end
