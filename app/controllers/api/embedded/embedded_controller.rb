# frozen_string_literal: true

module Api
  module Embedded
    class EmbeddedController < ApplicationController
      include SingleValueParams

      before_action :verify_single_value_params
    end
  end
end
