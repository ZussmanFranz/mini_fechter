@tool
class_name TownBlocks
extends RefCounted
## Subtracts the street network from the walled land, then builds rows in the blocks.

# Inflating only bake geometry joins shared sides despite clipping round-off.
const OBSTRUCTION_MARGIN := Level.OBSTRUCTION_MARGIN
const APPROACH_DISTANCE := LevelChecks.NODE_CLEARANCE + OBSTRUCTION_MARGIN
# Allow polygon clipping's coordinate quantization at shared boundaries.
const AREA_EPSILON := 0.1
# Absorbs float error when a row sits exactly on its own street edge.
const STREET_TOLERANCE := 0.01
# Keeps cleanup from reopening exactly 44 px, which the navmesh rasterizes as a slot.
const SLIVER_MARGIN := 1.0
## Contact tolerance for open land against street and junction cut boundaries:
## clipper quantization can move a shared edge by up to a pixel.
const CONTACT_TOLERANCE := 1.0


class Block:
	var outline: PackedVector2Array
	var bounds: Rect2
	var obstructions: Array[PackedVector2Array] = []


class FrontRow:
	var block: Block
	var origin: Vector2
	var along: Vector2
	var inward: Vector2
	var width: float
	var depth: float
	var first_house: int
	var count: int
	var wall_edge: int
	var kind: TownLayout.HouseKind
	var obstruction: PackedVector2Array


# === Build ===

## Builds street-front, wall-backed and infill houses and their bake outlines.
static func build(layout: TownLayout, settings: TownGenSettings, rng: RandomNumberGenerator) -> void:
	if layout.wall_inner_face.size() < 3:
		layout.wall_inner_face = LevelGeometry.wall_inner_face(layout.wall_outline)
	var blocks := _cut_blocks(layout, settings)
	var graph := layout.graph
	var depth := lerpf(settings.house_depth_min, settings.house_depth_max,
			inverse_lerp(TownGenSettings.MIN_DENSITY_SCALE, 1.0, minf(settings.density_scale, 1.0)))
	var spacing := settings.min_courtyard_width + 2.0 * OBSTRUCTION_MARGIN
	var row_gap := spacing + settings.sparse_row_gap * (1.0 - minf(settings.density_scale, 1.0))
	var front_rows: Array[FrontRow] = []
	for id: int in graph.widths.size():
		var a := graph.positions[graph.edges[2 * id]]
		var b := graph.positions[graph.edges[2 * id + 1]]
		var along := a.direction_to(b)
		for side: float in [-1.0, 1.0]:
			var inward := along.orthogonal() * side
			var setback := graph.widths[id] * 0.5 + settings.front_setback
			_place_rows(layout, blocks, settings, a + inward * setback, along, inward,
					a.distance_to(b), depth, row_gap, TownLayout.HouseKind.FRONT, -1, front_rows)

	layout.wall_house_clearance = LevelGeometry.wall_house_clearance(layout.wall_outline) + settings.wall_house_setback
	_place_wall_rows(layout, blocks, settings, depth, row_gap, front_rows)

	var reserved: Array[PackedVector2Array] = []
	if settings.are_interior_houses_enabled and settings.interior_fill > 0.0 and settings.density_scale > 1.0:
		# Reserve detached parcels before extra rows consume the remaining land.
		# Publish the reserved houses only after all regular rows are placed.
		for block: Block in blocks:
			reserved.append_array(_interior_parcels(layout, settings, rng, block))

	if settings.density_scale > 1.0:
		for row: FrontRow in front_rows:
			_deepen_row(layout, blocks, settings, row)

	# Attach second rows to the backs of existing rows, facing the remaining yard.
	# This deepens developed parcels without closing the gaps between parcels.
	if settings.density_scale > 1.0:
		for row: FrontRow in front_rows:
			_add_second_row(layout, blocks, settings, row)

	var lane_gap := spacing
	if settings.density_scale > 1.0:
		lane_gap = TownGenSettings.MIN_STREET_WIDTH + 2.0 * OBSTRUCTION_MARGIN
	# Yard rows sit one legal 44 px lane behind a placed row, so a filled yard
	# keeps a walkable lane between the two rows.
	for row: FrontRow in front_rows:
		if row.kind != TownLayout.HouseKind.FRONT or rng.randf() >= settings.courtyard_fill:
			continue
		# Allow the farthest miter corner, plus clipping round-off.
		var lane := lane_gap + OBSTRUCTION_MARGIN + AREA_EPSILON
		var origin := row.origin + row.inward * (row.depth + lane)
		_place_rows(layout, blocks, settings, origin, row.along, row.inward,
				row.width, settings.house_depth_min, lane_gap, TownLayout.HouseKind.INFILL)

	if settings.are_interior_houses_enabled and settings.interior_fill > 0.0 and settings.density_scale <= 1.0:
		for block: Block in blocks:
			reserved.append_array(_interior_parcels(layout, settings, rng, block))
	if depth > settings.house_depth_min:
		# Fit shallow wall houses only on frontage left after the regular rows and
		# detached parcels have claimed space for their lanes.
		_place_wall_rows(layout, blocks, settings, settings.house_depth_min, row_gap, [])
	for house: PackedVector2Array in reserved:
		layout.buildings.append(house)
		layout.house_kinds.append(TownLayout.HouseKind.INTERIOR)

	var footprint_before_fill := _footprint_area(layout.buildings)
	for block: Block in blocks:
		layout.obstructions.append_array(block.obstructions)
	for block: Block in blocks:
		var open_area := _open_land(block)
		layout.off_street_area_before_fill += open_area
		layout.off_street_area_after_fill += open_area - _absorb_slivers(layout, settings, block)
	# Fill must be bake-only: the footprints it was measured against stay exact.
	layout.off_street_footprint_loss = footprint_before_fill - _footprint_area(layout.buildings)


