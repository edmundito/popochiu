---
weight: 3044
---

# Joypad Support

Popochiu games can be played with a joypad on Windows, macOS, Linux and Steam Deck. Every GUI template works unchanged: the joypad moves the same cursor the mouse does and clicks where it points.

## Controls

| Input | Action | Input Map action |
|---|---|---|
| Right stick | Moves the cursor | `popochiu-cursor-left/right/up/down` |
| Left stick | Walks the player-controlled character (needs Direct Walk) | `popochiu-walk-left/right/up/down` |
| A | Left click | `popochiu-interact` |
| B | Right click | `popochiu-look` |
| X | Middle click | `popochiu-middle-click` |
| Start | Skip | `popochiu-skip` |

Buttons are positional. On Nintendo controllers the same buttons are labelled **B**, **A** and **Y**.

To remap a control, edit its action in **Project Settings > Input Map**. Popochiu never overwrites events you add there.

The cursor moves slowly and precisely with a slight tilt and speeds up exponentially as the stick tilts further. Moving the mouse takes over from the joypad at any time, and the cursor continues from wherever the mouse left it.

## Walking with the left stick

Walking with the left stick is off by default. Turn on **Project Settings > Popochiu > Input > Direct Walk > Enabled** to enable it.

The character walks through the room's walkable areas and slides along their edges. Characters with `ignore_walkable_areas` enabled move freely.

Clicks and scripted walks take priority. If the player clicks somewhere, or a script calls `walk()`, while the stick is held, the character follows that walk and ignores the stick until it is released. The stick is also ignored during cutscenes, dialogs, while the GUI is blocked, and when the character's `can_move` is off. After a room change, the stick has to be released before it walks again.

Followers react once per stick walk, as they do for clicks.

## Cursor snap

When the player walks up to an object with the left stick, the cursor can jump onto it, so **A** acts on it without aiming with the right stick. Cursor snap needs **Direct Walk** on.

An object is in reach when the player is within the cursor snap **Radius** of its walk-to point, the same spot clicking the object walks to. The cursor lands on the center of the object's interaction polygon and the object is hovered as if the mouse were over it.

Choose which types of object snap with **Characters**, **Hotspots** and **Props** under **Project Settings > Popochiu > Input > Direct Walk > Cursor Snap**, next to **Radius**. Override it per object with its **Cursor Snap** property:

| Value | Snaps |
|---|---|
| Project Default | When the project setting for the object's type is on. The inspector shows its current value, e.g. **Project Default (Disabled)**. |
| Enabled | Always, even when the project setting is off. |
| Disabled | Never, even when the project setting is on. |

For example:

- **Every object:** turn on all three.
- **Exits only:** turn on Hotspots and set decorative hotspots to **Disabled**.
- **Talk-heavy games:** turn on Characters.
- **Only doors:** leave all three off and set the door hotspots to **Enabled**.

The player character is never a snap target. Change `cursor_snap` from scripts to turn snapping on or off for an object at runtime:

```gdscript
$Hotspots/Door.cursor_snap = PopochiuClickable.CursorSnap.ENABLED
```

The object keeps its value when the player leaves and returns to the room.

The project-wide settings can change at runtime too, through `E.settings`. They reset to the Project Settings values on the next launch:

```gdscript
E.settings.cursor_snap_hotspots = true
E.settings.cursor_snap_radius = 32.0
```

How snapping behaves:

- Only walks driven by the stick snap. Click and scripted walks never do, even while the stick is held.
- If several objects are in reach, the nearest wins. Walking closer to another object moves the cursor to it.
- Moving the cursor with the right stick or the mouse leaves the object. The cursor does not snap back to it, even after snapping to a nearby object, until the player walks away and returns.
- The object is released once the player is 1.5 times the radius away from its walk-to point, or when it is hidden or made unclickable.
- While snapped, the cursor follows the object if the camera scrolls.

## Settings

Find these in **Project Settings > Popochiu > Input**.

!!! note
    Godot does not show descriptions for addon settings in Project Settings. The descriptions are in this table, and in Godot's built-in help: search for `PopochiuSettings`.

### Direct Walk

| Setting | Default | Description |
|---|---|---|
| Enabled | `false` | Lets players walk the player-controlled character with the left stick, as well as by clicking. |

#### Cursor Snap

Snapping only happens during direct walks, so these settings have no effect while Direct Walk is off.

| Setting | Default | Description |
|---|---|---|
| Characters | `false` | Snaps the cursor to a character when the player walks up to it with Direct Walk. Each character can override it. |
| Hotspots | `false` | Same, for hotspots. |
| Props | `false` | Same, for props. |
| Radius | `24.0` | Distance, in room pixels, from an object's walk-to point within which the cursor snaps to it. |

### Joypad

| Setting | Default | Description |
|---|---|---|
| Enabled | `true` | Turns joypad support on: the right stick moves the cursor and A/B/X click. Walking with the left stick also needs Direct Walk. When off, sticks and A/B/X do nothing. Start still skips, since `popochiu-skip` is a regular Input Map action. |
| Cursor Speed | `1.0` | Viewport widths per second the cursor travels at full right stick tilt. |
| Cursor Response Curve | `2.5` | How much slower small tilts are than large ones. `0` is linear. |
| Device Speed Multipliers | `{"Joy-Con": 0.6, "Nintendo": 0.6}` | Cursor speed multiplier per controller. Controllers matching no key use `1.0`. |

### Device speed multipliers

Some controllers have shorter or less precise sticks, so the cursor feels too fast on them. Each key in **Device Speed Multipliers** is matched, case-insensitively, against the controller's name. The first key found in the name wins. Controllers that match no key use `1.0`.

Controller names depend on the operating system and drivers. Popochiu prints each controller's name to the Output panel when it connects, e.g. `Joypad 0 connected: Nintendo Switch Joy-Con (L/R) (cursor speed x0.6)`. Use that name to pick a key.

!!! note
    Steam Input may present any controller as a virtual Xbox controller, so its real name never reaches the game. In that case, multipliers keyed on the real name do not apply.

## Changing settings at runtime

Popochiu creates a `PopochiuJoypad` node when joypad support is enabled. Access it with `PopochiuUtils.joypad`, which is `null` when joypad support is disabled.

```gdscript
# E.g. from an in-game settings slider.
func _on_cursor_speed_slider_value_changed(value: float) -> void:
	PopochiuUtils.joypad.cursor_speed = value


# Show button prompts only to joypad players.
func _process(_delta: float) -> void:
	$ButtonPrompts.visible = (
		PopochiuUtils.joypad.active_device == PopochiuJoypad.InputDevice.JOYPAD
	)
```

`active_device` is read-only. It changes to `JOYPAD` when the joypad moves the cursor or clicks, and back to `MOUSE` when the mouse moves.

To make the player walk in a direction from your own code, call `walk_direction()` on the character every frame while the direction is held, and with `Vector2.ZERO` to stop:

```gdscript
C.player.walk_direction(Vector2.LEFT)
```

`is_walking_by_direction()` returns `true` while `walk_direction()` is driving the walk, and `false` once a click or scripted walk takes over.

## Limitations

- The D-pad does not navigate GUI buttons yet. Use the cursor.
- Console builds are not supported.
- Projects created before joypad support get the joypad bindings through the Popochiu migration offered when the project is opened in the editor.
