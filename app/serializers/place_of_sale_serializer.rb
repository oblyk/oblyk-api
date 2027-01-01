# frozen_string_literal: true

class PlaceOfSaleSerializer < BaseSerializer
  belongs_to :user

  attributes :id,
             :name,
             :url,
             :description,
             :latitude,
             :longitude,
             :code_country,
             :country,
             :postal_code,
             :city,
             :region,
             :address,
             :guide_book_paper_id

  attribute :history do |object|
    {
      created_at: object.created_at,
      updated_at: object.updated_at
    }
  end
end
