# frozen_string_literal: true

class SprayWallPipelineJob < ApplicationJob
  queue_as :default
  sidekiq_options retry: false

  def perform(pipeline_id)
    pipeline = SprayWallPipeline.find pipeline_id
    ai_service = pipeline.outline_holds_ai_service

    return unless ai_service
    return if pipeline.canceled?
    return pipeline.failed! unless pipeline.spray_wall.picture.attached?

    pipeline.status = "ai_running"
    pipeline.save
    response = ai_service.service.outline_holds(pipeline.spray_wall.picture.download)
    if response
      pipeline.body = response
      pipeline.status = "holds_creating"
      pipeline.save
      pipeline.create_holds_from_contours_json!
    else
      pipeline.failed!
    end
  rescue StandardError
    # No retry: never leave a pipeline "running" forever, then let the error be reported
    pipeline&.failed!
    raise
  end
end
