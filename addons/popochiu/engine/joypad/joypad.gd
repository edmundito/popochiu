# @popochiu-docs-category game-user-interface
class_name PopochiuJoypad
extends Node
## Lets players control the game with a joypad.
##
## The right stick moves the cursor, the left stick walks the player-controlled character when
## [member PopochiuSettings.direct_walk] is on, and the face buttons click at the cursor:
## [b]A[/b] is a left click, [b]B[/b] a right click and [b]X[/b] a middle click. Buttons are
## positional, so on Nintendo controllers they are labelled [b]B[/b], [b]A[/b] and [b]Y[/b].[br][br]
## Popochiu creates this node when [b]Project Settings > Popochiu > Input > Joypad > Enabled[/b] is
## on. Access it from game scripts with [code]PopochiuUtils.joypad[/code].

## The device that last moved the cursor or clicked.
enum InputDevice {
	## A mouse, touchpad or touchscreen.
	MOUSE,
	## A joypad.
	JOYPAD,
}

const _InputActions = preload("res://addons/popochiu/engine/others/input_actions.gd")
# Stick deflection treated as full speed, so worn sticks that never reach 1.0 still go full speed.
const _MAX_DEFLECTION := 0.9
# Viewport pixels within which a mouse motion is considered the echo of our own warp.
const _WARP_ECHO_TOLERANCE := 1.0
# Snap targets release beyond this many radii, so the cursor does not flicker at the edge.
const _SNAP_RELEASE_FACTOR := 1.5

## The device that last moved the cursor or clicked. Read-only.
var active_device: InputDevice : get = get_active_device, set = _set_active_device_read_only
## Viewport widths per second the cursor travels at full right stick deflection. Starts with the
## value of [b]Project Settings > Popochiu > Input > Joypad > Cursor Speed[/b]; change it at runtime
## to override it (e.g. from an in-game settings slider).
var cursor_speed := 1.0

var _active_device := InputDevice.MOUSE
var _cursor_position := Vector2.ZERO
var _has_cursor_position := false
var _last_warp_position := Vector2.INF
var _last_joypad_device := 0
var _device_multipliers := {}
var _has_cursor_actions := false
var _has_walk_actions := false
# The character the left stick is walking, so releasing the stick stops it exactly once.
var _walking_character: PopochiuCharacter = null
var _walk_room: PopochiuRoom = null
# Set on room change so the player stays idle in the new room until the stick is released.
var _is_waiting_walk_release := false
# Per device, the strength of each stick action. Kept per device so a device whose axes rest
# deflected (wheel, pedals, HOTAS) cannot drive the game: an action counts only after its device
# reported it at rest once.
var _stick_strengths := {}
var _armed_stick_actions := {}
# Maps each JoyAxis to the stick actions bound to it.
var _axis_actions := {}
# The object the cursor is snapped to, kept until the player walks away so it is not re-snapped.
var _snap_target: PopochiuClickable = null
var _snap_room: PopochiuRoom = null
# Set when the player moves the cursor away from the snap target with the right stick or mouse.
var _is_snap_overridden := false
# Objects the player moved the cursor away from. They are skipped until the player walks away from
# them, so switching to a nearer object and back does not snap to them again.
var _overridden_snap_targets: Array[PopochiuClickable] = []


#region Godot ######################################################################################
func _ready() -> void:
	# Menus and popups may pause the tree; the cursor must still move there.
	process_mode = Node.PROCESS_MODE_ALWAYS
	cursor_speed = PopochiuUtils.e.settings.joypad_cursor_speed
	_has_cursor_actions = _has_actions([
		_InputActions.CURSOR_LEFT,
		_InputActions.CURSOR_RIGHT,
		_InputActions.CURSOR_UP,
		_InputActions.CURSOR_DOWN,
	])
	_has_walk_actions = _has_actions([
		_InputActions.WALK_LEFT,
		_InputActions.WALK_RIGHT,
		_InputActions.WALK_UP,
		_InputActions.WALK_DOWN,
	])
	_map_axis_actions()

	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	for device in Input.get_connected_joypads():
		_on_joy_connection_changed(device, true)


func _process(delta: float) -> void:
	if _has_walk_actions and PopochiuUtils.e.settings.direct_walk:
		_walk_player()
	else:
		# Turning direct walk off at runtime must stop a walk in progress.
		_stop_walking_character()
	_update_cursor_snap(
		is_instance_valid(_walking_character) and _walking_character.is_walking_by_direction()
	)
	if _has_cursor_actions:
		_move_cursor(delta)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_on_mouse_motion(event)
		return

	if event is InputEventJoypadMotion:
		_on_joypad_motion(event)
		return

	if not event is InputEventJoypadButton:
		return

	_last_joypad_device = event.device
	var button_index := _get_mouse_button_index(event)
	if button_index == MOUSE_BUTTON_NONE:
		return

	_ensure_cursor_position()
	_active_device = InputDevice.JOYPAD
	get_viewport().set_input_as_handled()
	# Mouse events parsed while Godot dispatches this joypad event never reach clickables.
	_send_mouse_button.call_deferred(button_index, event.pressed)


