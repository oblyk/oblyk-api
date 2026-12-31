# frozen_string_literal: true

module GymLabelPdf
  # Builds the pages of a gym label print: selects and sorts the routes,
  # groups them into pages (by anchor, by sector or by a fixed number of routes)
  # and renders the header / footer texts and QR codes of each page.
  #
  # Shared by the JSON print endpoint (rendered by the front) and the PDF renderer.
  #
  # == Usage
  #
  #   GymLabelPdf::PagesBuilder.new(
  #     gym: gym,
  #     gym_label_template: template,
  #     sector_id: 12,             # or route_ids: [1, 2, 3], or preview_routes_set: "simple"
  #     group_by: "sector",        # "anchor", "sector" or anything else (= fixed routes per page)
  #     sort_by: "grade",          # "grade", "anchor", "sector" or "opened_at"
  #     sort_direction: "asc",
  #     reference: "Bloc A",
  #     routes_by_page: 7
  #   ).pages
  #
  # Each page is a Hash: { order:, footer_body:, header_body:, reference:, routes:, footer_qrcode:, footer_qrcode_url: }
  class PagesBuilder
    DEFAULT_ROUTES_BY_PAGE = 7

    attr_reader :gym, :gym_label_template

    def initialize(gym:, gym_label_template:, sector_id: nil, route_ids: nil, preview_routes_set: nil, group_by: nil, sort_by: nil, sort_direction: nil, reference: nil, routes_by_page: nil)
      @gym = gym
      @gym_label_template = gym_label_template
      @sector_id = sector_id
      @route_ids = route_ids
      @preview_routes_set = preview_routes_set
      @group_by = group_by
      @sort_by = sort_by || "grade"
      @sort_direction = (sort_direction || "asc") == "asc" ? "asc" : "desc"
      @reference = reference
      @routes_by_page = (routes_by_page || DEFAULT_ROUTES_BY_PAGE).to_i
    end

    def pages
      @pages ||= build_pages
    end

    private

    def build_pages
      gym_routes = route_hashes
      add_route_qr_codes gym_routes if gym_label_template.qr_code_position == "in_label"
      render_descriptions gym_routes if gym_label_template.display_description

      pages = case @group_by
              when "anchor"
                pages_by_anchor gym_routes
              when "sector"
                pages_by_sector gym_routes
              else
                pages_by_count gym_routes
              end

      add_page_qr_codes pages if gym_label_template.page_qr_code?
      pages
    end

    # Routes

    def route_hashes
      return build_preview_routes(@preview_routes_set) if @preview_routes_set

      sorted_routes.map { |gym_route| gym_route.summary_to_json.dup }
    end

    def selected_routes
      if @sector_id
        gym.gym_sectors.find(@sector_id).gym_routes.mounted
      elsif @route_ids
        GymRoute.where(id: @route_ids, gym_sector_id: gym.gym_sectors.select(:id))
      else
        GymRoute.none
      end
    end

    def sorted_routes
      gym_routes = selected_routes
      gym_routes = gym_routes.order(min_grade_value: @sort_direction) if @group_by == "anchor" || @sort_by == "grade"
      gym_routes = gym_routes.order("anchor_number #{@sort_direction}, min_grade_value") if @group_by == "sector" || @sort_by == "anchor"
      gym_routes = gym_routes.joins(:gym_sector).order("gym_sectors.order #{@sort_direction}, gym_sectors.name, min_grade_value") if @sort_by == "sector"
      gym_routes = gym_routes.order("opened_at #{@sort_direction}") if @sort_by == "opened_at"
      gym_routes
    end

    def add_route_qr_codes(gym_routes)
      gym_routes.each do |gym_route|
        gym_route[:qrcode] = qr_code_svg gym_route[:short_app_path]
      end
    end

    def render_descriptions(gym_routes)
      gym_routes.each do |gym_route|
        gym_route[:description] = description_markdown.render(gym_route[:description]) if gym_route[:description].present?
      end
    end

    # Pages

    def pages_by_anchor(gym_routes)
      gym_routes.group_by { |gym_route| gym_route[:anchor_number] }.map do |anchor_number, routes|
        build_page order: anchor_number, type: "Relais", value: anchor_number, routes: routes
      end
    end

    def pages_by_sector(gym_routes)
      groups = gym_routes.group_by { |gym_route| gym_route[:gym_sector_id] }
      sectors = GymSector.where(id: groups.keys).index_by(&:id)
      groups.map do |sector_id, routes|
        sector = sectors[sector_id]
        build_page order: sector&.order, type: "Secteur", value: sector&.name, routes: routes
      end
    end

    def pages_by_count(gym_routes)
      slice_size = @routes_by_page.positive? ? @routes_by_page : [ gym_routes.size, 1 ].max # < 1 means "everything on one page"
      gym_routes.each_slice(slice_size).each_with_index.map do |routes, page_index|
        build_page order: page_index, type: "", value: @reference, routes: routes
      end
    end

    def build_page(order:, type:, value:, routes:)
      {
        order: order,
        footer_body: replace_tags(gym_label_template.footer_options["center_top"]["body"], type, value),
        header_body: replace_tags(gym_label_template.header_options["center"]["body"], type, value),
        reference: replace_tags(gym_label_template.footer_options["center_bottom"]["body"], type, value),
        routes: routes
      }
    end

    def add_page_qr_codes(pages)
      pages.each do |page|
        routes_query = page[:routes].map { |route| "r[]=#{route[:id]}" }.join("&")
        page[:footer_qrcode_url] = "#{ENV.fetch('OBLYK_APP_URL', nil)}/grs/#{gym.id}?#{routes_query}"
        page[:footer_qrcode] = qr_code_svg page[:footer_qrcode_url]
      end
    end

    # Helpers

    def qr_code_svg(content)
      RQRCode::QRCode.new(content, level: :l).as_svg(viewbox: true, use_path: true)
    end

    def markdown
      @markdown ||= Redcarpet::Markdown.new(
        Redcarpet::Render::HTML.new(no_links: true, no_images: true, hard_wrap: true)
      )
    end

    # Unlike header and footer texts, a description cannot contain HTML
    def description_markdown
      @description_markdown ||= Redcarpet::Markdown.new(
        Redcarpet::Render::HTML.new(no_links: true, no_images: true, hard_wrap: true, filter_html: true)
      )
    end

    def replace_tags(body, group_type, group_value)
      body = body&.gsub("%type_de_groupe%", group_type || "")
      body = body&.gsub("%reference%", group_value.to_s)
      body = body&.gsub("%salle%", gym&.name || "")
      body = body&.gsub("****", "")
      body = body&.gsub("__", "")
      body.present? ? markdown.render(body) : ""
    end

    def preview_short_path(id)
      "#{ENV.fetch('OBLYK_APP_URL', nil)}/gr/#{gym.id}-#{id}"
    end

    def build_preview_routes(set)
      routes = [
        {
          sets: %w[simple multi_pitch],
          id: "a",
          name: "Nom voie 1",
          climbing_type: "sport_climbing",
          description: "Une description sur la voie",
          short_app_path: preview_short_path("a"),
          openers: [
            { name: "Simon" }, { name: "Léa" }
          ],
          opened_at: Date.current,
          hold_colors: [ "#ffcc00" ],
          tag_colors: [ "#ffcc00" ],
          sections: [ { grade: "5a", styles: %w[technical] } ],
          grade_to_s: "5a",
          points: 100,
          anchor_number: 1
        },
        {
          sets: %w[simple],
          id: "b",
          name: "Cotation complex",
          climbing_type: "sport_climbing",
          description: nil,
          short_app_path: preview_short_path("b"),
          openers: [
            { name: "Simon" }
          ],
          opened_at: Date.current,
          hold_colors: [ "#0055d4" ],
          tag_colors: %w[#0055d4 #ab37c8],
          sections: [ { grade: "6a+/b", styles: %w[physics resistance] } ],
          grade_to_s: "6a+/b",
          points: 150,
          anchor_number: 1
        },
        {
          sets: [ "multi_pitch" ],
          id: "c",
          name: "Deux longueurs",
          climbing_type: "sport_climbing",
          description: "Voie de deux longeurs",
          short_app_path: preview_short_path("c"),
          openers: [
            { name: "Simon" }
          ],
          opened_at: Date.current,
          hold_colors: [ "#0055d4" ],
          tag_colors: %w[#0055d4 #ab37c8],
          sections: [ { grade: "6a", styles: %w[physics] }, { grade: "6c+", styles: %w[resistance] } ],
          grade_to_s: "6a, 6c",
          points: 250,
          anchor_number: 1
        },
        {
          sets: %w[simple multi_pitch],
          id: "d",
          name: "Cotation complex",
          climbing_type: "sport_climbing",
          description: nil,
          short_app_path: preview_short_path("d"),
          openers: [
            { name: "Simon" }
          ],
          opened_at: Date.current,
          hold_colors: [ "#ab37c8" ],
          tag_colors: [ "#ab37c8" ],
          sections: [ { grade: "6c", styles: %w[boulder] } ],
          grade_to_s: "6c",
          points: 200,
          anchor_number: 1
        },
        {
          sets: %w[simple multi_pitch],
          id: "e",
          name: "Voie avec 3 ouvreurs",
          climbing_type: "sport_climbing",
          description: nil,
          short_app_path: preview_short_path("e"),
          openers: [
            { name: "Simon" }, { name: "Léa" }, { name: "Pierre" }
          ],
          opened_at: Date.current,
          hold_colors: %w[#ff0000 #000000],
          tag_colors: [ "#ff0000" ],
          sections: [ { grade: "7a+", styles: %w[endurance] } ],
          grade_to_s: "7a+",
          points: 300,
          anchor_number: 1
        }
      ]
      routes.filter { |route| route[:sets].include?(set) }
    end
  end
end
