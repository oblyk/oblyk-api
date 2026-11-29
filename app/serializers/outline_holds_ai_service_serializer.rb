# frozen_string_literal: true

class OutlineHoldsAiServiceSerializer < BaseSerializer
  attributes :id,
             :name,
             :description,
             :order,
             :version,
             :experimental
end