#endregion

#region SetGet #####################################################################################
func get_active_device() -> InputDevice:
	return _active_device


# Only this node knows which device is in control, so writes from outside are refused.
func _set_active_device_read_only(_value: InputDevice) -> void:
	PopochiuUtils.print_warning("PopochiuJoypad.active_device is read-only.")


#endregion

#region Private ####################################################################################
# The single place where the cursor moves. Warping the OS pointer keeps every mouse-based check in
# Popochiu (hover, click-to-walk, cursor sprite) working unchanged.
func _set_cursor_position(target: Vector2) -> void:
	var rect := get_viewport().get_visible_rect()
	_cursor_position = target.clamp(rect.position, rect.end)
	_has_cursor_position = true
	_last_warp_position = _cursor_position
	get_viewport().warp_mouse(_cursor_position)


func _move_cursor(delta: float) -> void:
	var stick := _get_stick_vector(
		_InputActions.CURSOR_LEFT,
		_InputActions.CURSOR_RIGHT,
		_InputActions.CURSOR_UP,
		_InputActions.CURSOR_DOWN
	)
	if stick == Vector2.ZERO:
		return

	_ensure_cursor_position()
	_active_device = InputDevice.JOYPAD
	_override_snap_target()
	_set_cursor_position(_cursor_position + _get_cursor_displacement(
		stick,
		PopochiuUtils.e.settings.joypad_cursor_response_curve,
		cursor_speed,
		get_viewport().get_visible_rect().size.x,
		_device_multipliers.get(_last_joypad_device, 1.0),
		delta
	))


func _ensure_cursor_position() -> void:
	if _has_cursor_position:
		return

	_set_cursor_position(get_viewport().get_visible_rect().get_center())


func _on_mouse_motion(event: InputEventMouseMotion) -> void:
	if event.position.distance_to(_last_warp_position) <= _WARP_ECHO_TOLERANCE:
		return

	_last_warp_position = Vector2.INF
	_cursor_position = event.position
	_has_cursor_position = true
	_active_device = InputDevice.MOUSE
	_override_snap_target()


func _get_mouse_button_index(event: InputEventJoypadButton) -> MouseButton:
	if event.is_action(_InputActions.INTERACT):
		return MOUSE_BUTTON_LEFT
	if event.is_action(_InputActions.LOOK):
		return MOUSE_BUTTON_RIGHT
	if event.is_action(_InputActions.MIDDLE_CLICK):
		return MOUSE_BUTTON_MIDDLE

	return MOUSE_BUTTON_NONE


func _send_mouse_button(button_index: MouseButton, pressed: bool) -> void:
	var button := InputEventMouseButton.new()
	button.button_index = button_index
	button.pressed = pressed
	button.position = get_viewport().get_screen_transform() * _cursor_position
	button.global_position = button.position
	Input.parse_input_event(button)


func _on_joy_connection_changed(device: int, connected: bool) -> void:
	if not connected:
		_device_multipliers.erase(device)
		_stick_strengths.erase(device)
		_armed_stick_actions.erase(device)
		if device == _last_joypad_device:
			_stop_walking_character()
		return

	# Godot also reports pads that were already connected when the game started.
	if _device_multipliers.has(device):
		return

	var joy_name := Input.get_joy_name(device)
	_device_multipliers[device] = _get_device_speed_multiplier(
		joy_name, PopochiuUtils.e.settings.joypad_device_speed_multipliers
	)
	PopochiuUtils.print_normal(
		"Joypad %d connected: %s (cursor speed x%s)" % [
			device, joy_name, _device_multipliers[device]
		]
	)


func _walk_player() -> void:
	var stick := _get_stick_vector(
		_InputActions.WALK_LEFT,
		_InputActions.WALK_RIGHT,
		_InputActions.WALK_UP,
		_InputActions.WALK_DOWN
	)

	if PopochiuUtils.r.current != _walk_room:
		_walk_room = PopochiuUtils.r.current
		_is_waiting_walk_release = stick != Vector2.ZERO
		_stop_walking_character()

	if _is_waiting_walk_release:
		_is_waiting_walk_release = stick != Vector2.ZERO
		return

	var player: PopochiuCharacter = PopochiuUtils.c.player
	if stick == Vector2.ZERO or not _can_walk(player):
		_stop_walking_character()
		return

	_walking_character = player
	_active_device = InputDevice.JOYPAD
	player.walk_direction(stick)


