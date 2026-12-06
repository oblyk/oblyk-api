# frozen_string_literal: true

class Crag < ApplicationRecord
  include StripTagable
  include Geolocable
  include SoftDeletable
  include Slugable
  include GapGradable
  include RouteFigurable
  include Elevable
  include AttachmentResizable
  include MeiliSearch::Rails

  meilisearch synchronous: Rails.env.test? do
    attribute %i[name city latitude longitude]
    attribute :areas_name do
      areas.map(&:name).join(" ")
    end

    searchable_attributes %i[name city areas_name]
    filterable_attributes %i[latitude longitude]
    sortable_attributes %i[latitude longitude]
  end

  has_paper_trail only: %i[
    name
    rocks
    rain
    sun
    latitude
    longitude
    code_country
    country
    city
    region
    sport_climbing
    bouldering
    multi_pitch
    trad_climbing
    aid_climbing
    deep_water
    via_ferrata
    summer
    autumn
    winter
    spring
    north
    north_east
    east
    south_east
    south
    south_west
    west
    north_west
  ], if: proc { |_obj| ENV["PAPER_TRAIL"] == "true" }

  has_one_attached :static_map
  has_one_attached :static_map_banner
  belongs_to :user, optional: true
  belongs_to :photo, optional: true
  belongs_to :department, optional: true
  has_one :user_crag_declaration, -> { where(user_id: Current.user_id) }
  has_many :comments, as: :commentable
  has_many :links, as: :linkable
  has_many :follows, as: :followable
  has_many :alerts, as: :alertable
  has_many :videos, as: :viewable
  has_many :parks
  has_many :crag_sectors
  has_many :crag_routes
  has_many :area_crags
  has_many :areas, through: :area_crags
  has_many :guide_book_webs
  has_many :guide_book_pdfs
  has_many :guide_book_paper_crags
  has_many :guide_book_papers, through: :guide_book_paper_crags
  has_many :photos, as: :illustrable
  has_many :reports, as: :reportable
  has_many :approaches
  has_many :article_crags
  has_many :articles, through: :article_crags
  has_many :rock_bars
  has_many :publications, as: :publishable
  has_many :user_crag_declarations, dependent: :destroy

  validates :name, :latitude, :longitude, :city, presence: true
  validates :rain, inclusion: { in: Rain::LIST }, allow_nil: true
  validates :sun, inclusion: { in: Sun::LIST }, allow_nil: true
  validates :grade_protection_level, inclusion: { in: GradeProtectionLevel::LEVELS }, allow_nil: true
  validate :validate_rocks

  after_update :update_routes_location
  after_save :historize_around_towns
  after_save :historize_static_map
  after_create_commit :publication_push!

  def location
    [ latitude, longitude ]
  end

  def rich_name
    "#{name} (#{city})"
  end

  def climbing_types
    Climb::CRAG_LIST.select { |climbing_type| self[climbing_type] }
  end

  def seasons
    Season::LIST.select { |season| self[season] }
  end

  def orientations
    Orientation::LIST.select { |orientation| self[orientation] }
  end

  def climbing_key
    key = ""
    key += sport_climbing ? "1" : "0"
    key += multi_pitch || trad_climbing || aid_climbing ? "1" : "0"
    key += bouldering ? "1" : "0"
    key += deep_water ? "1" : "0"
    key += via_ferrata ? "1" : "0"
    key
  end

  def all_photos
    photos = self.photos
    crag_sectors.each { |crag_sector| photos += crag_sector.photos }
    crag_routes.each { |crag_route| photos += crag_route.photos }
    photos
  end

  def all_videos
    videos = self.videos
    crag_routes.each { |crag_route| videos += crag_route.videos }
    videos
  end

  def all_photos_count
    crag_sectors.sum(:photos_count) + crag_routes.sum(:photos_count) + (photos_count || 0)
  end

  def all_videos_count
    crag_routes.sum(:videos_count) + (videos_count || 0)
  end

  def update_climbing_type!
    climbing_types = crag_routes.select(:climbing_type).distinct&.pluck(:climbing_type)

    self.sport_climbing = climbing_types.include?("sport_climbing")
    self.bouldering = climbing_types.include?("bouldering")
    self.multi_pitch = climbing_types.include?("multi_pitch")
    self.trad_climbing = climbing_types.include?("trad_climbing")
    self.aid_climbing = climbing_types.include?("aid_climbing")
    self.deep_water = climbing_types.include?("deep_water")
    self.via_ferrata = climbing_types.include?("via_ferrata")

    save
  end

  def cover_attachment_object
    if photo_id.present?
      attachment_object(photo.picture, "Crag_cover")
    else
      attachment_object(static_map, "Crag_cover")
    end
  end

  def app_path
    "/crags/#{id}/#{slug_name}"
  end

  def summary_to_json
    Rails.cache.fetch("#{cache_key_with_version}/summary_crag", expires_in: 28.days) do
      {
        id: id,
        name: name,
        slug_name: slug_name,
        app_path: app_path,
        grade_protection_level: grade_protection_level,
        rain: rain,
        sun: sun,
        sport_climbing: sport_climbing,
        bouldering: bouldering,
        multi_pitch: multi_pitch,
        trad_climbing: trad_climbing,
        aid_climbing: aid_climbing,
        deep_water: deep_water,
        via_ferrata: via_ferrata,
        climbing_types: climbing_types,
        north: north,
        north_east: north_east,
        east: east,
        south_east: south_east,
        south: south,
        south_west: south_west,
        west: west,
        north_west: north_west,
        orientations: orientations,
        summer: summer,
        autumn: autumn,
        winter: winter,
        spring: spring,
        seasons: seasons,
        latitude: latitude,
        longitude: longitude,
        elevation: elevation,
        code_country: code_country,
        country: country,
        city: city,
        region: region,
        rocks: rocks,
        crag_routes_count: crag_routes_count,
        follows_count: follows_count,
        ascents_count: ascents_count,
        ascent_users_count: ascent_users_count,
        photo: {
          id: photo&.id,
          attachments: {
            picture: attachment_object(photo&.picture, "Crag_picture")
          }
        },
        attachments: {
          static_map: attachment_object(static_map),
          static_map_banner: attachment_object(static_map_banner),
          cover: cover_attachment_object
        },
        approaches: {
          min_time: min_approach_time,
          max_time: max_approach_time
        },
        routes_figures: {
          route_count: crag_routes_count,
          grade: {
            min_value: min_grade_value,
            max_value: max_grade_value,
            max_text: max_grade_text,
            min_text: min_grade_text
          }
        }
      }
    end
  end

  def detail_to_json
    summary_to_json.merge(
      {
        comment_count: comments_count,
        link_count: links.count,
        park_count: parks.count,
        alert_count: alerts.count,
        video_count: videos_count,
        photo_count: photos_count,
        versions_count: versions.count,
        articles_count: articles_count,
        all_photos_count: all_photos_count,
        all_videos_count: all_videos_count,
        guide_books: {
          web_count: guide_book_webs.count,
          pdf_count: guide_book_pdfs.count,
          paper_count: guide_book_papers.count
        },
        creator: user&.summary_to_json,
        sectors: crag_sectors.map { |sector| { id: sector.id, name: sector.name, app_path: sector.app_path } },
        areas: areas.map { |area| { id: area.id, name: area.name, slug_name: area.slug_name, app_path: area.app_path } },
        history: {
          created_at: created_at,
          updated_at: updated_at
        }
      }
    )
  end

  def to_geo_json(minimalistic: false)
    Rails.cache.fetch("#{cache_key_with_version}/#{'minimalistic_' if minimalistic}geo_json_crag", expires_in: 28.days) do
      features = {
        type: "Feature",
        properties: {
          type: "Crag",
          id: id,
          name: name,
          icon: "crag-marker-#{climbing_key}"
        },
        geometry: { type: "Point", coordinates: [ Float(longitude), Float(latitude), 0.0 ] }
      }
      unless minimalistic
        features[:properties].merge!(
          {
            name: name,
            slug_name: slug_name,
            climbing_key: climbing_key,
            localization: "#{city}, #{region}",
            sport_climbing: sport_climbing,
            bouldering: bouldering,
            multi_pitch: multi_pitch,
            trad_climbing: trad_climbing,
            aid_climbing: aid_climbing,
            deep_water: deep_water,
            via_ferrata: via_ferrata,
            climbing_types: climbing_types,
            route_count: crag_routes_count,
            grade_min_value: min_grade_value,
            grade_max_value: max_grade_value,
            grade_max_text: max_grade_text,
            grade_min_text: min_grade_text
          }
        )
      end
      features
    end
  end

  def historize_approach_times
    approaches_from_park = approaches.where(from_park: true)
    return if approaches_from_park.none?

    min_time = nil
    max_time = nil
    approaches_from_park.find_each do |approach|
      next if approach.walking_time.blank?

      min_time = approach.walking_time if min_time.nil? || approach.walking_time < min_time
      max_time = approach.walking_time if max_time.nil? || approach.walking_time > max_time
    end
    update min_approach_time: min_time, max_approach_time: max_time
  end

  def update_ascents_count!
    self.ascent_users_count = AscentCragRoute.select("COUNT(DISTINCT ascents.user_id) AS count")
                                             .joins(:crag_route)
                                             .find_by(
                                               crag_routes: { crag_id: id },
                                               ascents: { ascent_status: AscentStatus::FIRST_TOP_LIST }
                                             )[:count]
    self.ascents_count = AscentCragRoute.select("COUNT(*) AS count")
                                        .joins(:crag_route)
                                        .find_by(
                                          crag_routes: { crag_id: id },
                                          ascents: { ascent_status: AscentStatus::FIRST_TOP_LIST }
                                        )[:count]
    save
  end

  def publication_push!(publishable_subject = :create)
    Publication.create(
      publishable_id: id,
      publishable_type: "Crag",
      publishable_subject: publishable_subject,
      published_at: created_at,
      last_updated_at: created_at,
      generated: true,
      author_id: user_id
    )
  end

  private

  def validate_rocks
    self.rocks ||= []
    return if rocks&.count&.zero?

    rocks.each do |rock|
      errors.add(:rocks, I18n.t("activerecord.errors.messages.inclusion")) if Rock::LIST.exclude? rock
    end
  end

  def update_routes_location
    return unless saved_change_to_latitude? || saved_change_to_longitude?

    crag_routes.each(&:set_location!)
  end

  def historize_around_towns
    if saved_change_to_latitude? ||
       saved_change_to_longitude? ||
       saved_change_to_name? ||
       saved_change_to_crag_routes_count? ||
       saved_change_to_sport_climbing? ||
       saved_change_to_bouldering? ||
       saved_change_to_multi_pitch? ||
       saved_change_to_trad_climbing? ||
       saved_change_to_aid_climbing? ||
       saved_change_to_deep_water? ||
       saved_change_to_via_ferrata? ||
       saved_change_to_summer? ||
       saved_change_to_autumn? ||
       saved_change_to_winter? ||
       saved_change_to_spring? ||
       saved_change_to_north? ||
       saved_change_to_north_east? ||
       saved_change_to_east? ||
       saved_change_to_south_east? ||
       saved_change_to_south? ||
       saved_change_to_south_west? ||
       saved_change_to_west? ||
       saved_change_to_north_west? ||
       saved_change_to_crag_routes_count? ||
       saved_change_to_min_approach_time? ||
       saved_change_to_max_approach_time?
      HistorizeTownsAroundJob.set(wait: 1.hour).perform_later(latitude.to_f, longitude.to_f, Time.current)
    end
  end

  def historize_static_map
    return unless saved_change_to_latitude? || saved_change_to_longitude?

    HistorizeCragStaticMapJob.perform_later id
  end
end
