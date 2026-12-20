extends Node

# Read-only probe for FOB Command. F7 during a match writes
# user://fob_command/probe_<n>.json. It reads properties and signatures; it never
# calls game functions.

const MAX_DEPTH := 4
const MAX_ITEMS := 12
const MAX_TEXT := 200

var _api = null
var _count := 0


func _mod_init(api) -> void:
	_api = api
	_api.register_hotkey("fob_probe", KEY_F7, "Write FOB Command probe report", _write_report)
	_api.log_info("FOB Command Probe: loaded, press F7 in a match")


func _write_report() -> void:
	var game = _api.get_game()
	if game == null or not _api.is_in_match():
		_api.notify("Start a match first", "warn")
		return
	if _api.is_online_mp():
		_api.notify("Single-player only", "warn")
		return
	var supply = game.get("supply")
	var general = game.get("rts_commander")
	var report := {
		"team": _api.get_player_team(),
		"solo_split": _api.is_solo_split_active(),
		"game": _describe(game, false),
		"supply": _describe(supply, true),
		"general": _describe(general, true),
		"command": _describe(game.get("command"), false),
		"fobs": _samples(_prop(supply, "fobs")),
		"facilities": _samples(_prop(supply, "facilities")),
		"squads": _samples(_api.get_squads()),
		"soldiers": _samples(_api.get_soldiers()),
		"vehicles": _samples(_api.get_vehicles()),
	}
	# The general's helpers hold the decision code, so record their interfaces too.
	for helper in ["brain", "war", "ops", "economy", "ground", "scout", "armour", "engineer"]:
		report["general_" + helper] = _describe(_prop(general, helper), true)
	_count += 1
	var path := "user://fob_command/probe_%d.json" % _count
	if _api.save_json(path, report):
		_api.notify("Probe report %d saved" % _count)
		_api.log_info("wrote " + path)
	else:
		_api.notify("Could not save the probe report", "error")
		_api.log_error("could not write " + path)


func _prop(obj, prop: String):
	return obj.get(prop) if is_instance_valid(obj) else null


# Up to three entries, spread across the list so both teams are likely to appear.
func _samples(list) -> Array:
	var out := []
	if not (list is Array) or list.is_empty():
		return out
	var picked := {}
	for i in [0, list.size() / 2, list.size() - 1]:
		if picked.has(i):
			continue
		picked[i] = true
		out.append(_describe(list[i], true) if typeof(list[i]) == TYPE_OBJECT else _value(list[i], 0))
	return out


func _describe(obj, with_values: bool):
	if typeof(obj) != TYPE_OBJECT or not is_instance_valid(obj):
		return null
	var out := {"object": _label(obj), "methods": [], "properties": {}}
	var script = obj.get_script()
	if script != null:
		for m in script.get_script_method_list():
			var args := []
			for a in m.get("args", []):
				args.append("%s: %s" % [a.get("name", ""), type_string(int(a.get("type", 0)))])
			out["methods"].append({
				"name": m.get("name", ""),
				"args": args,
				"defaults": _value(m.get("default_args", []), 0),
			})
	for p in obj.get_property_list():
		if int(p.get("usage", 0)) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var key := str(p["name"])
			out["properties"][key] = _value(obj.get(key), 0) if with_values else type_string(int(p["type"]))
	return out


func _label(obj) -> String:
	var script = obj.get_script()
	var path: String = str(script.resource_path) if script != null else ""
	return "%s %s #%d" % [obj.get_class(), path, obj.get_instance_id()]


# Depth and length limits keep the report small and stop on circular references.
func _value(v, depth: int):
	match typeof(v):
		TYPE_NIL, TYPE_BOOL, TYPE_INT, TYPE_FLOAT:
			return v
		TYPE_OBJECT:
			return _label(v) if is_instance_valid(v) else "<freed>"
		TYPE_DICTIONARY:
			if depth >= MAX_DEPTH:
				return "{%d entries}" % v.size()
			var d := {}
			for k in v:
				if d.size() >= MAX_ITEMS * 3:
					d["..."] = v.size()
					break
				d[str(_value(k, MAX_DEPTH))] = _value(v[k], depth + 1)
			return d
		TYPE_ARRAY:
			if depth >= MAX_DEPTH:
				return "[%d entries]" % v.size()
			var a := []
			for item in v.slice(0, MAX_ITEMS):
				a.append(_value(item, depth + 1))
			if v.size() > MAX_ITEMS:
				a.append("... %d in all" % v.size())
			return a
	if typeof(v) >= TYPE_PACKED_BYTE_ARRAY:
		return "%s[%d] %s" % [type_string(typeof(v)), v.size(), str(v.slice(0, 4))]
	return str(v).left(MAX_TEXT)