func _can_walk(player: PopochiuCharacter) -> bool:
	return (
		is_instance_valid(player)
		and is_instance_valid(PopochiuUtils.r.current)
		and PopochiuUtils.r.current.is_ancestor_of(player)
		and player.can_move
		and not get_tree().paused
		and not PopochiuUtils.g.is_blocked
		and not PopochiuUtils.e.playing_queue
		and not PopochiuUtils.d.current_dialog
	)


func _stop_walking_character() -> void:
	if is_instance_valid(_walking_character):
		_walking_character.walk_direction(Vector2.ZERO)
	_walking_character = null


# Keeps the cursor on the object the player walked up to, so A acts on it without aiming.
func _update_cursor_snap(is_stick_walking: bool) -> void:
	var settings: PopochiuSettings = PopochiuUtils.e.settings
	var player: PopochiuCharacter = PopochiuUtils.c.player
	if not settings.direct_walk or not is_instance_valid(player):
		_release_snap_target()
		return

	if _snap_target != null and (
		not _is_snap_candidate(_snap_target, player)
		or _snap_room != PopochiuUtils.r.current
		or _is_beyond_release(
			player.global_position,
			_snap_target.to_global(_snap_target.walk_to_point),
			settings.cursor_snap_radius
		)
	):
		_release_snap_target()

	_overridden_snap_targets = _overridden_snap_targets.filter(
		func(clickable: PopochiuClickable) -> bool: return (
			is_instance_valid(clickable)
			and clickable.is_inside_tree()
			and not _is_beyond_release(
				player.global_position,
				clickable.to_global(clickable.walk_to_point),
				settings.cursor_snap_radius
			)
		)
	)

	if _active_device != InputDevice.JOYPAD:
		return

	if is_stick_walking:
		var candidates := _get_snap_candidates(player)
		var points := PackedVector2Array()
		for candidate in candidates:
			points.append(candidate.to_global(candidate.walk_to_point))
		var nearest := _get_nearest_in_radius(
			player.global_position, points, settings.cursor_snap_radius
		)
		if nearest != -1 and candidates[nearest] != _snap_target:
			_snap_target = candidates[nearest]
			_snap_room = PopochiuUtils.r.current
			_is_snap_overridden = false

	if _snap_target == null or _is_snap_overridden:
		return

	# Re-applied every frame so the cursor follows the object while the camera scrolls.
	var target := _get_snap_screen_position(_snap_target)
	if target.distance_to(_cursor_position) > _WARP_ECHO_TOLERANCE:
		_set_cursor_position(target)


func _get_snap_candidates(player: PopochiuCharacter) -> Array[PopochiuClickable]:
	var candidates: Array[PopochiuClickable] = []
	var room: PopochiuRoom = PopochiuUtils.r.current
	if not is_instance_valid(room):
		return candidates

	for node: Node in room.get_props() + room.get_hotspots() + room.get_characters():
		# The current target stays in the running even when overridden, so overriding it does not
		# hand the cursor to a farther object.
		if (
			node is PopochiuClickable
			and _is_snap_candidate(node, player)
			and (node == _snap_target or not node in _overridden_snap_targets)
		):
			candidates.append(node)
	return candidates


func _is_snap_candidate(clickable: PopochiuClickable, player: PopochiuCharacter) -> bool:
	return (
		is_instance_valid(clickable)
		and clickable != player
		and clickable.is_inside_tree()
		and clickable.is_enabled()
		and _is_snap_enabled(clickable.cursor_snap, _get_snap_project_default(clickable))
	)


func _get_snap_project_default(clickable: PopochiuClickable) -> bool:
	var settings: PopochiuSettings = PopochiuUtils.e.settings
	if clickable is PopochiuCharacter:
		return settings.cursor_snap_characters
	if clickable is PopochiuHotspot:
		return settings.cursor_snap_hotspots
	if clickable is PopochiuProp:
		return settings.cursor_snap_props
	return false


func _get_snap_screen_position(clickable: PopochiuClickable) -> Vector2:
	var global_point := clickable.global_position
	var polygon := clickable.get_node_or_null(^"InteractionPolygon") as CollisionPolygon2D
	if polygon:
		global_point = polygon.to_global(_get_polygon_center(polygon.polygon, Vector2.ZERO))
	return get_viewport().get_canvas_transform() * global_point


func _override_snap_target() -> void:
	if _snap_target == null:
		return

	_is_snap_overridden = true
	if not _snap_target in _overridden_snap_targets:
		_overridden_snap_targets.append(_snap_target)


func _release_snap_target() -> void:
	_snap_target = null
	_snap_room = null
	_is_snap_overridden = false


