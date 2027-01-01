# frozen_string_literal: true

class Town < ApplicationRecord
  include Geolocable
  include RouteFigurable
  include AttachmentResizable
  include MeiliSearch::Rails

  meilisearch synchronous: Rails.env.test? do
    attribute %i[name zipcode latitude longitude department_id]
    attribute :department_name do
      department&.name
    end
    attribute :country_id do
      department&.country_id
    end

    searchable_attributes %i[name zipcode department_name]
    filterable_attributes %i[latitude longitude department_id country_id]
    sortable_attributes %i[latitude longitude]
  end

  belongs_to :department
  has_one :country, through: :department
  has_many :town_json_objects

  MAX_DIST = 50

  attr_accessor :dist_around

  def app_path
    "/escalade-autour-de/#{slug_name}"
  end

  def default_dist
    if population <= 10_000
      10
    elsif population <= 25_000
      15
    elsif population <= 50_000
      20
    else
      30
    end
  end

  def crags
    Crag.includes(:crag_routes).geo_search(latitude, longitude, dist_around)
  end

  def crag_routes
    @crag_routes ||= CragRoute.where(crag_id: crags.pluck(:id).uniq)
  end

  def gyms
    Gym.geo_search(latitude, longitude, dist_around)
  end

  # Crags, gyms and guide books around the town: heavy, stored in TownJsonObject for the default distance
  def around(dist)
    self.dist_around = dist

    nearest_gym = nil
    nearest_gym_dist = nil

    around_gyms = gyms.select(%i[id slug_name name country city]).includes(logo_attachment: :blob).map do |gym|
      {
        id: gym.id,
        slug_name: gym.slug_name,
        name: gym.name,
        country: gym.country,
        city: gym.city,
        attachments: {
          logo: attachment_object(gym.logo)
        }
      }
    end

    if around_gyms.empty?
      first_nearest_gym = Gym.select(%i[id slug_name name country city latitude longitude])
                             .order(Arel.sql(Gym.sanitize_sql([ "ST_DISTANCE_SPHERE(POINT(gyms.longitude, gyms.latitude), POINT(?, ?))", longitude.to_f, latitude.to_f ])))
                             .first
      nearest_gym = {
        id: first_nearest_gym.id,
        slug_name: first_nearest_gym.slug_name,
        name: first_nearest_gym.name,
        country: first_nearest_gym.country,
        city: first_nearest_gym.city,
        attachments: {
          logo: attachment_object(first_nearest_gym.logo)
        }
      }
      nearest_gym_dist = GeoHelper.geo_range(latitude, longitude, first_nearest_gym.latitude, first_nearest_gym.longitude)
    end

    guide_book_papers = []
    nearest_crag = nil
    nearest_crag_dist = nil

    around_crags = Crag.geo_search(latitude, longitude, dist_around)

    climbing_types = {
      sport_climbing: 0,
      bouldering: 0,
      multi_pitch: 0,
      trad_climbing: 0,
      aid_climbing: 0,
      deep_water: 0,
      via_ferrata: 0
    }
    around_crags.each do |crag|
      climbing_types[:sport_climbing] += 1 if crag.sport_climbing
      climbing_types[:bouldering] += 1 if crag.bouldering
      climbing_types[:multi_pitch] += 1 if crag.multi_pitch
      climbing_types[:trad_climbing] += 1 if crag.trad_climbing
      climbing_types[:aid_climbing] += 1 if crag.aid_climbing
      climbing_types[:deep_water] += 1 if crag.deep_water
      climbing_types[:via_ferrata] += 1 if crag.via_ferrata
    end

    crag_statistic = ::Statistics::CragStatistic.new
    crag_statistic.crags = around_crags
    crag_with_levels = crag_statistic.crag_with_levels

    if around_crags.empty?
      first_nearest_crag = Crag.order(
        Arel.sql(Crag.sanitize_sql([ "ST_DISTANCE_SPHERE(POINT(crags.longitude, crags.latitude), POINT(?, ?))", longitude.to_f, latitude.to_f ]))
      ).first
      nearest_crag_dist = GeoHelper.geo_range(latitude, longitude, first_nearest_crag.latitude, first_nearest_crag.longitude)
      nearest_crag = {
        id: first_nearest_crag.id,
        name: first_nearest_crag.name,
        slug_name: first_nearest_crag.slug_name,
        country: first_nearest_crag.country,
        city: first_nearest_crag.city,
        photo: {
          attachments: {
            picture: attachment_object(first_nearest_crag.photo&.picture, "Crag_picture")
          }
        }
      }
    else
      guide_book_papers = GuideBookPaper.select(%i[id slug_name name author])
                                        .includes(:guide_book_paper_crags, cover_attachment: :blob)
                                        .where(guide_book_paper_crags: { crag_id: around_crags.map(&:id) })
                                        .map do |guide_book|
        {
          id: guide_book.id,
          slug_name: guide_book.slug_name,
          name: guide_book.name,
          author: guide_book.author,
          attachments: {
            cover: attachment_object(guide_book.cover)
          }
        }
      end
    end

    {
      dist: dist,
      crags: {
        nearest: nearest_crag,
        nearest_dist: nearest_crag_dist,
        crag_count_around: around_crags.size,
        crag_count_by_climbing_types: climbing_types,
        route_figures: around_crags.size.positive? ? route_figures : nil,
        crag_with_levels: crag_with_levels
      },
      gyms: {
        nearest: nearest_gym,
        nearest_dist: nearest_gym_dist,
        around: around_gyms
      },
      guide_book_papers: guide_book_papers
    }
  end

  # Last stored version, even if it is outdated: `historize!` keeps a single row per distance.
  # No ORDER BY: MySQL may load `json_object` in its sort buffer and fail with "Out of sort memory"
  def stored_around
    town_json_objects.find_by(dist: default_dist)
  end

  # The previous version stays readable while the new one is computed.
  # The date is the one of the beginning: a crag changed in the meantime must trigger a new version.
  def historize!
    historize_date = Time.current.change(usec: 0)
    dist = default_dist
    json_object = around(dist)

    transaction do
      touch(time: historize_date)
      town_json_object = TownJsonObject.find_or_initialize_by(town: self, dist: dist)
      town_json_object.update!(json_object: json_object, version_date: historize_date)
    end
  end

  # At most one job per hour and per town: these pages are mostly visited by robots
  def historize_later
    return unless Rails.cache.write("town-#{id}/historize_later", true, unless_exist: true, expires_in: 1.hour)

    HistorizeTownJob.perform_later(id)
  end
end
