# frozen_string_literal: true

class SprayWallRouteHold < ApplicationRecord
  belongs_to :spray_wall_route
  belongs_to :spray_wall_hold, counter_cache: :spray_wall_route_holds_count

  before_validation :set_default

  validates :hold_type, presence: true, inclusion: { in: %w[start middle top] }
  validates :hold_usage, presence: true, inclusion: { in: %w[hand hand_or_foot foot] }
  validates :spray_wall_hold_id, uniqueness: { scope: :spray_wall_route_id }
  validate :hold_in_route_spray_wall
  validate :hold_must_be_active, on: :create

  private

  def hold_in_route_spray_wall
    return unless spray_wall_hold && spray_wall_route
    return if spray_wall_hold.spray_wall_id == spray_wall_route.spray_wall_id

    errors.add(:spray_wall_hold_id, "must_belong_to_route_spray_wall")
  end

  def hold_must_be_active
    return unless spray_wall_hold
    return if spray_wall_hold.active

    errors.add(:spray_wall_hold_id, "inactive_hold")
  end

  def set_default
    self.hold_type ||= "middle"
    self.hold_usage ||= "hand_or_foot"
  end
end
