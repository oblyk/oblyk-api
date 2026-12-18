# frozen_string_literal: true

require "test_helper"

module GymLabelPdf
  class GymLogoTest < ActiveSupport::TestCase
    setup do
      @gym = gyms(:my_gym)
      @pdf = Prawn::Document.new
      @box = Layout::Box.new(x: 10, y: 500, width: 50, height: 50)
    end

    def attach_logo(path, content_type)
      @gym.logo.attach(io: File.open(path), filename: File.basename(path), content_type: content_type)
    end

    test "converts a WebP logo to a PNG no larger than 720px" do
      webp = ImageProcessing::Vips.source(file_fixture("image.jpg")).resize_to_limit(1000, 1000).convert("webp").call
      attach_logo webp.path, "image/webp"
      png = GymLogo.new(@gym).png
      image = Vips::Image.new_from_file(png.path)

      assert png.path.end_with?(".png")
      assert_operator [ image.width, image.height ].max, :<=, GymLogo::MAX_SIZE
    end

    test "draws the logo fitted and centered in the box" do
      attach_logo file_fixture("image.jpg"), "image/jpeg"
      calls = []
      @pdf.stub(:image, ->(path, **options) { calls << [ path, options ] }) { GymLogo.new(@gym).draw(@pdf, @box) }

      assert_equal 1, calls.size
      assert_equal({ fit: [ 50, 50 ], position: :center, vposition: :center }, calls.first[1])
    end

    test "converts the logo only once" do
      attach_logo file_fixture("image.jpg"), "image/jpeg"
      logo = GymLogo.new(@gym)

      assert_same logo.png, logo.png
    end

    test "skips a gym without logo" do
      logo = GymLogo.new(@gym)

      assert_nil logo.png
      assert_nil logo.draw(@pdf, @box)
      assert_nil GymLogo.new(nil).png
    end

    test "skips an unreadable logo" do
      attach_logo file_fixture("participants.csv"), "image/png"

      assert_nil GymLogo.new(@gym).png
    end
  end
end
