# frozen_string_literal: true

# Outlines the holds of a spray wall picture by sending it to a Roboflow workflow tile by tile.
#
# A model sees the whole picture at its own (small) input size: on a spray wall most holds are then a few pixels wide
# and are missed. Cutting the picture into overlapping tiles keeps holds big enough (recall ~20% -> ~95% with the same
# workflow, see ai_spray_wall_project/PROJECT.md).
#
# Same interface as RoboflowApi: returns the workflow output format ({ "contours_json" => [{ "vertices" => [...] }] }),
# vertices in pixels of the given image, or false when a tile can't be processed.
class RoboflowTiledApi
  TILE_SIZE = 1024
  TILE_OVERLAP = 0.2
  MIN_PICTURE_SIZE = 3000 # smaller pictures are upscaled first, so that their holds are not too small in a tile
  THREADS = 4
  ATTEMPTS = 2 # per tile
  DUPLICATE_IOU = 0.5 # same hold seen by two tiles
  CUT_FRAGMENT_COVERAGE = 0.6 # part of a hold cut by a tile edge, already seen whole by another tile
  EDGE_MARGIN = 3 # px: a polygon this close to an inner tile edge is cut by the tile
  OVERLAP_ROWS = 64 # sampled rows to compute the intersection of two polygons

  attr_accessor :api_key, :end_point

  def initialize(api_key, end_point)
    @api_key = api_key
    @end_point = end_point
  end

  # @param [String] image binary content
  # @param [Proc] on_tiles called with the number of tiles, before the first call to Roboflow
  # @param [Proc] on_tile_done called each time a tile is processed, always in the calling thread
  def outline_holds(image, on_tiles: nil, on_tile_done: nil)
    original = Vips::Image.new_from_buffer(image, "").autorot
    picture = upscaled(original)
    boxes = self.class.tiles(picture.width, picture.height)
    on_tiles&.call(boxes.size)

    results = process_tiles(picture, boxes, on_tile_done)
    return false unless results

    candidates = results.each_with_index.flat_map do |contours, index|
      x0, y0, width, height = boxes[index]
      contours.map do |contour|
        points = contour["vertices"].map { |vertex| [ vertex["x"].to_f + x0, vertex["y"].to_f + y0 ] }
        cut = self.class.touches_inner_edge?(points, [ x0, y0, width, height ], picture.width, picture.height)
        { points: points, confidence: contour["confidence"], cut: cut }
      end
    end
    kept = self.class.merge(candidates)

    scale_x = original.width.to_f / picture.width
    scale_y = original.height.to_f / picture.height
    {
      "contours_json" => kept.map do |candidate|
        {
          "vertices" => candidate[:points].map { |x, y| { "x" => (x * scale_x).round(1), "y" => (y * scale_y).round(1) } },
          "confidence" => candidate[:confidence]
        }
      end,
      "tiling" => {
        "picture_width" => picture.width,
        "picture_height" => picture.height,
        "tiles" => boxes.size,
        "raw_count" => candidates.size,
        "kept_count" => kept.size
      }
    }
  end

  # Start positions along one axis, evenly spread: first tile at 0, last one ending at `length`
  def self.grid(length, tile = TILE_SIZE, overlap = TILE_OVERLAP)
    return [ 0 ] if length <= tile

    count = ((length - tile) / (tile * (1 - overlap))).ceil + 1
    Array.new(count) { |i| (i * (length - tile).to_f / (count - 1)).round }
  end

  # [[x, y, width, height], ...] covering the whole picture
  def self.tiles(width, height, tile = TILE_SIZE, overlap = TILE_OVERLAP)
    grid(height, tile, overlap).flat_map do |y|
      grid(width, tile, overlap).map { |x| [ x, y, [ tile, width ].min, [ tile, height ].min ] }
    end
  end

  # True when the polygon touches an edge of its tile that is not an edge of the whole picture: the hold is cut
  def self.touches_inner_edge?(points, box, width, height)
    x0, y0, tile_width, tile_height = box
    points.any? do |x, y|
      (x0.positive? && x <= x0 + EDGE_MARGIN) ||
        (x0 + tile_width < width && x >= x0 + tile_width - 1 - EDGE_MARGIN) ||
        (y0.positive? && y <= y0 + EDGE_MARGIN) ||
        (y0 + tile_height < height && y >= y0 + tile_height - 1 - EDGE_MARGIN)
    end
  end

  # Removes the polygons seen several times because tiles overlap.
  # Containment alone never removes a polygon: holds screwed on macros must survive.
  # @param [Array<Hash>] candidates { points: [[x, y], ...], confidence: Float|nil, cut: Boolean }
  def self.merge(candidates)
    ordered = candidates.each_with_index
                        .select { |candidate, _index| candidate[:points].size >= 3 }
                        .sort_by { |candidate, index| [ candidate[:cut] ? 1 : 0, -(candidate[:confidence] || 0), index ] }
                        .map(&:first)
    kept = []
    ordered.each do |candidate|
      box = bbox(candidate[:points])
      duplicate = kept.any? do |other|
        next false unless bbox_overlap?(box, other[:bbox])

        intersection, area, other_area = overlap(candidate[:points], other[:points])
        union = area + other_area - intersection
        (union.positive? && intersection / union > DUPLICATE_IOU) ||
          (candidate[:cut] && area.positive? && intersection / area > CUT_FRAGMENT_COVERAGE)
      end
      kept << candidate.merge(bbox: box) unless duplicate
    end
    kept.map { |candidate| candidate.except(:bbox) }
  end

  # [intersection area, area of a, area of b] of two polygons
  def self.overlap(a, b)
    area_a = polygon_area(a)
    area_b = polygon_area(b)
    top = [ a.map(&:last).min, b.map(&:last).min ].max
    bottom = [ a.map(&:last).max, b.map(&:last).max ].min
    return [ 0.0, area_a, area_b ] if bottom <= top

    step = (bottom - top).fdiv(OVERLAP_ROWS)
    intersection = Array.new(OVERLAP_ROWS) do |row|
      y = top + ((row + 0.5) * step)
      spans_intersection(spans(a, y), spans(b, y))
    end.sum * step
    [ intersection, area_a, area_b ]
  end

  def self.polygon_area(points)
    points.each_with_index.sum do |(x0, y0), i|
      x1, y1 = points[(i + 1) % points.size]
      (x0 * y1) - (x1 * y0)
    end.abs / 2.0
  end

  # Sorted [[x_start, x_end], ...] where the horizontal line `y` is inside the polygon (even-odd rule)
  def self.spans(points, y)
    crossings = []
    points.each_with_index do |(x0, y0), i|
      x1, y1 = points[(i + 1) % points.size]
      next if (y0 > y) == (y1 > y)

      crossings << (x0 + ((y - y0) * (x1 - x0) / (y1 - y0)))
    end
    crossings.sort.each_slice(2).select { |pair| pair.size == 2 }
  end

  def self.spans_intersection(spans_a, spans_b)
    total = 0.0
    i = j = 0
    while i < spans_a.size && j < spans_b.size
      start = [ spans_a[i][0], spans_b[j][0] ].max
      finish = [ spans_a[i][1], spans_b[j][1] ].min
      total += finish - start if finish > start
      spans_a[i][1] < spans_b[j][1] ? i += 1 : j += 1
    end
    total
  end

  def self.bbox(points)
    xs = points.map(&:first)
    ys = points.map(&:last)
    [ xs.min, ys.min, xs.max, ys.max ]
  end

  def self.bbox_overlap?(a, b)
    a[0] <= b[2] && b[0] <= a[2] && a[1] <= b[3] && b[1] <= a[3]
  end

  private

  def upscaled(picture)
    longest = [ picture.width, picture.height ].max
    return picture if longest >= MIN_PICTURE_SIZE

    picture.resize(MIN_PICTURE_SIZE.to_f / longest, kernel: :lanczos3)
  end

  # Calls Roboflow on every tile, THREADS at a time.
  # Returns the contours of each tile (same order as boxes), or nil as soon as a tile fails ATTEMPTS times.
  def process_tiles(picture, boxes, on_tile_done)
    tile_images = boxes.map { |x, y, width, height| picture.crop(x, y, width, height).jpegsave_buffer(Q: 90, strip: true) }
    pending = Queue.new
    tile_images.each_index { |index| pending << index }
    done = Queue.new

    workers = Array.new([ THREADS, boxes.size ].min) do
      Thread.new do
        client = RoboflowApi.new(api_key, end_point)
        while (index = next_index(pending))
          done << [ index, outline_tile(client, tile_images[index]) ]
        end
      end
    end

    results = Array.new(boxes.size)
    boxes.size.times do
      index, output = done.pop
      return nil unless output

      results[index] = output.fetch("contours_json", [])
      on_tile_done&.call
    end
    results
  ensure
    pending&.clear
    workers&.each(&:join)
  end

  def next_index(queue)
    queue.pop(true)
  rescue ThreadError # empty queue
    nil
  end

  def outline_tile(client, tile_image)
    ATTEMPTS.times do
      output = client.outline_holds(tile_image)
      return output if output
    end
    false
  rescue StandardError
    false
  end
end
