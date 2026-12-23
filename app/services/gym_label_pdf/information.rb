# frozen_string_literal: true

module GymLabelPdf
  # Draws the information part of a label: name, description, opening date and
  # openers, anchor number, climbing styles. Blocks are stacked and the stack is aligned
  # in +box+ (start, center or end); blocks that do not fit are dropped.
  class Information
    PADDING_X = Css.length("3mm")
    NAME_MARGIN = Css.length("1mm")
    DESCRIPTION_MARGIN = Css.length("0.6mm")
    LINE_MARGIN = Css.length("1mm")
    DEFAULT_SIZE = "14pt"
    SMALL_RATIO = 0.9
    ELLIPSIS = "…"
    # Climbing styles line (front: .climbing-styles): 10pt labels, icons 1.5 × larger
    STYLE_SIZE = 10
    STYLE_ICON_SIZE = STYLE_SIZE * 1.5
    STYLE_PADDING = Css.length("1.5mm")
    STYLES_MARGIN_LEFT = Css.length("1.2mm")
    STYLE_DEFAULT_COLOR = "#000000"

    Block = Data.define(:text, :size, :styles, :single_line, :margin_top)
    StylesBlock = Data.define(:climbing_styles, :margin_top)

    # +style_colors+: { [climbing_type, style] => "#rrggbb" } colors chosen by the gym
    def initialize(pdf, gym_label_template, gym_route, box, vertical_align: "center", style_colors: {})
      @pdf = pdf
      @template = gym_label_template
      @gym_route = gym_route
      @box = box
      @vertical_align = vertical_align
      @style_colors = style_colors
    end

    def draw
      # Not even room for one character: Prawn cannot lay out text in such a box
      return if inner_width < size

      @pdf.font(family) do
        placed = fitting_blocks
        y = start_y(placed.sum { |block, height| block.margin_top + height })
        placed.each do |block, height|
          y -= block.margin_top
          draw_block block, y, height
          y -= height
        end
      end
    end

    def blocks
      @blocks ||= [ name_block, description_block, openers_block, anchor_block, climbing_styles_block ].compact.each_with_index.map do |block, index|
        index.zero? ? block.with(margin_top: 0) : block
      end
    end

    def openers_to_s
      names = Array(@gym_route[:openers]).filter_map { |opener| opener[:name].presence }
      return names.first.to_s if names.size <= 1

      "#{names[0..-2].join(', ')} et #{names.last}"
    end

    private

    def name_block
      return unless @template.display_name && @gym_route[:name].present?

      Block.new(text: @gym_route[:name].to_s, size: size, styles: [ :bold ], single_line: true, margin_top: 0)
    end

    def description_block
      return unless @template.display_description && @gym_route[:description].present?

      Block.new(text: RichText.to_prawn(@gym_route[:description]), size: size, styles: [ :italic ], single_line: false, margin_top: NAME_MARGIN + DESCRIPTION_MARGIN)
    end

    def openers_block
      parts = []
      parts << opened_at_to_s if @template.display_opened_at
      parts << openers_to_s if @template.display_openers
      text = parts.compact_blank.join(" ")
      return if text.blank?

      Block.new(text: text, size: size * SMALL_RATIO, styles: [], single_line: true, margin_top: NAME_MARGIN)
    end

    def anchor_block
      return unless @template.display_anchor && @gym_route[:anchor_number].present?

      Block.new(text: "Relais n°#{@gym_route[:anchor_number]}", size: size, styles: [], single_line: true, margin_top: LINE_MARGIN)
    end

    def climbing_styles_block
      return unless @template.display_climbing_style

      climbing_styles = Array(@gym_route[:sections]).flat_map { |section| Array(section[:styles]) }
                                                    .select { |style| ClimbingStyleIcons::PATHS.key?(style.to_s) }
      return if climbing_styles.empty?

      StylesBlock.new(climbing_styles: climbing_styles.map(&:to_s), margin_top: LINE_MARGIN)
    end

    def opened_at_to_s
      date = @gym_route[:opened_at]
      date = Date.parse(date.to_s) unless date.respond_to?(:strftime)
      I18n.l(date.to_date, format: "%d/%m/%Y")
    rescue Date::Error
      nil
    end

    def inner_width
      @box.width - (2 * PADDING_X)
    end

    # [[block, height], …] of the blocks that fit in the box height
    def fitting_blocks
      used = 0
      blocks.each_with_object([]) do |block, placed|
        height = block_height(block)
        break placed if used + block.margin_top + height > @box.height + 0.01

        used += block.margin_top + height
        placed << [ block, height ]
      end
    end

    def block_height(block)
      if block.is_a?(StylesBlock)
        STYLE_ICON_SIZE
      elsif block.single_line
        Fonts.line_height(@pdf, text_for(block), block.size)
      else
        Fonts.height_of(@pdf, text_for(block), width: inner_width, size: block.size, style: style_for(block), leading: leading(block))
      end
    rescue Prawn::Errors::CannotFit
      # A word wider than the box: the block is treated as not fitting
      Float::INFINITY
    end

    def start_y(total_height)
      case @vertical_align
      when "start" then @box.y
      when "end" then @box.y - @box.height + total_height
      else @box.y - ((@box.height - total_height) / 2.0)
      end
    end

    def draw_block(block, y, height)
      return draw_climbing_styles(block, y, height) if block.is_a?(StylesBlock)

      text = text_for(block)
      # Prawn applies the :style option to the label font only: the tag makes emoji bold too
      text = "<b>#{text}</b>" if block.styles.include?(:bold) && Emoji.any?(@pdf, text)
      @pdf.text_box(
        text,
        at: [ @box.x + PADDING_X, y ],
        width: inner_width,
        height: height + 0.01,
        size: block.size,
        style: style_for(block),
        inline_format: true,
        leading: leading(block),
        overflow: :truncate
      )
    rescue Prawn::Errors::CannotFit
      nil
    end

    # Icon + label for each style, on one line; styles that do not fit are dropped
    def draw_climbing_styles(block, y, height)
      x = @box.x + PADDING_X - STYLES_MARGIN_LEFT
      right = @box.x + PADDING_X + inner_width
      block.climbing_styles.each do |style|
        label = Fonts.printable(@pdf, I18n.t("climbing_style.#{style}", default: style))
        label_width = @pdf.width_of(label, size: STYLE_SIZE)
        x += STYLE_PADDING
        break if x + STYLE_ICON_SIZE + label_width > right

        @pdf.svg style_icon_svg(style), at: [ x, y - ((height - STYLE_ICON_SIZE) / 2.0) ], width: STYLE_ICON_SIZE, height: STYLE_ICON_SIZE
        x += STYLE_ICON_SIZE
        @pdf.text_box RichText.escape(label), at: [ x, y ], width: label_width + 1, height: height, size: STYLE_SIZE, valign: :center, inline_format: true, overflow: :truncate
        x += label_width
      end
    end

    def style_icon_svg(style)
      color = @style_colors[[ @gym_route[:climbing_type].to_s, style ]] || STYLE_DEFAULT_COLOR
      %(<svg xmlns="http://www.w3.org/2000/svg" viewBox="#{ClimbingStyleIcons::VIEW_BOX}"><path d="#{ClimbingStyleIcons::PATHS[style]}" style="fill:#{color}"/></svg>)
    end

    # Single line blocks hold plain text, other blocks hold Prawn inline format
    def text_for(block)
      text = Fonts.printable(@pdf, block.text)
      text = RichText.escape(ellipsize(text, block)) if block.single_line
      Emoji.tag(@pdf, text)
    end

    # Shortens a single line text with "…" to fit the width, like CSS text-overflow: ellipsis
    def ellipsize(text, block)
      return text if text_width(text, block) <= inner_width

      shortened = text
      shortened = shortened.grapheme_clusters[0..-2].join while shortened.present? && text_width("#{shortened.rstrip}#{ELLIPSIS}", block) > inner_width
      "#{shortened.rstrip}#{ELLIPSIS}"
    end

    def text_width(text, block)
      Fonts.width_of(@pdf, text, size: block.size, style: style_for(block))
    end

    def style_for(block)
      block.styles.size == 2 ? :bold_italic : (block.styles.first || :normal)
    end

    def leading(block)
      Fonts.leading(@pdf, information_options["font_family"], block.size)
    end

    def size
      Css.length(information_options["font_size"].presence || DEFAULT_SIZE)
    end

    def family
      Fonts.family(information_options["font_family"])
    end

    def information_options
      @template.label_options&.dig("information") || {}
    end
  end
end
