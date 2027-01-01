# frozen_string_literal: true

class Department < ApplicationRecord
  include RouteFigurable
  include AttachmentResizable

  belongs_to :country
  has_many :towns
  has_many :crags
  has_many :gyms
  has_many :crag_routes, through: :crags

  def app_path
    "/escalade-en/france/#{department_number}/#{slug_name}"
  end

  def town_list
    towns.order(:name).map { |town| { name: town.name, slug_name: town.slug_name, zipcode: town.zipcode } }
  end

  # Latest editions of the guide books covering the crags of the department
  def guide_book_papers
    guide_book_paper_crags = GuideBookPaperCrag.where(crag_id: crags.select(:id))

    GuideBookPaper.select(%i[id slug_name name author])
                  .includes(cover_attachment: :blob)
                  .where(id: guide_book_paper_crags.select(:guide_book_paper_id), next_guide_book_paper_id: nil)
                  .order(publication_year: :desc, id: :desc)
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

  def figures
    {
      crags: {
        count: {
          all: crags.count,
          types: {
            sport_climbing: crags.where(sport_climbing: true).count,
            bouldering: crags.where(bouldering: true).count,
            multi_pitch: crags.where(multi_pitch: true).count,
            trad_climbing: crags.where(trad_climbing: true).count,
            aid_climbing: crags.where(aid_climbing: true).count,
            deep_water: crags.where(deep_water: true).count,
            via_ferrata: crags.where(via_ferrata: true).count
          }
        }
      },
      crag_routes: {
        count: {
          all: crag_routes.count
        },
        hardest_sport_climbing: hardest_crag_route("sport_climbing"),
        hardest_bouldering: hardest_crag_route("bouldering")
      },
      gyms: {
        count: {
          all: gyms.count
        }
      }
    }
  end

  def to_geo_json
    {
      type: "Feature",
      properties: {
        type: "Department",
        id: id,
        name: name,
        slug_name: slug_name,
        department_number: department_number,
        country_code: country.code_country,
        country_slug_name: country.slug_name
      },
      geometry: { type: "Polygon", coordinates: geo_polygon }
    }
  end

  private

  def hardest_crag_route(climbing_type)
    crag_route = crag_routes.select("crag_routes.*, crags.name AS crag_name, crags.slug_name AS crag_slug_name")
                            .where(climbing_type: climbing_type)
                            .order(max_grade_value: :desc, id: :asc)
                            .first
    crag_route_json(crag_route) if crag_route
  end
end
