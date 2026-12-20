extends Node

class FakeSquad extends RefCounted:
	var cmd := 0
	var cmd_at := Vector3.ZERO
	var known := {}
	var members := [1, 2, 3]
	var medical := false
	var retreat = null
	var here := Vector3.ZERO
	var fighting := false
	var orders := 0
	var clock := 100.0
	func order_move(at: Vector3, _face: Vector3) -> void:
		cmd = 1
		cmd_at = at
		orders += 1
	var worked_at = null
	func order_work(at: Vector3) -> void: worked_at = at
	func alive() -> Array: return members
	func centre() -> Vector3: return here
	func in_contact() -> bool: return fighting
	func _now() -> float: return clock

class FakeFob extends Node3D:
	var contested := false
	var team := 0
	var built := true
	var og := true

class FakeFlag extends Node3D:
	var team := 0

class FakeShed extends Node3D:
	var kind := 0
	var built := false
	var team := 0
	var host = null
	var builders := 0
	var queue := []

class FakeRules extends RefCounted:
	var bad := 0
	func placement_error(_g, _at: Vector3, _team: int, _kind: int) -> String:
		bad -= 1
		return "ON THE SUPPLY ROAD" if bad >= 0 else ""

class FakeSupply extends Node:
	var fobs := []
	var facilities := []
	var people := 100.0
	var pays := false
	var command = null
	func ground_y(_at: Vector3) -> float: return 0.0
	func men_for(_tr: int, _u: int) -> int: return 4
	func men(_t: int) -> float: return people
	func has_men(_t: int, n: int) -> bool: return people >= n
	func spend_men(_t: int, n: int) -> void: people -= n
	func has_force_room(_t: int, _w: float) -> bool: return true
	func train(_t: int, _k: int, unit: int, cost: float, _below: bool, want) -> bool:
		want.queue.append(unit)
		if pays:
			command.money -= cost
			people -= 4
		return true
	func build_facility(at: Vector3, _t: int, kind: int):
		var s := FakeShed.new()
		s.kind = kind
		s.host = fobs[0]
		add_child(s)
		s.position = at
		facilities.append(s)
		return s

class FakeCommand extends Node:
	const Tool := {"BARRACKS": 0, "SQ_MG": 1, "SQ_RIFLES": 2, "SQ_AT": 3}
	const TOOL_NAME := ["BARRACKS", "MG TEAM", "RIFLE SQUAD", "AT TEAM"]
	const TOOL_FACILITY := [0, -1, -1, -1]
	const _TOOL_TRAINER := [-1, 0, 0, 0]
	const TOOL_UNIT := [-1, 221, 220, 222]
	var prices := [170, 70, 100, 50]
	var money := 1000.0
	func budget() -> float: return money
	func charge(n: int) -> void: money -= n
	func price_of(t: int) -> int: return prices[t]
	func tool_available(_t: int) -> bool: return true
	func _cap_weight(_t: int) -> float: return 1.0
	var squads := []
	func my_squads() -> Array: return squads
	func held_squads() -> Array: return squads

class FakeGame extends Node:
	var supply = null
	var command = null
	var rts_commander = null

class FakeApi extends RefCounted:
	var game = null
	var real = null
	var notes := []
	var overlay = null
	func get_game(): return game
	func get_squads() -> Array: return game.command.squads
	func get_player_team() -> int: return 0
	func is_in_match() -> bool: return true
	func is_online_mp() -> bool: return false
	func load_script(p: String): return real.load_script(p)
	func register_setting(_k, _s): return null
	func register_hotkey(_a, _k, _d, _c): pass
	func register_quick_button(_a, _l, _h, _c): pass
	func on(_e, _c): pass
	var flag_nodes := []
	func find_nodes_by_script(_f): return flag_nodes
	func add_overlay(n): overlay = n; real.get_se().add_child(n)
	func get_setting(_k, d): return d
	func save_json(_p, _d): return true
	func notify(m, _k = "info", _d = 3.0): notes.append(m)
	func log_info(_m): pass
	func log_error(m): notes.append(m)

var _api = null
var _failed := 0

func _mod_init(api) -> void:
	_api = api
	_run.call_deferred()

