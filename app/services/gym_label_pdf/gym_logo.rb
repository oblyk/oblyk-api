# frozen_string_literal: true

module GymLabelPdf
  # Gym logo for the header / footer side parts.
  # The Active Storage file is downloaded and converted once to a PNG (Prawn cannot read
  # WebP and other formats), limited to 720px like the front image variant.
  # A missing or unreadable logo is skipped: it must not prevent printing the labels.
  class GymLogo
    MAX_SIZE = 720

    def initialize(gym)
      @gym = gym
    end

    # Draws the logo inside +box+, scaled to fit and centered (CSS object-fit: contain)
    def draw(pdf, box)
      return unless png

      pdf.bounding_box([ box.x, box.y ], width: box.width, height: box.height) do
        pdf.image png.path, fit: [ box.width, box.height ], position: :center, vposition: :center
      end
    end

    # Converted logo file, or nil when the gym has no usable logo
    def png
      return @png if defined?(@png)

      @png = convert
    end

    private

    def convert
      return unless @gym&.logo&.attached?

      @gym.logo.open do |file|
        ImageProcessing::Vips.source(file)
                             .resize_to_limit(MAX_SIZE, MAX_SIZE)
                             .convert("png")
                             .call
      end
    rescue StandardError => e
      Rails.logger.warn("GymLabelPdf::GymLogo: gym #{@gym&.id} logo skipped (#{e.class}: #{e.message})")
      nil
    end
  end
end
