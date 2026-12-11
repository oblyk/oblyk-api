# frozen_string_literal: true

module Embedded
  class SprayWallHoldSerializer < BaseSerializer
    attributes :id,
               :points,
               :cx,
               :cy,
               :area,
               :min_x,
               :min_y,
               :max_x,
               :max_y,
               :active,
               :hidden_hold
  end
end
