extends Node

# FOB Command: the F6 panel, and the clock that lets each FOB's commander think.

const THINK_EVERY := 3.0
const LATER := ["Search & Destroy", "Eliminate"]
const PRIORITY_NAMES := {1: "Low", 2: "Normal", 3: "High"}
const DOOR_REACH := 30.0  # new squads are noticed this close to their barracks
const TAG_NAME := "FobCommandTag"

var _api = null
var _link = null
var _commander_script: GDScript = null
var _buyer = null
var _diggers = null
var _seen_squads := {}  # squad instance ids, to notice newly trained ones
var _commanders := {}  # FOB instance id -> commander
var _guarded_flags := {}  # flags a FOB has guarded, so a lost one is retaken
var _next_number := 2
var _clock := 0.0
var _since_think := 0.0
var _wrote_constants := false
var _broken := false

var _panel: PanelContainer = null
var _rows: VBoxContainer = null
var _row_parts := {}  # FOB instance id -> {status, manual, defend}


func _mod_init(api) -> void:
	_api = api
	_link = _api.load_script("game_link.gd").new()
	_link.setup(_api)
	_commander_script = _api.load_script("commander.gd")
	_buyer = _api.load_script("purchasing.gd").new()
	_buyer.link = _link
	_diggers = _api.load_script("diggers.gd").new()
	_diggers.link = _link
	_api.register_setting("supply_floor", {
		"type": "int", "label": "FOBs never spend below (supply)", "default": 300, "min": 0, "max": 5000, "step": 50,
	})
	_api.register_setting("squads_wanted", {
		"type": "int", "label": "Squads per FOB (plus one per flag)", "default": 4, "min": 1, "max": 12, "step": 1,
	})
	_api.register_setting("auto_barracks", {
		"type": "int", "label": "New FOBs lay out a barracks at once (1 = yes, 0 = no)", "default": 1, "min": 0, "max": 1, "step": 1,
	})
	_api.register_setting("army_share", {
		"type": "int", "label": "Most of the army cap one FOB may hold (%)", "default": 25, "min": 5, "max": 100, "step": 5,
	})
	_api.register_setting("army_share_all", {
		"type": "int", "label": "Most of the army cap all FOBs together may hold (%)", "default": 60, "min": 5, "max": 100, "step": 5,
	})
	_api.register_setting("outposts_wanted", {
		"type": "int", "label": "Outposts per FOB (0 = none, the game allows 2)", "default": 2, "min": 0, "max": 2, "step": 1,
	})
	_api.register_setting("radius", {
		"type": "int", "label": "Defend radius (metres)", "default": 30, "min": 15, "max": 80, "step": 5,
	})
	_api.register_setting("smart_diggers", {
		"type": "int", "label": "Smart Auto diggers: nearest free digger to each job (1 = on, 0 = off)", "default": 1, "min": 0, "max": 1, "step": 1,
	})
	_api.register_setting("secure_range", {
		"type": "int", "label": "Search & Secure: hunt enemies within (metres)", "default": 150, "min": 50, "max": 400, "step": 10,
	})
	_api.register_setting("flag_range", {
		"type": "int", "label": "Guard flags within (metres, 0 = off)", "default": 150, "min": 0, "max": 400, "step": 10,
	})
	_api.register_hotkey("panel", KEY_F6, "Show or hide FOB Command", _toggle_panel)
	_api.register_quick_button("panel", "FOB Command", "F6", _toggle_panel)
	_api.on("match_started", func(_game): _reset())
	_api.on("match_ended", func(_game): _reset())
	_build_panel()
	_api.log_info("FOB Command ready, press F6 in a match")


func _mod_unload() -> void:
	_reset()


