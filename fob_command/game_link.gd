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
var post_rules = null     # outpost_link.gd, whose static why_not checks an outpost against its FOB
var cap_rules = null      # army_cap.gd, whose static weight_of_tool says how much of the army cap a unit takes
var crew_rules = null     # outpost_garrison.gd, whose static tool_of names the unit behind a crew role
var line_rules = null     # field_lines.gd, whose static lay_stroke plans wire and tank traps as the player draws them
var digger_rules = null   # digger_work.gd, whose static auto_of says whether a digger is on auto build

const FACILITY_SCRIPT := "res://scripts/logistics/facility.gd"
const SITES_A_LOOK := 10  # placement checks are slow, so spread them out
const SITE_RINGS := [26.0, 32.0, 38.0, 44.0]  # sheds must stand within 46 m of a base
const SITE_ANGLES := 16
const SHED_QUEUE_MAX := 3

const POST_LINK_SCRIPT := "res://scripts/logistics/outpost_link.gd"
const POST_REACH := 120.0  # the game allows outposts 40 to 120 m from their FOB
const POSTS_A_LOOK := 3    # each check also looks for a way for the link trench
const POST_DISTANCES := [90.0, 75.0, 105.0, 60.0, 45.0]
const POST_TURNS := [0.0, 50.0, -50.0, 100.0, -100.0]
const POSTS_APART := 60.0
const POSTS_SPREAD := 40.0 # degrees between two outposts, seen from their FOB
const POST_DANGER := 60.0  # no new outpost this close to a spotted enemy
const POST_AIMS := 3       # outposts look toward the nearest few flags and enemy bases
const POST_TURNS_NEAR := [0.0, 15.0, -15.0, 30.0, -30.0]
const OWN_FLAG_FAR := 2.0  # a flag we already hold counts as twice as far away
const ENEMY_KEEP := 80.0   # the game keeps outposts this far from enemy works
const SEEN_FROM := 150.0   # enemy forward bases and outposts count once this close to our men or bases
# The first ring of defences, in the order they are built. Angles are degrees off the front.
const FIELD_LINES_SCRIPT := "res://scripts/world/field_lines.gd"
const DEFENCES := [
	{"name": "FIRE TRENCH", "tool": "TRENCH", "r": 35.0, "from": -40.0, "to": 40.0},
	{"name": "MG NEST", "tool": "HMG", "r": 32.0, "at": -30.0},
	{"name": "MG NEST", "tool": "HMG", "r": 32.0, "at": 30.0},
	{"name": "WIRE", "tool": "WIRE", "r": 50.0, "from": -50.0, "to": -8.0},
	{"name": "WIRE", "tool": "WIRE", "r": 50.0, "from": 8.0, "to": 50.0},
	{"name": "TANK TRAPS", "tool": "TANKTRAP", "r": 60.0, "from": -20.0, "to": 20.0},
	{"name": "MINES", "tool": "MINE", "r": 56.0, "spots": [-42.0, -34.0, -26.0, 26.0, 34.0, 42.0]},
]
const DIGGER_WORK_SCRIPT := "res://scripts/vehicles/digger_work.gd"
const DIGGER_REACH := 150.0  # trench work this close to a base or a digger is a job for diggers
const SAME_JOB := 15.0
const WORK_NEAR := 75.0     # unfinished works this close to a FOB keep it from planning more
const CELL := 3.6
const ARMY_CAP_SCRIPT := "res://scripts/logistics/army_cap.gd"
const GARRISON_SCRIPT := "res://scripts/logistics/outpost_garrison.gd"

# Hired in this order: role, and how many before moving on to the next.
const CREW := [["RUNNER", 1], ["GUNNER", 2], ["OBSERVER", 1], ["RUNNER", 2], ["MORTAR", 1], ["PILOT", 1]]
const CREW_CODES := {"GUNNER": 0, "OBSERVER": 1, "MORTAR": 2, "PILOT": 3}  # outpost_garrison.gd Role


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


# Outpost crews are left out: the outpost commands them.
func my_squads() -> Array:
	return _command_list("my_squads").filter(func(sq): return not sq.has_meta("op_unit"))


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
	# The queue may not grow if training starts at once; the game taking the supply also means ordered.
	var ordered: bool = shed.get("queue").size() > waiting or supply_left() <= supply_before - cost * 0.5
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


