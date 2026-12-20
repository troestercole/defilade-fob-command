extends RefCounted

# The only file that touches Defilade's own objects. When a game update renames
# something, this is the place to fix it.

const SQUAD_METHODS := ["order_move", "order_work", "alive", "centre", "in_contact", "_now"]
const SQUAD_PROPS := ["cmd", "cmd_at", "known", "members", "medical", "retreat"]
const THREAT_MAX_AGE := 60.0
const SAME_FLAG := 26.0  # the game may fly two flags over one objective

var _api = null
var _flags: Array = []
var _codes := {}          # the command script's constants: Tool, TOOL_UNIT, ...
var shed_rules = null     # facility.gd, whose static placement_error checks a site

const FACILITY_SCRIPT := "res://scripts/logistics/facility.gd"
const SITES_A_LOOK := 10  # placement checks are slow, so spread them out
const SITE_RINGS := [26.0, 32.0, 38.0, 44.0]  # sheds must stand within 46 m of a base
const SITE_ANGLES := 16
const SHED_QUEUE_MAX := 3


func setup(api) -> void:
	_api = api


# Built FOBs that belong to the player, not to an allied commander.
func my_fobs() -> Array:
	var supply = _part("supply")
	if supply == null or not (supply.get("fobs") is Array):
		return []
	var team: int = _api.get_player_team()
	var out := []
	for fob in supply.get("fobs"):
		if not is_instance_valid(fob) or fob.get("team") != team or not fob.get("built"):
			continue
		if supply.has_method("mine_now") and not supply.mine_now(fob):
			continue
		out.append(fob)
	return out


func my_squads() -> Array:
	return _command_list("my_squads")


func held_squads() -> Array:
	return _command_list("held_squads")


# Names whatever this game build lacks; empty when the squad can be commanded.
func missing_from(sq) -> Array:
	var out := []
	for m in SQUAD_METHODS:
		if not sq.has_method(m):
			out.append(m)
	for p in SQUAD_PROPS:
		if not (p in sq):
			out.append(p)
	return out


# Walks the whole scene, so call it rarely; flags do not move.
func find_flags() -> void:
	_flags = _api.find_nodes_by_script("world/town_flag.gd")


# {id: {at, team}} of every flag objective. Who holds a flag is shown to all players.
func flags() -> Dictionary:
	var out := {}
	for flag in _flags:
		if not is_instance_valid(flag) or not flag.is_inside_tree():
			continue
		var at: Vector3 = flag.global_position
		if not out.values().any(func(f): return flat_distance(f["at"], at) < SAME_FLAG):
			out[flag.get_instance_id()] = {"at": at, "team": int(flag.get("team"))}
	return out


func strength(sq) -> int:
	if not is_instance_valid(sq):
		return 0
	var living = sq.alive()
	return living.size() if living is Array else int(living)


func position_of(sq) -> Vector3:
	return sq.centre()


func is_busy(sq) -> bool:
	return bool(sq.in_contact()) or sq.get("retreat") != null


func has_order(sq) -> bool:
	return int(sq.get("cmd")) != 0


func order_point(sq) -> Vector3:
	return sq.get("cmd_at")


func send(sq, at: Vector3, facing: Vector3) -> void:
	sq.order_move(at, facing)


func send_to_work(sq, at: Vector3) -> void:
	sq.order_work(at)


# --- Buying --------------------------------------------------------------

func supply_left() -> float:
	return float(_part("command").budget())


func price(tool: String) -> float:
	return float(_part("command").price_of(_tool(tool)))


func tool_name(tool: String) -> String:
	return str(_code("TOOL_NAME")[_tool(tool)])


# The FOB's building that is, or that trains, the given tool. May be unfinished.
func shed_of(fob, tool: String):
	var t := _tool(tool)
	var kind: int = _code("TOOL_FACILITY")[t]
	if kind < 0:
		kind = _code("_TOOL_TRAINER")[t]
	for shed in _sheds(fob):
		if int(shed.get("kind")) == kind:
			return shed
	return null


func unfinished_shed(fob):
	for shed in _sheds(fob):
		if not shed.get("built"):
			return shed
	return null


# Men in a full squad of this kind.
func squad_size(tool: String) -> int:
	var t := _tool(tool)
	return int(_part("supply").men_for(_code("_TOOL_TRAINER")[t], _code("TOOL_UNIT")[t]))


# Orders a squad at this exact building. Returns "" or what is in the way.
func train_squad(tool: String, shed) -> String:
	var command = _part("command")
	var supply = _part("supply")
	var team: int = _api.get_player_team()
	var t := _tool(tool)
	var trainer: int = _code("_TOOL_TRAINER")[t]
	var unit: int = _code("TOOL_UNIT")[t]
	if not command.tool_available(t):
		return "not available"
	var men_needed := int(supply.men_for(trainer, unit))
	if not supply.has_men(team, men_needed):
		return "not enough men"
	if not supply.has_force_room(team, float(command._cap_weight(t))):
		return "army is full"
	var waiting: int = shed.get("queue").size()
	if waiting >= SHED_QUEUE_MAX:
		return "barracks is busy"
	var cost := price(tool)
	var supply_before := supply_left()
	var men_before := float(supply.men(team))
	var answer = supply.train(team, trainer, unit, cost, false, shed)
	var ordered: bool = shed.get("queue").size() > waiting
	_settle("%s answer=%s ordered=%s" % [tool, answer, ordered], ordered, cost, supply_before)
	if not ordered:
		return "barracks refused"
	if float(supply.men(team)) > men_before - men_needed * 0.5:
		supply.spend_men(team, men_needed)
	return ""


