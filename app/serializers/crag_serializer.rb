# frozen_string_literal: true

class CragSerializer < BaseSerializer
  include AttachmentsSerializerHelper

  belongs_to :user, if: proc { |_object, params| with_details?(params, :Crag) }

  attributes :id,
             :name,
             :app_path,
             :grade_protection_level,
             :slug_name,
             :latitude,
             :longitude,
             :rain,
             :sun,
             :sport_climbing,
             :bouldering,
             :multi_pitch,
             :trad_climbing,
             :aid_climbing,
             :deep_water,
             :via_ferrata,
             :north,
             :north_east,
             :east,
             :south_east,
             :south,
             :south_west,
             :west,
             :north_west,
             :summer,
             :autumn,
             :winter,
             :spring,
             :elevation,
             :code_country,
             :country,
             :city,
             :region,
             :rocks,
             :crag_routes_count,
             :follows_count,
             :ascents_count,
             :ascent_users_count,
             :climbing_types,
             :orientations,
             :seasons

  attribute :approaches do |object|
    {
      min_time: object.min_approach_time,
      max_time: object.max_approach_time
    }
  end

  attribute :routes_figures do |object|
    {
      route_count: object.crag_routes_count,
      grade: {
        min_value: object.min_grade_value,
        max_value: object.max_grade_value,
        max_text: object.max_grade_text,
        min_text: object.min_grade_text
      }
    }
  end

  attribute :photo, if: proc { |_object, params| params[:with_photo] == true } do |object|
    {
      id: object.photo&.id,
      attachments: {
        picture: object.attachment_object(object.photo&.picture, "Crag_picture")
      }
    }
  end

  attribute :current_user do |object, params|
    user_level = params[:current_user] ? 1 : 0
    user_level = object.user_crag_declaration.equivalent_level if object.user_crag_declaration
    {
      grade_protection: {
        level: user_level,
        required_level: object.grade_protection_level,
        need_level_up: object.grade_protection_level > user_level
      }
    }
  end

  attribute :comment_count, if: proc { |_object, params| with_details?(params, :Crag) } do |object|
    object.comments_count
  end

  attribute :link_count, if: proc { |_object, params| with_details?(params, :Crag) } do |object|
    object.links.count
  end

  attribute :park_count, if: proc { |_object, params| with_details?(params, :Crag) } do |object|
    object.parks.count
  end

  attribute :alert_count, if: proc { |_object, params| with_details?(params, :Crag) } do |object|
    object.alerts.count
  end

  attribute :video_count, if: proc { |_object, params| with_details?(params, :Crag) } do |object|
    object.videos_count
  end

  attribute :photo_count, if: proc { |_object, params| with_details?(params, :Crag) } do |object|
    object.photos_count
  end

  attribute :versions_count, if: proc { |_object, params| with_details?(params, :Crag) } do |object|
    object.versions.count
  end

  attribute :articles_count, if: proc { |_object, params| with_details?(params, :Crag) } do |object|
    object.articles_count
  end

  attribute :all_photos_count, if: proc { |_object, params| with_details?(params, :Crag) } do |object|
    object.all_photos_count
  end

  attribute :all_videos_count, if: proc { |_object, params| with_details?(params, :Crag) } do |object|
    object.all_videos_count
  end

  attribute :guide_books, if: proc { |_object, params| with_details?(params, :Crag) } do |object|
    {
      web_count: object.guide_book_webs.count,
      pdf_count: object.guide_book_pdfs.count,
      paper_count: object.guide_book_papers.count
    }
  end

  attribute :sectors, if: proc { |_object, params| with_details?(params, :Crag) } do |object|
    object.crag_sectors.map { |sector| { id: sector.id, name: sector.name, app_path: sector.app_path } }
  end

  attribute :areas, if: proc { |_object, params| with_details?(params, :Crag) } do |object|
    object.areas.map { |area| { id: area.id, name: area.name, slug_name: area.slug_name, app_path: area.app_path } }
  end

  attribute :history, if: proc { |_object, params| with_details?(params, :Crag) } do |object|
    {
      created_at: object.created_at,
      updated_at: object.updated_at
    }
  end

  def self.cover_attachment(object)
    object.photo_id.present? ? object.attachment_object(object.photo.picture, "Crag_cover") : object.attachment_object(object.static_map, "Crag_cover")
  end

  def self.avatar_attachment(object)
    cover_attachment(object)
  end

  def self.static_map_attachment(object)
    object.attachment_object(object.static_map)
  end

  def self.static_map_banner_attachment(object)
    object.attachment_object(object.static_map_banner)
  end
end