static func _footprint_area(buildings: Array[PackedVector2Array]) -> float:
	var total := 0.0
	for house: PackedVector2Array in buildings:
		total += absf(_area(house))
	return total


## Land inside the block that the non-overlapping obstructions leave open.
## Measure the covered area directly so interior holes count as occupied.
static func _open_land(block: Block) -> float:
	var total := absf(_area(block.outline))
	for obstruction: PackedVector2Array in block.obstructions:
		for covered: PackedVector2Array in Geometry2D.intersect_polygons(block.outline, obstruction):
			total -= _area(covered)
	return total


## Adds land that no agent can walk across, plus any yard it seals off, to the
## block's bake outline. Open land must also keep the 44 px floor after it is
## reopened, or the navmesh would carve a narrow slot. Building footprints, and
## so coverage, are unchanged.
static func _absorb_slivers(layout: TownLayout, settings: TownGenSettings, block: Block) -> float:
	var pieces: Array[PackedVector2Array] = [block.outline]
	for obstruction: PackedVector2Array in block.obstructions:
		pieces = _subtract(pieces, obstruction)
	var filled := pieces
	for area: PackedVector2Array in _street_linked_land(layout, settings, pieces):
		filled = _subtract(filled, area)
	var filled_area := 0.0
	for sliver: PackedVector2Array in filled:
		if _area(sliver) <= AREA_EPSILON:
			continue
		# Simplification can move a shared edge into another obstruction. Clip the
		# final shape, including against obstructions from neighboring blocks.
		var candidates: Array[PackedVector2Array] = [_remove_collinear(sliver)]
		for obstruction: PackedVector2Array in layout.obstructions:
			if not _bounds(sliver).intersects(_bounds(obstruction)):
				continue
			candidates = _subtract(candidates, obstruction)
		for candidate: PackedVector2Array in candidates:
			# Clipping along the wall can leave a zero-width retraced edge.
			candidate = _remove_clipping_spikes(candidate)
			var area := _area(candidate)
			if area > AREA_EPSILON:
				# Keep fill separate: the house union drops holes and can seal open yards.
				layout.obstructions.append(candidate)
				filled_area += area
	return filled_area


