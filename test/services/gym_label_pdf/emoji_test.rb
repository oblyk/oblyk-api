# frozen_string_literal: true

require "test_helper"

module GymLabelPdf
  class EmojiTest < ActiveSupport::TestCase
    setup do
      @pdf = Prawn::Document.new
      Fonts.register @pdf
    end

    test "installs the emoji font as fallback, with its licence" do
      assert_equal [ Emoji::FONT ], @pdf.fallback_fonts
      assert_predicate Fonts::DIRECTORY.join(Emoji::FONT, "OFL.txt"), :exist?
    end

    test "finds the emoji that have an image" do
      [ "🎉", "🧗‍♀️", "👍🏽", "🇫🇷", "❤️‍🔥", "1️⃣" ].each { |emoji| assert Emoji.image?(emoji), "no image for #{emoji}" }
      [ "1", "a", "é", " ", "漢", "🧗‍🔥" ].each { |text| assert_not Emoji.image?(text), text }
    end

    test "writes emoji without image with the emoji font" do
      assert Emoji.emoji?(@pdf, "❤")
      assert_not Emoji.emoji?(@pdf, "é")
      assert_not Emoji.emoji?(@pdf, "漢")
      assert_not Emoji.emoji?(@pdf, "\n")
    end

    test "selects the emoji font around emoji only" do
      assert_equal "<b>Micron <font name='noto_emoji'>🎉🧗‍♀️</font></b> &amp; co", Emoji.tag(@pdf, "<b>Micron 🎉🧗‍♀️</b> &amp; co")
      assert_equal "Micron", Emoji.tag(@pdf, "Micron")
      assert_equal "", Emoji.tag(@pdf, "")
    end

    test "gives images their drawn width in every style" do
      %i[normal bold italic bold_italic].each do |style|
        @pdf.font(Emoji::FONT, style: style) do
          assert_in_delta 17, @pdf.width_of("🎉🇫🇷", size: 10)
        end
      end
    end

    test "embeds the image of a drawn emoji" do
      @pdf.text Emoji.tag(@pdf, "Micron 🎉"), inline_format: true

      assert_includes @pdf.render, "/Subtype /Image"
    end
  end
end
