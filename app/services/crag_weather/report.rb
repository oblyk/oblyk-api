# frozen_string_literal: true

module CragWeather
  # Weather report of a crag or a crag sector: one summary per checked face,
  # plus the best one (see ranking_key) with its hourly detail. rain and sun are not scored,
  # only passed through for display.
  module Report
    module_function

    # @param [CragWeather::Forecast] forecast
    # @param [Array<Symbol>] orientations checked faces (Orientation::ALL values)
    # @param [Array<String>, nil] rocks values of Rock::LIST
    # @param [Time] now
    # @param [String, nil] rain protected | exposed
    # @param [String, nil] sun sunny_all_day | shady | sunny_afternoon | sunny_morning
    # @param [Integer] horizon_hours
    # @return [Hash]
    def build(forecast, orientations:, rocks:, now:, rain: nil, sun: nil, horizon_hours: Summary::HORIZON_HOURS)
      rock_class = RockClass.from_rocks(rocks)
      checked = Orientation::ALL.select { |orientation| orientations.include?(orientation) }
      scoring = { rock_class: rock_class, now: now, horizon_hours: horizon_hours }

      faces = checked.map { |orientation| Summary.for_face(forecast, orientation: orientation, **scoring) }
      best_index = faces.each_index.max_by { |index| ranking_key(faces[index], index) }
      best_orientation = best_index && checked[best_index]
      best = best_index ? faces[best_index] : Summary.for_face(forecast, orientation: nil, **scoring)
      days = Summary.days(Summary.score_slots(forecast, orientation: best_orientation, **scoring))

      {
        rock_class: rock_class.to_s,
        check_dryness: rock_class == RockClass::FAST_RESERVED,
        rain: rain,
        sun: sun,
        timezone: forecast.timezone,
        timezone_abbreviation: forecast.timezone_abbreviation,
        utc_offset_seconds: forecast.utc_offset_seconds,
        horizon_hours: horizon_hours,
        best: rounded(best).merge(days: days),
        faces: faces.map { |face| rounded(face) }
      }
    end

    # Most good hours first, then the best mean score, then the best score,
    # then the first face in Orientation::ALL order. Faces without score come last.
    #
    # @return [Array] comparable key, the greatest one is the best face
    def ranking_key(face, index)
      [ face[:good_hours], face[:mean_score] || -Float::INFINITY, face[:score] || -Float::INFINITY, -index ]
    end

    def rounded(face)
      face.merge(score: face[:score]&.round(2), mean_score: face[:mean_score]&.round(2))
    end
  end
end
