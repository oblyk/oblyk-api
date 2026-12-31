# frozen_string_literal: true

module CragWeather
  # Drying class of a crag, derived from its rocks (values of Rock::LIST).
  #
  # - fast: dries within a few hours (6 h lookback, soft recent rain penalty)
  # - fast_reserved: dries like fast, but is fragile or slippery when damp,
  #   so a small extra penalty applies after rain (ScoreWeights::FAST_RESERVED_PENALTY)
  # - slow: may seep for a day or more (24 h lookback, severe recent rain penalty)
  module RockClass
    FAST = :fast
    FAST_RESERVED = :fast_reserved
    SLOW = :slow

    # From best to worst: with several rocks, the worst one wins.
    RANKING = [ FAST, FAST_RESERVED, SLOW ].freeze

    BY_ROCK = {
      "granite" => FAST,
      "gneiss" => FAST,
      "migmatite" => FAST,
      "gabbro" => FAST,
      "quartzite" => FAST,
      "rhyolite" => FAST,
      "andesite" => FAST,
      "phonolite" => FAST,
      "sandstone" => FAST_RESERVED,
      "slate" => FAST_RESERVED,
      "schist" => FAST_RESERVED,
      "basalt" => FAST_RESERVED,
      "silex" => FAST_RESERVED,
      "limestone" => SLOW,
      "conglomerate" => SLOW,
      "molasses" => SLOW,
      "serpentinite" => SLOW
      # "resin" (artificial holds) says nothing about drying: ignored on purpose
    }.freeze

    module_function

    # @param [Array<String>, nil] rocks
    # @return [Symbol] the worst class among known rocks, SLOW when none is known
    def from_rocks(rocks)
      classes = Array(rocks).filter_map { |rock| BY_ROCK[rock.to_s] }
      return SLOW if classes.empty?

      classes.max_by { |rock_class| RANKING.index(rock_class) }
    end

    def recent_rain_per_mm(rock_class)
      rock_class == SLOW ? ScoreWeights::RECENT_RAIN_PER_MM_SLOW : ScoreWeights::RECENT_RAIN_PER_MM_FAST
    end
  end
end