func check(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
	_api.log_info(("PASS " if ok else "FAIL ") + what)

func _run() -> void:
	var dir: String = _api.mod_dir.get_base_dir().path_join("fob_command")
	var link = _api.load_script(dir.path_join("game_link.gd")).new()
	var c = _api.load_script(dir.path_join("commander.gd")).new()
	var fob := FakeFob.new()
	_api.get_se().add_child(fob)
	c.link = link
	c.fob = fob
	c.title = "T"
	var a := FakeSquad.new()
	var b := FakeSquad.new()
	var north := Vector3(0, 0, -1)
	c.add_squad(a)
	c.add_squad(a)
	c.add_squad(b)
	check(c.posts.size() == 2, "no duplicate squads")
	c.think(0.0, [a, b], north)
	check(a.orders == 0, "manual gives no orders")
	c.set_mode("defend")
	c.think(3.0, [a, b], north)
	check(a.orders == 1 and b.orders == 1, "defend orders each squad once")
	check(a.cmd_at.distance_to(Vector3(0, 0, -30)) < 0.1, "first squad faces the front at 30 m")
	a.here = a.cmd_at
	b.here = b.cmd_at
	c.think(6.0, [a, b], north)
	c.think(60.0, [a, b], north)
	check(a.orders == 1, "squad at its post is left alone")
	a.here = Vector3(200, 0, 0)
	a.fighting = true
	c.think(90.0, [a, b], north)
	check(a.orders == 1, "fighting squad is not interrupted")
	a.fighting = false
	c.think(93.0, [a, b], north)
	check(a.orders == 2, "strayed squad is recalled")
	a.here = a.cmd_at
	a.known = {1: {"enemy": null, "pos": Vector3(100, 0, 0), "time": 10.0}}
	c.think(130.0, [a, b], north)
	check(a.orders == 2, "stale sighting ignored")
	a.known = {1: {"enemy": null, "pos": Vector3(100, 0, 0), "time": 95.0}}
	c.think(133.0, [a, b], north)
	check(a.cmd_at.distance_to(Vector3(30, 0, 0)) < 0.1, "turns to a fresh sighting")
	a.here = a.cmd_at
	fob.contested = true
	c.think(170.0, [a, b], north)
	check(absf(a.cmd_at.length() - 12.0) < 0.1, "contested FOB pulls squads in")
	a.cmd_at = Vector3(300, 0, 300)
	var events: Array = c.think(173.0, [a, b], north)
	check(not c.has_squad(a) and events.any(func(e): return e.begins_with("You took")), "player order takes squad back")
	b.members = []
	c.think(176.0, [a, b], north)
	check(c.posts.is_empty(), "dead squad dropped")

	# Flags: one squad always stays, the nearest spare squad takes each flag.
	var d = _api.load_script(dir.path_join("commander.gd")).new()
	d.link = link
	d.fob = fob
	d.title = "D"
	fob.contested = false
	var q := []
	for i in 3:
		q.append(FakeSquad.new())
		d.add_squad(q[i])
	q[2].here = Vector3(100, 0, 0)
	d.set_mode("defend")
	d.think(0.0, q, north, {7: Vector3(100, 0, 0)})
	check(d.flags_guarded() == 1 and q[2].cmd_at.distance_to(Vector3(105, 0, 0)) < 0.1, "nearest spare squad guards the flag")
	check(q[0].cmd_at.distance_to(Vector3(0, 0, -30)) < 0.1, "front squad stays at the FOB")
	var before: Vector3 = q[1].cmd_at
	for sq in q: sq.here = sq.cmd_at
	d.think(40.0, q, north, {7: Vector3(100, 0, 0), 8: Vector3(0, 0, 90), 9: Vector3(0, 0, 120)})
	check(d.flags_guarded() == 2 and q[0].orders == 1, "more flags than squads keeps one at the FOB")
	for sq in q: sq.here = sq.cmd_at
	d.think(80.0, q, north, {7: Vector3(100, 0, 0)})
	check(d.flags_guarded() == 1 and q[1].cmd_at.distance_to(before) < 0.1 and q[2].orders == 1, "freed squad returns, flag squad undisturbed")
	fob.contested = true
	d.think(120.0, q, north, {7: Vector3(100, 0, 0)})
	check(d.flags_guarded() == 0 and absf(q[2].cmd_at.length() - 12.0) < 0.1, "contested FOB recalls flag squads")
	fob.contested = false
	for sq in q: sq.here = sq.cmd_at
	d.think(160.0, q, north, {7: Vector3(100, 0, 0)})
	q[0].members = []
	var guard = d.posts.filter(func(p): return p["flag"] != 0)[0]["squad"]
	d.remove_squad(q[1] if is_same(guard, q[2]) else q[2])
	d.think(200.0, q, north, {7: Vector3(100, 0, 0)})
	check(d.posts.size() == 1 and d.flags_guarded() == 0, "last squad leaves the flag for the FOB")

	_purchase_tests(dir)
	_contract_tests()

	# The whole mod, panel included, against a stand-in game.
	var game := FakeGame.new()
	game.supply = FakeSupply.new()
	game.command = FakeCommand.new()
	fob.contested = false
	game.supply.fobs = [fob]
	var s := FakeSquad.new()
	game.command.squads = [s]
	var fake := FakeApi.new()
	fake.game = game
	fake.real = _api
	var real_dir: String = _api.mod_dir
	_api.mod_dir = dir
	var mod = _api.load_script("main.gd").new()
	mod._mod_init(fake)
	_api.mod_dir = real_dir
	_api.get_se().add_child(mod)
	mod._toggle_panel()
	check(mod._commanders.size() == 1 and mod._panel.visible, "panel lists the FOB")
	var id: int = fob.get_instance_id()
	for spec in [[Vector3(100, 0, 0), 0], [Vector3(110, 0, 0), 0], [Vector3(0, 0, 100), 1], [Vector3(0, 0, -100), -1], [Vector3(500, 0, 0), 0]]:
		var flag := FakeFlag.new()
		flag.team = spec[1]
		_api.get_se().add_child(flag)
		flag.global_position = spec[0]
		fake.flag_nodes.append(flag)
	mod._link.find_flags()
	mod._commanders[id].set_mode("defend")
	var near: Dictionary = mod._flags_by_fob().get(id, {})
	check(near.size() == 2, "picks near own and neutral flags, skips doubles, enemy and far")
	mod._guarded_flags[fake.flag_nodes[2].get_instance_id()] = true
	check(mod._flags_by_fob()[id].size() == 3, "guarded flag that fell is retaken")
	mod._add_selected(id)
	mod._set_mode(id, "defend")
	mod._process(3.1)
	check(s.orders == 1, "panel to order works end to end")
	check(fob.get_node_or_null("FobCommandTag") != null, "map tag added")
	mod._release(id)
	check(mod._commanders[id].posts.is_empty(), "release works")
	fob.team = 1
	mod._process(3.1)
	check(mod._commanders.is_empty(), "lost FOB removed")
	var lacking = link.missing_from(RefCounted.new())
	check(lacking.size() == 12, "missing interface detected")
	# New squads and the panel's queue.
	fob.team = 0
	game.supply.command = game.command
	_api.get_se().add_child(game.supply)
	mod._sync_fobs()
	var c2 = mod._commanders[id]
	c2.set_mode("defend")
	var shed := FakeShed.new()
	shed.host = fob
	shed.built = true
	game.supply.add_child(shed)
	game.supply.facilities = [shed]
	c2.add_squad(s)
	mod._process(3.1)
	check(c2.orders.size() == 1 and not c2.queue.is_empty(), "defending FOB fills its queue and buys")
	check(mod._row_parts[id]["queue_box"].get_child_count() == c2.queue.size(), "panel shows the queue")
	c2.paused = true
	mod._process(3.1)
	check(mod._row_parts[id]["queue_note"].text.ends_with("Not buying: buying paused"), "panel shows the reason")
	check(c2.why == "buying paused" and c2.why_at == mod._clock, "main loop logs the reason")
	c2.paused = false
	var crew := FakeSquad.new()
	crew.members = [1]
	var stranger := FakeSquad.new()
	stranger.here = Vector3(52, 0, 0)
	var bigger := FakeSquad.new()
	bigger.members = [1, 2, 3, 4, 5, 6, 7, 8, 9]
	mod._hand_over_new_squads([crew, stranger, bigger])
	check(c2.orders.size() == 1 and c2.posts.size() == 1, "bailed-out crew, distant squad and wrong size are not taken")
	var fresh := FakeSquad.new()
	game.command.squads = [s, fresh]
	mod._hand_over_new_squads(game.command.squads)
	check(c2.has_squad(fresh) and c2.orders.is_empty(), "trained squad joins its FOB")
	var mine := FakeSquad.new()
	mod._hand_over_new_squads([mine])
	check(not c2.has_squad(mine), "squad nobody ordered stays with the player")
	var size_before: int = c2.queue.size()
	mod._cancel_item(id, c2.queue[0])
	check(c2.queue.size() == size_before - 1, "cancel removes one item")
	_api.log_info("TESTS DONE failed=%d" % _failed)
	get_tree().quit()


func _purchase_tests(dir: String) -> void:
	var game := FakeGame.new()
	game.supply = FakeSupply.new()
	game.command = FakeCommand.new()
	game.supply.command = game.command
	var fake := FakeApi.new()
	fake.game = game
	fake.real = _api
	var link = _api.load_script(dir.path_join("game_link.gd")).new()
	link.setup(fake)
	link.shed_rules = FakeRules.new()
	var buyer = _api.load_script(dir.path_join("purchasing.gd")).new()
	buyer.link = link
	var make := func(title: String, priority: int):
		var f := FakeFob.new()
		_api.get_se().add_child(f)
		game.supply.fobs.append(f)
		var c = _api.load_script(dir.path_join("commander.gd")).new()
		c.link = link
		c.fob = f
		c.title = title
		c.priority = priority
		c.set_mode("defend")
		return c
	_api.get_se().add_child(game.supply)
	var a = make.call("A", 2)
	buyer.fill(a, 0.0, 0)
	check(a.queue.is_empty(), "no squad, no building")
	check(buyer.explain(a, 0.0).contains("needs a squad"), "explains a FOB without squads")
	var digger := FakeSquad.new()
	a.add_squad(digger)
	buyer.fill(a, 0.0, 0)
	buyer.fill(a, 1.0, 0)
	check(a.queue.size() == 1 and a.queue[0]["tool"] == "BARRACKS", "barracks queued once, first")
	link.shed_rules.bad = 12
	buyer.buy([a], 2.0)
	check(game.command.money == 1000.0 and a.queue.size() == 1, "no payment while looking for a site")
	buyer.buy([a], 5.0)
	check(game.command.money == 830.0 and a.queue.is_empty(), "barracks sited and paid once")
	var shed = game.supply.facilities[0]
	check(shed.position.length() <= 46.0, "barracks within reach of the FOB")
	a.think(6.0, [digger], Vector3.FORWARD)
	check(digger.worked_at == shed.global_position and digger.orders == 0, "squad sent to build")
	buyer.fill(a, 7.0, 0)
	check(a.queue.is_empty(), "squads wait for the barracks")
	check(buyer.reason(a, 7.0) == "waiting for its barracks to be built", "explains an unfinished barracks")
	shed.built = true
	a.think(9.0, [digger], Vector3.FORWARD)
	check(digger.orders == 1, "digger returns to its post")
	buyer.fill(a, 10.0, 1)
	check(a.queue.size() == 4, "queues up to four squads plus one per flag")
	buyer.buy([a], 12.0)
	check(game.command.money == 760.0 and game.supply.people == 96.0, "unpaid order is charged once")
	game.supply.pays = true
	buyer.buy([a], 15.0)
	check(game.command.money == 660.0 and game.supply.people == 92.0, "order the game charged is not charged twice")
	game.command.money = 349.0
	buyer.buy([a], 18.0)
	check(game.command.money == 349.0 and a.queue[0]["note"] == "saving up", "never goes below 300")
	var why: String = buyer.explain(a, 18.0)
	check(why == "A is not buying: saving up for AT TEAM: costs 50, keeping 300 (supply 349)", "explains saving up, with the numbers")
	game.command.money = 340.0
	check(buyer.explain(a, 21.0) == "", "same reason is not logged again at once")
	check(buyer.explain(a, 78.0).contains("(supply 340)"), "lasting reason is logged again after a minute")
	game.command.money = 350.0
	buyer.buy([a], 21.0)
	check(game.command.money == 300.0, "may spend down to exactly 300")
	a.queue.clear()
	a.squads_target = 4
	check(buyer.reason(a, 22.0) == "has enough squads: 1 here, 3 in training, wants 4", "explains a full FOB")
	a.squads_target = 5
	check(buyer.reason(a, 22.0).contains("will retry"), "explains squads set aside")

	# Saving blocks cheaper FOBs for a minute, then the turn passes.
	game.supply.facilities.clear()
	game.command.money = 400.0
	var rich = make.call("R", 2)
	var poor = make.call("P", 2)
	rich.queue = [buyer._item("BARRACKS")]
	poor.queue = [buyer._item("SQ_AT")]
	var ps := FakeShed.new()
	ps.host = poor.fob
	ps.built = true
	game.supply.facilities.append(ps)
	buyer._turn = 0
	buyer.buy([rich, poor], 100.0)
	buyer.buy([rich, poor], 130.0)
	check(poor.queue.size() == 1, "saving up holds back cheaper buys")
	check(buyer.reason(poor, 130.0) == "waiting while R saves up", "explains waiting for another FOB")
	buyer.buy([rich, poor], 160.0)
	buyer.buy([rich, poor], 163.0)
	check(poor.queue.is_empty(), "turn passes after a minute")

	# High priority gets three turns to low's one; blocked items are dropped.
	game.command.money = 100000.0
	var h = make.call("H", 3)
	var l = make.call("L", 1)
	for c in [h, l]:
		var cs := FakeShed.new()
		cs.host = c.fob
		cs.built = true
		game.supply.facilities.append(cs)
		for i in 5:
			c.queue.append(buyer._item("SQ_AT"))
	buyer._turn = 0
	for i in 4:
		for sh in game.supply.facilities:
			sh.queue.clear()
		buyer.buy([h, l], 200.0 + i)
	check(h.queue.size() == 2 and l.queue.size() == 4, "high priority buys three to one")
	game.supply.people = 0.0
	l.paused = true
	buyer.buy([h, l], 300.0)
	check(h.queue[0]["note"] == "not enough men", "shows why an item is blocked")
	check(buyer.reason(h, 300.0) == "AT TEAM blocked, not enough men" and buyer.reason(l, 300.0) == "buying paused", "explains blocked and paused")
	buyer.buy([h, l], 361.0)
	check(h.queue.size() < 2 and l.queue.size() == 4, "blocked item dropped, paused FOB untouched")


# The real game's scripts must still offer what game_link.gd calls.
func _contract_tests() -> void:
	var wanted := {
		"res://scripts/logistics/facility.gd": {"placement_error": 4},
		"res://scripts/logistics/supply_net.gd": {"train": 6, "build_facility": 3, "men_for": 2, "men": 1, "has_men": 2, "spend_men": 2, "has_force_room": 2, "ground_y": 1, "mine_now": 1},
		"res://scripts/ui/command.gd": {"budget": 0, "charge": 1, "price_of": 1, "tool_available": 1, "_cap_weight": 1, "my_squads": 0, "held_squads": 0},
		"res://scripts/ai/squad.gd": {"order_move": 2, "order_work": 1, "alive": 0, "centre": 0, "in_contact": 0, "_now": 0},
	}
	for path in wanted:
		var script = load(path)
		var methods := {}
		for m in script.get_script_method_list():
			methods[str(m["name"])] = m
		for name in wanted[path]:
			var m = methods.get(name)
			var given: int = wanted[path][name]
			var fits: bool = m != null and given <= m["args"].size() and given >= m["args"].size() - m["default_args"].size()
			check(fits, "real %s.%s accepts %d arguments" % [path.get_file(), name, given])
			if name == "placement_error":
				check(m != null and (int(m["flags"]) & METHOD_FLAG_STATIC) != 0, "real placement_error is static")
			if m != null and name in ["placement_error", "train", "build_facility", "budget", "price_of", "tool_available", "has_men"]:
				_api.log_info("INFO %s returns %s" % [name, type_string(int(m["return"]["type"]))])
	var codes: Dictionary = load("res://scripts/ui/command.gd").get_script_constant_map()
	for tool in ["BARRACKS", "SQ_MG", "SQ_RIFLES", "SQ_AT"]:
		var t = codes["Tool"].get(tool, -1)
		check(t >= 0 and (codes["TOOL_FACILITY"][t] == 0 or codes["_TOOL_TRAINER"][t] == 0), "real code for %s" % tool)