# Looks at a few sites per call and builds on the first good one. Returns "" or why not.
func build_near(fob, tool: String, search: Dictionary, rear: Vector3) -> String:
	if shed_rules == null:
		shed_rules = load(FACILITY_SCRIPT)
	var game = _api.get_game()
	var supply = _part("supply")
	var team: int = _api.get_player_team()
	var kind: int = _code("TOOL_FACILITY")[_tool(tool)]
	var problem := "looking for a site"
	for i in SITES_A_LOOK:
		var n: int = search["site_try"] % (SITE_RINGS.size() * SITE_ANGLES)
		search["site_try"] += 1
		# Fan out from the rear: 0, +1, -1, +2, -2 steps ...
		var step := n % SITE_ANGLES
		var turn := ceili(step / 2.0) * (1 if step % 2 == 1 else -1) * TAU / SITE_ANGLES
		var at: Vector3 = fob.global_position + rear.rotated(Vector3.UP, turn) * SITE_RINGS[n / SITE_ANGLES]
		at.y = float(supply.ground_y(at))
		var refusal := str(shed_rules.placement_error(game, at, team, kind))
		if not refusal.is_empty():
			problem = "no site yet: " + refusal.to_lower()
			continue
		var cost := price(tool)
		var supply_before := supply_left()
		var count: int = supply.get("facilities").size()
		var answer = supply.build_facility(at, team, kind)
		var sited: bool = supply.get("facilities").size() > count
		_settle("%s answer=%s sited=%s at=%s" % [tool, answer, sited, at], sited, cost, supply_before)
		return "" if sited else "site refused"
	return problem


# Pays only if the game did not, and records both sides for checking.
func _settle(what: String, done: bool, cost: float, supply_before: float) -> void:
	var game_paid := supply_left() <= supply_before - cost * 0.5
	if done and not game_paid:
		_part("command").charge(roundi(cost))
	_api.log_info("purchase %s cost=%.0f supply %.0f -> %.0f game_paid=%s" % [
		what, cost, supply_before, supply_left(), game_paid
	])


func _sheds(fob) -> Array:
	var facilities = _part("supply").get("facilities")
	return facilities.filter(func(f): return is_instance_valid(f) and is_same(f.get("host"), fob) and f.get("team") == fob.get("team"))


func _tool(name: String) -> int:
	return _code("Tool")[name]


func _code(name: String):
	if _codes.is_empty():
		_codes = _part("command").get_script().get_script_constant_map()
	return _codes[name]


# Nearest enemy our own squads have recently seen, or null. Never reads hidden units.
func nearest_threat(squads: Array, at: Vector3, reach: float):
	var best = null
	var best_d := reach
	for sq in squads:
		if not is_instance_valid(sq):
			continue
		var now := float(sq._now())
		var known: Dictionary = sq.get("known")
		for id in known:
			var seen: Dictionary = known[id]
			if now - float(seen["time"]) > THREAT_MAX_AGE:
				continue
			var pos: Vector3 = seen["pos"]
			var d := flat_distance(pos, at)
			if d < best_d:
				best_d = d
				best = pos
	return best


func flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# Named constants of the scripts the next modes need (order, unit and building codes).
func write_constants(path: String) -> void:
	var sources := {"command": _part("command"), "supply": _part("supply"), "general": _part("rts_commander")}
	var squads: Array = _api.get_squads()
	if not squads.is_empty():
		sources["squad"] = squads[0]
	var supply = sources["supply"]
	if supply != null:
		sources["points"] = supply.get("points")
		var facilities = supply.get("facilities")
		if facilities is Array and not facilities.is_empty():
			sources["facility"] = facilities[0]
	var report := {}
	for key in sources:
		var obj = sources[key]
		if not is_instance_valid(obj) or obj.get_script() == null:
			continue
		var constants: Dictionary = obj.get_script().get_script_constant_map()
		var plain := {}
		for c in constants:
			if typeof(constants[c]) != TYPE_OBJECT:
				plain[str(c)] = str(constants[c]).left(1500)
		report[key] = plain
	_api.save_json(path, report)


func _part(prop: String):
	var game = _api.get_game()
	if game == null:
		return null
	var part = game.get(prop)
	return part if is_instance_valid(part) else null


func _command_list(method: String) -> Array:
	var command = _part("command")
	if command == null or not command.has_method(method):
		return []
	var found = command.call(method)
	return found if found is Array else []