# --- Outposts ------------------------------------------------------------

# The outposts this FOB feeds, finished or not, including any the player placed.
func outposts_of(fob) -> Array:
	var supply = _part("supply")
	var posts = supply.get("posts") if supply != null else null
	if not (posts is Array):
		return []
	return posts.filter(func(p): return is_instance_valid(p) and p.get("team") == fob.get("team") and _fed_by(p, fob))


func _fed_by(post, fob) -> bool:
	var works = post.get("outpost")
	var link = works.get("link") if works != null else null
	if link == null:
		return flat_distance(post.global_position, fob.global_position) <= POST_REACH
	return is_same(link.base(), fob)


# Looks at a few sites per call: toward the nearest flags and enemy bases first, then the danger.
func build_outpost(fob, search: Dictionary, front: Vector3) -> String:
	if post_rules == null:
		post_rules = load(POST_LINK_SCRIPT)
	var game = _api.get_game()
	var supply = _part("supply")
	var team: int = _api.get_player_team()
	var sites := _outpost_sites(fob, front)
	var others: Array = outposts_of(fob)
	var problem := "looking for a site"
	for i in POSTS_A_LOOK:
		var at: Vector3 = sites[search["site_try"] % sites.size()]
		search["site_try"] += 1
		at.y = float(supply.ground_y(at))
		if others.any(func(p): return _covers_same_side(p.global_position, at, fob.global_position)):
			continue
		if nearest_threat(my_squads(), at, POST_DANGER) != null:
			problem = "no site yet: enemies there"
			continue
		var refusal := str(supply.outpost_error(at, team))
		if refusal.is_empty():
			refusal = str(post_rules.why_not(game, at, team, fob))
		if not refusal.is_empty():
			problem = "no site yet: " + refusal.to_lower()
			continue
		var cost := price("OUTPOST")
		var supply_before := supply_left()
		var count: int = supply.get("posts").size()
		var out: Vector3 = (at - fob.global_position).normalized()
		supply.build_outpost(at, team, Vector2(out.x, out.z), fob, null)
		var sited: bool = supply.get("posts").size() > count
		_settle("OUTPOST sited=%s at=%s" % [sited, at], sited, cost, supply_before)
		return "" if sited else "site refused"
	return problem


func _covers_same_side(a: Vector3, b: Vector3, home: Vector3) -> bool:
	var from_home_a := Vector2(a.x - home.x, a.z - home.z)
	var from_home_b := Vector2(b.x - home.x, b.z - home.z)
	return flat_distance(a, b) < POSTS_APART or absf(rad_to_deg(from_home_a.angle_to(from_home_b))) < POSTS_SPREAD


func _outpost_sites(fob, front: Vector3) -> Array:
	var home: Vector3 = fob.global_position
	var sites := []
	for aim in _outpost_aims(home).slice(0, POST_AIMS):
		var toward: Vector3 = aim["at"] - home
		toward.y = 0.0
		var d := toward.length()
		var reach: Array = [105.0, 90.0, 75.0]
		if aim["flag"] and d <= POST_REACH:
			reach = [d - 15.0, d - 30.0, d]  # just short of the flag
		elif not aim["flag"]:
			reach = reach.filter(func(r): return r <= d - ENEMY_KEEP)
		for turn in POST_TURNS_NEAR:
			for r in reach:
				sites.append(home + toward.normalized().rotated(Vector3.UP, deg_to_rad(turn)) * clampf(r, 45.0, 115.0))
	if front == Vector3.ZERO:
		return sites if not sites.is_empty() else [home + Vector3.FORWARD * 90.0]
	for nudge in [0.0, 15.0, -15.0]:
		for turn in POST_TURNS:
			for d in POST_DISTANCES:
				sites.append(home + front.rotated(Vector3.UP, deg_to_rad(turn + nudge)) * d)
	return sites


