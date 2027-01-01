# frozen_string_literal: true

class HistorizeTownJob < ApplicationJob
  queue_as :low

  # Two jobs may create the first version of a town at the same time: the retry updates the existing row
  retry_on ActiveRecord::RecordNotUnique

  def perform(town_id)
    town = Town.find town_id
    town.historize!
  end
end
