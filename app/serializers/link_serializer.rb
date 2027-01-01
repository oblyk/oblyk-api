# frozen_string_literal: true

class LinkSerializer < BaseSerializer
  belongs_to :user

  attributes :id,
             :name,
             :app_path,
             :url,
             :description

  attribute :history do |object|
    {
      created_at: object.created_at,
      updated_at: object.updated_at
    }
  end
end