# Flags, and enemy bases and outposts we know of, nearest first. A flag we hold counts as farther.
func _outpost_aims(home: Vector3) -> Array:
	var team: int = _api.get_player_team()
	var aims := []
	var all_flags := flags()
	for id in all_flags:
		var flag: Dictionary = all_flags[id]
		var far := flat_distance(home, flag["at"]) * (OWN_FLAG_FAR if flag["team"] == team else 1.0)
		aims.append({"at": flag["at"], "far": far, "flag": true})
	var eyes: Array = my_squads().map(func(sq): return position_of(sq))
	for f in my_fobs():
		eyes.append(f.global_position)
	var supply = _part("supply")
	for list_name in ["fobs", "posts"]:
		var works = supply.get(list_name) if supply != null else null
		if not (works is Array):
			continue
		for w in works:
			if not is_instance_valid(w) or w.get("team") == null or int(w.get("team")) == team:
				continue
			var at: Vector3 = w.global_position
			if not bool(w.get("og")) and not eyes.any(func(e): return flat_distance(e, at) <= SEEN_FROM):
				continue
			aims.append({"at": at, "far": flat_distance(home, at), "flag": false})
	aims.sort_custom(func(a, b): return a["far"] < b["far"])
	return aims


# --- Defences ----------------------------------------------------------------

func defence_name(step: int) -> String:
	return DEFENCES[step]["name"]


# A rough price, only used to keep to the supply floor; the game charges what it charges.
func defence_price(step: int) -> float:
	var d: Dictionary = DEFENCES[step]
	if d["tool"] == "TRENCH":
		return 0.0
	if d.has("at"):
		return price(d["tool"])
	if d.has("spots"):
		return price(d["tool"]) * d["spots"].size()
	var metres: float = deg_to_rad(d["to"] - d["from"]) * d["r"]
	return price(d["tool"]) * ceilf(metres / CELL)


# Where planned but unfinished works near this FOB still need hands, or null.
func work_near(fob):
	var trench = _api.get_game().get("trench")
	if trench == null:
		return null
	var at: Vector3 = trench.next_work(_api.get_player_team(), fob.global_position, WORK_NEAR)
	return at if is_finite(at.x) else null


# Plans one step of the ring facing front. Returns "" or what is in the way.
func build_defence(fob, step: int, front: Vector3) -> String:
	var game = _api.get_game()
	var trench = game.get("trench")
	if trench == null:
		return "no trench grid on this map"
	var d: Dictionary = DEFENCES[step]
	var team: int = _api.get_player_team()
	var home: Vector3 = fob.global_position
	var f2 := Vector2(front.x, front.z).normalized()
	var supply_before := supply_left()
	var done := false
	var answer = null
	match d["tool"]:
		"TRENCH":
			answer = trench.plan_stroke(_arc(home, f2, d), 0, f2, team, {})
			done = work_near(fob) != null
		"HMG":
			var out := _toward(f2, d["at"])
			var at: Vector3 = home + Vector3(out.x, 0.0, out.y) * float(d["r"])
			at.y = float(_part("supply").ground_y(at))
			var facing := Vector3(out.x, 0.0, out.y)
			answer = game.build_mg_nest(at, team, facing, facing)
			done = game.nest_at(at, team, 4.0) != null
			_settle("MG NEST at=%s answer=%s" % [at, answer], done, price("HMG"), supply_before)
			return "" if done else "nest refused"
		"WIRE", "TANKTRAP":
			if line_rules == null:
				line_rules = load(FIELD_LINES_SCRIPT)
			var line := _arc(home, f2, d)
			var job: String = _code("TOOL_JOB")[_tool(d["tool"])]
			# lay_stroke fits the line to the ground; plan_line then places it, as when the player draws one.
			var fitted = line_rules.lay_stroke(line, trench, job, team, f2, deg_to_rad(d["to"] - d["from"]) * d["r"])
			var laid: PackedVector2Array = fitted.get("line", line) if fitted is Dictionary else line
			answer = "keys=%s plan_line=%s" % [fitted.keys() if fitted is Dictionary else fitted, trench.plan_line(laid, job, team, {})]
			done = work_near(fob) != null
		"MINE":
			var laid := 0
			for angle in d["spots"]:
				var out := _toward(f2, angle)
				var c: Vector2i = trench.cell_of(home + Vector3(out.x, 0.0, out.y) * d["r"])
				if trench.can_place_job(c, "mine") and trench.plan_job(c, "mine", team):
					laid += 1
			answer = laid
			done = laid > 0
	_api.log_info("defence %s planned=%s answer=%s supply %.0f -> %.0f" % [d["name"], done, answer, supply_before, supply_left()])
	return "" if done else "the ground refused it"


