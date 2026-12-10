# frozen_string_literal: true

class OutlineHoldsAiService < ApplicationRecord
  has_many :spray_wall_pipelines

  encrypts :api_key

  SERVICE_CLASSES = %w[RoboflowApi RoboflowTiledApi].freeze

  validates :api_key, :name, :description, :end_point, :order, :version, presence: true
  validates :service_class, inclusion: { in: SERVICE_CLASSES }

  def service
    case service_class
    when "RoboflowApi" then RoboflowApi.new(api_key, end_point)
    when "RoboflowTiledApi" then RoboflowTiledApi.new(api_key, end_point)
    end
  end
end