func _map_axis_actions() -> void:
	for action_name: String in [
		_InputActions.CURSOR_LEFT,
		_InputActions.CURSOR_RIGHT,
		_InputActions.CURSOR_UP,
		_InputActions.CURSOR_DOWN,
		_InputActions.WALK_LEFT,
		_InputActions.WALK_RIGHT,
		_InputActions.WALK_UP,
		_InputActions.WALK_DOWN,
	]:
		if not InputMap.has_action(action_name):
			continue

		for event in InputMap.action_get_events(action_name):
			if event is InputEventJoypadMotion:
				_axis_actions.get_or_add(event.axis, []).append(action_name)


func _on_joypad_motion(event: InputEventJoypadMotion) -> void:
	var strengths: Dictionary = _stick_strengths.get_or_add(event.device, {})
	var armed: Dictionary = _armed_stick_actions.get_or_add(event.device, {})
	for action_name: String in _axis_actions.get(event.axis, []):
		var strength := 0.0
		if event.is_action(action_name):
			strength = event.get_action_strength(action_name)
		if is_zero_approx(strength):
			armed[action_name] = true
		strengths[action_name] = strength if armed.has(action_name) else 0.0

		if strengths[action_name] > 0.0:
			_last_joypad_device = event.device


func _get_stick_vector(left: String, right: String, up: String, down: String) -> Vector2:
	var vector := Vector2.ZERO
	for strengths: Dictionary in _stick_strengths.values():
		vector += Vector2(
			strengths.get(right, 0.0) - strengths.get(left, 0.0),
			strengths.get(down, 0.0) - strengths.get(up, 0.0)
		)
	return vector.limit_length(1.0)


# Projects migrated without the joypad actions would otherwise flood the output with errors.
func _has_actions(action_names: Array[String]) -> bool:
	var missing := action_names.filter(
		func(action_name: String) -> bool: return not InputMap.has_action(action_name)
	)
	if missing.is_empty():
		return true

	PopochiuUtils.print_warning(
		"Joypad input disabled. Missing input actions: %s. Run Popochiu migrations." % [
			", ".join(missing)
		]
	)
	return false


# Maps stick [param magnitude] (0..1) to a speed factor (0..1) with an exponential curve: precise at
# small deflections, fast at large ones. A [param curve] of 0 or less is linear.
static func _get_cursor_response(magnitude: float, curve: float) -> float:
	var normalized := clampf(magnitude / _MAX_DEFLECTION, 0.0, 1.0)
	if curve <= 0.0:
		return normalized

	return (exp(curve * normalized) - 1.0) / (exp(curve) - 1.0)


# Returns the multiplier of the first key in [param multipliers] found in [param joy_name]
# (case-insensitive), or 1.0 when none matches. Compensates controllers with less precise sticks.
static func _get_device_speed_multiplier(joy_name: String, multipliers: Dictionary) -> float:
	for key: String in multipliers:
		if joy_name.containsn(key):
			return multipliers[key]

	return 1.0


# Returns how far the cursor moves this frame for [param stick]. [param speed] is in viewport
# widths per second at full deflection, so the feel is the same at any resolution.
static func _get_cursor_displacement(
	stick: Vector2,
	curve: float,
	speed: float,
	viewport_width: float,
	multiplier: float,
	delta: float
) -> Vector2:
	if stick == Vector2.ZERO:
		return Vector2.ZERO

	var response := _get_cursor_response(stick.length(), curve)
	return stick.normalized() * response * speed * viewport_width * multiplier * delta


# Resolves an object's [param snap] override against the project-wide [param project_default].
static func _is_snap_enabled(snap: PopochiuClickable.CursorSnap, project_default: bool) -> bool:
	match snap:
		PopochiuClickable.CursorSnap.ENABLED:
			return true
		PopochiuClickable.CursorSnap.DISABLED:
			return false

	return project_default


# Returns the index of the point nearest to [param origin] within [param radius], or -1. Ties keep
# the lower index, so the choice is stable between frames.
static func _get_nearest_in_radius(
	origin: Vector2, points: PackedVector2Array, radius: float
) -> int:
	var nearest := -1
	var nearest_distance := radius
	for index in points.size():
		var distance := origin.distance_to(points[index])
		if distance < nearest_distance or (nearest == -1 and distance <= radius):
			nearest = index
			nearest_distance = distance

	return nearest


static func _is_beyond_release(origin: Vector2, point: Vector2, radius: float) -> bool:
	return origin.distance_to(point) > radius * _SNAP_RELEASE_FACTOR


# Vertex average: close enough to the visual center for the convex-ish shapes clickables use.
static func _get_polygon_center(polygon: PackedVector2Array, fallback: Vector2) -> Vector2:
	if polygon.is_empty():
		return fallback

	var sum := Vector2.ZERO
	for point in polygon:
		sum += point
	return sum / polygon.size()


#endregion
