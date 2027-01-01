# frozen_string_literal: true

class AreaSerializer < BaseSerializer
  include AttachmentsSerializerHelper

  has_many :crags, lazy_load_data: true
  belongs_to :user

  attributes :id,
             :name,
             :slug_name,
             :app_path,
             :comments_count

  attribute :history do |object|
    {
      created_at: object.created_at,
      updated_at: object.updated_at
    }
  end

  # Attribute and not a relationship, as for the crags (see CragSerializer)
  attribute :photo, if: proc { |_object, params| params[:with_photo] == true } do |object|
    {
      id: object.photo&.id,
      illustrable_type: object.photo&.illustrable_type,
      illustrable_name: object.photo&.illustrable&.rich_name,
      attachments: {
        picture: object.attachment_object(object.photo&.picture, "Area_picture")
      }
    }
  end

  attribute :crags_count, if: proc { |_object, params| with_details?(params, :Area) } do |object|
    object.crags.count
  end

  attribute :crag_routes_count, if: proc { |_object, params| with_details?(params, :Area) } do |object|
    object.crag_routes_count
  end

  attribute :area_crags, if: proc { |_object, params| with_details?(params, :Area) } do |object|
    # A deleted crag (soft delete) keeps its area_crag
    object.area_crags.includes(:crag).select(&:crag).map do |area_crag|
      { id: area_crag.id, crag: { id: area_crag.crag.id, name: area_crag.crag.name } }
    end
  end

  attribute :routes_figures, if: proc { |_object, params| with_details?(params, :Area) } do |object|
    easiest = object.easiest_route
    hardest = object.hardest_route
    {
      routes_count: object.crag_routes_count,
      grade: {
        min_value: easiest&.min_grade_value,
        min_text: easiest&.min_grade_text,
        max_value: hardest&.max_grade_value,
        max_text: hardest&.max_grade_text
      }
    }
  end

  def self.avatar_attachment(object)
    object.attachment_object(object.photo&.picture, "Area_picture")
  end
end
