# frozen_string_literal: true

require "test_helper"

module GymLabelPdf
  class RichTextTest < ActiveSupport::TestCase
    def markdown(text)
      Redcarpet::Markdown.new(Redcarpet::Render::HTML.new(no_links: true, no_images: true, hard_wrap: true)).render(text)
    end

    test "converts inline tags" do
      html = "<p><strong>a</strong> <b>b</b> <em>c</em> <i>d</i> <u>e</u> <del>f</del> <s>g</s> <sup>h</sup> <sub>i</sub></p>"

      assert_equal "<b>a</b> <b>b</b> <i>c</i> <i>d</i> <u>e</u> <strikethrough>f</strikethrough> <strikethrough>g</strikethrough> <sup>h</sup> <sub>i</sub>",
                   RichText.to_prawn(html)
    end

    test "converts Redcarpet paragraphs and hard wraps to line breaks" do
      assert_equal "Découvre <b>Ma salle</b>\net suis ta progression\nDeuxième paragraphe",
                   RichText.to_prawn(markdown("Découvre **Ma salle**\net suis ta progression\n\nDeuxième paragraphe"))
    end

    test "converts titles and lists" do
      assert_equal "<b>Titre</b>\n• un\n• deux", RichText.to_prawn(markdown("# Titre\n\n- un\n- deux"))
    end

    test "keeps the text of unknown tags and drops comments" do
      assert_equal "code", RichText.to_prawn("<code>code</code><!-- comment -->")
    end

    test "escapes text so it is not read as Prawn tags" do
      assert_equal "a &lt;b&gt; &amp; c", RichText.to_prawn("<p>a &lt;b&gt; &amp; c</p>")
      assert_equal "1 &lt; 2 &amp;&amp; 3 &gt; 2", RichText.escape("1 < 2 && 3 > 2")
    end

    test "returns an empty string for blank html" do
      assert_equal "", RichText.to_prawn(nil)
      assert_equal "", RichText.to_prawn("")
    end
  end
end
