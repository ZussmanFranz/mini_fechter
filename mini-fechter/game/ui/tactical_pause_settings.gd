class_name TacticalPauseSettings
extends Resource
## Tunable parameters for tactical pause slowdown, outside-comms shader grading,
## shader selection/target markers, and box selection visuals.

@export_group("Timing")
## Duration (in real seconds) of the slowdown on enter and speedup on exit.
@export_range(0.05, 3.0, 0.05, "suffix:s") var transition_duration: float = 0.5
## Target Engine.time_scale when tactical pause is fully engaged.
@export_range(0.0, 0.5, 0.01) var paused_time_scale: float = 0.0

@export_group("Comms Zone Shader")
## Desaturation applied outside the captain's comms_range (0 = none, 1 = grayscale).
@export_range(0.0, 1.0, 0.05) var desaturation: float = 0.85
## Brightness multiplier outside the captain's comms_range.
@export_range(0.1, 1.0, 0.05) var outside_brightness: float = 0.55
## Soft transition width around the comms_range perimeter in screen pixels.
@export_range(2.0, 120.0, 2.0, "suffix:px") var comms_feather_px: float = 28.0
## Subtle perimeter ring drawn at the edge of comms_range.
@export var comms_ring_color: Color = Color(0.4, 0.85, 1.0, 0.45)
@export_range(0.5, 6.0, 0.5, "suffix:px") var comms_ring_width: float = 2.0

@export_group("Selection & Order Markers")
## World-space diameter of ground shader markers under characters and cursor.
@export_range(24.0, 120.0, 2.0, "suffix:px") var marker_size_px: float = 54.0
## Highlight color for selected allies under command.
@export var selected_color: Color = Color(0.35, 0.95, 0.65, 0.95)
## Highlight color when subtracting fighters from selection with tactical_deselect (Alt) held.
@export var deselect_color: Color = Color(1.0, 0.58, 0.25, 0.95)
## Highlight color when hovering an ally/captain (Escort or select).
@export var hover_ally_color: Color = Color(0.45, 0.88, 1.0, 0.95)
## Highlight color when hovering an enemy target (Attack).
@export var hover_enemy_color: Color = Color(1.0, 0.35, 0.3, 0.95)
## Cursor waypoint color when hovering open ground for a Hold order.
@export var cursor_hold_color: Color = Color(0.35, 0.78, 1.0, 0.9)

@export_group("Box Selection")
## Pick radius around cursor when clicking individual fighters.
@export_range(8.0, 60.0, 2.0, "suffix:px") var pick_radius: float = 24.0
## Mouse drag distance (in world pixels) required to start a selection rectangle.
@export_range(2.0, 30.0, 1.0, "suffix:px") var drag_threshold: float = 10.0
@export var box_fill_color: Color = Color(0.4, 0.85, 1.0, 0.12)
@export var box_border_color: Color = Color(0.45, 0.9, 1.0, 0.85)
