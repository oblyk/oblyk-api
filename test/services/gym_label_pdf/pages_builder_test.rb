# frozen_string_literal: true

require "test_helper"

module GymLabelPdf
  class PagesBuilderTest < ActiveSupport::TestCase
    setup do
      @gym = gyms(:my_gym)
      @template = gym_label_templates(:one)
      @sector = gym_sectors(:my_gym_sector)
      @route_one = gym_routes(:gym_route_one) # 6a
      @route_two = gym_routes(:gym_route_two) # 6b
    end

    def build(**options)
      PagesBuilder.new(gym: @gym, gym_label_template: @template, **options).pages
    end

    def route_ids(page)
      page[:routes].pluck(:id)
    end

    test "returns no page when no route is selected" do
      assert_empty build
    end

    test "groups sector routes on one page with rendered header, footer and reference" do
      pages = build(sector_id: @sector.id, group_by: "sector")

      assert_equal 1, pages.size
      page = pages.first

      assert_equal @sector.order, page[:order]
      assert_equal [ @route_one.id, @route_two.id ], route_ids(page)
      assert_includes page[:header_body], "<strong>#{@gym.name}</strong>"
      assert_includes page[:footer_body], "<strong>#{@gym.name}</strong>"
      assert_includes page[:reference], "Secteur <strong>#{@sector.name}</strong>"
    end

    test "ignores dismounted routes of a sector" do
      @route_two.update_column :dismounted_at, Time.current

      assert_equal [ @route_one.id ], route_ids(build(sector_id: @sector.id, group_by: "sector").first)
    end

    test "raises when the sector does not belong to the gym" do
      assert_raises(ActiveRecord::RecordNotFound) { build(sector_id: 0) }
    end

    test "only keeps selected routes belonging to the gym" do
      orphan_route = GymRoute.create!(name: "Orpheline", climbing_type: "bouldering", opened_at: Date.current, sections: [ { grade: "5a" } ])

      pages = build(route_ids: [ @route_one.id, orphan_route.id ])

      assert_equal [ @route_one.id ], route_ids(pages.first)
    end

    test "splits routes by count and uses the reference param" do
      pages = build(route_ids: [ @route_one.id, @route_two.id ], routes_by_page: "1", reference: "Bloc A")

      assert_equal [ 0, 1 ], pages.pluck(:order)
      assert_equal [ [ @route_one.id ], [ @route_two.id ] ], pages.map { |page| route_ids(page) }
      assert_includes pages.first[:reference], "<strong>Bloc A</strong>"
      assert_not_includes pages.first[:reference], "%type_de_groupe%"
    end

    test "puts every route on one page when routes_by_page is not positive" do
      pages = build(route_ids: [ @route_one.id, @route_two.id ], routes_by_page: "0")

      assert_equal 1, pages.size
      assert_equal 2, pages.first[:routes].size
    end

    test "defaults to 7 routes by page" do
      assert_equal 1, build(route_ids: [ @route_one.id, @route_two.id ]).size
    end

    test "sorts by grade in both directions" do
      ids = [ @route_one.id, @route_two.id ]

      assert_equal ids, route_ids(build(route_ids: ids, sort_by: "grade", sort_direction: "asc").first)
      assert_equal ids.reverse, route_ids(build(route_ids: ids, sort_by: "grade", sort_direction: "desc").first)
      assert_equal ids.reverse, route_ids(build(route_ids: ids, sort_by: "grade", sort_direction: "anything").first)
    end

    test "sorts by anchor, opened_at and sector" do
      @route_one.update_columns anchor_number: 2, opened_at: Date.current
      @route_two.update_columns anchor_number: 1, opened_at: 1.month.ago
      ids = [ @route_one.id, @route_two.id ]

      assert_equal ids.reverse, route_ids(build(route_ids: ids, sort_by: "anchor").first)
      assert_equal ids.reverse, route_ids(build(route_ids: ids, sort_by: "opened_at").first)
      assert_equal ids, route_ids(build(route_ids: ids, sort_by: "sector").first)
    end

    test "groups routes by anchor" do
      @route_one.update_column :anchor_number, 2
      @route_two.update_column :anchor_number, 1

      pages = build(route_ids: [ @route_one.id, @route_two.id ], group_by: "anchor")

      assert_equal [ 2, 1 ], pages.pluck(:order)
      assert_includes pages.first[:reference], "Relais <strong>2</strong>"
    end

    test "groups routes of several sectors on one page each" do
      other_sector = GymSector.create!(name: "Secteur 2", gym_space: @sector.gym_space, order: 2, height: 4, climbing_type: "bouldering")
      other_route = GymRoute.create!(name: "Voie 3", gym_sector: other_sector, climbing_type: "bouldering", opened_at: Date.current, sections: [ { grade: "5a" } ])

      pages = build(route_ids: [ @route_one.id, @route_two.id, other_route.id ], group_by: "sector")

      assert_equal [ 1, 2 ], pages.pluck(:order).sort
      other_page = pages.find { |page| page[:order] == 2 }

      assert_equal [ other_route.id ], route_ids(other_page)
      assert_includes other_page[:reference], "Secteur <strong>Secteur 2</strong>"
    end

    test "adds a QR code to each route when qr code is in label" do
      page = build(sector_id: @sector.id).first

      page[:routes].each { |route| assert_includes route[:qrcode], "<svg" }
    end

    test "does not add route QR codes when qr code is not in label" do
      @template.update_column :qr_code_position, "footer"

      assert_nil build(sector_id: @sector.id).first[:routes].first[:qrcode]
    end

    test "adds a page QR code when header or footer displays one" do
      page = build(sector_id: @sector.id).first

      assert_includes page[:footer_qrcode], "<svg"
      assert page[:footer_qrcode_url].end_with?("/grs/#{@gym.id}?r[]=#{@route_one.id}&r[]=#{@route_two.id}")
    end

    test "does not add a page QR code when no header or footer displays one" do
      footer_options = @template.footer_options.deep_dup
      footer_options["right"]["display"] = false
      @template.update_column :footer_options, footer_options

      page = build(sector_id: @sector.id).first

      assert_not page.key?(:footer_qrcode)
      assert_not page.key?(:footer_qrcode_url)
    end

    test "renders route descriptions as markdown when displayed" do
      @route_one.update_column :description, "**Dalle**"
      @template.update_column :display_description, true

      route = build(route_ids: [ @route_one.id ]).first[:routes].first

      assert_includes route[:description], "<strong>Dalle</strong>"
    end

    test "keeps raw descriptions when not displayed" do
      @route_one.update_column :description, "**Dalle**"
      @template.update_column :display_description, false

      assert_equal "**Dalle**", build(route_ids: [ @route_one.id ]).first[:routes].first[:description]
    end

    test "builds preview routes sets" do
      simple = build(preview_routes_set: "simple")
      multi_pitch = build(preview_routes_set: "multi_pitch")

      assert_equal %w[a b d e], simple.first[:routes].pluck(:id)
      assert_equal %w[a c d e], multi_pitch.first[:routes].pluck(:id)
      assert_includes simple.first[:routes].first[:short_app_path], "/gr/#{@gym.id}-a"
    end

    test "renders empty bodies when template texts are blank" do
      header_options = @template.header_options.deep_dup
      header_options["center"]["body"] = "****"
      @template.update_column :header_options, header_options

      assert_equal "", build(sector_id: @sector.id).first[:header_body]
    end

    test "renders route descriptions without their HTML" do
      # Stored before the tags were stripped
      @route_one.update_column :description, "**Dalle** <svg onload=alert(1)>"
      @template.update_column :display_description, true

      description = build(sector_id: @sector.id).first[:routes].find { |route| route[:id] == @route_one.id }[:description]

      assert_includes description, "<strong>Dalle</strong>"
      assert_not_includes description, "<svg"
    end
  end
end