func _process(delta: float) -> void:
	if _api == null or _broken or get_tree().paused or not _active():
		return
	_clock += delta
	_since_think += delta
	if _since_think < THINK_EVERY:
		return
	_since_think = 0.0
	_sync_fobs()
	var squads: Array = _link.my_squads()
	if not _check_build(squads):
		return
	_hand_over_new_squads(squads)
	_buyer.supply_floor = float(_api.get_setting("supply_floor", 300))
	_buyer.squads_wanted = int(_api.get_setting("squads_wanted", 4))
	_buyer.outposts_wanted = int(_api.get_setting("outposts_wanted", 2))
	_buyer.auto_barracks = int(_api.get_setting("auto_barracks", 1)) == 1
	_buyer.fob_share = int(_api.get_setting("army_share", 25)) / 100.0
	_buyer.fobs_share = int(_api.get_setting("army_share_all", 60)) / 100.0
	var flags := _flags_by_fob()
	for id in _commanders:
		var c = _commanders[id]
		c.radius = float(_api.get_setting("radius", 30))
		c.secure_range = float(_api.get_setting("secure_range", 150))
		for event in c.think(_clock, squads, _front_of(c), flags.get(id, {})):
			_api.log_info(event)
			if event.begins_with("You took"):
				_api.notify(event)
		_buyer.fill(c, _clock, flags.get(id, {}).size())
	for event in _buyer.buy(_commanders.values(), _clock):
		_api.log_info(event)
	if int(_api.get_setting("smart_diggers", 1)) == 1:
		for event in _diggers.think(_clock):
			_api.log_info(event)
			_api.notify(event)
	elif not _diggers.managed.is_empty():
		_diggers.release()
		_api.notify("Diggers handed back to the game's auto build")
	for id in _commanders:
		var why: String = _buyer.explain(_commanders[id], _clock)
		if not why.is_empty():
			_api.log_info(why)
	_refresh()


func _active() -> bool:
	return _api.is_in_match() and not _api.is_online_mp()


func _reset() -> void:
	for id in _commanders:
		_remove_tag(_commanders[id].fob)
	_commanders.clear()
	_diggers.managed.clear()
	_guarded_flags.clear()
	_seen_squads.clear()
	_next_number = 2
	_clock = 0.0
	_since_think = 0.0
	_wrote_constants = false
	_broken = false
	if is_instance_valid(_panel):
		_panel.hide()
		_rebuild_rows()


# Stop cleanly if a game update changed the squad interface.
func _check_build(squads: Array) -> bool:
	if squads.is_empty():
		return true
	var missing: Array = _link.missing_from(squads[0])
	if not missing.is_empty():
		_broken = true
		_api.log_error("This game build lacks: " + ", ".join(missing))
		_api.notify("FOB Command is off: the game update changed squads", "error", 8.0)
		return false
	if not _wrote_constants:
		_wrote_constants = true
		for sq in squads:
			_seen_squads[sq.get_instance_id()] = true
		_link.find_flags()
		_link.write_constants("user://fob_command/constants.json")
	return true


func _sync_fobs() -> void:
	var current := {}
	for fob in _link.my_fobs():
		current[fob.get_instance_id()] = fob
	var changed := false
	for id in _commanders.keys():
		if not current.has(id):
			_api.notify("%s is lost" % _commanders[id].title, "warn")
			_remove_tag(_commanders[id].fob)
			_commanders.erase(id)
			changed = true
	for id in current:
		if _commanders.has(id):
			continue
		var c = _commander_script.new()
		c.link = _link
		c.fob = current[id]
		if c.fob.get("og"):
			c.title = "Main base"
		else:
			c.title = "FOB %d" % _next_number
			_next_number += 1
		_commanders[id] = c
		changed = true
	if changed:
		_rebuild_rows()


# A new squad at a barracks where a FOB has one in training belongs to that FOB.
# It must be about the size ordered: crews bailing out of vehicles also appear as squads.
func _hand_over_new_squads(squads: Array) -> void:
	for sq in squads:
		var squad_id: int = sq.get_instance_id()
		if _seen_squads.has(squad_id) or _link.strength(sq) == 0:
			continue
		_seen_squads[squad_id] = true
		if sq.get("medical"):
			continue
		for id in _commanders:
			var c = _commanders[id]
			var order = null
			for o in c.orders:
				if _fits_order(sq, o):
					order = o
					break
			if order != null:
				c.orders.erase(order)
				c.add_squad(sq)
				_api.log_info("%s received a new squad" % c.title)
				break


func _fits_order(sq, order: Dictionary) -> bool:
	var men: int = _link.strength(sq)
	return (
		is_instance_valid(order["shed"])
		and men <= order["men"] and men * 2 > order["men"]
		and _link.flat_distance(_link.position_of(sq), order["shed"].global_position) < DOOR_REACH
	)


