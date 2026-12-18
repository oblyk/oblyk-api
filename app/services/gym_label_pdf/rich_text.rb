# frozen_string_literal: true

module GymLabelPdf
  # Converts the HTML rendered by Redcarpet (descriptions, header and footer texts)
  # into Prawn inline format: <b>, <i>, <u>, <strikethrough>, <sup>, <sub> and line breaks.
  # Other tags are dropped, their text is kept.
  module RichText
    INLINE_TAGS = {
      "strong" => "b",
      "b" => "b",
      "em" => "i",
      "i" => "i",
      "u" => "u",
      "del" => "strikethrough",
      "s" => "strikethrough",
      "sup" => "sup",
      "sub" => "sub"
    }.freeze
    BLOCK_TAGS = %w[p div blockquote ul ol pre].freeze

    module_function

    def to_prawn(html)
      render_nodes(Nokogiri::HTML::DocumentFragment.parse(html.to_s).children)
        .gsub(/\n{2,}/, "\n")
        .strip
    end

    def render_nodes(nodes)
      nodes.map { |node| render_node node }.join
    end

    def render_node(node)
      # Redcarpet puts "\n" between tags: line breaks only come from <br> and blocks
      return escape(node.text.delete("\n")) if node.text?
      return "" unless node.element?

      inner = render_nodes(node.children)
      case node.name
      when "br" then "\n"
      when *INLINE_TAGS.keys then "<#{INLINE_TAGS[node.name]}>#{inner}</#{INLINE_TAGS[node.name]}>"
      when /\Ah[1-6]\z/ then "<b>#{inner}</b>\n"
      when "li" then "• #{inner.strip}\n"
      when *BLOCK_TAGS then "#{inner}\n"
      else inner
      end
    end

    def escape(text)
      text.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
    end
  end
end
