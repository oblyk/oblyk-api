# frozen_string_literal: true

module CragWeather
  # Every threshold and weight of the additive score model.
  # Recalibrate here, never inline in the scoring code.
  #
  # Scale: [0, 10]. BASE = 6 (neutral conditions, before bonuses/penalties).
  # Levels: score >= THRESHOLD_GOOD -> good, >= THRESHOLD_OK -> ok, otherwise bad.
  module ScoreWeights
    BASE = 6.0

    # Thresholds
    MIN_TEMP = 2.0         # °C before the orientation adjustment; dry cold only bites close to 0°C
    MIN_WIND_DRYING = 15.0 # km/h, facing wind strong enough to actively dry the wall
    MAX_PRECIP = 0.5       # mm/h, above this the slot is considered rainy

    # Active precipitation (per mm/h)
    PRECIP_ACTIVE_PER_MM = -2.5

    # Precipitation probability
    PRECIP_PROB_HIGH = -3.0
    PRECIP_PROB_HIGH_THRESHOLD = 70.0
    PRECIP_PROB_WARN = -2.0
    PRECIP_PROB_WARN_THRESHOLD = 40.0

    # Recent rain, per mm accumulated over the rock lookback window.
    # Fast drying rock (granite, gneiss...) gets a soft penalty over 6 hours,
    # slow drying rock (limestone, conglomerate...) a severe one over 24 hours.
    RECENT_RAIN_PER_MM_FAST = -0.5
    RECENT_RAIN_PER_MM_SLOW = -1.5
    RECENT_RAIN_LOOKBACK_FAST = 6 # hours
    RECENT_RAIN_LOOKBACK_SLOW = 24 # hours

    # "Make sure it is dry" reserve for fast drying rock that is fragile or
    # slippery when damp (sandstone, schist, slate, basalt, silex): applied when
    # any rain fell in the last 24 hours, on top of the fast rock penalty.
    # Kept small on purpose (same magnitude as WMO_CLEAR_BONUS): it must rank
    # such a wall below a granite one after rain without ever turning a dry
    # day into a bad one. To be calibrated against field feedback.
    FAST_RESERVED_PENALTY = -0.5

    # Wind exposure multiplier applied to the recent rain penalty
    # (0 = strong facing wind -> active drying -> no recent rain penalty)
    EXPOSURE_SHELTERED = 1.00
    EXPOSURE_SIDE = 0.75
    EXPOSURE_EXPOSED_WEAK = 0.50
    EXPOSURE_EXPOSED_STRONG = 0.00

    # Effective temperature, per degree below the threshold. Small residual
    # penalty: dry cold is not an issue for climbing (better friction).
    TEMP_COLD_PER_DEG = 0.5

    # Drying wind bonus (exposed face + wind >= MIN_WIND_DRYING)
    WIND_DRYING_BONUS = 1.0

    # Strong wind (discomfort / safety)
    WIND_STRONG_PENALTY = -1.5
    WIND_STRONG_THRESHOLD = 60.0 # km/h

    # Clear sky bonus (WMO codes 0 and 1)
    WMO_CLEAR_BONUS = 0.5

    # "Excellent conditions" bonuses, only on a clean slot: no penalty
    # triggered and no recent rain. BASE + clear + dry + ideal temperature
    # = 10.0 exactly, without depending on the drying wind (which saturates
    # through the [0, 10] clamp).
    DRY_STREAK_BONUS = 2.0 # 0 mm over the rock lookback window
    TEMP_IDEAL_BONUS = 1.5 # optimal friction
    TEMP_IDEAL_MIN = 5.0   # °C, band shifted by the orientation adjustment
    TEMP_IDEAL_MAX = 18.0  # °C

    # WMO category penalties (applied once, not cumulative)
    WMO_STORM_PENALTY = -6.0
    WMO_SNOW_PENALTY = -4.0
    WMO_HEAVY_RAIN_PENALTY = -3.0

    # Level thresholds
    THRESHOLD_GOOD = 7.0
    THRESHOLD_OK = 4.0

    SCORE_MIN = 0.0
    SCORE_MAX = 10.0
  end
end