# Each flag goes to the nearest defending FOB in range. Enemy flags are left alone,
# unless we were guarding them when they fell.
func _flags_by_fob() -> Dictionary:
	var reach := float(_api.get_setting("flag_range", 150))
	var out := {}
	var flags: Dictionary = _link.flags()
	for flag_id in flags:
		var flag: Dictionary = flags[flag_id]
		var enemy_held: bool = flag["team"] >= 0 and flag["team"] != _api.get_player_team()
		if enemy_held and not _guarded_flags.has(flag_id):
			continue
		var nearest := 0
		var nearest_d := reach
		for id in _commanders:
			if _commanders[id].mode != "defend":
				continue
			var d: float = _link.flat_distance(_commanders[id].fob.global_position, flag["at"])
			if d < nearest_d:
				nearest_d = d
				nearest = id
		if nearest != 0:
			if not out.has(nearest):
				out[nearest] = {}
			out[nearest][flag_id] = flag["at"]
	for id in _commanders:
		for p in _commanders[id].posts:
			if p["flag"] != 0:
				_guarded_flags[p["flag"]] = true
	return out


# With nothing spotted: face away from the main base; the main base faces the map centre.
func _front_of(c) -> Vector3:
	var at: Vector3 = c.fob.global_position
	var away := -at
	for id in _commanders:
		var other = _commanders[id].fob
		if other.get("og") and not is_same(other, c.fob):
			away = at - other.global_position
	away.y = 0.0
	return away.normalized() if away.length() > 1.0 else Vector3.FORWARD


func _set_mode(id: int, mode: String) -> void:
	_commanders[id].set_mode(mode)
	_api.log_info("%s set to %s" % [_commanders[id].title, mode])
	_refresh()


func _add_selected(id: int) -> void:
	var added := 0
	var refused := 0
	for sq in _link.held_squads():
		if sq.get("medical"):
			refused += 1
			continue
		for other in _commanders:
			if other != id:
				_commanders[other].remove_squad(sq)
		_commanders[id].add_squad(sq)
		added += 1
	if added > 0:
		_api.notify("%d squad(s) given to %s" % [added, _commanders[id].title])
	elif refused > 0:
		_api.notify("Medical squads stay with you", "warn")
	else:
		_api.notify("Select one or more squads first", "warn")
	_refresh()


func _release(id: int) -> void:
	_commanders[id].posts.clear()
	_refresh()


func _cycle_priority(id: int) -> void:
	_commanders[id].priority = _commanders[id].priority % 3 + 1
	_refresh()


func _toggle_pause(id: int) -> void:
	_commanders[id].paused = not _commanders[id].paused
	_refresh()


func _toggle_outposts(id: int) -> void:
	_commanders[id].build_outposts = not _commanders[id].build_outposts
	_refresh()


func _toggle_defences(id: int) -> void:
	_commanders[id].build_defences = not _commanders[id].build_defences
	_refresh()


func _cancel_item(id: int, item: Dictionary) -> void:
	var c = _commanders[id]
	c.queue = c.queue.filter(func(i): return not is_same(i, item))
	c.avoid[item["tool"]] = _clock + 120.0  # do not queue it straight back
	_refresh()


# --- Panel ---------------------------------------------------------------

func _toggle_panel() -> void:
	if not _active():
		_api.notify("FOB Command works in single-player matches", "warn")
		return
	_sync_fobs()
	if not _panel.visible:
		_link.find_flags()
	_panel.visible = not _panel.visible
	_refresh()


func _build_panel() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 90
	_panel = PanelContainer.new()
	_panel.position = Vector2(24, 130)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.hide()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	var heading := Label.new()
	heading.text = "FOB COMMAND  (F6 to close)"
	box.add_child(heading)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 12)
	box.add_child(_rows)
	_panel.add_child(box)
	layer.add_child(_panel)
	_api.add_overlay(layer)


func _rebuild_rows() -> void:
	_row_parts.clear()
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	for id in _commanders:
		var row := VBoxContainer.new()
		var status := Label.new()
		row.add_child(status)
		var modes := HBoxContainer.new()
		var manual := _button(modes, "Manual", _set_mode.bind(id, "manual"))
		var defend := _button(modes, "Defend", _set_mode.bind(id, "defend"))
		var secure := _button(modes, "Search & Secure", _set_mode.bind(id, "secure"))
		manual.toggle_mode = true
		defend.toggle_mode = true
		secure.toggle_mode = true
		for later in LATER:
			_button(modes, later, Callable()).disabled = true
		row.add_child(modes)
		var actions := HBoxContainer.new()
		_button(actions, "Add selected squads", _add_selected.bind(id))
		_button(actions, "Release squads", _release.bind(id))
		var priority := _button(actions, "", _cycle_priority.bind(id))
		var pause := _button(actions, "Pause buying", _toggle_pause.bind(id))
		pause.toggle_mode = true
		var outposts := _button(actions, "Build outposts", _toggle_outposts.bind(id))
		outposts.toggle_mode = true
		var defences := _button(actions, "Build defences", _toggle_defences.bind(id))
		defences.toggle_mode = true
		row.add_child(actions)
		var queue_note := Label.new()
		row.add_child(queue_note)
		var queue_box := HBoxContainer.new()
		row.add_child(queue_box)
		_rows.add_child(row)
		_row_parts[id] = {
			"status": status, "manual": manual, "defend": defend, "secure": secure, "priority": priority,
			"pause": pause, "outposts": outposts, "defences": defences, "queue_note": queue_note, "queue_box": queue_box, "shown": [],
		}
	_panel.reset_size()
	_refresh()


