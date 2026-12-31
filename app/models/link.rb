# frozen_string_literal: true

class Link < ApplicationRecord
  include StripTagable
  include WebUrlValidatable

  belongs_to :user, optional: true
  belongs_to :linkable, polymorphic: true
  has_many :reports, as: :reportable

  validates :name, :url, presence: true
  validates_web_url :url
  validates :linkable_type, inclusion: { in: %w[Crag CragSector CragRoute GuideBookPaper Area].freeze }

  def app_path
    "/links/#{id}"
  end

  def summary_to_json
    detail_to_json
  end

  def detail_to_json
    {
      id: id,
      name: name,
      app_path: app_path,
      url: url,
      description: description,
      user: user&.summary_to_json(with_avatar: false),
      history: {
        created_at: created_at,
        updated_at: updated_at
      }
    }
  end
end
