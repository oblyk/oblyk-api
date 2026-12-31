# frozen_string_literal: true

require "test_helper"

module Api
  module V1
    class SprayWallRoutesControllerTest < ActionDispatch::IntegrationTest
      setup do
        @gym = gyms(:my_gym)
        @spray_wall = spray_walls(:my_spray_wall)
        @route_one = spray_wall_routes(:route_one) # normal_user, level_index 0, styles finger/technical, 1 ascension
        @route_two = spray_wall_routes(:route_two) # other_user, 6b, style dynamic
        @owner_headers = api_headers(user: :normal_user)
        @other_headers = api_headers(user: :other_user)
        @public_headers = api_access_token_headers
      end

      def index_url(params = {})
        api_v1_gym_spray_wall_spray_wall_routes_url({ gym_id: @gym.id, spray_wall_id: @spray_wall.id }.merge(params))
      end

      def route_url(route)
        api_v1_gym_spray_wall_spray_wall_route_url(gym_id: @gym.id, spray_wall_id: @spray_wall.id, id: route.id)
      end

      def data_ids
        response.parsed_body["data"].pluck("id").map(&:to_i)
      end

      def get_index(filters: nil, **params)
        params[:filters] = filters.map(&:to_json) if filters
        get index_url, params: params, headers: @public_headers

        assert_response :success
      end

      # index

      test "should get index without session" do
        get_index

        assert_equal [ @route_one.id, @route_two.id ].sort, data_ids.sort
        assert_equal 3, response.parsed_body["included"].count { |item| item["type"] == "spray_wall_route_hold" }
      end

      test "should get index with current user ascents" do
        get index_url, headers: @owner_headers

        assert_response :success
        route = response.parsed_body["data"].find { |r| r["id"].to_i == @route_one.id }

        assert route["attributes"]["current_user"]["is_author"]
        assert_equal [ ascent_spray_wall_routes(:spray_wall_ascent_one).id ], route["relationships"]["my_ascents"]["data"].pluck("id").map(&:to_i)
      end

      test "should order index by difficulty" do
        get_index(order_by: "difficulty", direction: "desc")

        assert_equal [ @route_two.id, @route_one.id ], data_ids
      end

      test "should order index by ascents_count" do
        get_index(order_by: "ascents_count", direction: "asc")

        assert_equal [ @route_two.id, @route_one.id ], data_ids
      end

      test "should filter index with Rails notation" do
        @route_two.update_column(:spray_wall_route_parent_id, @route_one.id)

        {
          { type: "style", value: "dynamic" } => @route_two,
          { type: "user", value: users(:normal_user).id } => @route_one,
          { type: "spray_wall_route_variants", value: @route_one.id } => @route_two,
          { type: "hide_spray_wall_route_variants", value: true } => @route_one,
          { type: "spray_wall_hold", value: spray_wall_holds(:hold_three).id } => @route_two
        }.each do |filter, expected_route|
          get index_url, params: { filters: { "0" => filter } }, headers: @public_headers

          assert_response :success
          assert_equal [ expected_route.id ], data_ids, filter[:type]
        end
      end

      test "should combine filters with Rails notation" do
        filters = {
          "0" => { type: "user", value: users(:normal_user).id },
          "1" => { type: "spray_wall_hold", value: spray_wall_holds(:hold_three).id }
        }
        get index_url, params: { filters: filters }, headers: @public_headers

        assert_response :success
        assert_empty data_ids
      end

      test "should not fail on malformed filters with Rails notation" do
        [ { foo: "bar" }, { "0" => { type: "unknown", value: "1" } }, { "0" => { value: { id: 1 } } } ].each do |filters|
          get index_url, params: { filters: filters }, headers: @public_headers

          assert_response :success
          assert_equal 2, data_ids.size
        end
      end

      test "should accept every order_by" do
        %w[opened_at difficulty ascents_count likes_count comments_count unknown].each do |order_by|
          get_index(order_by: order_by)

          assert_equal 2, data_ids.size, order_by
        end
      end

      test "should filter index by style" do
        get_index(filters: [ { type: "style", value: "dynamic" } ])

        assert_equal [ @route_two.id ], data_ids
      end

      test "should ignore unknown style filter" do
        get_index(filters: [ { type: "style", value: "not_a_style" } ])

        assert_equal 2, data_ids.size
      end

      test "should filter index by user" do
        get_index(filters: [ { type: "user", value: users(:normal_user).id } ])

        assert_equal [ @route_one.id ], data_ids
      end

      test "should filter index by spray wall hold" do
        get_index(filters: [ { type: "spray_wall_hold", value: spray_wall_holds(:hold_three).id } ])

        assert_equal [ @route_two.id ], data_ids
      end

      test "should combine filters" do
        get_index(filters: [ { type: "style", value: "dynamic" }, { type: "user", value: users(:normal_user).id } ])

        assert_empty data_ids
      end

      test "should not fail with invalid json filter" do
        get index_url, params: { filters: [ "not json" ] }, headers: @public_headers

        assert_response :success
      end

      # show

      test "should show route without session" do
        get route_url(@route_one), headers: @public_headers

        assert_response :success
        json = response.parsed_body

        assert_equal @route_one.id, json["data"]["id"].to_i
        assert_not json["data"]["attributes"]["current_user"]["is_author"]
        assert(json["included"].any? { |item| item["type"] == "spray_wall" })
        assert(json["included"].any? { |item| item["type"] == "user" })
      end

      test "should show route as author" do
        get route_url(@route_two), headers: @other_headers

        assert_response :success
        current_user = response.parsed_body["data"]["attributes"]["current_user"]

        assert current_user["is_author"]
        assert current_user["can_be_edit"]
      end

      test "author can edit route with only his own ascents" do
        get route_url(@route_one), headers: @owner_headers

        current_user = response.parsed_body["data"]["attributes"]["current_user"]

        assert current_user["is_author"]
        assert current_user["can_be_edit"]
      end

      test "author cannot fully edit route sent by other users" do
        AscentSprayWallRoute.create!(spray_wall_route: @route_one, user: users(:other_user), ascent_status: "sent", released_at: Date.current)
        get route_url(@route_one), headers: @owner_headers

        current_user = response.parsed_body["data"]["attributes"]["current_user"]

        assert_not current_user["can_be_edit"]
        assert current_user["can_edit_details"]
      end

      test "should return not found for route of another spray wall" do
        get api_v1_gym_spray_wall_spray_wall_route_url(gym_id: @gym.id, spray_wall_id: spray_walls(:draft_spray_wall).id, id: @route_one.id),
            headers: @public_headers

        assert_response :not_found
      end

      # available_filters

      test "should get available filters without session" do
        get available_filters_api_v1_gym_spray_wall_spray_wall_routes_url(gym_id: @gym.id, spray_wall_id: @spray_wall.id), headers: @public_headers

        assert_response :success
        json = response.parsed_body

        assert_equal({ "finger" => 1, "technical" => 1, "dynamic" => 1 }, json["styles"])
        assert_equal [ users(:other_user).id, users(:normal_user).id ].sort, json["climbers"].pluck("id").sort
        assert(json["climbers"].none? { |climber| climber["friend"] })
      end

      test "available filters sort friends first then by routes count" do
        # normal_user suit super_admin_user (follow accepté)
        SprayWallRoute.create!(spray_wall: @spray_wall, user: users(:super_admin_user))
        SprayWallRoute.create!(spray_wall: @spray_wall, user: users(:other_user))

        get available_filters_api_v1_gym_spray_wall_spray_wall_routes_url(gym_id: @gym.id, spray_wall_id: @spray_wall.id), headers: @owner_headers

        assert_response :success
        climbers = response.parsed_body["climbers"]

        assert_equal [ users(:super_admin_user).id, users(:other_user).id, users(:normal_user).id ], climbers.pluck("id")
        assert climbers.first["friend"]
        assert_equal 2, climbers.second["spray_wall_routes_count"]
      end

      # create

      test "should create route with holds" do
        assert_difference({ "SprayWallRoute.count" => 1, "SprayWallRouteHold.count" => 2 }) do
          post index_url,
               params: {
                 spray_wall_route: {
                   name: "Nouveau bloc",
                   level_index: 0,
                   styles: %w[dynamic finger],
                   authorize_little_foot_holds: true,
                   spray_wall_route_holds_attributes: [
                     { spray_wall_hold_id: spray_wall_holds(:hold_one).id, hold_type: "start", hold_usage: "foot" },
                     { spray_wall_hold_id: spray_wall_holds(:hold_two).id, hold_type: "top" }
                   ]
                 }
               },
               headers: @other_headers, as: :json
        end
        assert_response :success
        route = SprayWallRoute.find(response.parsed_body["data"]["id"])

        assert_equal users(:other_user), route.user
        assert_equal "#ffff00", route.level_color
        assert_equal %w[dynamic finger], route.styles
        assert route.authorize_little_foot_holds
        assert_not route.authorize_volume_foot_holds

        holds = route.spray_wall_route_holds.index_by(&:spray_wall_hold_id)

        assert_equal %w[start foot], holds[spray_wall_holds(:hold_one).id].slice(:hold_type, :hold_usage).values
        assert_equal %w[top hand_or_foot], holds[spray_wall_holds(:hold_two).id].slice(:hold_type, :hold_usage).values
      end

      test "should not create route with the former foot hold type" do
        assert_no_difference("SprayWallRoute.count") do
          post index_url,
               params: { spray_wall_route: { spray_wall_route_holds_attributes: [ { spray_wall_hold_id: spray_wall_holds(:hold_one).id, hold_type: "foot" } ] } },
               headers: @other_headers, as: :json
        end
        assert_response :unprocessable_content
      end

      test "should not create route with an inactive hold" do
        spray_wall_holds(:hold_one).update!(active: false)

        assert_no_difference("SprayWallRoute.count") do
          post index_url,
               params: { spray_wall_route: { spray_wall_route_holds_attributes: [ { spray_wall_hold_id: spray_wall_holds(:hold_one).id } ] } },
               headers: @other_headers, as: :json
        end
        assert_response :unprocessable_content
      end

      test "should not create route with a hold of another spray wall" do
        assert_no_difference("SprayWallRoute.count") do
          post index_url,
               params: { spray_wall_route: { spray_wall_route_holds_attributes: [ { spray_wall_hold_id: spray_wall_holds(:draft_hold).id } ] } },
               headers: @other_headers, as: :json
        end
        assert_response :unprocessable_content
      end

      test "should update route keeping an inactive hold" do
        spray_wall_holds(:hold_three).update!(active: false)

        patch route_url(@route_two),
              params: { spray_wall_route: { name: "Toujours là", spray_wall_route_holds_attributes: [ { spray_wall_hold_id: spray_wall_holds(:hold_three).id } ] } },
              headers: @other_headers, as: :json

        assert_response :success
        assert_equal 1, response.parsed_body["data"]["attributes"]["inactive_holds_count"]
      end

      test "index exposes removed holds count" do
        spray_wall_holds(:hold_two).update!(active: false)
        get_index

        counts = response.parsed_body["data"].to_h { |route| [ route["id"].to_i, route["attributes"]["inactive_holds_count"] ] }

        assert_equal({ @route_one.id => 1, @route_two.id => 0 }, counts)
      end

      test "should not create route with invalid grade" do
        assert_no_difference("SprayWallRoute.count") do
          post index_url, params: { spray_wall_route: { grade_text: "toto" } }, headers: @other_headers, as: :json
        end
        assert_response :unprocessable_content
        assert_predicate response.parsed_body["error"]["grade_text"], :present?
      end

      test "should not create route with out of range level_index" do
        assert_no_difference("SprayWallRoute.count") do
          post index_url, params: { spray_wall_route: { level_index: 10 } }, headers: @other_headers, as: :json
        end
        assert_response :unprocessable_content
        assert_predicate response.parsed_body["error"]["level_index"], :present?
      end

      test "should not create route without session" do
        assert_no_difference("SprayWallRoute.count") do
          post index_url, params: { spray_wall_route: { name: "X" } }, headers: @public_headers, as: :json
        end
        assert_response :unauthorized
      end

      def create_route_on(spray_wall, headers)
        post api_v1_gym_spray_wall_spray_wall_routes_url(gym_id: @gym.id, spray_wall_id: spray_wall.id),
             params: { spray_wall_route: { name: "Nouveau" } },
             headers: headers, as: :json
      end

      test "should not create route on a draft spray wall if not gym team member" do
        assert_no_difference("SprayWallRoute.count") do
          create_route_on(spray_walls(:draft_spray_wall), @other_headers)
        end
        assert_response :forbidden
      end

      test "gym team member without manage_opening role can create route on a draft spray wall" do
        assert_difference("SprayWallRoute.count", 1) do
          create_route_on(spray_walls(:draft_spray_wall), api_headers(user: :lulu))
        end
        assert_response :success
      end

      test "super admin can create route on a draft spray wall" do
        create_route_on(spray_walls(:draft_spray_wall), api_headers(user: :super_admin_user))

        assert_response :success
      end

      test "should not create route on an archived spray wall" do
        assert_no_difference("SprayWallRoute.count") do
          create_route_on(spray_walls(:archived_spray_wall), @other_headers)
        end
        assert_response :forbidden
      end

      test "gym team member can not create route on an archived spray wall" do
        assert_no_difference("SprayWallRoute.count") do
          create_route_on(spray_walls(:archived_spray_wall), api_headers(user: :gym_route_setter_user))
        end
        assert_response :forbidden
      end

      # variants

      test "should create a variant of a route of the same spray wall" do
        assert_difference("SprayWallRoute.count", 1) do
          post index_url, params: { spray_wall_route: { name: "Variante", spray_wall_route_parent_id: @route_one.id } }, headers: @other_headers, as: :json
        end
        assert_response :success
        assert_equal @route_one.id, response.parsed_body["data"]["attributes"]["spray_wall_route_parent_id"]
        assert_equal 1, @route_one.reload.spray_wall_route_variants_count
      end

      test "should notify the parent author when creating a variant" do
        assert_difference -> { users(:normal_user).notifications.where(notification_type: "new_spray_wall_route_variant").count }, 1 do
          post index_url, params: { spray_wall_route: { name: "Variante", spray_wall_route_parent_id: @route_one.id } }, headers: @other_headers, as: :json
        end
        assert_response :success
      end

      test "should not notify when creating a variant of his own route" do
        assert_no_difference("Notification.count") do
          post index_url, params: { spray_wall_route: { name: "Variante", spray_wall_route_parent_id: @route_two.id } }, headers: @other_headers, as: :json
        end
        assert_response :success
      end

      test "should not create a variant of a route of another spray wall" do
        other_wall_route = SprayWallRoute.create!(spray_wall: spray_walls(:draft_spray_wall), user: users(:other_user), name: "Ailleurs")

        assert_no_difference("SprayWallRoute.count") do
          post index_url, params: { spray_wall_route: { name: "Variante", spray_wall_route_parent_id: other_wall_route.id } }, headers: @other_headers, as: :json
        end
        assert_response :unprocessable_content
        assert_predicate response.parsed_body["error"]["spray_wall_route_parent_id"], :present?
        assert_equal 0, other_wall_route.reload.spray_wall_route_variants_count
      end

      test "should not change the parent of a route" do
        patch route_url(@route_two), params: { spray_wall_route: { spray_wall_route_parent_id: @route_one.id } }, headers: @other_headers, as: :json

        assert_response :unprocessable_content
        assert_includes response.parsed_body["error"]["spray_wall_route_parent_id"], "can_not_be_changed"
        assert_nil @route_two.reload.spray_wall_route_parent_id
      end

      test "should not create a variant identical to its parent" do
        assert_no_difference("SprayWallRoute.count") do
          post index_url,
               params: {
                 spray_wall_route: {
                   name: "Copie",
                   spray_wall_route_parent_id: @route_two.id,
                   circus: true,
                   spray_wall_route_holds_attributes: [ { spray_wall_hold_id: spray_wall_holds(:hold_three).id, hold_type: "middle" } ]
                 }
               },
               headers: @owner_headers, as: :json
        end
        assert_response :unprocessable_content
        assert_includes response.parsed_body["error"]["base"], "identical_to_parent"
      end

      test "should filter index by variants of a route" do
        variant = SprayWallRoute.create!(spray_wall: @spray_wall, user: users(:other_user), name: "Variante", spray_wall_route_parent: @route_one)
        SprayWallRoute.create!(spray_wall: @spray_wall, user: users(:other_user), name: "Sous-variante", spray_wall_route_parent: variant, circus: true)

        get_index(filters: [ { type: "spray_wall_route_variants", value: @route_one.id } ])

        assert_equal [ variant.id ], data_ids
      end

      test "should hide variants in index" do
        SprayWallRoute.create!(spray_wall: @spray_wall, user: users(:other_user), name: "Variante", spray_wall_route_parent: @route_one)

        get_index(filters: [ { type: "hide_spray_wall_route_variants", value: true } ])

        assert_equal [ @route_one.id, @route_two.id ].sort, data_ids.sort
      end

      test "should combine hide variants with another filter" do
        SprayWallRoute.create!(spray_wall: @spray_wall, user: users(:normal_user), name: "Variante", spray_wall_route_parent: @route_two)

        get_index(filters: [ { type: "hide_spray_wall_route_variants", value: true }, { type: "user", value: users(:normal_user).id } ])

        assert_equal [ @route_one.id ], data_ids
      end

      test "should update a variant giving the same parent" do
        variant = SprayWallRoute.create!(spray_wall: @spray_wall, user: users(:other_user), name: "Variante", spray_wall_route_parent: @route_one)

        patch route_url(variant), params: { spray_wall_route: { name: "Renommée", spray_wall_route_parent_id: @route_one.id } }, headers: @other_headers, as: :json

        assert_response :success
        assert_equal "Renommée", variant.reload.name
      end

      # update

      test "should update route by owner" do
        patch route_url(@route_two), params: { spray_wall_route: { name: "Renommé", grade_text: "7a" } }, headers: @other_headers, as: :json

        assert_response :success
        @route_two.reload

        assert_equal "Renommé", @route_two.name
        assert_equal Grade.to_value("7a"), @route_two.grade_value
      end

      test "should not update holds of a route sent by other users" do
        AscentSprayWallRoute.create!(spray_wall_route: @route_two, user: users(:normal_user), ascent_status: "sent", released_at: Date.current)

        patch route_url(@route_two),
              params: { spray_wall_route: { spray_wall_route_holds_attributes: [ { spray_wall_hold_id: spray_wall_holds(:hold_one).id } ] } },
              headers: @other_headers, as: :json

        assert_response :unprocessable_content
        assert_includes response.parsed_body["error"]["base"], "locked_by_other_users_ascents"
        assert_equal [ spray_wall_holds(:hold_three).id ], @route_two.reload.spray_wall_route_holds.map(&:spray_wall_hold_id)
      end

      test "should update details of a route sent by other users" do
        AscentSprayWallRoute.create!(spray_wall_route: @route_two, user: users(:normal_user), ascent_status: "sent", released_at: Date.current)

        patch route_url(@route_two),
              params: {
                spray_wall_route: {
                  name: "Renommé",
                  grade_text: "7a",
                  spray_wall_route_holds_attributes: [ { spray_wall_hold_id: spray_wall_holds(:hold_three).id, hold_type: "middle" } ]
                }
              },
              headers: @other_headers, as: :json

        assert_response :success
        assert_equal "Renommé", @route_two.reload.name
      end

      test "index exposes can_be_edit according to other users sent ascents" do
        AscentSprayWallRoute.create!(spray_wall_route: @route_two, user: users(:normal_user), ascent_status: "project", released_at: Date.current)
        sent_route = SprayWallRoute.create!(spray_wall: @spray_wall, user: users(:other_user), name: "Enchaîné")
        AscentSprayWallRoute.create!(spray_wall_route: sent_route, user: users(:normal_user), ascent_status: "sent", released_at: Date.current)

        get index_url, headers: @other_headers

        assert_response :success
        can_be_edit = response.parsed_body["data"].to_h { |r| [ r["attributes"]["name"], r["attributes"]["current_user"]["can_be_edit"] ] }

        assert_equal({ "Le petit bloc" => false, "Le gros bloc" => true, "Enchaîné" => false }, can_be_edit)
      end

      test "should not update route of another user" do
        patch route_url(@route_two), params: { spray_wall_route: { name: "Hack" } }, headers: @owner_headers, as: :json

        assert_response :forbidden
        assert_equal "Le gros bloc", @route_two.reload.name
      end

      test "should not update route without session" do
        patch route_url(@route_two), params: { spray_wall_route: { name: "Hack" } }, headers: @public_headers, as: :json

        assert_response :unauthorized
      end

      # destroy

      test "should destroy route by owner" do
        assert_difference({ "SprayWallRoute.count" => -1, "SprayWallRouteHold.count" => -1 }) do
          delete route_url(@route_two), headers: @other_headers
        end
        assert_response :no_content
      end

      test "should not destroy route of another user" do
        assert_no_difference("SprayWallRoute.count") do
          delete route_url(@route_two), headers: @owner_headers
        end
        assert_response :forbidden
      end

      test "should destroy route with only author ascents" do
        assert_difference({ "SprayWallRoute.count" => -1, "AscentSprayWallRoute.count" => -1 }) do
          delete route_url(@route_one), headers: @owner_headers
        end
        assert_response :no_content
      end

      test "should not destroy route with ascents of other users" do
        AscentSprayWallRoute.create!(spray_wall_route: @route_one, user: users(:other_user), ascent_status: "sent", released_at: Date.current)

        assert_no_difference [ "SprayWallRoute.count", "AscentSprayWallRoute.count" ] do
          delete route_url(@route_one), headers: @owner_headers
        end
        assert_response :unprocessable_content
        assert_includes response.parsed_body["error"]["base"], "has_other_users_ascents"
      end

      test "index exposes can_be_destroy for author routes" do
        AscentSprayWallRoute.create!(spray_wall_route: @route_two, user: users(:normal_user), ascent_status: "sent", released_at: Date.current)
        SprayWallRoute.create!(spray_wall: @spray_wall, user: users(:other_user), name: "Sans croix")

        get index_url, headers: @other_headers

        assert_response :success
        can_be_destroy = response.parsed_body["data"].to_h { |r| [ r["attributes"]["name"], r["attributes"]["current_user"]["can_be_destroy"] ] }

        assert_equal({ "Le petit bloc" => false, "Le gros bloc" => false, "Sans croix" => true }, can_be_destroy)
      end

      # plan souscrit

      test "should still create route and variant with free plan" do
        @gym.update_column(:plan, "free")

        assert_difference("SprayWallRoute.count", 2) do
          post index_url,
               params: { spray_wall_route: { name: "Bloc gratuit", spray_wall_route_holds_attributes: [ { spray_wall_hold_id: spray_wall_holds(:hold_one).id, hold_type: "start" } ] } },
               headers: @other_headers, as: :json

          assert_response :success

          post index_url, params: { spray_wall_route: { name: "Variante gratuite", spray_wall_route_parent_id: @route_one.id } }, headers: @other_headers, as: :json

          assert_response :success
        end
      end

      test "ascents should respect private comments and private log books" do
        ascent = ascent_spray_wall_routes(:spray_wall_ascent_one)
        ascent.update_column :comment, "Private note"
        ascent.user.update_columns(public_profile: true, public_indoor_ascents: true)
        url = ascents_api_v1_gym_spray_wall_spray_wall_route_url(gym_id: @gym.id, spray_wall_id: @spray_wall.id, id: @route_one.id)

        get url, headers: @other_headers

        assert_equal [ ascent.id ], data_ids
        assert_not_includes response.body, "Private note"

        get url, headers: @owner_headers

        assert_includes response.body, "Private note"

        ascent.user.update_column :public_indoor_ascents, false
        get url, headers: @other_headers

        assert_empty data_ids

        get url, headers: @owner_headers

        assert_equal [ ascent.id ], data_ids
      end
    end
  end
end
