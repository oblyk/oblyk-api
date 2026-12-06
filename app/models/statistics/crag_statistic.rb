# frozen_string_literal: true

module Statistics
  class CragStatistic
    include RouteFigurable

    attr_accessor :crags

    def crag_routes
      CragRoute.where(crag_id: crags.pluck(:id))
    end

    def crag_with_levels(current_user: nil)
      loaded_crags = crags.includes(:user_crag_declaration).to_a
      levels_by_crag = CragRoute.where(crag_id: loaded_crags.map(&:id))
                                .where("crag_routes.max_grade_value > 0")
                                .group(:crag_id, :max_grade_value)
                                .count

      crag_with_levels = {}
      loaded_crags.each do |crag|
        crag_json = CragSerializer.new(crag, params: { current_user: current_user }).flat_hash
        crag_json[:id] = crag.id
        crag_with_levels["crag-#{crag.id}"] ||= { levels: {}, crag: crag_json }
      end

      levels_by_crag.each do |(crag_id, max_grade_value), count|
        crag_with_levels["crag-#{crag_id}"][:levels][max_grade_value] = { count: count }
      end
      crag_with_levels
    end
  end
end
