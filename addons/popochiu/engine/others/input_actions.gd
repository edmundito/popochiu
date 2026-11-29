# @popochiu-docs-ignore-class
const INTERACT := 'popochiu-interact'
const LOOK := 'popochiu-look'
const MIDDLE_CLICK := 'popochiu-middle-click'
const SKIP := 'popochiu-skip'
const WALK_LEFT := 'popochiu-walk-left'
const WALK_RIGHT := 'popochiu-walk-right'
const WALK_UP := 'popochiu-walk-up'
const WALK_DOWN := 'popochiu-walk-down'
const CURSOR_LEFT := 'popochiu-cursor-left'
const CURSOR_RIGHT := 'popochiu-cursor-right'
const CURSOR_UP := 'popochiu-cursor-up'
const CURSOR_DOWN := 'popochiu-cursor-down'
# Lower than Godot's 0.5 default so small stick deflections still give precise cursor control.
const STICK_DEADZONE := 0.2
# InputEvent device matching every connected joypad, not only the first one.
const ALL_DEVICES := -1
const ACTIONS := [
	{
		name = INTERACT,
		button = MOUSE_BUTTON_LEFT,
		joy_button = JOY_BUTTON_A
	},
	{
		name = LOOK,
		button = MOUSE_BUTTON_RIGHT,
		joy_button = JOY_BUTTON_B
	},
	{
		name = MIDDLE_CLICK,
		button = MOUSE_BUTTON_MIDDLE,
		joy_button = JOY_BUTTON_X
	},
	{
		name = SKIP,
		key = KEY_ESCAPE,
		joy_button = JOY_BUTTON_START
	},
	{
		name = WALK_LEFT, joy_axis = JOY_AXIS_LEFT_X, joy_axis_value = -1.0,
		deadzone = STICK_DEADZONE
	},
	{
		name = WALK_RIGHT, joy_axis = JOY_AXIS_LEFT_X, joy_axis_value = 1.0,
		deadzone = STICK_DEADZONE
	},
	{
		name = WALK_UP, joy_axis = JOY_AXIS_LEFT_Y, joy_axis_value = -1.0,
		deadzone = STICK_DEADZONE
	},
	{
		name = WALK_DOWN, joy_axis = JOY_AXIS_LEFT_Y, joy_axis_value = 1.0,
		deadzone = STICK_DEADZONE
	},
	{
		name = CURSOR_LEFT, joy_axis = JOY_AXIS_RIGHT_X, joy_axis_value = -1.0,
		deadzone = STICK_DEADZONE
	},
	{
		name = CURSOR_RIGHT, joy_axis = JOY_AXIS_RIGHT_X, joy_axis_value = 1.0,
		deadzone = STICK_DEADZONE
	},
	{
		name = CURSOR_UP, joy_axis = JOY_AXIS_RIGHT_Y, joy_axis_value = -1.0,
		deadzone = STICK_DEADZONE
	},
	{
		name = CURSOR_DOWN, joy_axis = JOY_AXIS_RIGHT_Y, joy_axis_value = 1.0,
		deadzone = STICK_DEADZONE
	},
]


# Builds the default input events of [param action], one of the [constant ACTIONS] entries.
static func build_events(action: Dictionary) -> Array[InputEvent]:
	var events: Array[InputEvent] = []

	if action.has("button"):
		var mouse_button := InputEventMouseButton.new()
		mouse_button.button_index = action.button
		events.append(mouse_button)
	elif action.has("key"):
		var key := InputEventKey.new()
		key.keycode = action.key
		events.append(key)

	if action.has("joy_button"):
		var joy_button := InputEventJoypadButton.new()
		joy_button.device = ALL_DEVICES
		joy_button.button_index = action.joy_button
		events.append(joy_button)
	elif action.has("joy_axis"):
		var joy_motion := InputEventJoypadMotion.new()
		joy_motion.device = ALL_DEVICES
		joy_motion.axis = action.joy_axis
		joy_motion.axis_value = action.joy_axis_value
		events.append(joy_motion)

	return events
