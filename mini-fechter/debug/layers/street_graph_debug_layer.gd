extends DebugLayer

const STREET := Color(0.25, 0.79, 0.95, 0.18)
const CENTER := Color(0.43, 0.87, 1.0, 0.8)
const NODE := Color("b4efff")
const ZONES: Array[Color] = [Color("8bf5a2"), Color("ffa774")]

func _init() -> void:
	display_name = "Level: streets"
	z_index = 12

func _draw_layer() -> void:
	var level := get_parent().get_parent() as Level
	if level == null or level.street_graph == null:
		return
	var graph := level.street_graph
	for edge: int in graph.widths.size():
		var a := to_local(level.to_global(graph.get_position(graph.edges[edge * 2])))
		var b := to_local(level.to_global(graph.get_position(graph.edges[edge * 2 + 1])))
		draw_line(a, b, STREET, graph.widths[edge], true)
		draw_line(a, b, CENTER, 1.0, true)
	var font := ThemeDB.fallback_font
	for id: int in graph.get_node_count():
		var point := to_local(level.to_global(graph.get_position(id)))
		match graph.get_kind(id):
			StreetGraph.Kind.CROSSING:
				draw_line(point + Vector2(-6, 0), point + Vector2(6, 0), NODE, 2.0)
				draw_line(point + Vector2(0, -6), point + Vector2(0, 6), NODE, 2.0)
			StreetGraph.Kind.SQUARE:
				draw_rect(Rect2(point - Vector2(6, 6), Vector2(12, 12)), NODE, false, 2.0)
			StreetGraph.Kind.DEAD_END:
				draw_colored_polygon(PackedVector2Array([point + Vector2(0, -6),
						point + Vector2(6, 5), point + Vector2(-6, 5)]), NODE)
			StreetGraph.Kind.BEND:
				draw_circle(point, 3.0, NODE)
		draw_string(font, point + Vector2(7, -6), str(id), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, NODE)
	for index: int in level.start_zones.size():
		var zone := level.start_zones[index]
		var color := ZONES[index % ZONES.size()]
		for spawn: Vector2 in zone.spawn_points:
			var point := to_local(level.to_global(spawn))
			var end := to_local(level.to_global(spawn + zone.facing.normalized() * 22.0))
			var tip := point.direction_to(end) * 6.0
			draw_arc(point, 10.0, 0.0, TAU, 24, color, 2.0, true)
			draw_line(point, end, color, 2.0, true)
			draw_line(end, end - tip.rotated(PI / 4.0), color, 2.0, true)
			draw_line(end, end - tip.rotated(-PI / 4.0), color, 2.0, true)
