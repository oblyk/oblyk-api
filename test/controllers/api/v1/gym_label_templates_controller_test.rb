# frozen_string_literal: true

require "test_helper"

module Api
  module V1
    class GymLabelTemplatesControllerTest < ActionDispatch::IntegrationTest
      setup do
        @gym = gyms(:my_gym)
        @template = gym_label_templates(:one)
        @admin = users(:other_user)
        GymAdministrator.create!(
          user: @admin,
          gym: @gym,
          requested_email: @admin.email,
          roles: [ GymRole::MANAGE_OPENING, GymRole::MANAGE_SPACE ]
        )
        @admin_headers = api_headers(user: :other_user)
      end

      test "should get index" do
        get api_v1_gym_gym_label_templates_url(gym_id: @gym.id), headers: @admin_headers

        assert_response :success
      end

      test "should get index with archived templates" do
        @template.archive!
        get api_v1_gym_gym_label_templates_url(gym_id: @gym.id), params: { with_archived: "true" }, headers: @admin_headers

        assert_response :success
        assert_includes response.parsed_body.pluck("id"), @template.id
      end

      test "should get default template model" do
        get model_api_v1_gym_gym_label_templates_url(gym_id: @gym.id), headers: @admin_headers

        assert_response :success
        assert_equal "one_by_row", response.parsed_body["label_direction"]
      end

      test "should copy template" do
        assert_difference("GymLabelTemplate.count") do
          post copy_api_v1_gym_gym_label_template_url(gym_id: @gym.id, id: @template.id), headers: @admin_headers
        end
        assert_response :success
        assert_equal "#{@template.name} - copie", response.parsed_body["name"]
      end

      test "should show template" do
        get api_v1_gym_gym_label_template_url(gym_id: @gym.id, id: @template.id), headers: @admin_headers

        assert_response :success
      end

      test "should create template" do
        assert_difference("GymLabelTemplate.count") do
          post api_v1_gym_gym_label_templates_url(gym_id: @gym.id),
               params: {
                 gym_label_template: {
                   name: "New Template",
                   label_direction: "one_by_row",
                   font_family: "lato",
                   qr_code_position: "in_label",
                   page_format: "A4",
                   page_direction: "portrait",
                   label_arrangement: "rectangular_horizontal",
                   grade_style: "none",
                   label_options: GymLabelTemplate.default_label_options,
                   layout_options: GymLabelTemplate.default_layout_options,
                   footer_options: GymLabelTemplate.default_footer_options,
                   header_options: GymLabelTemplate.default_header_options
                 }
               },
               as: :json,
               headers: @admin_headers
        end
        assert_response :success
      end

      test "should update template" do
        patch api_v1_gym_gym_label_template_url(gym_id: @gym.id, id: @template.id),
              params: { gym_label_template: { name: "Updated Name" } },
              as: :json,
              headers: @admin_headers

        assert_response :success
        @template.reload

        assert_equal "Updated Name", @template.name
      end

      test "should archive template" do
        put archived_api_v1_gym_gym_label_template_url(gym_id: @gym.id, id: @template.id), headers: @admin_headers

        assert_response :success
        @template.reload

        assert_not_nil @template.archived_at
      end

      test "should unarchive template" do
        @template.archive!
        put unarchived_api_v1_gym_gym_label_template_url(gym_id: @gym.id, id: @template.id), headers: @admin_headers

        assert_response :success
        @template.reload

        assert_nil @template.archived_at
      end

      test "should destroy template" do
        assert_difference("GymLabelTemplate.count", -1) do
          delete api_v1_gym_gym_label_template_url(gym_id: @gym.id, id: @template.id), headers: @admin_headers
        end
        assert_response :success
      end

      test "should print template" do
        sector = gym_sectors(:my_gym_sector)
        get print_api_v1_gym_gym_label_template_url(gym_id: @gym.id, id: @template.id),
            params: { sector_id: sector.id },
            headers: @admin_headers

        assert_response :success
        body = response.parsed_body

        assert_equal @template.id, body["gym_label_template"]["id"]
        assert_equal @gym.id, body["gym"]["id"]
        assert_equal 1, body["pages"].size
        assert_equal 2, body["pages"].first["routes"].size
      end

      test "should print selected routes with grouping and sorting params" do
        route_one = gym_routes(:gym_route_one)
        route_two = gym_routes(:gym_route_two)
        get print_api_v1_gym_gym_label_template_url(gym_id: @gym.id, id: @template.id),
            params: {
              route_ids: [ route_one.id, route_two.id ],
              group_by: "ungroup",
              sort_by: "grade",
              sort_direction: "desc",
              routes_by_page: 1,
              reference: "Bloc A"
            },
            headers: @admin_headers

        assert_response :success
        pages = response.parsed_body["pages"]

        assert_equal [ [ route_two.id ], [ route_one.id ] ], pages.map { |page| page["routes"].pluck("id") }
        assert_includes pages.first["reference"], "Bloc A"
      end

      test "should print preview routes set" do
        get print_api_v1_gym_gym_label_template_url(gym_id: @gym.id, id: @template.id),
            params: { preview_routes_set: "simple", reference: "[Réf]" },
            headers: @admin_headers

        assert_response :success
        assert_equal %w[a b d e], response.parsed_body["pages"].first["routes"].pluck("id")
      end

      test "should print template as PDF" do
        get print_pdf_api_v1_gym_gym_label_template_url(gym_id: @gym.id, id: @template.id),
            params: { sector_id: gym_sectors(:my_gym_sector).id, reference: "Bloc A", construction_line: "true" },
            headers: @admin_headers

        assert_response :success
        assert_equal "application/pdf", response.media_type
        assert response.body.start_with?("%PDF")
        assert_includes response.headers["Content-Disposition"], "inline"
        assert_equal "Étiquettes - Bloc A - #{I18n.l(Date.current, format: :iso)} - #{@gym.name}.pdf", response.headers["X-Filename"]
      end

      test "should name the PDF after the template without reference" do
        get print_pdf_api_v1_gym_gym_label_template_url(gym_id: @gym.id, id: @template.id),
            params: { preview_routes_set: "simple" },
            headers: @admin_headers

        assert_response :success
        assert_includes response.headers["X-Filename"], "Étiquettes - #{@template.name} - "
      end

      test "should require page setup to print a free template as PDF" do
        @template.update!(page_format: "free")
        url = print_pdf_api_v1_gym_gym_label_template_url(gym_id: @gym.id, id: @template.id)

        get url, params: { preview_routes_set: "simple" }, headers: @admin_headers

        assert_response :unprocessable_content
        assert_equal [ "is_mandatory" ], response.parsed_body["error"]["page_format"]

        get url, params: { preview_routes_set: "simple", page_format: "A5" }, headers: @admin_headers

        assert_response :success
      end

      test "should not print PDF without routes" do
        get print_pdf_api_v1_gym_gym_label_template_url(gym_id: @gym.id, id: @template.id), headers: @admin_headers

        assert_response :unprocessable_content
        assert_equal [ "is_mandatory" ], response.parsed_body["error"]["routes"]
      end

      test "should not print PDF without manage space role" do
        get print_pdf_api_v1_gym_gym_label_template_url(gym_id: @gym.id, id: @template.id),
            params: { preview_routes_set: "simple" },
            headers: api_headers(user: :lulu)

        assert_response :forbidden
      end

      test "should not print without session" do
        get print_api_v1_gym_gym_label_template_url(gym_id: @gym.id, id: @template.id),
            headers: api_access_token_headers

        assert_response :unauthorized
      end

      test "should not print for user outside the gym team" do
        get print_api_v1_gym_gym_label_template_url(gym_id: @gym.id, id: @template.id),
            headers: api_headers(user: :normal_user)

        assert_response :forbidden
      end

      test "should not print without manage space role" do
        get print_api_v1_gym_gym_label_template_url(gym_id: @gym.id, id: @template.id),
            headers: api_headers(user: :lulu)

        assert_response :forbidden
      end
    end
  end
end
