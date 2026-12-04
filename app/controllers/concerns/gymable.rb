# frozen_string_literal: true

module Gymable
  extend ActiveSupport::Concern
  include GymRolesVerification

  included do
    before_action :protected_by_session
    before_action :set_gym
    before_action :protected_by_gym_administrator
  end

  private

  def set_gym
    @gym = Gym.find params[:gym_id]
  end

  def protected_by_gym_administrator
    return if @current_user.super_admin

    forbidden unless gym_team_user?
  end

  def protected_by_subscribed_plan
    return if @gym.subscribed_plan?

    render json: {
      error: "This feature requires a subscribed plan",
      code_error: "subscribed_plan_required",
      need: {
        gym_name: @gym.name,
        plans: Gym::SUBSCRIBED_PLAN_LIST
      }
    }, status: :forbidden
  end
end
