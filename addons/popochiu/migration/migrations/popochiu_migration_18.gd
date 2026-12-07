@tool
class_name PopochiuMigration18
extends PopochiuMigration

const VERSION = 18
const DESCRIPTION = "Add joypad bindings to Popochiu input actions"
const STEPS = [
	"Add joypad events to existing Popochiu input actions",
	"Create missing Popochiu input actions",
]
const InputActions = preload("res://addons/popochiu/engine/others/input_actions.gd")
const DEFAULT_DEADZONE := 0.5


#region Virtual ####################################################################################
func _do_migration() -> bool:
	return await PopochiuMigrationHelper.execute_migration_steps(
		self,
		[
			_add_joypad_events_to_existing_actions,
			_create_missing_actions,
		]
	)


func _is_reload_required() -> bool:
	return false


#endregion

#region Private ####################################################################################
# The plugin only creates actions that do not exist, so projects created before joypad support
# never get the new joypad events. User-added events are kept.
func _add_joypad_events_to_existing_actions() -> Completion:
	var changed := false

	for action: Dictionary in InputActions.ACTIONS:
		var setting_name: String = "input/" + action.name
		if not action.has("joy_button") or not ProjectSettings.has_setting(setting_name):
			continue

		var setting: Dictionary = ProjectSettings.get_setting(setting_name)
		var events: Array = setting.get("events", [])
		if _has_joypad_button(events, action.joy_button):
			continue

		var joypad_event := InputEventJoypadButton.new()
		joypad_event.device = InputActions.ALL_DEVICES
		joypad_event.button_index = action.joy_button
		events.append(joypad_event)
		setting.events = events
		ProjectSettings.set_setting(setting_name, setting)
		changed = true

	if not changed:
		return Completion.IGNORED

	ProjectSettings.save()
	return Completion.DONE


func _create_missing_actions() -> Completion:
	var changed := false

	for action: Dictionary in InputActions.ACTIONS:
		var setting_name: String = "input/" + action.name
		if ProjectSettings.has_setting(setting_name):
			continue

		ProjectSettings.set_setting(
			setting_name,
			{
				deadzone = float(action.get("deadzone", DEFAULT_DEADZONE)),
				events = InputActions.build_events(action),
			}
		)
		changed = true

	if not changed:
		return Completion.IGNORED

	ProjectSettings.save()
	return Completion.DONE


func _has_joypad_button(events: Array, button_index: JoyButton) -> bool:
	return events.any(
		func(event: InputEvent) -> bool:
			return event is InputEventJoypadButton and event.button_index == button_index
	)


#endregion
