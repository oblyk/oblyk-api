# frozen_string_literal: true

class SprayWallPipeline < ApplicationRecord
  belongs_to :spray_wall
  belongs_to :outline_holds_ai_service

  before_validation :set_status

  after_save :broadcast

  validates :status, inclusion: { in: %w[initialised queuing ai_running holds_creating completed failed cancelled] }

  def run!
    self.status = "queuing"
    self.start_at = Time.zone.now
    save
    SprayWallPipelineJob.set(wait: 1.second).perform_later(self.id)
  end

  def run?
    %w[completed failed cancelled].exclude? status
  end

  # image_width / image_height: size of the image sent to the AI (it can be a reduced copy of the picture),
  # contour vertices are in pixels of that image
  # Holds are validated one by one (invalid contours are skipped), then inserted with a single query:
  # the spray wall counter is updated and the new holds are broadcast once, in one message
  def create_holds_from_contours_json!(image_width: spray_wall.picture_width, image_height: spray_wall.picture_height)
    holds = body["contours_json"].filter_map do |contour_json|
      points = contour_json["vertices"].map do |xy|
        [ xy["x"].to_f / image_width, xy["y"].to_f / image_height ]
      end
      hold = SprayWallHold.new(spray_wall: spray_wall, points: points, confidence: contour_json["confidence"], source: "ai_segmentation")
      hold if hold.valid?
    end

    created_holds = []
    transaction do
      if holds.any?
        last_id = SprayWallHold.unscoped.maximum(:id) || 0
        SprayWallHold.insert_all!(holds.map { |hold| hold.attributes.except("id", "created_at", "updated_at") })
        created_holds = spray_wall.spray_wall_holds.where(source: "ai_segmentation").where("spray_wall_holds.id > ?", last_id).to_a
        SprayWall.update_counters(spray_wall_id, spray_wall_holds_count: created_holds.size, touch: true)
      end
      self.detected_holds_count = body["contours_json"].size
      self.end_at = Time.zone.now
      self.status = "completed"
      save!
    end
    SprayWallHold.broadcast_collection(spray_wall_id, created_holds)
  end

  def failed!
    self.status = "failed"
    self.end_at = Time.zone.now
    save
  end

  def canceled?
    status == "cancelled"
  end

  def broadcast
    data = SprayWallPipelineSerializer.new(self).serializable_hash
    ActionCable.server.broadcast "spray_wall_#{spray_wall_id}.spray_wall_pipeline", data
  end

  private

  def set_status
    self.status ||= "initialised"
  end
end
