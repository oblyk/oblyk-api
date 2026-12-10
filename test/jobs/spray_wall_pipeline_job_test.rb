# frozen_string_literal: true

require "test_helper"

class SprayWallPipelineJobTest < ActiveJob::TestCase
  include ActionCable::TestHelper

  setup do
    # Spray wall neuf (sans prise) : la photo ne peut plus être changée une fois des prises créées
    @spray_wall = SprayWall.create!(
      gym: gyms(:my_gym),
      name: "Spray wall photo",
      picture_width: 1000,
      picture_height: 800,
      picture: { io: File.open(file_fixture("image.jpg")), filename: "image.jpg", content_type: "image/jpeg" }
    )
    @ai_service = outline_holds_ai_services(:roboflow_service)
    @pipeline = SprayWallPipeline.create!(spray_wall: @spray_wall, outline_holds_ai_service: @ai_service, status: "queuing")
  end

  # Replaces the AI service client (RoboflowApi instance) by a fake one
  # result: value returned by outline_holds, or lambda called with the image (and the progress callbacks if it takes 2 arguments)
  def stub_outline_holds(result, &)
    fake_client = Object.new
    fake_client.define_singleton_method(:outline_holds) do |image, **callbacks|
      next result unless result.respond_to?(:call)

      result.arity == 2 ? result.call(image, callbacks) : result.call(image)
    end
    RoboflowApi.stub(:new, fake_client, &)
  end

  def roboflow_response
    {
      "contours_json" => [
        { "vertices" => [ { "x" => 0, "y" => 0 }, { "x" => 0, "y" => 80 }, { "x" => 100, "y" => 80 }, { "x" => 100, "y" => 0 } ] },
        { "vertices" => [ { "x" => 500, "y" => 400 }, { "x" => 500, "y" => 480 }, { "x" => 600, "y" => 480 }, { "x" => 600, "y" => 400 } ] }
      ]
    }
  end

  test "sends picture to roboflow and creates holds" do
    sent_image = nil
    outline_holds = lambda do |image|
      sent_image = image
      roboflow_response
    end

    stub_outline_holds(outline_holds) do
      assert_difference -> { @spray_wall.spray_wall_holds.where(source: "ai_segmentation").count }, 2 do
        SprayWallPipelineJob.perform_now(@pipeline.id)
      end
    end

    assert_equal File.binread(file_fixture("image.jpg")), sent_image
    @pipeline.reload

    assert_equal "completed", @pipeline.status
    assert_equal roboflow_response, @pipeline.body
    assert_equal 2, @pipeline.detected_holds_count
    assert_not_nil @pipeline.end_at
  end

  test "sends a reduced picture to roboflow when picture is too big and normalizes holds on it" do
    big_picture = Vips::Image.black(8192, 6144).jpegsave_buffer
    @spray_wall.update!(picture_width: 8192, picture_height: 6144)
    @spray_wall.picture.attach(io: StringIO.new(big_picture), filename: "big.jpg", content_type: "image/jpeg")
    sent_image = nil
    outline_holds = lambda do |image|
      sent_image = image
      # Vertices in pixels of the reduced image (4096 x 3072)
      { "contours_json" => [ { "vertices" => [ { "x" => 0, "y" => 0 }, { "x" => 0, "y" => 307.2 }, { "x" => 409.6, "y" => 307.2 }, { "x" => 409.6, "y" => 0 } ] } ] }
    end

    stub_outline_holds(outline_holds) do
      SprayWallPipelineJob.perform_now(@pipeline.id)
    end

    sent = Vips::Image.new_from_buffer(sent_image, "")

    assert_equal [ 4096, 3072 ], [ sent.width, sent.height ]
    assert_equal "completed", @pipeline.reload.status

    hold = @spray_wall.spray_wall_holds.where(source: "ai_segmentation").find_by(min_x: 0.0)

    assert_in_delta 0.0, hold.min_x
    assert_in_delta 0.1, hold.max_x
    assert_in_delta 0.1, hold.max_y
  end

  test "uses the api key and end point of the pipeline ai service" do
    client_args = nil
    fake_client = Object.new
    fake_client.define_singleton_method(:outline_holds) { |_image, **_callbacks| false }
    new_client = lambda do |*args|
      client_args = args
      fake_client
    end

    RoboflowApi.stub :new, new_client do
      SprayWallPipelineJob.perform_now(@pipeline.id)
    end

    assert_equal [ "test-roboflow-api-key", "https://serverless.roboflow.com/test-workflow" ], client_args
  end

  test "goes through ai_running and holds_creating statuses" do
    statuses = []
    callback = ->(pipeline) { statuses << pipeline.status }
    SprayWallPipeline.set_callback(:save, :after, callback)

    stub_outline_holds(roboflow_response) do
      SprayWallPipelineJob.perform_now(@pipeline.id)
    end

    assert_equal %w[ai_running holds_creating completed], statuses
  ensure
    SprayWallPipeline.skip_callback(:save, :after, callback)
  end

  test "marks pipeline as failed when roboflow fails" do
    stub_outline_holds(false) do
      assert_no_difference "SprayWallHold.count" do
        SprayWallPipelineJob.perform_now(@pipeline.id)
      end
    end
    @pipeline.reload

    assert_equal "failed", @pipeline.status
    assert_not_nil @pipeline.end_at
  end

  test "does nothing when pipeline is cancelled" do
    @pipeline.update!(status: "cancelled")
    roboflow_called = false

    stub_outline_holds(->(_image) { roboflow_called = true }) do
      SprayWallPipelineJob.perform_now(@pipeline.id)
    end

    assert_not roboflow_called
    assert_equal "cancelled", @pipeline.reload.status
  end

  test "marks pipeline as failed when spray wall has no picture" do
    @spray_wall.picture.purge
    roboflow_called = false

    stub_outline_holds(->(_image) { roboflow_called = true }) do
      SprayWallPipelineJob.perform_now(@pipeline.id)
    end

    assert_not roboflow_called
    assert_equal "failed", @pipeline.reload.status
    assert_not_nil @pipeline.end_at
  end

  test "marks pipeline as failed and re-raises on unexpected error" do
    raise_error = ->(_image) { raise ActiveStorage::FileNotFoundError }

    stub_outline_holds(raise_error) do
      assert_raises(ActiveStorage::FileNotFoundError) do
        SprayWallPipelineJob.perform_now(@pipeline.id)
      end
    end

    assert_equal "failed", @pipeline.reload.status
    assert_not_nil @pipeline.end_at
  end

  test "creates no hold when holds creation fails" do
    broken_response = { "contours_json" => [ roboflow_response["contours_json"].first, { "vertices" => nil } ] }

    stub_outline_holds(broken_response) do
      assert_no_difference "SprayWallHold.count" do
        assert_raises(NoMethodError) { SprayWallPipelineJob.perform_now(@pipeline.id) }
      end
    end

    assert_equal "failed", @pipeline.reload.status
  end

  test "saves and broadcasts the progress reported tile by tile" do
    outline_holds = lambda do |_image, callbacks|
      callbacks[:on_tiles].call(3)
      3.times { callbacks[:on_tile_done].call }
      roboflow_response
    end
    stream = "spray_wall_#{@spray_wall.id}.spray_wall_pipeline"

    stub_outline_holds(outline_holds) do
      SprayWallPipelineJob.perform_now(@pipeline.id)
    end

    @pipeline.reload

    assert_equal [ 3, 3 ], [ @pipeline.tiles_count, @pipeline.tiles_processed_count ]
    progress = broadcasts(stream).map { |message| JSON.parse(message)["data"]["attributes"].values_at("tiles_count", "tiles_processed_count") }

    assert_includes progress, [ 3, 0 ]
    assert_includes progress, [ 3, 1 ]
    assert_includes progress, [ 3, 2 ]
    assert_includes progress, [ 3, 3 ]
  end

  test "outlines holds tile by tile with the tiled roboflow service" do
    @pipeline.update!(outline_holds_ai_service: outline_holds_ai_services(:roboflow_tiled_service))
    @spray_wall.update!(picture_width: 512, picture_height: 512)
    fake_client = Object.new
    # Every tile answers a 100 px square at (100, 100): image.jpg (512 px) is upscaled to 3000 px, i.e. 16 tiles
    fake_client.define_singleton_method(:outline_holds) do |_tile|
      { "contours_json" => [ { "vertices" => [ { "x" => 100, "y" => 100 }, { "x" => 200, "y" => 100 }, { "x" => 200, "y" => 200 }, { "x" => 100, "y" => 200 } ] } ] }
    end

    RoboflowApi.stub(:new, fake_client) do
      assert_difference -> { @spray_wall.spray_wall_holds.where(source: "ai_segmentation").count }, 16 do
        SprayWallPipelineJob.perform_now(@pipeline.id)
      end
    end

    @pipeline.reload

    assert_equal "completed", @pipeline.status
    assert_equal [ 16, 16 ], [ @pipeline.tiles_count, @pipeline.tiles_processed_count ]
    assert_equal 16, @pipeline.body["tiling"]["tiles"]
    first_hold = @spray_wall.spray_wall_holds.where(source: "ai_segmentation").min_by(&:min_x)

    assert_in_delta 100.0 / 3000, first_hold.min_x, 0.001
    assert_in_delta 200.0 / 3000, first_hold.max_x, 0.001
  end

  test "is enqueued on default queue" do
    assert_enqueued_with(job: SprayWallPipelineJob, queue: "default") do
      SprayWallPipelineJob.perform_later(@pipeline.id)
    end
  end
end