func _toward(f2: Vector2, degrees: float) -> Vector2:
	return f2.rotated(deg_to_rad(degrees))


func _arc(home: Vector3, f2: Vector2, d: Dictionary) -> PackedVector2Array:
	var line := PackedVector2Array()
	var a: float = d["from"]
	while a <= d["to"] + 0.01:
		line.append(Vector2(home.x, home.z) + _toward(f2, a) * d["r"])
		a += 5.0
	return line


# --- Diggers -------------------------------------------------------------------

func my_diggers() -> Array:
	var team: int = _api.get_player_team()
	return _api.get_vehicles().filter(func(v): return (
		is_instance_valid(v) and v.has_method("is_digger") and v.is_digger()
		and v.get("team") == team and not bool(v.get("dead")) and v.get("digger") != null
	))


func digger_auto(v) -> bool:
	return bool(_digger_rules().auto_of(v))


func set_digger_auto(v, on: bool) -> void:
	var command = _part("command")
	if command != null and command.has_method("set_digger_auto"):
		command.set_digger_auto(v, 1 if on else 0)  # the player's own switch
	else:
		_digger_rules().set_auto(v, on)


func digger_at(v) -> Vector3:
	return v.global_position


func digger_idle(v) -> bool:
	return int(v.get("digger").get("state")) == 0  # digger_work.gd State.IDLE


# The player moved it somewhere other than its job.
func digger_moved_away(v, job: Vector3, reach: float) -> bool:
	return bool(v.has_orders()) and flat_distance(v.order_point(), job) > reach


func order_digger(v, at: Vector3) -> void:
	var trench = _api.get_game().get("trench")
	v.get("digger").order_work(trench.cell_of(at))
	_api.log_info("digger sent to work at %s" % at)


# Unfinished buildings of ours, then planned digging near our bases and diggers.
func digger_jobs(diggers: Array) -> Array:
	var team: int = _api.get_player_team()
	var supply = _part("supply")
	var jobs := []
	for list_name in ["fobs", "facilities", "posts"]:
		var works = supply.get(list_name)
		if works is Array:
			for w in works:
				if is_instance_valid(w) and w.get("team") == team and not bool(w.get("built")):
					_add_job(jobs, w.global_position)
	var trench = _api.get_game().get("trench")
	if trench != null:
		var places: Array = my_fobs().map(func(f): return f.global_position)
		places.append_array(diggers.map(func(v): return digger_at(v)))
		for at in places:
			var work: Vector3 = trench.next_work(team, at, DIGGER_REACH)
			if is_finite(work.x):
				_add_job(jobs, work)
	return jobs


func _add_job(jobs: Array, at: Vector3) -> void:
	if not jobs.any(func(j): return flat_distance(j, at) < SAME_JOB):
		jobs.append(at)


func _digger_rules():
	if digger_rules == null:
		digger_rules = load(DIGGER_WORK_SCRIPT)
	return digger_rules


# --- Army cap --------------------------------------------------------------

# The game's cap on the army, in its own weight units; 0 when there is none.
func army_cap() -> float:
	var supply = _part("supply")
	if supply == null or not supply.has_method("force_cap"):
		return 0.0
	var cap := float(supply.force_cap(_api.get_player_team()))
	return cap if cap > 0.0 and cap < 100000.0 else 0.0


func army_used() -> float:
	return float(_part("supply").force_used(_api.get_player_team()))


func weight_of(tool: String) -> float:
	return float(_cap_rules().weight_of_tool(_tool(tool)))


# What one rifleman weighs against the cap, used for men whose unit is unknown.
func man_weight() -> float:
	return weight_of("SQ_RIFLES") / maxf(1.0, float(squad_size("SQ_RIFLES")))


func crew_weight(role: String) -> float:
	if role == "RUNNER":
		return man_weight()
	if crew_rules == null:
		crew_rules = load(GARRISON_SCRIPT)
	return float(_cap_rules().weight_of_tool(crew_rules.tool_of(CREW_CODES[role])))


