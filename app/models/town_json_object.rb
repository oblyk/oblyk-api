# frozen_string_literal: true

class TownJsonObject < ApplicationRecord
  belongs_to :town

  # `version_date` is stored to the second, unlike `updated_at`
  def outdated?
    version_date < town.updated_at.change(usec: 0)
  end
end
