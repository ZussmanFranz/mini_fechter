class_name CommsDebugLayer
extends DebugLayer
## Shows voice communication: each character's open-air voice range circle,
## plus fading lines for recent shouts (solid) and relays (dashed).
## Yellow: enemy spotted. Red-orange: help needed.

const TEAM_COLORS: Array[Color] = [
	Color(0.95, 0.75, 0.3),
	Color(0.9, 0.3, 0.25),
	Color(0.35, 0.8, 0.45),
	Color(0.4, 0.6, 0.95),
]
const RANGE_ALPHA := 0.22
const RANGE_WIDTH := 1.0
const SEGMENTS := 64

const SPOTTED_COLOR := Color(1.0, 0.85, 0.25)
const HELP_COLOR := Color(1.0, 0.35, 0.25)
const LINE_WIDTH := 2.0
const RELAY_DASH := 8.0
const FADE_TIME := 1.2
const PULSE_RADIUS := 36.0


class Transmission:
	var from: Vector2
	var to: Array[Vector2] = []
	var kind: CommsMessage.Kind
	var is_relay: bool
	var time_left: float


var _transmissions: Array[Transmission] = []


func _init() -> void:
	display_name = "Comms"
	enabled = false


func _process(delta: float) -> void:
	_connect_new_characters()
	if not get_tree().paused:
		var i := 0
		while i < _transmissions.size():
			_transmissions[i].time_left -= delta
			if _transmissions[i].time_left <= 0.0:
				_transmissions.remove_at(i)
			else:
				i += 1
	super._process(delta)


func _draw_layer() -> void:
	for character in get_characters():
		_draw_range(character)
	for entry in _transmissions:
		_draw_transmission(entry)


# === Private ===

func _connect_new_characters() -> void:
	for character in get_characters():
		if character.comms == null:
			continue
		if not character.comms.message_sent.is_connected(_on_comms_message_sent):
			character.comms.message_sent.connect(_on_comms_message_sent)


func _draw_range(character: Character) -> void:
	if not character.is_alive() or character.comms == null:
		return
	var radius := character.comms.get_range()
	if radius <= 0.0:
		return
	var color := TEAM_COLORS[posmod(character.color_index, TEAM_COLORS.size())]
	color.a = RANGE_ALPHA
	draw_arc(character.global_position, radius, 0.0, TAU, SEGMENTS, color, RANGE_WIDTH, true)


func _draw_transmission(entry: Transmission) -> void:
	var progress := clampf(entry.time_left / FADE_TIME, 0.0, 1.0)
	var color := HELP_COLOR if entry.kind == CommsMessage.Kind.HELP_NEEDED else SPOTTED_COLOR
	color.a = progress * 0.9
	var pulse := lerpf(PULSE_RADIUS, 8.0, progress)
	draw_arc(entry.from, pulse, 0.0, TAU, 24, color, 1.5, true)
	for target_pos in entry.to:
		if entry.is_relay:
			draw_dashed_line(entry.from, target_pos, color, LINE_WIDTH, RELAY_DASH)
		else:
			draw_line(entry.from, target_pos, color, LINE_WIDTH)
		draw_circle(target_pos, 3.5, color)


# === Signal handlers ===

func _on_comms_message_sent(sender: Character, message: CommsMessage,
		recipients: Array[Character]) -> void:
	var entry := Transmission.new()
	entry.from = sender.global_position
	entry.kind = message.kind
	entry.is_relay = message.is_relay
	entry.time_left = FADE_TIME
	for ally in recipients:
		if is_instance_valid(ally):
			entry.to.append(ally.global_position)
	_transmissions.append(entry)
