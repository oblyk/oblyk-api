# frozen_string_literal: true

module Embedded
  class SprayWallRouteHoldSerializer < BaseSerializer
    belongs_to :spray_wall_hold, serializer: Embedded::SprayWallHoldSerializer

    attributes :id,
               :spray_wall_hold_id,
               :hold_type,
               :hold_usage,
               :hold_rule,
               :number
  end
end
