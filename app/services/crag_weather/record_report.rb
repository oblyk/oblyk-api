# frozen_string_literal: true

module CragWeather
  # Weather report of a Crag or a CragSector. A sector falls back on its crag
  # for every value it leaves blank (location, elevation, faces, rain, sun);
  # rocks are only known at the crag level.
  module RecordReport
    module_function

    # @param [Crag, CragSector] record
    # @param [Time] now
    # @return [Hash, nil] the report, nil when Open-Meteo is unavailable
    def build(record, now: Time.current)
      crag = record.is_a?(CragSector) ? record.crag : record

      json = OpenMeteoApi.forecast(
        latitude: inherited(record, crag, :latitude).to_f,
        longitude: inherited(record, crag, :longitude).to_f,
        elevation: inherited(record, crag, :elevation)&.to_f
      )
      return if json.nil?

      orientations = Orientation.from_record(record)
      orientations = Orientation.from_record(crag) if orientations.empty?

      Report.build(
        Forecast.from_open_meteo(json),
        orientations: orientations,
        rocks: crag.rocks,
        now: now,
        rain: inherited(record, crag, :rain),
        sun: inherited(record, crag, :sun)
      ).merge(attribution: OpenMeteoApi::ATTRIBUTION)
    end

    def inherited(record, crag, attribute)
      record.public_send(attribute).presence || crag.public_send(attribute)
    end
  end
end
