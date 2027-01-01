# frozen_string_literal: true

class Word < ApplicationRecord
  include StripTagable
  include Slugable
  include MeiliSearch::Rails

  meilisearch synchronous: Rails.env.test? do
    attribute %i[name definition]
    searchable_attributes %i[name definition]
  end

  has_paper_trail only: %i[name definition], if: proc { |_obj| ENV["PAPER_TRAIL"] == "true" }

  has_one_attached :picture
  belongs_to :user, optional: true
  has_many :reports, as: :reportable

  validates :name, :definition, presence: true

  default_scope { order(:name) }

  def app_path
    "/words/#{id}/#{slug_name}"
  end

  private

  def search_indexes
    [ { value: name, column_names: %i[name] } ]
  end
end
