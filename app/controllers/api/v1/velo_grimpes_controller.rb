# frozen_string_literal: true

module Api
  module V1
    class VeloGrimpesController < ApiController
      VELO_GRIMPE_OBLYK_GET_ID_URL = "https://velogrimpe.fr/api/public/oblyk-get-id.php"

      def oblyk_get_id
        velo_grimpe_response = VeloGrimpeApi.oblyk_get_id(params[:crag_id].to_i)
        if velo_grimpe_response
          render json: velo_grimpe_response, status: :ok
        else
          render status: :bad_gateway
        end
      end
    end
  end
end