static func _street_linked_land(layout: TownLayout, settings: TownGenSettings,
		pieces: Array[PackedVector2Array]) -> Array[PackedVector2Array]:
	var radius := TownGenSettings.MIN_STREET_WIDTH * 0.5
	var walkable: Array[PackedVector2Array] = []
	for piece: PackedVector2Array in pieces:
		if _area(piece) <= AREA_EPSILON:
			continue
		for core: PackedVector2Array in Geometry2D.offset_polygon(piece, -(radius + SLIVER_MARGIN),
				Geometry2D.JOIN_MITER):
			walkable.append_array(Geometry2D.offset_polygon(core, radius + SLIVER_MARGIN, Geometry2D.JOIN_MITER))
	var open: Array[bool] = []
	open.resize(walkable.size())
	var queue := PackedInt32Array()
	for id: int in walkable.size():
		open[id] = _touches_street(layout, settings, walkable[id])
		if open[id]:
			queue.append(id)
	var head := 0
	while head < queue.size():
		var id := queue[head]
		head += 1
		for next: int in walkable.size():
			if open[next] or not _overlap(walkable[id], walkable[next]):
				continue
			open[next] = true
			queue.append(next)
	var linked: Array[PackedVector2Array] = []
	for id: int in queue:
		linked.append(walkable[id])
	return linked