func _button(parent: Node, text: String, pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE  # keep game keys from pressing it
	if pressed.is_valid():
		b.pressed.connect(pressed)
	parent.add_child(b)
	return b


func _refresh() -> void:
	for id in _row_parts:
		if not _commanders.has(id):
			continue
		var c = _commanders[id]
		var parts: Dictionary = _row_parts[id]
		var outposts: Array = _link.outposts_of(c.fob) if is_instance_valid(c.fob) else []
		var crew := 0
		for post in outposts:
			crew += _link.crew_size(post)
		parts["status"].text = "%s:  %d squads, %d men, %d flags guarded, %d outposts with %d crew" % [
			c.title, c.posts.size(), c.men(), c.flags_guarded(), outposts.size(), crew
		]
		var cap: float = _link.army_cap()
		if cap > 0.0 and is_instance_valid(c.fob):
			parts["status"].text += ", army %.0f of %.0f allowed" % [_buyer.army_held(c), cap * _buyer.fob_share]
		parts["outposts"].set_pressed_no_signal(c.build_outposts)
		parts["defences"].set_pressed_no_signal(c.build_defences)
		if c.defence_step > 0 or c.defence_rings > 0:
			parts["status"].text += ", defences %d of %d laid, %d rings" % [c.defence_step, _link.DEFENCES.size(), c.defence_rings]
		parts["manual"].set_pressed_no_signal(c.mode == "manual")
		parts["defend"].set_pressed_no_signal(c.mode == "defend")
		parts["secure"].set_pressed_no_signal(c.mode == "secure")
		if c.mode == "secure":
			parts["status"].text += ", %d hunting" % c.hunting
		parts["priority"].text = "Priority: " + PRIORITY_NAMES[c.priority]
		parts["pause"].set_pressed_no_signal(c.paused)
		parts["queue_note"].text = _queue_words(c)
		_show_queue(id, c, parts)
		_update_tag(c)


func _queue_words(c) -> String:
	var words := "%d in training" % c.orders.size()
	var why: String = _buyer.reason(c, _clock)
	return words if why.is_empty() else "%s. Not buying: %s" % [words, why]


# One button per waiting item; clicking cancels it. Rebuilt only when the queue changes.
func _show_queue(id: int, c, parts: Dictionary) -> void:
	var shown: Array = parts["shown"]
	if shown.size() == c.queue.size():
		var same := true
		for i in shown.size():
			same = same and is_same(shown[i], c.queue[i])
		if same:
			return
	parts["shown"] = c.queue.duplicate()
	var box: HBoxContainer = parts["queue_box"]
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	for item in c.queue:
		var b := _button(box, "%s  x" % _buyer.item_name(item), _cancel_item.bind(id, item))
		b.tooltip_text = "Click to cancel"


# Name above each FOB while the panel is open, so rows can be matched to the map.
func _update_tag(c) -> void:
	if not is_instance_valid(c.fob):
		return
	var tag = c.fob.get_node_or_null(TAG_NAME)
	if tag == null:
		tag = Label3D.new()
		tag.name = TAG_NAME
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.no_depth_test = true
		tag.pixel_size = 0.06
		tag.font_size = 64
		tag.outline_size = 16
		tag.position = Vector3(0, 14, 0)
		c.fob.add_child(tag)
	tag.text = "%s\n%s" % [c.title, c.mode.to_upper()]
	tag.visible = _panel.visible


func _remove_tag(fob) -> void:
	if is_instance_valid(fob):
		var tag = fob.get_node_or_null(TAG_NAME)
		if tag != null:
			tag.queue_free()
