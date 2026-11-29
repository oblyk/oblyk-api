# frozen_string_literal: true

module Api
  module V1
    class OutlineHoldsAiServicesController < ApiController
      def index
        ai_services = OutlineHoldsAiService.where(archived_at: nil).order(:order, version: :desc)
        render json: serializer(OutlineHoldsAiServiceSerializer, ai_services), status: :ok
      end
    end
  end
end
