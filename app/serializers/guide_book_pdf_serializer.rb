# frozen_string_literal: true

class GuideBookPdfSerializer < BaseSerializer
  belongs_to :user
  belongs_to :crag

  attributes :id,
             :name,
             :app_path,
             :description,
             :author,
             :publication_year,
             :pdf_url

  attribute :history do |object|
    {
      created_at: object.created_at,
      updated_at: object.updated_at
    }
  end
end
