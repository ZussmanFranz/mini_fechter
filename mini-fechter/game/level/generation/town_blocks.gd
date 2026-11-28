@tool
class_name TownBlocks
extends RefCounted

static var lot_gap := 6.0
const CORNER_CLEARANCE := 27.0
const MIN_LOT_SIZE := 6.0

static func build(layout: TownLayout, settings: TownGenSettings) -> void:
	var roads := _street_widths(layout)
	var lots: Array[PackedVector2Array] = []
	for y: int in layout.dimensions.y - 1:
		for x: int in layout.dimensions.x - 1:
			var first := y * layout.dimensions.x + x
			var row := layout.dimensions.x
			var ids := PackedInt32Array([first, first + 1, first + row + 1, first + row])
			var cell := layout.cell_outline(x, y)
			var block := cell.duplicate()
			for side: int in 4:
				var next := (side + 1) % 4
				var key := Vector2i(mini(ids[side], ids[next]), maxi(ids[side], ids[next]))
				var width := roads.get(key, lot_gap) as float
				var normal := cell[side].direction_to(cell[next]).rotated(PI * 0.5)
				block = _clip(block, normal, cell[side].dot(normal) + width * 0.5)
			var center := (cell[0] + cell[1] + cell[2] + cell[3]) * 0.25
			for corner: int in 4:
				var inward := cell[corner].direction_to(center)
				block = _clip(block, inward, cell[corner].dot(inward) + CORNER_CLEARANCE)
			_add_lots(lots, block, settings.max_building_size)
	for lot: PackedVector2Array in lots:
		layout.buildings.append(lot)

static func _street_widths(layout: TownLayout) -> Dictionary[Vector2i, float]:
	var graph := layout.graph
	var lattice_count := layout.dimensions.x * layout.dimensions.y
	var roads: Dictionary[Vector2i, float] = {}
	for edge: int in graph.widths.size():
		var a := graph.edges[edge * 2]
		var b := graph.edges[edge * 2 + 1]
		if a >= lattice_count:
			continue
		var next_edge := edge
		while b >= lattice_count:
			next_edge += 1
			b = graph.edges[next_edge * 2 + 1]
		roads[Vector2i(a, b)] = graph.widths[edge]
	return roads

static func _add_lots(buildings: Array[PackedVector2Array], block: PackedVector2Array,
		limit: float) -> void:
	if block.size() < 3:
		return
	var box := Rect2(block[0], Vector2.ZERO)
	for point: Vector2 in block:
		box = box.expand(point)
	var columns := maxi(1, ceili(box.size.x / limit))
	var rows := maxi(1, ceili(box.size.y / limit))
	var size := box.size / Vector2(columns, rows)
	for row: int in rows:
		for column: int in columns:
			var start := box.position + Vector2(column, row) * size
			var end := start + size
			var lot := block
			if columns > 1:
				lot = _clip(lot, Vector2.RIGHT, start.x + (lot_gap * 0.5 if column > 0 else 0.0))
				lot = _clip(lot, Vector2.LEFT, -end.x + (lot_gap * 0.5 if column < columns - 1 else 0.0))
			if rows > 1:
				lot = _clip(lot, Vector2.DOWN, start.y + (lot_gap * 0.5 if row > 0 else 0.0))
				lot = _clip(lot, Vector2.UP, -end.y + (lot_gap * 0.5 if row < rows - 1 else 0.0))
			if lot.size() < 3:
				continue
			var area := 0.0
			for i: int in lot.size():
				area += lot[i].cross(lot[(i + 1) % lot.size()])
			if absf(area) > 8.0:
				_add_if_wide(buildings, lot)

static func _add_if_wide(buildings: Array[PackedVector2Array], lot: PackedVector2Array) -> void:
	var box := Rect2(lot[0], Vector2.ZERO)
	for point: Vector2 in lot:
		box = box.expand(point)
	if minf(box.size.x, box.size.y) >= MIN_LOT_SIZE:
		buildings.append(lot)

static func _clip(points: PackedVector2Array, normal: Vector2, minimum: float) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i: int in points.size():
		var a := points[i]
		var b := points[(i + 1) % points.size()]
		var da := a.dot(normal) - minimum
		var db := b.dot(normal) - minimum
		if da >= 0.0:
			_append_distinct(result, a)
		if (da < 0.0 and db > 0.0) or (da > 0.0 and db < 0.0):
			_append_distinct(result, a.lerp(b, da / (da - db)))
	if result.size() > 1 and result[0].distance_squared_to(result[-1]) < 0.000001:
		result.resize(result.size() - 1)
	return result

static func _append_distinct(points: PackedVector2Array, point: Vector2) -> void:
	if points.is_empty() or points[-1].distance_squared_to(point) > 0.000001:
		points.append(point)
