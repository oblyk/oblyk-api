# frozen_string_literal: true

class SprayWallPipelineJob < ApplicationJob
  queue_as :default
  sidekiq_options retry: false

  # Larger pictures are reduced before being sent to the AI (Roboflow refuses too big payloads / images)
  AI_PICTURE_MAX_SIZE = 4096

  def perform(pipeline_id)
    pipeline = SprayWallPipeline.find pipeline_id
    ai_service = pipeline.outline_holds_ai_service

    return unless ai_service
    return if pipeline.canceled?
    return pipeline.failed! unless pipeline.spray_wall.picture.attached?

    pipeline.status = "ai_running"
    pipeline.save
    image, image_dimensions = ai_picture(pipeline.spray_wall.picture.download)
    response = ai_service.service.outline_holds(image, **progress_callbacks(pipeline))
    if response
      pipeline.body = response
      pipeline.status = "holds_creating"
      pipeline.save
      pipeline.create_holds_from_contours_json!(**image_dimensions)
    else
      pipeline.failed!
    end
  rescue StandardError
    # No retry: never leave a pipeline "running" forever, then let the error be reported
    pipeline&.failed!
    raise
  end

  private

  # The AI service reports its progress tile by tile, broadcast to the front for a progress bar
  def progress_callbacks(pipeline)
    {
      on_tiles: lambda do |count|
        pipeline.tiles_count = count
        pipeline.tiles_processed_count = 0
        pipeline.save
      end,
      on_tile_done: lambda do
        pipeline.increment!(:tiles_processed_count)
        pipeline.broadcast
      end
    }
  end

  # Returns the image to send to the AI and its dimensions (empty when the original picture is sent as is)
  def ai_picture(picture)
    header = Vips::Image.new_from_buffer(picture, "")
    return [ picture, {} ] if [ header.width, header.height ].max <= AI_PICTURE_MAX_SIZE

    # thumbnail_buffer keeps the aspect ratio and uses shrink-on-load: the full picture is never decoded in memory
    thumbnail = Vips::Image.thumbnail_buffer(picture, AI_PICTURE_MAX_SIZE, height: AI_PICTURE_MAX_SIZE, size: :down)
    [ thumbnail.jpegsave_buffer(Q: 90, strip: true), { image_width: thumbnail.width, image_height: thumbnail.height } ]
  end
end
