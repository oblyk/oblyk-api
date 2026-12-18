# frozen_string_literal: true

module GymLabelPdf
  # Renders the pages built by PagesBuilder as a PDF with Prawn.
  #
  # == Usage
  #
  #   pages = GymLabelPdf::PagesBuilder.new(gym: gym, gym_label_template: template, sector_id: 1).pages
  #   GymLabelPdf::Document.new(
  #     gym: gym,
  #     gym_label_template: template,
  #     pages: pages,
  #     page_format: "A4",          # only used when the template format is "free"
  #     page_direction: "portrait", # only used when the template direction is "free"
  #     construction_line: false    # draws the layout boxes in blue
  #   ).render # => PDF String
  #
  # A built page whose routes do not fit on one PDF page continues on the next
  # one, with the same header and footer.
  class Document
    class InvalidPageSetup < StandardError; end

    PAGE_FORMATS = (GymLabelTemplate::PAGE_FORMAT_LIST - [ "free" ]).freeze
    PAGE_DIRECTIONS = (GymLabelTemplate::PAGE_DIRECTION_LIST - [ "free" ]).freeze
    CONSTRUCTION_LINE_COLOR = "0000FF"

    attr_reader :page_format, :page_direction

    def initialize(gym:, gym_label_template:, pages:, page_format: nil, page_direction: nil, construction_line: false)
      @gym = gym
      @template = gym_label_template
      @pages = pages
      @page_format = resolve(@template.page_format, page_format, PAGE_FORMATS, "page_format")
      @page_direction = resolve(@template.page_direction, page_direction, PAGE_DIRECTIONS, "page_direction")
      @construction_line = construction_line
    end

    def render
      pdf = Prawn::Document.new(
        page_size: page_format,
        page_layout: page_direction.to_sym,
        margin: page_margin,
        info: { Title: @template.name.to_s, Creator: "Oblyk" }
      )
      Fonts.register pdf
      layout = Layout.new(@template, width: pdf.bounds.width, height: pdf.bounds.height)
      @gym_logo = GymLogo.new(@gym)

      sheets(layout).each_with_index do |(page, routes), index|
        pdf.start_new_page if index.positive?
        draw_sheet pdf, layout, page, routes
      end

      pdf.render
    end

    private

    def resolve(template_value, param_value, allowed, attribute)
      value = template_value == "free" ? param_value : template_value
      raise InvalidPageSetup, attribute unless allowed.include?(value)

      value
    end

    # Prawn margins: [top, right, bottom, left]
    def page_margin
      margins = Css.box(@template.layout_options&.dig("page_margin"), default: Css.length("10mm"))
      margins.values_at(:top, :right, :bottom, :left)
    end

    # [[page, routes of the PDF page], …]
    def sheets(layout)
      @pages.flat_map do |page|
        routes = page[:routes].presence || [ nil ]
        routes.each_slice(layout.labels_per_page).map { |sheet_routes| [ page, sheet_routes.compact ] }
      end
    end

    def draw_sheet(pdf, layout, page, routes)
      HeaderFooter.new(pdf, @template, page, layout, gym_logo: @gym_logo).draw
      layout.label_boxes(routes.size).zip(routes).each do |box, gym_route|
        Label.new(pdf, @template, gym_route, box, construction_line: @construction_line, style_colors: style_colors).draw
      end

      draw_construction_lines pdf, layout, routes.size if @construction_line
    end

    # { [climbing_type, style] => "#rrggbb" } of the gym active climbing styles
    def style_colors
      @style_colors ||= if @template.display_climbing_style && @gym
                          @gym.gym_climbing_styles.activated.where.not(color: [ nil, "" ]).to_h do |style|
                            [ [ style.climbing_type, style.style ], style.color ]
                          end
                        else
                          {}
                        end
    end

    # +count+ labels on the sheet: the labels area depends on the (possibly shrunk) vertical gap
    def draw_construction_lines(pdf, layout, count)
      rows = [ (count.to_f / layout.columns).ceil, 1 ].max
      boxes = [ layout.content_box, layout.header_box, layout.footer_box, layout.labels_area(layout.row_gap_for(rows)) ]
      boxes += layout.header_parts.values + layout.footer_parts.values

      pdf.save_graphics_state do
        pdf.line_width = 0.5
        pdf.stroke_color = CONSTRUCTION_LINE_COLOR
        boxes.compact.each do |box|
          pdf.stroke_rectangle [ box.x, box.y ], box.width, box.height
        end
      end
    end
  end
end
