# frozen_string_literal: true

class OutlineHoldsAiService < ApplicationRecord
  has_many :spray_wall_pipelines

  encrypts :api_key

  validates :api_key, :name, :description, :end_point, :order, :version, presence: true
  validates :service_class, inclusion: { in: %w[RoboflowApi] }

  def service
    RoboflowApi.new(api_key, end_point) if service_class == "RoboflowApi"
  end
end
