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
  STITCH_IOU = 0.7 # two fragments cut by different tiles are the same hold above this IoU inside the tiles' common area
  STITCH_GRID = 200 # cells on the longest side of the raster used to outline a stitched hold
  STITCH_MAX_POINTS = 60
  # Walking an outline: for a heading [dx, dy], offsets of the cells ahead on the left and on the right of a grid corner
  AHEAD_CELLS = {
    [ 1, 0 ] => [ [ 0, -1 ], [ 0, 0 ] ],
    [ 0, 1 ] => [ [ 0, 0 ], [ -1, 0 ] ],
    [ -1, 0 ] => [ [ -1, 0 ], [ -1, -1 ] ],
    [ 0, -1 ] => [ [ -1, -1 ], [ 0, -1 ] ]
  }.freeze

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
        { points: points, confidence: contour["confidence"], cut: cut, tile: boxes[index] }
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
        "kept_count" => kept.size,
        "tile_counts" => results.map(&:size)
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
  # @param [Array<Hash>] candidates { points: [[x, y], ...], confidence: Float|nil, cut: Boolean, tile: [x, y, w, h]|nil }
  def self.merge(candidates)
    ordered = stitch(candidates).each_with_index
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

  # Joins the fragments of a hold that no tile sees entirely (hold bigger than the tiles' overlap).
  # Two polygons cut by two different tiles are the same hold when their IoU inside the area common to both tiles is
  # above STITCH_IOU: a hold screwed on a macro does not match the macro there, and polygons of the same tile are never
  # joined. Each group is replaced, at the place of its first fragment, by the outline of their union.
  # Same algorithm as ai_spray_wall_project/scripts/tiling.py.
  def self.stitch(candidates)
    fragments = candidates.each_index.select do |i|
      candidates[i][:cut] && candidates[i][:tile] && candidates[i][:points].size >= 3
    end
    parents = fragments.to_h { |i| [ i, i ] }
    find = lambda do |i|
      i = parents[i] = parents[parents[i]] while parents[i] != i
      i
    end
    boxes = fragments.index_with { |i| bbox(candidates[i][:points]) }
    fragments.each_with_index do |i, position|
      fragments[(position + 1)..].each do |j|
        a = candidates[i]
        b = candidates[j]
        next if a[:tile] == b[:tile] || !bbox_overlap?(boxes[i], boxes[j])
        next unless common_area_iou(a[:points], b[:points], a[:tile], b[:tile]) > STITCH_IOU

        parents[find.call(j)] = find.call(i)
      end
    end

    joined = {}
    fragments.group_by { |i| find.call(i) }.each_value do |members|
      next if members.size < 2

      outline = union_outline(members.map { |i| candidates[i][:points] })
      next unless outline

      confidences = members.filter_map { |i| candidates[i][:confidence] }
      joined[members.first] = { points: outline, confidence: confidences.max, cut: true, tile: nil, stitched: members.size }
      members.drop(1).each { |i| joined[i] = nil }
    end
    candidates.each_with_index.filter_map { |candidate, i| joined.key?(i) ? joined[i] : candidate }
  end

  # IoU of two polygons restricted to the rectangle common to their tiles
  def self.common_area_iou(a, b, tile_a, tile_b)
    x_min = [ tile_a[0], tile_b[0] ].max
    y_min = [ tile_a[1], tile_b[1] ].max
    x_max = [ tile_a[0] + tile_a[2], tile_b[0] + tile_b[2] ].min
    y_max = [ tile_a[1] + tile_a[3], tile_b[1] + tile_b[3] ].min
    top = [ y_min, a.map(&:last).min, b.map(&:last).min ].max
    bottom = [ y_max, a.map(&:last).max, b.map(&:last).max ].min
    return 0.0 if x_max <= x_min || bottom <= top

    step = (bottom - top).fdiv(OVERLAP_ROWS)
    intersection = area_a = area_b = 0.0
    OVERLAP_ROWS.times do |row|
      y = top + ((row + 0.5) * step)
      spans_a = clip_spans(spans(a, y), x_min, x_max)
      spans_b = clip_spans(spans(b, y), x_min, x_max)
      intersection += spans_intersection(spans_a, spans_b)
      area_a += spans_a.sum { |start, finish| finish - start }
      area_b += spans_b.sum { |start, finish| finish - start }
    end
    union = area_a + area_b - intersection
    union.positive? ? intersection / union : 0.0
  end

  def self.clip_spans(spans, x_min, x_max)
    spans.filter_map do |start, finish|
      start = [ start, x_min ].max
      finish = [ finish, x_max ].min
      [ start, finish ] if finish > start
    end
  end

  # Outline of the union of polygons (its largest connected part), from a raster of STITCH_GRID cells, simplified.
  # nil when no valid polygon comes out (the fragments are then kept as they are)
  def self.union_outline(polygons)
    xs = polygons.flatten(1).map(&:first)
    ys = polygons.flatten(1).map(&:last)
    left = xs.min
    top = ys.min
    cell = [ 1.0, [ xs.max - left, ys.max - top ].max / STITCH_GRID.to_f ].max
    columns = ((xs.max - left) / cell).ceil + 1
    rows = ((ys.max - top) / cell).ceil + 1

    filled = Array.new(rows) { Array.new(columns, false) }
    rows.times do |row|
      y = top + ((row + 0.5) * cell)
      polygons.each do |polygon|
        spans(polygon, y).each do |start, finish|
          first = [ 0, (((start - left) / cell) - 0.5).ceil ].max
          last = [ columns - 1, (((finish - left) / cell) - 0.5).floor ].min
          (first..last).each { |column| filled[row][column] = true }
        end
      end
    end

    labels, start = largest_part(filled, rows, columns)
    return nil unless start

    corners = border_midpoints(outer_corners(labels, start, rows, columns)).map { |x, y| [ left + (x * cell), top + (y * cell) ] }
    tolerance = cell
    outline = simplify_closed(corners, tolerance)
    while outline.size > STITCH_MAX_POINTS
      tolerance *= 1.5
      outline = simplify_closed(corners, tolerance)
    end
    return nil if outline.size < 3 || self_intersecting?(outline)

    outline
  end

  # [labels of the 4-connected parts, [row, column, label] of the first cell of the largest one] (nil if empty)
  def self.largest_part(filled, rows, columns)
    labels = Array.new(rows) { Array.new(columns, 0) }
    best = nil
    best_size = 0
    count = 0
    rows.times do |row|
      columns.times do |column|
        next if !filled[row][column] || labels[row][column].positive?

        count += 1
        labels[row][column] = count
        stack = [ [ row, column ] ]
        size = 0
        while (current = stack.pop)
          size += 1
          r, c = current
          [ [ r + 1, c ], [ r - 1, c ], [ r, c + 1 ], [ r, c - 1 ] ].each do |nr, nc|
            next unless nr.between?(0, rows - 1) && nc.between?(0, columns - 1)
            next if !filled[nr][nc] || labels[nr][nc].positive?

            labels[nr][nc] = count
            stack << [ nr, nc ]
          end
        end
        if size > best_size
          best = [ row, column, count ]
          best_size = size
        end
      end
    end
    [ labels, best ]
  end

  # Grid corners where the outer border of a part turns, walked clockwise (y down) from the top-left corner of its
  # first cell, with the part on the right-hand side
  def self.outer_corners(labels, start_cell, rows, columns)
    row, column, label = start_cell
    inside = ->(x, y) { y.between?(0, rows - 1) && x.between?(0, columns - 1) && labels[y][x] == label }
    start = [ column, row ]
    heading = [ 1, 0 ]
    corner = start
    direction = heading
    corners = []
    loop do
      (left_dx, left_dy), (right_dx, right_dy) = AHEAD_CELLS[direction]
      x, y = corner
      turned = if inside.call(x + left_dx, y + left_dy)
                 [ direction[1], -direction[0] ]
               elsif inside.call(x + right_dx, y + right_dy)
                 direction
               else
                 [ -direction[1], direction[0] ]
               end
      if turned != direction
        corners << corner
        direction = turned
        break if corner == start && direction == heading

        next
      end
      corner = [ x + direction[0], y + direction[1] ]
      break if corner == start && direction == heading
    end
    corners
  end

  # Midpoints of the unit edges between the corners of a border: a staircase becomes a straight line, removed by the
  # simplification
  def self.border_midpoints(corners)
    corners.each_with_index.flat_map do |(x, y), i|
      next_x, next_y = corners[(i + 1) % corners.size]
      steps = (next_x - x).abs + (next_y - y).abs
      dx = (next_x - x) / steps
      dy = (next_y - y) / steps
      Array.new(steps) { |k| [ x + (dx * (k + 0.5)), y + (dy * (k + 0.5)) ] }
    end
  end

  # Douglas-Peucker on a closed polygon, split at its first point and at the point farthest from it
  def self.simplify_closed(points, tolerance)
    return points.dup if points.size <= 3

    x0, y0 = points.first
    far = points.each_index.max_by { |i| ((points[i][0] - x0)**2) + ((points[i][1] - y0)**2) }
    first = douglas_peucker(points[0..far], tolerance)
    second = douglas_peucker(points[far..] + [ points.first ], tolerance)
    first[0...-1] + second[0...-1]
  end

  def self.douglas_peucker(points, tolerance)
    return points.dup if points.size < 3

    (x0, y0) = points.first
    (x1, y1) = points.last
    dx = x1 - x0
    dy = y1 - y0
    length = Math.hypot(dx, dy)
    index = 0
    distance = -1.0
    (1...(points.size - 1)).each do |i|
      px, py = points[i]
      d = length.positive? ? (dy * (px - x0) - dx * (py - y0)).abs / length : Math.hypot(px - x0, py - y0)
      if d > distance
        index = i
        distance = d
      end
    end
    return [ points.first, points.last ] if distance <= tolerance

    douglas_peucker(points[0..index], tolerance)[0...-1] + douglas_peucker(points[index..], tolerance)
  end

  # Same test as SprayWallHold#self_intersecting? (such a hold would not be saved)
  def self.self_intersecting?(points)
    count = points.size
    edges = points.each_with_index.map { |point, i| [ point, points[(i + 1) % count] ] }
    orientation = ->(p, q, r) { ((q[0] - p[0]) * (r[1] - p[1])) - ((q[1] - p[1]) * (r[0] - p[0])) }
    edges.each_with_index.any? do |(a, b), i|
      edges.each_with_index.any? do |(c, d), j|
        next false if (i - j).abs <= 1 || (i.zero? && j == count - 1) || (j.zero? && i == count - 1)

        orientation.(a, b, c) * orientation.(a, b, d) < 0 && orientation.(c, d, a) * orientation.(c, d, b) < 0
      end
    end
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

      results[index] = output["contours_json"]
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

  # A tile with no contour is asked again (a tile of a spray wall is rarely empty, and Roboflow sometimes answers
  # nothing): it is accepted empty only if every attempt says so. An answer without contours_json is a failure.
  def outline_tile(client, tile_image)
    empty = nil
    ATTEMPTS.times do
      output = client.outline_holds(tile_image)
      next unless output.is_a?(Hash) && output["contours_json"].is_a?(Array)
      return output if output["contours_json"].any?

      empty = output
    end
    empty || false
  rescue StandardError
    false
  end
end
