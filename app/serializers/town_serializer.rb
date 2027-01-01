# frozen_string_literal: true

class TownSerializer < BaseSerializer
  belongs_to :department

  attributes :id,
             :name,
             :app_path,
             :slug_name,
             :latitude,
             :longitude,
             :population,
             :town_code,
             :zipcode,
             :department_id

  # `params[:around]`: result of Town#around, usually read from TownJsonObject
  %i[dist crags gyms guide_book_papers].each do |key|
    attribute key, if: proc { |_object, params| params[:around].present? } do |_object, params|
      params[:around][key] || params[:around][key.to_s] # string keys once stored
    end
  end

  attribute :date_version, if: proc { |_object, params| params[:around].present? } do |_object, params|
    params[:date_version]
  end

  attribute :history do |object|
    {
      created_at: object.created_at,
      updated_at: object.updated_at
    }
  end
end
