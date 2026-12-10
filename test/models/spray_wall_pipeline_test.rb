# frozen_string_literal: true

require "test_helper"

class SprayWallPipelineTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include ActionCable::TestHelper

  setup do
    @spray_wall = spray_walls(:my_spray_wall) # 1000 x 800 px
    @pipeline = spray_wall_pipelines(:completed_pipeline)
  end

  # Contour en pixels d'un carré de 100 x 80 px en haut à gauche de l'image
  def square_contour(x, y)
    {
      "vertices" => [
        { "x" => x, "y" => y },
        { "x" => x, "y" => y + 80 },
        { "x" => x + 100, "y" => y + 80 },
        { "x" => x + 100, "y" => y }
      ]
    }
  end

  test "fixture is valid" do
    assert_predicate @pipeline, :valid?
  end

  test "invalid without outline holds ai service" do
    @pipeline.outline_holds_ai_service = nil

    assert_not @pipeline.valid?
  end

  test "status defaults to initialised" do
    pipeline = SprayWallPipeline.create!(spray_wall: @spray_wall, outline_holds_ai_service: outline_holds_ai_services(:roboflow_service))

    assert_equal "initialised", pipeline.status
  end

  test "invalid with unknown status" do
    @pipeline.status = "unknown"

    assert_not @pipeline.valid?
  end

  test "run! sets queuing status, start_at and enqueues job" do
    pipeline = SprayWallPipeline.create!(spray_wall: @spray_wall, outline_holds_ai_service: outline_holds_ai_services(:roboflow_service))

    freeze_time do
      assert_enqueued_with(job: SprayWallPipelineJob, args: [ pipeline.id ]) do
        pipeline.run!
      end

      assert_equal "queuing", pipeline.reload.status
      assert_equal Time.zone.now, pipeline.start_at
    end
  end

  test "run? is true while pipeline is not finished" do
    %w[initialised queuing ai_running holds_creating].each do |status|
      @pipeline.status = status

      assert_predicate @pipeline, :run?, status
    end
    %w[completed failed cancelled].each do |status|
      @pipeline.status = status

      assert_not @pipeline.run?, status
    end
  end

  test "failed! sets status and end_at" do
    pipeline = spray_wall_pipelines(:initialised_pipeline)

    freeze_time do
      pipeline.failed!

      assert_equal "failed", pipeline.reload.status
      assert_equal Time.zone.now, pipeline.end_at
    end
  end

  test "canceled?" do
    assert_not @pipeline.canceled?
    @pipeline.status = "cancelled"

    assert_predicate @pipeline, :canceled?
  end

  test "create_holds_from_contours_json! creates normalized holds" do
    @pipeline.update!(status: "holds_creating", body: { "contours_json" => [ square_contour(0, 0), square_contour(500, 400) ] })

    assert_difference -> { @spray_wall.spray_wall_holds.count }, 2 do
      @pipeline.create_holds_from_contours_json!
    end

    hold = @spray_wall.spray_wall_holds.where(source: "ai_segmentation").find_by(min_x: 0.0)

    assert_in_delta 0.1, hold.max_x
    assert_in_delta 0.1, hold.max_y
    assert_in_delta 0.01, hold.area
    assert_equal "completed", @pipeline.reload.status
    assert_not_nil @pipeline.end_at
    assert_equal 2, @pipeline.detected_holds_count
  end

  test "create_holds_from_contours_json! normalizes on given image dimensions" do
    @pipeline.update!(status: "holds_creating", body: { "contours_json" => [ square_contour(0, 0) ] })

    @pipeline.create_holds_from_contours_json!(image_width: 200, image_height: 400)

    hold = @spray_wall.spray_wall_holds.where(source: "ai_segmentation").find_by(min_x: 0.0)

    assert_in_delta 0.5, hold.max_x
    assert_in_delta 0.2, hold.max_y
  end

  test "create_holds_from_contours_json! skips invalid contours" do
    degenerate = { "vertices" => [ { "x" => 10, "y" => 10 }, { "x" => 20, "y" => 20 } ] }
    @pipeline.update!(body: { "contours_json" => [ degenerate, square_contour(0, 0) ] })

    assert_difference -> { SprayWallHold.count }, 1 do
      @pipeline.create_holds_from_contours_json!
    end
    assert_equal "completed", @pipeline.reload.status
    assert_equal 2, @pipeline.detected_holds_count
  end

  test "create_holds_from_contours_json! rolls back everything on error" do
    @pipeline.update!(status: "holds_creating", end_at: nil, body: { "contours_json" => [ square_contour(0, 0), { "vertices" => nil } ] })

    assert_no_difference [ "SprayWallHold.count", -> { @spray_wall.reload.spray_wall_holds_count } ] do
      assert_no_broadcasts("spray_wall_#{@spray_wall.id}.spray_wall_hold") do
        assert_raises(NoMethodError) { @pipeline.create_holds_from_contours_json! }
      end
    end
    @pipeline.reload

    assert_equal "holds_creating", @pipeline.status
    assert_nil @pipeline.end_at
  end

  test "create_holds_from_contours_json! broadcasts created holds in one message" do
    @pipeline.update!(body: { "contours_json" => [ square_contour(0, 0), square_contour(500, 400) ] })

    assert_broadcasts("spray_wall_#{@spray_wall.id}.spray_wall_hold", 1) do
      @pipeline.create_holds_from_contours_json!
    end
    message = broadcasts("spray_wall_#{@spray_wall.id}.spray_wall_hold").last
    data = ActiveSupport::JSON.decode(message)["data"]

    assert_equal 2, data.size
    assert_equal @spray_wall.spray_wall_holds.where(source: "ai_segmentation").order(:id).last(2).map { |hold| hold.id.to_s }.sort, data.pluck("id").sort
    assert(data.all? { |hold| hold["attributes"]["source"] == "ai_segmentation" })
  end

  test "create_holds_from_contours_json! updates spray wall counter and touches it" do
    @pipeline.update!(body: { "contours_json" => [ square_contour(0, 0), square_contour(500, 400) ] })
    @spray_wall.update_column(:updated_at, 1.day.ago)

    assert_difference -> { @spray_wall.reload.spray_wall_holds_count }, 2 do
      @pipeline.create_holds_from_contours_json!
    end
    assert_operator @spray_wall.updated_at, :>, 1.minute.ago
  end

  test "create_holds_from_contours_json! stores computed geometry and defaults" do
    @pipeline.update!(body: { "contours_json" => [ square_contour(500, 400) ] })

    @pipeline.create_holds_from_contours_json!
    hold = @spray_wall.spray_wall_holds.where(source: "ai_segmentation").reorder(:id).last

    assert_in_delta 0.55, hold.cx
    assert_in_delta 0.55, hold.cy
    assert_equal 4, hold.points.size
    assert_predicate hold, :active
    assert_not hold.hidden_hold
    assert_equal 0, hold.spray_wall_route_holds_count
    assert_not_nil hold.created_at
  end

  test "create_holds_from_contours_json! stores AI confidence" do
    @pipeline.update!(body: { "contours_json" => [ square_contour(0, 0).merge("confidence" => 0.8731), square_contour(500, 400) ] })

    @pipeline.create_holds_from_contours_json!
    holds = @spray_wall.spray_wall_holds.where(source: "ai_segmentation").reorder(:id).last(2)

    assert_in_delta 0.8731, holds.first.confidence
    assert_nil holds.last.confidence
  end

  test "create_holds_from_contours_json! with no valid contour inserts and broadcasts nothing" do
    degenerate = { "vertices" => [ { "x" => 10, "y" => 10 }, { "x" => 20, "y" => 20 } ] }
    @pipeline.update!(body: { "contours_json" => [ degenerate ] })

    assert_no_difference [ "SprayWallHold.count", -> { @spray_wall.reload.spray_wall_holds_count } ] do
      assert_no_broadcasts("spray_wall_#{@spray_wall.id}.spray_wall_hold") do
        @pipeline.create_holds_from_contours_json!
      end
    end
    assert_equal "completed", @pipeline.reload.status
    assert_equal 1, @pipeline.detected_holds_count
  end

  test "broadcast on save" do
    assert_broadcasts("spray_wall_#{@spray_wall.id}.spray_wall_pipeline", 1) do
      @pipeline.update!(status: "failed")
    end
  end
end
