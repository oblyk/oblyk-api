# frozen_string_literal: true

module Api
  module V1
    class CountriesController < ApiController
      before_action :set_countries, only: %i[show geo_json route_figures]

      def index
        render json: serializer(CountrySerializer, Country.all), status: :ok
      end

      def show
        render json: serializer(CountrySerializer, @country), status: :ok
      end

      def route_figures
        render json: @country.route_figures, status: :ok
      end

      def geo_json
        features = []

        # Departments
        @country.departments.find_each do |department|
          features << department.to_geo_json if department.geo_polygon
        end

        render json: {
          type: "FeatureCollection",
          crs: {
            type: "name",
            properties: {
              name: "urn"
            }
          },
          features: features
        }, status: :ok
      end

      private

      def set_countries
        @country = Country.find_by code_country: params[:id]

        head :not_found unless @country
      end
    end
  end
end