static func _overlap(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	if not _bounds(a).intersects(_bounds(b)):
		return false
	for polygon: PackedVector2Array in Geometry2D.intersect_polygons(a, b):
		if _area(polygon) > AREA_EPSILON:
			return true
	return false


## True when the area reaches a street surface, the only way in from outside.
## Block land starts at the street edge plus the setback, or at the
## circumscribed junction cutter, so compare against those cut boundaries.
static func _touches_street(layout: TownLayout, settings: TownGenSettings,
		area: PackedVector2Array) -> bool:
	var graph := layout.graph
	for id: int in graph.widths.size():
		var a := graph.positions[graph.edges[2 * id]]
		var b := graph.positions[graph.edges[2 * id + 1]]
		if _edge_distance(area, a, b) <= graph.widths[id] * 0.5 + settings.front_setback + CONTACT_TOLERANCE:
			return true
	for id: int in graph.positions.size():
		var radius := _node_radius(graph, id, _max_half_width(graph, id)) + settings.front_setback
		radius /= cos(PI / settings.junction_sides)
		if _point_distance(area, graph.positions[id]) <= radius + CONTACT_TOLERANCE:
			return true
	return false


static func _max_half_width(graph: StreetGraph, node: int) -> float:
	var half := 0.0
	for id: int in graph.widths.size():
		if graph.edges[2 * id] == node or graph.edges[2 * id + 1] == node:
			half = maxf(half, graph.widths[id] * 0.5)
	return half


# === Block boundaries ===

static func _cut_blocks(layout: TownLayout, settings: TownGenSettings) -> Array[Block]:
	var graph := layout.graph
	var radii := PackedFloat32Array()
	radii.resize(graph.positions.size())
	var incident: Array[PackedInt32Array] = []
	incident.resize(graph.positions.size())
	for id: int in graph.widths.size():
		for node: int in [graph.edges[2 * id], graph.edges[2 * id + 1]]:
			incident[node].append(id)
			radii[node] = maxf(radii[node], graph.widths[id] * 0.5)

	# Begin at a gate and subtract a connected set of cutters. Each new cutter
	# overlaps a previous cut, so subtraction cannot introduce a land contour hole.
	var pieces: Array[PackedVector2Array] = [layout.wall_inner_face]
	var queue := PackedInt32Array()
	for node: int in incident.size():
		if incident[node].size() == 1:
			queue.append(node)
			break
	var visited: Dictionary[int, bool] = {}
	var cut_edges: Dictionary[int, bool] = {}
	var head := 0
	while head < queue.size():
		var node := queue[head]
		head += 1
		if visited.has(node):
			continue
		visited[node] = true
		var point := graph.positions[node]
		var radius := _node_radius(graph, node, radii[node])
		# Circumscribe the clearance circle, even at the lowest disc resolution.
		radius = (radius + settings.front_setback) / cos(PI / settings.junction_sides)
		var disc := PackedVector2Array()
		for i: int in settings.junction_sides:
			disc.append(point + Vector2.from_angle(TAU * i / settings.junction_sides) * radius)
		if incident[node].size() == 1:
			var neighbor := graph.get_neighbors(node)[0]
			var outward := graph.positions[neighbor].direction_to(point)
			var span := layout.bounds.size.length()
			var half := radii[node] + settings.front_setback
			# Extend off the wall so the gate cut stays open at every grazing angle.
			pieces = _subtract(pieces, _rectangle(point - outward.orthogonal() * half,
					outward, outward.orthogonal(), span, 2.0 * half))
		pieces = _subtract(pieces, disc)
		for id: int in incident[node]:
			if cut_edges.has(id):
				continue
			cut_edges[id] = true
			var other := graph.edges[2 * id] if graph.edges[2 * id + 1] == node else graph.edges[2 * id + 1]
			queue.append(other)
			var end := graph.positions[other]
			var along := point.direction_to(end)
			var normal := along.orthogonal()
			var half := graph.widths[id] * 0.5 + settings.front_setback
			pieces = _subtract(pieces, _rectangle(point - normal * half, along, normal,
					point.distance_to(end), 2.0 * half))

	var blocks: Array[Block] = []
	for piece: PackedVector2Array in pieces:
		var block := Block.new()
		block.outline = piece
		block.bounds = _bounds(piece)
		blocks.append(block)
	return blocks


## Returns standalone outer contours only. A cutter enclosed by a piece leaves
## a clockwise hole boundary here, so consumers must account for its area separately.
static func _subtract(pieces: Array[PackedVector2Array], cutter: PackedVector2Array) -> Array[PackedVector2Array]:
	var remainder: Array[PackedVector2Array] = []
	for piece: PackedVector2Array in pieces:
		for contour: PackedVector2Array in Geometry2D.clip_polygons(piece, cutter):
			# Never treat a hole boundary as a standalone land polygon.
			if not Geometry2D.is_polygon_clockwise(contour) and absf(_area(contour)) > AREA_EPSILON:
				remainder.append(contour)
	return remainder


# === Rows ===

static func _interior_parcels(layout: TownLayout, settings: TownGenSettings,
		rng: RandomNumberGenerator, block: Block) -> Array[PackedVector2Array]:
	var houses: Array[PackedVector2Array] = []
	var pieces: Array[PackedVector2Array] = [block.outline]
	for obstruction: PackedVector2Array in block.obstructions:
		pieces = _subtract(pieces, obstruction)
	var parcels := _street_linked_land(layout, settings, pieces)
	var chance := minf(1.0, settings.interior_fill * pow(settings.density_scale, 3.0))
	# Leave an entire loop in the land retained by the sliver pass. The extra
	# pixels preserve the loop after obstruction inflation and morphological opening.
	var gap := settings.interior_min_gap + 2.0 * (SLIVER_MARGIN + OBSTRUCTION_MARGIN)
	var width := settings.house_frontage_min
	var depth := settings.house_depth_min
	var step := 0.25 * minf(width, depth)
	var candidates: Array[Vector2] = []
	for parcel: PackedVector2Array in parcels:
		if _area(parcel) < settings.interior_min_parcel_area:
			continue
		for core: PackedVector2Array in Geometry2D.offset_polygon(parcel, -gap, Geometry2D.JOIN_MITER):
			var box := _bounds(core)
			var y := box.position.y
			while y + depth <= box.end.y:
				var x := box.position.x
				while x + width <= box.end.x:
					var start := Vector2(x, y)
					var house := _rectangle(start, Vector2.RIGHT, Vector2.DOWN, width, depth)
					if Geometry2D.clip_polygons(house, core).is_empty():
						candidates.append(start)
					x += step
				y += step
	var blocks: Array[Block] = [block]
	for slot: int in settings.interior_max_per_block:
		if candidates.is_empty():
			break
		if rng.randf() >= chance:
			continue
		while not candidates.is_empty():
			var index := rng.randi_range(0, candidates.size() - 1)
			var start := candidates[index]
			candidates[index] = candidates[-1]
			candidates.pop_back()
			var house := _rectangle(start, Vector2.RIGHT, Vector2.DOWN, width, depth)
			if _fit(layout, blocks, settings, house, gap, TownLayout.HouseKind.INTERIOR, -1) == block:
				var grown := Geometry2D.offset_polygon(house, OBSTRUCTION_MARGIN, Geometry2D.JOIN_MITER)
				block.obstructions.append(grown[0])
				houses.append(house)
				break
	return houses


static func _place_wall_rows(layout: TownLayout, blocks: Array[Block], settings: TownGenSettings,
		depth: float, row_gap: float, rows: Array[FrontRow]) -> void:
	var wall := layout.wall_outline
	for id: int in wall.size():
		var a := wall[id]
		var b := wall[(id + 1) % wall.size()]
		var along := a.direction_to(b)
		var inward := -along.orthogonal()
		_place_rows(layout, blocks, settings, a + inward * layout.wall_house_clearance, along, inward,
				a.distance_to(b), depth, row_gap, TownLayout.HouseKind.WALL, id, rows)


static func _place_rows(layout: TownLayout, blocks: Array[Block], settings: TownGenSettings,
		origin: Vector2, along: Vector2, inward: Vector2, run: float, depth: float, gap: float,
		kind: TownLayout.HouseKind, wall_edge: int = -1, front_rows: Array[FrontRow] = []) -> void:
	var offset := 0.0
	var frontage := settings.house_frontage_min
	var clearance := TownGenSettings.MIN_STREET_WIDTH if kind == TownLayout.HouseKind.WALL \
			else settings.min_courtyard_width
	while offset + frontage <= run:
		var start := origin + along * offset
		var row := _rectangle(start, along, inward, frontage, depth)
		var block := _fit(layout, blocks, settings, row, clearance, kind, wall_edge)
		if block == null:
			offset += settings.frontage_search_step
			continue
		var width := frontage
		# Grow one uninterrupted group, then subdivide it into touching houses.
		while offset + width + settings.frontage_search_step <= run:
			var next := width + settings.frontage_search_step
			if _fit(layout, blocks, settings, _rectangle(start, along, inward, next, depth),
					clearance, kind, wall_edge) != block:
				break
			width = next
		var count := ceili(width / settings.house_frontage_max)
		if width / count < frontage:
			count = maxi(1, count - 1)
			width = minf(width, count * settings.house_frontage_max)
		# Sparse rows leave room on the same frontage too, not only between bends.
		if settings.density_scale < 1.0:
			width = lerpf(minf(width, settings.house_frontage_max), width,
					inverse_lerp(TownGenSettings.MIN_DENSITY_SCALE, 1.0, settings.density_scale))
			count = mini(count, maxi(1, floori(width / frontage)))
		var first_house := layout.buildings.size()
		var outline := _add_houses(layout, block, start, along, inward, width, depth, count, kind)
		var placed := FrontRow.new()
		placed.block = block
		placed.origin = start
		placed.along = along
		placed.inward = inward
		placed.width = width
		placed.depth = depth
		placed.obstruction = outline
		placed.kind = kind
		placed.first_house = first_house
		placed.count = count
		placed.wall_edge = wall_edge
		front_rows.append(placed)
		offset += width + gap


static func _deepen_row(layout: TownLayout, blocks: Array[Block], settings: TownGenSettings,
		row: FrontRow) -> void:
	var index := row.block.obstructions.find(row.obstruction)
	if index < 0:
		return
	var limit := row.depth * lerpf(1.0, settings.dense_depth_multiplier, settings.density_scale - 1.0)
	var gap := TownGenSettings.MIN_STREET_WIDTH + OBSTRUCTION_MARGIN
	row.block.obstructions.remove_at(index)
	var depth := limit
	while depth > row.depth:
		var footprint := _rectangle(row.origin, row.along, row.inward, row.width, depth)
		if _fit(layout, blocks, settings, footprint, gap, row.kind, row.wall_edge) == row.block:
			break
		depth -= settings.frontage_search_step
	if depth <= row.depth:
		row.block.obstructions.insert(index, row.obstruction)
		return
	var back := row.inward * (depth - row.depth)
	row.depth = depth
	for id: int in range(row.first_house, row.first_house + row.count):
		var house := layout.buildings[id]
		var back_start := 0 if row.kind == TownLayout.HouseKind.WALL else 2
		house[back_start] += back
		house[back_start + 1] += back
		layout.buildings[id] = house
		var grown := Geometry2D.offset_polygon(house, OBSTRUCTION_MARGIN, Geometry2D.JOIN_MITER)
		row.obstruction = _merge_obstruction(layout, row.block, grown[0])


static func _add_second_row(layout: TownLayout, blocks: Array[Block], settings: TownGenSettings,
		row: FrontRow) -> void:
	var back := row.origin + row.inward * row.depth
	var depth := lerpf(settings.house_depth_min, settings.house_depth_max, settings.density_scale - 1.0)
	var front := back + row.inward * depth
	var index := row.block.obstructions.find(row.obstruction)
	if index < 0:
		return
	var selected := PackedVector2Array()
	var width := row.width
	row.block.obstructions.remove_at(index)
	while width >= settings.house_frontage_min and selected.is_empty():
		for offset: float in [0.0, row.width - width]:
			var candidate := _rectangle(front + row.along * offset, row.along, -row.inward, width, depth)
			if _fit(layout, blocks, settings, candidate, TownGenSettings.MIN_STREET_WIDTH,
					TownLayout.HouseKind.INFILL, -1, false) == row.block:
				selected = candidate
				break
		width -= settings.frontage_search_step
	width += settings.frontage_search_step
	row.block.obstructions.insert(index, row.obstruction)
	if not selected.is_empty():
		_add_houses(layout, row.block, selected[0], row.along, -row.inward, width, depth,
				ceili(width / settings.house_frontage_max), TownLayout.HouseKind.INFILL)
		row.depth += depth


static func _add_houses(layout: TownLayout, block: Block, start: Vector2, along: Vector2,
		inward: Vector2, width: float, depth: float, count: int, kind: TownLayout.HouseKind) -> PackedVector2Array:
	var outline := PackedVector2Array()
	for i: int in count:
		var from := start + along * (width * i / count)
		var to := start + along * (width * (i + 1) / count)
		var back := inward * depth
		var house := PackedVector2Array([from, to, to + back, from + back])
		if kind == TownLayout.HouseKind.WALL:
			house.reverse()
		# Merge after inflation, not before, so bake seams can't separate houses.
		var grown := Geometry2D.offset_polygon(house, OBSTRUCTION_MARGIN, Geometry2D.JOIN_MITER)
		outline = _merge_obstruction(layout, block, grown[0])
		layout.buildings.append(house)
		layout.house_kinds.append(kind)
		if kind == TownLayout.HouseKind.FRONT:
			layout.building_approaches.append((from + to) * 0.5 - inward * APPROACH_DISTANCE)
	return outline


static func _fit(layout: TownLayout, blocks: Array[Block], settings: TownGenSettings,
		row: PackedVector2Array, gap: float, kind: TownLayout.HouseKind, wall_edge: int,
		keep_street_gap: bool = true) -> Block:
	var box := _bounds(row)
	var block: Block = null
	for land: Block in blocks:
		if not land.bounds.grow(OBSTRUCTION_MARGIN).encloses(box):
			continue
		var overlap := Geometry2D.intersect_polygons(row, land.outline)
		if overlap.size() == 1 and absf(_area(row)) - _area(overlap[0]) < 1.0:
			block = land
			break
	if block == null:
		return null
	# Obstructions carry inflation on both sides, so ask for it twice to keep the
	# clearance between the final outlines, not just between the crop rectangles.
	for obstruction: PackedVector2Array in block.obstructions:
		if box.grow(gap + 2.0 * OBSTRUCTION_MARGIN).intersects(_bounds(obstruction)) \
				and not _separated(row, obstruction, gap + 2.0 * OBSTRUCTION_MARGIN):
			return null
	var wall := layout.wall_outline if kind == TownLayout.HouseKind.WALL else layout.wall_inner_face
	var wall_gap := layout.wall_house_clearance if kind == TownLayout.HouseKind.WALL else gap
	for id: int in wall.size():
		if id == wall_edge:
			continue
		if _edge_distance(row, wall[id], wall[(id + 1) % wall.size()]) < wall_gap - STREET_TOLERANCE:
			return null
	var street_gap := gap if kind == TownLayout.HouseKind.INTERIOR else settings.front_setback
	if not _clear_of_streets(layout, row, street_gap):
		return null
	if kind == TownLayout.HouseKind.INFILL and keep_street_gap:
		var graph := layout.graph
		for id: int in graph.widths.size():
			var a := graph.positions[graph.edges[2 * id]]
			var b := graph.positions[graph.edges[2 * id + 1]]
			var clearance := graph.widths[id] * 0.5 + gap
			if box.intersects(Rect2(a, Vector2.ZERO).expand(b).grow(clearance)) \
					and _edge_distance(row, a, b) < clearance:
				return null
	return block


## Rejects rows closer than a street edge plus the front setback to any street
## center line or junction disc. A street-front row's frontage sits exactly on
## that limit, so allow round-off only. The junction radius is the real street
## clearance, not the circumscribed cutter.
static func _clear_of_streets(layout: TownLayout, row: PackedVector2Array, gap: float) -> bool:
	var graph := layout.graph
	var box := _bounds(row)
	var radii := PackedFloat32Array()
	radii.resize(graph.positions.size())
	for id: int in graph.widths.size():
		var from := graph.edges[2 * id]
		var to := graph.edges[2 * id + 1]
		var a := graph.positions[from]
		var b := graph.positions[to]
		var half := graph.widths[id] * 0.5
		radii[from] = maxf(radii[from], half)
		radii[to] = maxf(radii[to], half)
		var radius := half + gap
		if box.intersects(Rect2(a, Vector2.ZERO).expand(b).grow(radius)) \
				and (Geometry2D.is_point_in_polygon(a, row) or Geometry2D.is_point_in_polygon(b, row) \
				or _edge_distance(row, a, b) < radius - STREET_TOLERANCE):
			return false
	for id: int in graph.positions.size():
		var point := graph.positions[id]
		var radius := _node_radius(graph, id, radii[id]) + gap
		if box.grow(radius).has_point(point) \
				and (Geometry2D.is_point_in_polygon(point, row) \
				or _point_distance(row, point) < radius - STREET_TOLERANCE):
			return false
	return true


## Matches the navigator's junction clearance: the widest incident half-width
## plus the plaza apron, never below the node clearance.
static func _node_radius(graph: StreetGraph, id: int, radius: float) -> float:
	if graph.kinds[id] == StreetGraph.Kind.SQUARE:
		radius += StreetGraph.PLAZA_APRON
	return maxf(radius, LevelChecks.NODE_CLEARANCE)


# === Polygon helpers ===

static func _merge_obstruction(layout: TownLayout, block: Block, polygon: PackedVector2Array) -> PackedVector2Array:
	var i := 0
	while i < block.obstructions.size():
		if not _bounds(polygon).intersects(_bounds(block.obstructions[i])):
			i += 1
			continue
		var merged := Geometry2D.merge_polygons(polygon, block.obstructions[i])
		var outer := Level.single_outer_contour(merged)
		if outer.is_empty():
			i += 1
			continue
		# Contacts are only between houses in the same straight group. No approach
		# or spawn is inside the group's outer contour.
		layout.obstruction_holes_dropped += merged.size() - 1
		polygon = _remove_collinear(outer)
		block.obstructions.remove_at(i)
		i = 0
	block.obstructions.append(polygon)
	return polygon


static func _rectangle(origin: Vector2, along: Vector2, inward: Vector2,
		width: float, depth: float) -> PackedVector2Array:
	var front_end := origin + along * width
	var back := inward * depth
	return PackedVector2Array([origin, front_end, front_end + back, origin + back])


static func _separated(a: PackedVector2Array, b: PackedVector2Array, distance: float) -> bool:
	if Geometry2D.is_point_in_polygon(a[0], b) or Geometry2D.is_point_in_polygon(b[0], a):
		return false
	for i: int in b.size():
		if _edge_distance(a, b[i], b[(i + 1) % b.size()]) < distance:
			return false
	return true


static func _edge_distance(poly: PackedVector2Array, from: Vector2, to: Vector2) -> float:
	var best := INF
	for i: int in poly.size():
		var closest := Geometry2D.get_closest_points_between_segments(from, to,
				poly[i], poly[(i + 1) % poly.size()])
		best = minf(best, closest[0].distance_squared_to(closest[1]))
	return sqrt(best)


static func _point_distance(poly: PackedVector2Array, point: Vector2) -> float:
	var best := INF
	for i: int in poly.size():
		var closest := Geometry2D.get_closest_point_to_segment(point, poly[i], poly[(i + 1) % poly.size()])
		best = minf(best, closest.distance_squared_to(point))
	return sqrt(best)


static func _bounds(poly: PackedVector2Array) -> Rect2:
	var box := Rect2(poly[0], Vector2.ZERO)
	for point: Vector2 in poly:
		box = box.expand(point)
	return box


static func _area(poly: PackedVector2Array) -> float:
	var sum := 0.0
	for i: int in poly.size():
		sum += (poly[i] - poly[0]).cross(poly[(i + 1) % poly.size()] - poly[0])
	return sum * 0.5


static func _remove_clipping_spikes(polygon: PackedVector2Array) -> PackedVector2Array:
	var i := 0
	while i < polygon.size() and polygon.size() >= 5:
		var tip := (i + 1) % polygon.size()
		var next := (i + 2) % polygon.size()
		if polygon[i].distance_to(polygon[next]) <= Level.MERGE_EPSILON:
			polygon.remove_at(maxi(tip, next))
			polygon.remove_at(mini(tip, next))
			i = 0
		else:
			i += 1
	return polygon


static func _remove_collinear(polygon: PackedVector2Array) -> PackedVector2Array:
	var i := polygon.size() - 1
	while i >= 0 and polygon.size() > 3:
		var next := polygon[(i + 1) % polygon.size()]
		var closest := Geometry2D.get_closest_point_to_segment(polygon[i], polygon[i - 1], next)
		if polygon[i].distance_to(closest) < AREA_EPSILON:
			polygon.remove_at(i)
		i -= 1
	return polygon