# What a FOB holds against the cap: its men, plus its outposts' crews.
func army_of(fob, men: int) -> float:
	var total := men * man_weight()
	for post in outposts_of(fob):
		if _runners(post) == null:
			continue
		total += _crew_count(post, "RUNNER") * crew_weight("RUNNER")
		for role in CREW_CODES:
			total += _crew_count(post, role) * crew_weight(role)
	return total


func _cap_rules():
	if cap_rules == null:
		cap_rules = load(ARMY_CAP_SCRIPT)
	return cap_rules


# The next role this outpost lacks and can hire now, or "".
func crew_gap(post, can_spare: bool) -> String:
	if _runners(post) == null:
		return ""
	for want in CREW:
		var role: String = want[0]
		if role == "PILOT" and not can_spare:
			continue
		if _crew_count(post, role) < want[1] and _crew_refusal(post, role).is_empty():
			return role
	return ""


func crew_size(post) -> int:
	if _runners(post) == null:
		return 0
	var total := _crew_count(post, "RUNNER")
	for role in CREW_CODES:
		total += _crew_count(post, role)
	return total


func crew_price(post, role: String) -> float:
	if role == "RUNNER" or _runners(post) == null:
		return 0.0  # runners cost a man, not supply
	return float(_runners(post).garrison_of().price(CREW_CODES[role]))


func hire(post, role: String) -> String:
	if _runners(post) == null:
		return "outpost is gone"
	var refusal := _crew_refusal(post, role)
	if not refusal.is_empty():
		return refusal.to_lower()
	var cost := crew_price(post, role)
	var supply_before := supply_left()
	var hired: bool = _runners(post).buy() if role == "RUNNER" else _runners(post).garrison_of().buy(CREW_CODES[role])
	_settle("%s for outpost hired=%s" % [role, hired], hired, cost, supply_before)
	return "" if hired else "hire refused"


func _runners(post):
	var works = post.get("outpost") if is_instance_valid(post) else null
	return works.get("runners") if works != null else null


func _crew_count(post, role: String) -> int:
	return int(_runners(post).count() if role == "RUNNER" else _runners(post).garrison_of().count(CREW_CODES[role]))


func _crew_refusal(post, role: String) -> String:
	return str(_runners(post).can_buy() if role == "RUNNER" else _runners(post).garrison_of().can_buy(CREW_CODES[role]))


# Pays only if the game did not, and records both sides for checking.
func _settle(what: String, done: bool, cost: float, supply_before: float) -> void:
	var game_paid := supply_left() <= supply_before - cost * 0.5
	if done and not game_paid:
		_part("command").charge(roundi(cost))
	_api.log_info("purchase %s cost=%.0f supply %.0f -> %.0f game_paid=%s" % [
		what, cost, supply_before, supply_left(), game_paid
	])


# A building belongs to the nearest of our bases, whatever the game names as its host,
# so two FOBs never buy through the same barracks.
func _sheds(fob) -> Array:
	var facilities = _part("supply").get("facilities")
	var bases := my_fobs()
	if not bases.any(func(b): return is_same(b, fob)):
		bases.append(fob)
	return facilities.filter(func(f): return is_instance_valid(f) and f.get("team") == fob.get("team") and is_same(_nearest_base(f, bases), fob))


func _nearest_base(shed, bases: Array):
	if not shed.is_inside_tree():
		return shed.get("host")
	var best = null
	var best_d := INF
	for b in bases:
		if not b.is_inside_tree():
			continue
		var d := flat_distance(shed.global_position, b.global_position)
		if d < best_d:
			best_d = d
			best = b
	return best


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


# Every enemy our squads have recently seen within reach, as positions.
func threats(squads: Array, at: Vector3, reach: float) -> Array:
	var out := []
	for sq in squads:
		if not is_instance_valid(sq):
			continue
		var now := float(sq._now())
		var known: Dictionary = sq.get("known")
		for id in known:
			var seen: Dictionary = known[id]
			var pos: Vector3 = seen["pos"]
			if now - float(seen["time"]) <= THREAT_MAX_AGE and flat_distance(pos, at) <= reach:
				out.append(pos)
	return out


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
