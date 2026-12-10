# frozen_string_literal: true

require "test_helper"

class RoboflowTiledApiTest < ActiveSupport::TestCase
  # Fake Roboflow client: records the tiles it receives (thread safe) and answers with `answer.call(tile, call_number)`
  class FakeClient
    attr_reader :tiles, :calls

    def initialize(&answer)
      @answer = answer
      @tiles = []
      @calls = 0
      @mutex = Mutex.new
    end

    def outline_holds(image)
      call_number = @mutex.synchronize do
        @tiles << image
        @calls += 1
      end
      @answer.call(image, call_number)
    end
  end

  setup do
    @api = RoboflowTiledApi.new("my-api-key", "https://serverless.roboflow.com/my-workflow")
  end

  def square(x, y, size = 100, confidence: 0.5)
    { "vertices" => [ { "x" => x, "y" => y }, { "x" => x + size, "y" => y }, { "x" => x + size, "y" => y + size }, { "x" => x, "y" => y + size } ],
      "confidence" => confidence }
  end

  def candidate(id, x, y, size, confidence, cut)
    { id: id, points: [ [ x, y ], [ x + size, y ], [ x + size, y + size ], [ x, y + size ] ], confidence: confidence, cut: cut }
  end

  def picture(width, height)
    Vips::Image.black(width, height).jpegsave_buffer
  end

  # Calls outline_holds with a fake client answering one 100 px square per tile, at (100, 100) of the tile
  def outline_with_square_per_tile(image, **callbacks)
    client = FakeClient.new { |_tile, _call| { "contours_json" => [ square(100, 100) ] } }
    result = RoboflowApi.stub(:new, client) { @api.outline_holds(image, **callbacks) }
    [ result, client ]
  end

  def min_x_of(result)
    result["contours_json"].map { |contour| contour["vertices"].map { |v| v["x"] }.min }.sort
  end

  test "grid has a single position when the picture fits in a tile" do
    assert_equal [ 0 ], RoboflowTiledApi.grid(1024)
    assert_equal [ 0 ], RoboflowTiledApi.grid(500)
  end

  test "grid spreads overlapping tiles from the first to the last pixel" do
    assert_equal [ 0, 556, 1113, 1669 ], RoboflowTiledApi.grid(2693)
    assert_equal 4096, RoboflowTiledApi.grid(4096).last + RoboflowTiledApi::TILE_SIZE
  end

  test "tiles cover the whole picture, row by row" do
    tiles = RoboflowTiledApi.tiles(3000, 1000)

    assert_equal [ [ 0, 0, 1024, 1000 ], [ 659, 0, 1024, 1000 ], [ 1317, 0, 1024, 1000 ], [ 1976, 0, 1024, 1000 ] ], tiles
  end

  test "touches_inner_edge? detects holds cut by an inner tile edge only" do
    box = [ 0, 0, 1024, 1024 ]

    assert RoboflowTiledApi.touches_inner_edge?([ [ 1000, 100 ], [ 1022, 100 ], [ 1010, 130 ] ], box, 3000, 3000)
    assert RoboflowTiledApi.touches_inner_edge?([ [ 1002, 100 ], [ 1100, 150 ], [ 1050, 180 ] ], [ 1000, 0, 1024, 1024 ], 3000, 3000)
    assert_not RoboflowTiledApi.touches_inner_edge?([ [ 0, 100 ], [ 30, 100 ], [ 10, 130 ] ], box, 3000, 3000), "picture border is not a cut"
    assert_not RoboflowTiledApi.touches_inner_edge?([ [ 500, 500 ], [ 600, 500 ], [ 550, 600 ] ], box, 3000, 3000)
  end

  test "merge removes duplicates and cut fragments but keeps holds screwed on macros" do
    candidates = [
      candidate("macro", 100, 100, 300, 0.8, false),
      candidate("hold_on_macro", 200, 200, 40, 0.5, false),
      candidate("duplicate_macro", 105, 105, 295, 0.7, false),
      candidate("full_hold", 1000, 500, 60, 0.6, false),
      candidate("fragment", 1000, 500, 24, 0.9, true),
      candidate("lonely_cut", 2000, 500, 30, 0.4, true)
    ]

    kept = RoboflowTiledApi.merge(candidates).pluck(:id)

    assert_equal %w[macro full_hold hold_on_macro lonely_cut], kept
  end

  test "merge keeps the most confident of two duplicates and ignores degenerated polygons" do
    candidates = [
      candidate("low", 0, 0, 100, 0.3, false),
      candidate("high", 2, 2, 100, 0.9, false),
      { id: "line", points: [ [ 0, 0 ], [ 10, 10 ] ], confidence: 1, cut: false },
      candidate("no_confidence", 500, 500, 50, nil, false)
    ]

    assert_equal %w[high no_confidence], RoboflowTiledApi.merge(candidates).pluck(:id)
  end

  test "overlap measures intersection and areas of polygons" do
    a = [ [ 0, 0 ], [ 100, 0 ], [ 100, 100 ], [ 0, 100 ] ]
    half = [ [ 50, 0 ], [ 150, 0 ], [ 150, 100 ], [ 50, 100 ] ]
    far = [ [ 500, 500 ], [ 600, 500 ], [ 600, 600 ] ]
    concave = [ [ 0, 0 ], [ 100, 0 ], [ 100, 100 ], [ 50, 20 ], [ 0, 100 ] ] # notch in the middle

    assert_equal [ 0.0, 10_000.0, 5000.0 ], RoboflowTiledApi.overlap(a, far)
    intersection, area_a, area_half = RoboflowTiledApi.overlap(a, half)

    assert_in_delta 5000, intersection, 1
    assert_in_delta 10_000, area_a
    assert_in_delta 10_000, area_half
    intersection, = RoboflowTiledApi.overlap(a, concave)

    assert_in_delta RoboflowTiledApi.polygon_area(concave), intersection, 60
  end

  test "outline_holds sends every tile and shifts contours back into the picture" do
    tiles_count = nil
    done = 0
    result, client = outline_with_square_per_tile(picture(3000, 1000),
                                                  on_tiles: ->(count) { tiles_count = count },
                                                  on_tile_done: -> { done += 1 })

    assert_equal 4, tiles_count
    assert_equal 4, done
    assert_equal 4, client.calls
    assert(client.tiles.all? { |tile| Vips::Image.new_from_buffer(tile, "").then { |i| [ i.width, i.height ] } == [ 1024, 1000 ] })
    assert_equal [ 100.0, 759.0, 1417.0, 2076.0 ], min_x_of(result)
    assert_equal({ "picture_width" => 3000, "picture_height" => 1000, "tiles" => 4, "raw_count" => 4, "kept_count" => 4 }, result["tiling"])
    assert_in_delta 0.5, result["contours_json"].first["confidence"]
  end

  test "outline_holds upscales small pictures and returns contours in pixels of the given picture" do
    result, client = outline_with_square_per_tile(picture(1500, 500))

    assert_equal 4, client.calls
    assert_equal [ 3000, 1000 ], result["tiling"].values_at("picture_width", "picture_height")
    assert_equal [ 50.0, 379.5, 708.5, 1038.0 ], min_x_of(result)
  end

  test "outline_holds applies the exif orientation before cutting the picture" do
    rotated = Vips::Image.black(1000, 3000).mutate { |image| image.set_type!(GObject::GINT_TYPE, "orientation", 6) }.jpegsave_buffer

    result, = outline_with_square_per_tile(rotated)

    assert_equal [ 3000, 1000 ], result["tiling"].values_at("picture_width", "picture_height")
  end

  test "outline_holds retries a failed tile" do
    # A worker thread processes its tiles one after the other: failing its odd attempts fails each first attempt only
    client = FakeClient.new do |_tile, _call|
      attempts = Thread.current[:fake_attempts] = Thread.current[:fake_attempts].to_i + 1
      attempts.odd? ? false : { "contours_json" => [] }
    end

    result = RoboflowApi.stub(:new, client) { @api.outline_holds(picture(3000, 1000)) }

    assert_equal 8, client.calls
    assert_empty result["contours_json"]
  end

  test "outline_holds returns false when a tile keeps failing" do
    done = 0
    client = FakeClient.new { |_tile, _call| false }

    result = RoboflowApi.stub(:new, client) { @api.outline_holds(picture(3000, 1000), on_tile_done: -> { done += 1 }) }

    assert_not result
    assert_equal 0, done
  end

  test "outline_holds returns false when the client raises" do
    client = FakeClient.new { |_tile, _call| raise "boom" }

    result = RoboflowApi.stub(:new, client) { @api.outline_holds(picture(3000, 1000)) }

    assert_not result
  end

  test "outline_holds lets callback errors through and stops its threads" do
    threads = Thread.list.size
    client = FakeClient.new { |_tile, _call| { "contours_json" => [] } }

    assert_raises(ActiveRecord::StatementInvalid) do
      RoboflowApi.stub(:new, client) do
        @api.outline_holds(picture(3000, 1000), on_tile_done: -> { raise ActiveRecord::StatementInvalid })
      end
    end
    assert_equal threads, Thread.list.size
  end

  test "outline_holds uses the api key and end point for every tile client" do
    args = []
    new_client = lambda do |*client_args|
      args << client_args
      FakeClient.new { |_tile, _call| { "contours_json" => [] } }
    end

    RoboflowApi.stub(:new, new_client) { @api.outline_holds(picture(1000, 1000)) }

    assert_equal [ [ "my-api-key", "https://serverless.roboflow.com/my-workflow" ] ], args.uniq
  end
end
