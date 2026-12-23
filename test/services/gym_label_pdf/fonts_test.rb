# frozen_string_literal: true

require "test_helper"

module GymLabelPdf
  class FontsTest < ActiveSupport::TestCase
    setup do
      @pdf = Prawn::Document.new
    end

    test "every label font is installed with its licence" do
      GymLabelFont::FONTS.each_key do |ref|
        assert_predicate Fonts::DIRECTORY.join(ref.to_s, "regular.ttf"), :exist?, "#{ref} regular.ttf is missing"
        assert_predicate Fonts::DIRECTORY.join(ref.to_s, "OFL.txt"), :exist?, "#{ref} OFL.txt is missing"
      end
    end

    test "registers every label font and selects the default one" do
      Fonts.register @pdf

      GymLabelFont::FONTS.each_key { |ref| assert @pdf.font_families.key?(ref.to_s) }
      assert_equal Fonts::DEFAULT, @pdf.font.family
    end

    test "uses each style file when it exists" do
      files = Fonts.files_for(:lato)

      %w[regular bold italic bold_italic].zip(%i[normal bold italic bold_italic]).each do |name, style|
        assert files[style].end_with?("lato/#{name}.ttf")
      end
    end

    test "falls back on the closest style" do
      single_style = Fonts.files_for(:yeseva_one)

      assert_equal [ single_style[:normal] ] * 4, single_style.values_at(:normal, :bold, :italic, :bold_italic)

      unbounded = Fonts.files_for(:unbounded)

      assert unbounded[:bold_italic].end_with?("unbounded/bold.ttf")
      assert unbounded[:italic].end_with?("unbounded/regular.ttf")
    end

    test "returns no files for an unknown font" do
      assert_nil Fonts.files_for(:comic_sans)
    end

    test "returns the registered family or the default one" do
      assert_equal "raleway", Fonts.family("raleway")
      assert_equal "raleway", Fonts.family(:raleway)
      assert_equal Fonts::DEFAULT, Fonts.family("comic_sans")
      assert_equal Fonts::DEFAULT, Fonts.family(nil)
    end

    test "computes leading from the font line height" do
      Fonts.register @pdf

      assert_equal 0, Fonts.leading(@pdf, "lato", 12)
      assert_equal 0, Fonts.leading(@pdf, nil, 12)

      @pdf.font("lato") do
        expected = [ (1.3 * 20) - @pdf.font.height_at(20), 0 ].max

        assert_in_delta expected, Fonts.leading(@pdf, "sue_ellen_francisco", 20)
      end
    end

    test "removes characters the font cannot draw" do
      Fonts.register @pdf

      assert_equal "Dalle à Léa \n ", Fonts.printable(@pdf, "Dalle à Léa 漢\n ")
      assert_equal "", Fonts.printable(@pdf, nil)
    end

    test "keeps emoji that have an image, whole sequences included" do
      Fonts.register @pdf

      assert_equal "Micron 🎉", Fonts.printable(@pdf, "Micron 🎉")
      assert_equal "🧗‍♀️ 👍🏽 🇫🇷 1️⃣", Fonts.printable(@pdf, "🧗‍♀️ 👍🏽 🇫🇷 1️⃣")
    end

    test "reduces an emoji sequence without image to its first emoji" do
      Fonts.register @pdf

      assert_equal "🧗", Fonts.printable(@pdf, "🧗‍🔥")
    end

    test "measures text with emoji" do
      Fonts.register @pdf
      text_width = @pdf.width_of("Micron ", size: 14)

      assert_in_delta text_width, Fonts.width_of(@pdf, "Micron ", size: 14)
      assert_in_delta text_width + (14 * 0.85), Fonts.width_of(@pdf, "Micron 🎉", size: 14)
      assert_in_delta text_width + (14 * 0.85), Fonts.width_of(@pdf, "Micron 👨‍👩‍👧", size: 14, style: :normal)
      assert_in_delta @pdf.font.height_at(14), Fonts.line_height(@pdf, "Micron", 14)
    end

    test "measures the height of a text without its tags" do
      Fonts.register @pdf
      line = @pdf.height_of("Voie", size: 14)

      assert_in_delta line, Fonts.height_of(@pdf, "<b>Voie</b> <i>dure</i>", width: 80, size: 14)
      assert_operator Fonts.height_of(@pdf, Emoji.tag(@pdf, "Voie 🎉"), width: 80, size: 14), :<, line * 1.5
    end
  end
end
