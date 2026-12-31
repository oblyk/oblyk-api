# frozen_string_literal: true

module CragWeather
  # Wall orientations, named after the boolean columns of crags and crag_sectors.
  module Orientation
    # Degrees the wall faces (0 = north, 90 = east...)
    DEGREES = {
      north: 0.0,
      north_east: 45.0,
      east: 90.0,
      south_east: 135.0,
      south: 180.0,
      south_west: 225.0,
      west: 270.0,
      north_west: 315.0
    }.freeze

    ALL = DEGREES.keys.freeze

    # Adjustment applied to the temperature thresholds (not to the measured
    # temperature): a north face is colder (threshold raised), a south face warmer.
    TEMP_ADJUST = {
      north: 4.0,
      north_east: 3.0,
      north_west: 2.0,
      east: 0.0,
      west: 0.0,
      south_east: -1.0,
      south: -2.0,
      south_west: -2.0
    }.freeze

    EXPOSED = :exposed
    SIDE = :side
    SHELTERED = :sheltered

    module_function

    # @param [Object] record anything answering the eight orientation booleans (Crag, CragSector)
    # @return [Array<Symbol>] checked orientations, in ALL order
    def from_record(record)
      ALL.select { |orientation| record.public_send(orientation) }
    end

    # Exposure of a wall to a wind coming from wind_direction (meteorological degrees).
    def wind_exposure(wind_direction, orientation)
      diff = (wind_direction - DEGREES.fetch(orientation)).abs % 360.0
      diff = 360.0 - diff if diff > 180.0
      if diff <= 60.0
        EXPOSED
      elsif diff <= 120.0
        SIDE
      else
        SHELTERED
      end
    end
  end
end
