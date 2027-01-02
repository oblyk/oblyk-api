# frozen_string_literal: true

module Api
  module V1
    class OrganizationsController < ApiController
      before_action :protected_by_session
      rate_limit to: 10, within: 1.hour, by: -> { @current_user.id }, with: :too_many_requests, name: "create-organization", only: :create
      before_action :set_organization, except: %i[create index]
      before_action :protected_by_owner, except: %i[create index]

      def index
        organizations = Current.user.organizations
        render json: organizations.map(&:summary_to_json), status: :ok
      end

      def show
        render json: @organization.detail_to_json, status: :ok
      end

      def api_access_token
        render json: { api_access_token: @organization.api_access_token }, status: :ok
      end

      def create
        @organization = Organization.new organization_params
        @organization.organization_users << OrganizationUser.new(user: Current.user)
        if save_within_user_limit
          render json: @organization.detail_to_json, status: :ok
        else
          render json: { error: @organization.errors }, status: :unprocessable_content
        end
      end

      def refresh_api_access_token
        @organization.refresh_api_access_token!
        render json: { api_access_token: @organization.api_access_token }, status: :ok
      end

      def update
        if @organization.update(organization_params)
          render json: @organization.detail_to_json, status: :ok
        else
          render json: { error: @organization.errors }, status: :unprocessable_content
        end
      end

      def destroy
        @organization.destroy
        head :no_content
      end

      private

      # Each organization has its own API key: without a limit, a user could multiply the keys.
      # The lock prevents simultaneous requests from exceeding the limit.
      def save_within_user_limit
        Current.user.with_lock do
          if Current.user.organizations.count >= Organization::MAX_PER_USER
            @organization.errors.add(:base, "too_many_organizations")
            next false
          end

          @organization.save
        end
      end

      def set_organization
        @organization = Organization.find params[:id]
      end

      def protected_by_owner
        forbidden unless @organization.users.include?(Current.user)
      end

      def organization_params
        params.require(:organization).permit(
          :name,
          :api_usage_type,
          :phone,
          :email,
          :address,
          :city,
          :zipcode,
          :website,
          :website,
          :company_registration_number
        )
      end
    end
  end
end
