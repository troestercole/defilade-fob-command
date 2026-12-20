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

class FakeGarrison extends RefCounted:
	var crew := [0, 0, 0, 0]
	var command = null
	var up := true
	func price(role: int) -> float: return [68.0, 68.0, 250.0, 204.0][role]
	func count(role: int) -> int: return crew[role]
	func can_buy(_role: int) -> String: return "" if up else "THE OUTPOST IS NOT UP"
	func buy(role: int) -> bool:
		crew[role] += 1
		command.money -= price(role)
		return true

class FakeRunners extends RefCounted:
	var men := 0
	var garrison := FakeGarrison.new()
	func garrison_of(): return garrison
	func count() -> int: return men
	func can_buy() -> String: return ""
	func buy() -> bool:
		men += 1
		return true

class FakeLink extends RefCounted:
	var home = null
	func base(): return home

class FakeWorks extends RefCounted:
	var link = FakeLink.new()
	var runners = FakeRunners.new()

class FakePost extends Node3D:
	var team := 0
	var outpost = FakeWorks.new()

class FakePostRules extends RefCounted:
	var refuse := 0
	func why_not(_g, _at: Vector3, _team: int, _f) -> String:
		refuse -= 1
		return "NO WAY FOR ITS TRENCH" if refuse >= 0 else ""

class FakeCapRules extends RefCounted:
	func weight_of_tool(t: int) -> float: return [0.0, 3.0, 4.0, 3.0, 0.0][t]
	func tool_of(_role: int) -> int: return 1

class FakeSupply extends Node:
	var posts := []
	var cap := 0.0
	var used := 0.0
	func force_cap(_t: int) -> float: return cap
	func force_used(_t: int) -> float: return used
	var faced := []
	func outpost_error(_at: Vector3, _t: int) -> String: return ""
	func build_outpost(at: Vector3, _t: int, front: Vector2, base, _found) -> void:
		var p := FakePost.new()
		p.outpost.link.home = base
		p.outpost.runners.garrison.command = command
		add_child(p)
		p.position = at
		posts.append(p)
		faced.append(front)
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
	func set_digger_auto(v, on: int) -> void: v.auto = on == 1
	const Tool := {"BARRACKS": 0, "SQ_MG": 1, "SQ_RIFLES": 2, "SQ_AT": 3, "OUTPOST": 4, "TRENCH": 5, "HMG": 6, "WIRE": 7, "TANKTRAP": 8, "MINE": 9}
	const TOOL_NAME := ["BARRACKS", "MG TEAM", "RIFLE SQUAD", "AT TEAM", "OUTPOST", "TRENCH", "HMG", "WIRE", "TANK TRAPS", "MINE"]
	const TOOL_FACILITY := [0, -1, -1, -1, -1, -1, -1, -1, -1, -1]
	const _TOOL_TRAINER := [-1, 0, 0, 0, -1, -1, -1, -1, -1, -1]
	const TOOL_UNIT := [-1, 221, 220, 222, -1, -1, -1, -1, -1, -1]
	const TOOL_JOB := {6: "hmg", 7: "wire", 8: "traps", 9: "mine"}
	var prices := [170, 70, 100, 50, 100, 0, 34, 2, 7, 4]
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
	var trench = null
	var nests := []
	func build_mg_nest(at: Vector3, _t: int, facing: Vector3, _out: Vector3) -> void: nests.append([at, facing])
	func nest_at(p: Vector3, _t: int, r: float):
		for n in nests:
			if n[0].distance_to(p) < r:
				return n
		return null

class FakeTrench extends RefCounted:
	var strokes := []
	var lines := []
	var jobs := {}
	var open = null  # where unfinished work waits, or null
	func plan_stroke(line: PackedVector2Array, _k: int, _f: Vector2, _t: int, _m) -> int:
		strokes.append(line)
		open = Vector3(line[0].x, 0, line[0].y)
		return strokes.size()
	func next_work(_t: int, _at: Vector3, _r: float) -> Vector3: return open if open != null else Vector3(INF, INF, INF)
	func cell_of(p: Vector3) -> Vector2i: return Vector2i(floori(p.x / 3.6), floori(p.z / 3.6))
	func can_place_job(c: Vector2i, _k: String) -> bool: return not jobs.has(c)
	func plan_job(c: Vector2i, k: String, _t: int) -> bool:
		jobs[c] = k
		return true
	func plan_line(line: PackedVector2Array, job: String, _t: int, _m) -> int:
		lines.append(job)
		open = Vector3(line[0].x, 0, line[0].y)
		return lines.size()

class FakeLines extends RefCounted:
	func lay_stroke(raw: PackedVector2Array, _trench, _job: String, _t: int, _f: Vector2, _len: float) -> Dictionary:
		return {"line": raw}  # only fits it to the ground; plan_line places it

class FakeDiggerWork extends RefCounted:
	var state := 0
	var orders := []
	func order_work(c: Vector2i) -> void:
		orders.append(c)
		state = 1

class FakeDigger extends Node3D:
	var team := 0
	var dead := false
	var auto := false
	var digger = FakeDiggerWork.new()
	var moved := false
	var move_to := Vector3.ZERO
	func is_digger() -> bool: return true
	func has_orders() -> bool: return moved
	func order_point() -> Vector3: return move_to

class FakeDiggerRules extends RefCounted:
	func auto_of(v) -> bool: return v.auto
	func set_auto(v, on: bool) -> void: v.auto = on

class FakeApi extends RefCounted:
	var game = null
	var real = null
	var notes := []
	var overlay = null
	func get_game(): return game
	func get_squads() -> Array: return game.command.squads
	var vehicles := []
	func get_vehicles() -> Array: return vehicles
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
	_outpost_tests(dir)
	_new_fob_tests(dir)
	_aim_tests(dir)
	_army_tests(dir)
	_secure_tests(dir)
	_defence_tests(dir)
	_shed_owner_tests(dir)
	_barracks_first_tests(dir)
	_digger_tests(dir)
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
	c2.build_outposts = false
	c2.build_defences = false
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
		c.build_outposts = false  # these tests are about squads; outposts and defences have their own
		c.build_defences = false
		return c
	_api.get_se().add_child(game.supply)
	var a = make.call("A", 2)
	buyer.fill(a, 0.0, 0)
	check(a.queue.size() == 1 and a.queue[0]["tool"] == "BARRACKS", "a defending FOB queues its barracks at once, squad or not")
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
	game.command.prices[2] = 170  # a rifle squad as dear as a barracks; a barracks itself never gives up its turn
	rich.queue = [buyer._item("SQ_RIFLES")]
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
	game.command.prices[2] = 100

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


func _outpost_tests(dir: String) -> void:
	var game := FakeGame.new()
	game.supply = FakeSupply.new()
	game.command = FakeCommand.new()
	game.supply.command = game.command
	_api.get_se().add_child(game.supply)
	var fake := FakeApi.new()
	fake.game = game
	fake.real = _api
	var link = _api.load_script(dir.path_join("game_link.gd")).new()
	link.setup(fake)
	link.post_rules = FakePostRules.new()
	var buyer = _api.load_script(dir.path_join("purchasing.gd")).new()
	buyer.link = link
	buyer.squads_wanted = 2
	var fob := FakeFob.new()
	_api.get_se().add_child(fob)
	var shed := FakeShed.new()
	shed.host = fob
	shed.built = true
	game.supply.add_child(shed)
	game.supply.facilities = [shed]
	var c = _api.load_script(dir.path_join("commander.gd")).new()
	c.link = link
	c.fob = fob
	c.title = "O"
	c.build_defences = false
	c.set_mode("defend")
	var s1 := FakeSquad.new()
	var s2 := FakeSquad.new()
	game.command.squads = [s1, s2]
	game.command.money = 5000.0
	c.add_squad(s1)
	c.think(0.0, [s1], Vector3.FORWARD)
	buyer.fill(c, 0.0, 0)
	check(c.queue[0]["tool"] == "OUTPOST", "the first outpost comes with the first squad, ahead of more squads")
	c.queue.clear()
	c.add_squad(s2)
	c.think(3.0, [s1, s2], Vector3.FORWARD)
	buyer.fill(c, 3.0, 0)
	check(c.queue.size() == 1 and c.queue[0]["tool"] == "OUTPOST", "outpost queued after two squads")
	link.post_rules.refuse = 2
	buyer.buy([c], 3.0)
	var post = game.supply.posts[0]
	check(game.supply.posts.size() == 1 and game.command.money == 4900.0, "outpost built past two refused sites, paid once")
	check(post.position.z < -40.0 and absf(post.position.x) < 1.0 and game.supply.faced[0].distance_to(Vector2(0, -1)) < 0.01, "outpost stands in front and faces the danger")

	var garrison = post.outpost.runners.garrison
	garrison.up = false
	buyer.fill(c, 6.0, 0)
	buyer.buy([c], 6.0)
	check(post.outpost.runners.men == 1 and game.command.money == 4900.0, "first hire is a runner, at no supply")
	garrison.up = true
	var hired := []
	for i in 6:
		var now := 9.0 + i * 3.0
		buyer.outposts_wanted = 1
		buyer.fill(c, now, 0)
		if not c.queue.is_empty():
			hired.append(c.queue[0]["role"])
		buyer.buy([c], now)
	check(hired == ["GUNNER", "GUNNER", "OBSERVER", "RUNNER", "MORTAR", "PILOT"], "crew hired in order")
	check(game.command.money == 4900.0 - 68.0 * 3 - 250.0 - 204.0, "each hire paid once")
	buyer.fill(c, 40.0, 0)
	check(c.queue.is_empty() and link.crew_size(post) == 7, "full outpost hires nobody")
	garrison.crew[0] = 1
	buyer.fill(c, 43.0, 0)
	check(c.queue[0]["role"] == "GUNNER" and buyer.item_name(c.queue[0]) == "GUNNER", "lost gunner is replaced")
	game.command.money = 360.0
	buyer.buy([c], 43.0)
	check(garrison.crew[0] == 1 and c.queue[0]["note"] == "saving up", "hiring respects the floor")
	garrison.crew[3] = 0
	garrison.crew[0] = 2
	c.queue.clear()
	buyer.fill(c, 46.0, 0)
	check(c.queue.is_empty(), "no drone pilot when supply is short")

	game.command.money = 5000.0
	garrison.crew[3] = 1
	buyer.outposts_wanted = 2
	var flag := FakeFlag.new()
	flag.team = 1
	_api.get_se().add_child(flag)
	flag.position = Vector3(80, 0, 0)
	fake.flag_nodes = [flag]
	link.find_flags()
	buyer.fill(c, 50.0, 0)
	for i in 4:
		buyer.buy([c], 50.0 + i * 3.0)
	check(game.supply.posts.size() == 2 and game.supply.posts[1].position.distance_to(Vector3(65, 0, 0)) < 1.0, "second outpost goes just short of the flag")
	for p in game.supply.posts:
		p.outpost.runners.men = 2
		p.outpost.runners.garrison.crew = [2, 1, 1, 1]
	buyer.fill(c, 70.0, 0)
	check(c.queue.is_empty(), "stops at two outposts")
	game.supply.posts.clear()
	s1.known = {1: {"enemy": null, "pos": Vector3(0, 0, -90), "time": 95.0}}
	fake.flag_nodes = []
	link.find_flags()
	buyer.fill(c, 80.0, 0)
	buyer.squads_wanted = 3
	buyer.fill(c, 80.0, 0)
	buyer.buy([c], 80.0)
	check(game.supply.posts.is_empty() and c.queue[0]["tool"] != "OUTPOST" and c.queue[1]["tool"] == "OUTPOST", "no outpost beside the enemy, and squads need not wait")
	c.build_outposts = false
	buyer.fill(c, 83.0, 0)
	check(not c.queue.any(func(i): return i["tool"] == "OUTPOST"), "switching outposts off clears them from the queue")


# A defending FOB at the origin with a built barracks and two squads of three men.
func _world(dir: String) -> Dictionary:
	var game := FakeGame.new()
	game.supply = FakeSupply.new()
	game.command = FakeCommand.new()
	game.supply.command = game.command
	game.command.money = 5000.0
	_api.get_se().add_child(game.supply)
	var fake := FakeApi.new()
	fake.game = game
	fake.real = _api
	var link = _api.load_script(dir.path_join("game_link.gd")).new()
	link.setup(fake)
	link.post_rules = FakePostRules.new()
	link.cap_rules = FakeCapRules.new()
	link.crew_rules = FakeCapRules.new()
	var buyer = _api.load_script(dir.path_join("purchasing.gd")).new()
	buyer.link = link
	var fob := FakeFob.new()
	_api.get_se().add_child(fob)
	var shed := FakeShed.new()
	shed.host = fob
	shed.built = true
	game.supply.add_child(shed)
	game.supply.facilities = [shed]
	var c = _api.load_script(dir.path_join("commander.gd")).new()
	c.link = link
	c.fob = fob
	c.title = "W"
	c.set_mode("defend")
	var s1 := FakeSquad.new()
	var s2 := FakeSquad.new()
	game.command.squads = [s1, s2]
	c.add_squad(s1)
	c.add_squad(s2)
	c.think(0.0, [s1, s2], Vector3.FORWARD)
	c.build_defences = false
	return {"game": game, "fake": fake, "link": link, "buyer": buyer, "c": c, "fob": fob, "s1": s1, "s2": s2}


func _enemy_base(game, at: Vector3, main: bool) -> void:
	var f := FakeFob.new()
	f.team = 1
	f.og = main
	_api.get_se().add_child(f)
	f.position = at
	game.supply.fobs.append(f)


func _build_one_outpost(w: Dictionary, now: float) -> void:
	w["c"].queue.clear()
	w["buyer"].fill(w["c"], now, 0)
	w["buyer"].buy([w["c"]], now)


# Outposts go toward the nearest flag or enemy base, not just toward the last danger seen.
func _aim_tests(dir: String) -> void:
	var w := _world(dir)
	var game = w["game"]
	_enemy_base(game, Vector3(300, 0, 0), true)
	_enemy_base(game, Vector3(0, 0, 250), false)
	_build_one_outpost(w, 3.0)
	check(game.supply.posts.size() == 1 and game.supply.posts[0].position.distance_to(Vector3(105, 0, 0)) < 1.0, "first outpost faces the nearest enemy base we know of")
	game.supply.posts[0].outpost.runners.men = 2
	game.supply.posts[0].outpost.runners.garrison.crew = [2, 1, 1, 1]  # staffed, so the next buy is an outpost
	w["s1"].here = Vector3(0, 0, 150)
	_build_one_outpost(w, 6.0)
	check(game.supply.posts.size() == 2 and game.supply.posts[1].position.distance_to(Vector3(0, 0, 105)) < 1.0, "an enemy forward base counts once our men are near it")
	game.supply.posts.clear()
	var theirs := FakeFlag.new()
	theirs.team = 1
	var ours := FakeFlag.new()
	for f in [theirs, ours]:
		_api.get_se().add_child(f)
	theirs.position = Vector3(-90, 0, 0)
	ours.position = Vector3(0, 0, -60)
	w["fake"].flag_nodes = [theirs, ours]
	w["link"].find_flags()
	_build_one_outpost(w, 9.0)
	check(game.supply.posts.size() == 1 and game.supply.posts[0].position.distance_to(Vector3(-75, 0, 0)) < 1.0, "a nearer flag comes first, and one we hold counts as farther")
	var crew := FakeSquad.new()
	crew.set_meta("op_unit", true)
	game.command.squads.append(crew)
	check(not w["link"].my_squads().has(crew), "outpost crews are not taken as squads")


# A FOB keeps to its share of the army cap, counting squads in training and outpost crews.
func _army_tests(dir: String) -> void:
	var w := _world(dir)
	var game = w["game"]
	var c = w["c"]
	var buyer = w["buyer"]
	var link = w["link"]
	c.build_outposts = false
	game.supply.cap = 40.0
	buyer.fill(c, 0.0, 0)
	check(c.queue.size() == 1 and c.queue[0]["tool"] == "SQ_MG", "queues only what fits its quarter of the army cap")
	buyer.buy([c], 0.0)
	check(c.orders.size() == 1 and buyer.army_held(c) == 10.0, "a squad in training counts against the share")
	buyer.fill(c, 3.0, 0)
	check(c.queue.is_empty() and buyer.reason(c, 3.0).begins_with("holds its share of the army cap"), "a full share stops buying and says so")
	game.supply.cap = 0.0
	buyer.fill(c, 6.0, 0)
	check(c.queue.size() == 1, "no army cap, no limit")
	c.queue.clear()
	game.supply.cap = 40.0
	buyer.fob_share = 1.0
	buyer.fobs_share = 0.25
	buyer.buy([c], 9.0)
	buyer.fill(c, 9.0, 0)
	check(c.queue.is_empty(), "all FOBs together keep to their share")
	game.supply.build_outpost(Vector3(0, 0, -80), 0, Vector2.ZERO, w["fob"], null)
	var post = game.supply.posts[0]
	post.outpost.runners.men = 1
	post.outpost.runners.garrison.crew = [2, 0, 0, 0]
	check(link.army_of(w["fob"], 0) == 7.0, "outpost crews count against their FOB")


# Secure: one squad holds the FOB, the rest hunt enemies seen near it, or patrol.
func _secure_tests(dir: String) -> void:
	var w := _world(dir)
	var c = w["c"]
	var s1 = w["s1"]
	var s2 = w["s2"]
	var all := [s1, s2]
	c.set_mode("secure")
	c.think(3.0, all, Vector3.FORWARD, {5: Vector3(50, 0, 50)})
	check(s1.cmd_at.distance_to(Vector3(0, 0, -30)) < 0.1, "Secure keeps one squad at the FOB")
	check(s2.cmd_at.distance_to(Vector3(0, 0, -90)) < 0.1, "a spare squad patrols round the FOB")
	check(c.flags_guarded() == 0, "Secure does not guard flags")
	s2.here = Vector3(0, 0, -90)
	c.think(40.0, all, Vector3.FORWARD)
	check(s2.cmd_at.distance_to(Vector3(0, 0, -90)) > 50.0 and absf(s2.cmd_at.length() - 90.0) < 0.1, "the patrol moves on to its next stop")
	s1.known = {1: {"enemy": null, "pos": Vector3(100, 0, 0), "time": 95.0}}
	c.think(80.0, all, Vector3.FORWARD)
	check(s2.cmd_at == Vector3(100, 0, 0) and c.hunting == 1, "a spotted enemy in range is hunted")
	check(absf(s1.cmd_at.length() - 30.0) < 0.1, "the FOB keeps its guard while others hunt")
	s1.known[1]["pos"] = Vector3(120, 0, 0)
	c.think(85.0, all, Vector3.FORWARD)
	check(s2.cmd_at == Vector3(100, 0, 0), "a hunt is not redirected every few seconds")
	c.think(91.0, all, Vector3.FORWARD)
	check(s2.cmd_at == Vector3(120, 0, 0), "the hunters follow a moving enemy")
	s1.known[1]["pos"] = Vector3(300, 0, 0)
	c.think(95.0, all, Vector3.FORWARD)
	check(c.hunting == 0 and absf(s2.cmd_at.length() - 90.0) < 0.1, "enemies out of range are left alone, and the patrol resumes")
	c.set_mode("defend")
	s1.known[1]["pos"] = Vector3(100, 0, 0)
	c.think(100.0, all, Vector3.FORWARD)
	check(absf(s2.cmd_at.length() - 30.0) < 0.1, "Defend does not hunt")


# The defence ring: a trench, two nests, wire with a gap, tank traps and mines, one at a time.
func _defence_tests(dir: String) -> void:
	var w := _world(dir)
	var game = w["game"]
	var c = w["c"]
	var buyer = w["buyer"]
	var trench := FakeTrench.new()
	game.trench = trench
	w["link"].line_rules = FakeLines.new()
	c.build_outposts = false
	c.build_defences = true
	buyer.squads_wanted = 2  # the two it has
	buyer.fill(c, 3.0, 0)
	check(c.queue.size() == 1 and buyer.item_name(c.queue[0]) == "FIRE TRENCH", "the ring starts with a fire trench")
	buyer.buy([c], 3.0)
	var line: PackedVector2Array = trench.strokes[0] if not trench.strokes.is_empty() else PackedVector2Array()
	check(line.size() == 17 and line[8].distance_to(Vector2(0, -35)) < 0.1, "the trench arcs 35 m out, facing the danger")
	c.queue.clear()
	buyer.fill(c, 6.0, 0)
	check(c.queue.is_empty(), "nothing more is planned until it is dug")
	c.think(9.0, [w["s1"], w["s2"]], Vector3.FORWARD)
	check(w["s1"].worked_at == trench.open or w["s2"].worked_at == trench.open, "a squad is sent to dig it")
	for i in 7:
		trench.open = null
		c.queue.clear()
		buyer.fill(c, 12.0 + i * 3.0, 0)
		buyer.buy([c], 12.0 + i * 3.0)
	var nests: Array = game.nests
	check(nests.size() == 2 and nests[0][0].x * nests[1][0].x < 0.0 and absf(Vector2(nests[0][0].x, nests[0][0].z).length() - 32.0) < 0.1, "two MG nests, one each side, just behind the trench")
	check(game.command.money == 5000.0 - 68.0, "each nest is paid once")
	check(trench.lines == ["wire", "wire", "traps"], "wire on both sides of a gap, then tank traps")
	check(trench.jobs.size() == 6 and trench.jobs.values().all(func(k): return k == "mine"), "six mines in front")
	check(c.defence_rings == 1, "the ring is finished")
	trench.open = null
	c.queue.clear()
	buyer.fill(c, 40.0, 0)
	check(c.queue.is_empty(), "no second ring while the danger stays put")
	c._bearing = Vector3.RIGHT
	buyer.fill(c, 43.0, 0)
	check(c.queue.size() == 1 and c.queue[0]["tool"] == "DEFENCE" and c.queue[0]["step"] == 0, "a new ring once the danger comes from elsewhere")


# A barracks belongs to the nearest of our bases, so two FOBs never buy through one.
func _shed_owner_tests(dir: String) -> void:
	var w := _world(dir)
	var game = w["game"]
	var link = w["link"]
	var far := FakeFob.new()
	_api.get_se().add_child(far)
	far.position = Vector3(500, 0, 0)
	game.supply.fobs = [w["fob"], far]
	var shed = game.supply.facilities[0]
	shed.host = far
	check(is_same(link.shed_of(w["fob"], "BARRACKS"), shed) and link.shed_of(far, "BARRACKS") == null, "the barracks goes to the base it stands at, not the one named as host")


# A defending FOB without a barracks buys it before anything else any FOB wants.
func _barracks_first_tests(dir: String) -> void:
	var w := _world(dir)
	var game = w["game"]
	var buyer = w["buyer"]
	var c = w["c"]
	w["link"].shed_rules = FakeRules.new()
	c.build_outposts = false
	var far := FakeFob.new()
	_api.get_se().add_child(far)
	far.position = Vector3(500, 0, 0)
	game.supply.fobs = [w["fob"], far]
	var n = _api.load_script(dir.path_join("commander.gd")).new()
	n.link = w["link"]
	n.fob = far
	n.title = "New"
	n.priority = 1
	n.build_defences = false
	n.set_mode("defend")
	buyer.supply_floor = 0.0
	game.command.money = 100.0
	buyer.fill(c, 0.0, 0)
	buyer.fill(n, 0.0, 0)
	check(n.queue.size() == 1 and n.queue[0]["tool"] == "BARRACKS", "set to Defend, a FOB queues its barracks with no squads")
	for t in [0.0, 3.0, 70.0, 140.0]:
		buyer.buy([c, n], t)
	check(game.command.money == 100.0 and c.orders.is_empty(), "nobody else buys while it saves for its barracks, however long")
	check(buyer.reason(c, 140.0).begins_with("waiting while New saves up"), "the others say who they wait for")
	game.command.money = 200.0
	buyer.buy([c, n], 143.0)
	check(n.queue.is_empty() and game.supply.facilities.size() == 2 and game.command.money == 30.0, "the barracks is bought as soon as it can be")
	game.command.money = 500.0
	buyer.buy([c, n], 146.0)
	check(c.orders.size() == 1, "then the others buy again")


# Smart Auto: each job gets the nearest free digger, and only one.
func _digger_tests(dir: String) -> void:
	var w := _world(dir)
	var game = w["game"]
	var link = w["link"]
	var trench := FakeTrench.new()
	game.trench = trench
	link.digger_rules = FakeDiggerRules.new()
	var site := FakeShed.new()
	game.supply.add_child(site)
	site.position = Vector3(40, 0, 0)
	game.supply.facilities.append(site)
	trench.open = Vector3(0, 0, -80)
	var d1 := FakeDigger.new()
	var d2 := FakeDigger.new()
	var d3 := FakeDigger.new()
	for d in [d1, d2, d3]:
		_api.get_se().add_child(d)
	d1.position = Vector3(50, 0, 0)
	d2.position = Vector3(0, 0, -60)
	d3.position = Vector3(100, 0, 100)
	d1.auto = true
	d2.auto = true
	w["fake"].vehicles = [d1, d2, d3]
	var smart = _api.load_script(dir.path_join("diggers.gd")).new()
	smart.link = link
	var said: Array = smart.think(0.0)
	check(smart.managed.size() == 2 and not d1.auto and not d2.auto and said.size() == 2, "diggers switched to auto join Smart Auto")
	check(d3.digger.orders.is_empty(), "a digger not on auto is left alone")
	check(d1.digger.orders == [trench.cell_of(Vector3(40, 0, 0))] and d2.digger.orders == [trench.cell_of(Vector3(0, 0, -80))], "each job gets its nearest digger")
	smart.think(3.0)
	check(d1.digger.orders.size() == 1 and d2.digger.orders.size() == 1, "a digger at work is not re-ordered")
	site.built = true
	trench.open = null
	smart.think(6.0)
	trench.open = Vector3(60, 0, 0)
	smart.think(9.0)
	check(d1.digger.orders.size() == 2 and d2.digger.orders.size() == 1 and smart.working() == 1, "one new job sends one digger, not all of them")
	d1.digger.state = 0
	smart.think(30.0)
	check(d1.digger.orders.size() == 3, "an idle digger is reminded of its job")
	d1.moved = true
	d1.move_to = Vector3(300, 0, 0)
	smart.think(33.0)
	check(smart.managed.size() == 1 and not smart.managed.has(d1.get_instance_id()), "a move order of yours takes a digger off Smart Auto")
	smart.release()
	check(d2.auto and smart.managed.is_empty(), "switching Smart Auto off hands diggers back to the game's auto")


# A FOB built in the match lays out its barracks at once, in Manual mode, with no squads.
func _new_fob_tests(dir: String) -> void:
	var game := FakeGame.new()
	game.supply = FakeSupply.new()
	game.command = FakeCommand.new()
	game.supply.command = game.command
	_api.get_se().add_child(game.supply)
	var fake := FakeApi.new()
	fake.game = game
	fake.real = _api
	var link = _api.load_script(dir.path_join("game_link.gd")).new()
	link.setup(fake)
	link.shed_rules = FakeRules.new()
	var buyer = _api.load_script(dir.path_join("purchasing.gd")).new()
	buyer.link = link
	var fob := FakeFob.new()
	fob.og = false
	_api.get_se().add_child(fob)
	game.supply.fobs = [fob]
	var c = _api.load_script(dir.path_join("commander.gd")).new()
	c.link = link
	c.fob = fob
	c.title = "N"
	buyer.auto_barracks = false
	buyer.fill(c, 0.0, 0)
	check(c.queue.is_empty(), "setting off: a new FOB waits")
	buyer.auto_barracks = true
	fob.contested = true
	buyer.fill(c, 0.0, 0)
	check(c.queue.is_empty(), "no barracks while the FOB is contested")
	fob.contested = false
	buyer.fill(c, 3.0, 0)
	check(c.mode == "manual" and c.queue.size() == 1 and c.queue[0]["tool"] == "BARRACKS", "new FOB queues a barracks in Manual mode, without squads")
	check(buyer.reason(c, 3.0) == "", "panel does not call it idle")
	buyer.buy([c], 3.0)
	check(game.supply.facilities.size() == 1 and game.command.money == 830.0, "Manual FOB buys its barracks")
	var shed = game.supply.facilities[0]
	var sq := FakeSquad.new()
	c.add_squad(sq)
	c.think(6.0, [sq], Vector3.FORWARD)
	check(sq.worked_at == shed.global_position and sq.orders == 0, "squad given to a Manual FOB helps build")
	sq.cmd = 1
	sq.cmd_at = shed.global_position
	shed.built = true
	c.think(9.0, [sq], Vector3.FORWARD)
	buyer.fill(c, 9.0, 0)
	check(sq.orders == 0 and c.queue.is_empty() and c.has_squad(sq), "after that, a Manual FOB gives no orders and buys nothing")
	var main_base := FakeFob.new()
	_api.get_se().add_child(main_base)
	var m = _api.load_script(dir.path_join("commander.gd")).new()
	m.link = link
	m.fob = main_base
	buyer.fill(m, 12.0, 0)
	check(m.queue.is_empty(), "main base does not build one on its own")


# The real game's scripts must still offer what game_link.gd calls.
func _contract_tests() -> void:
	var wanted := {
		"res://scripts/logistics/facility.gd": {"placement_error": 4},
		"res://scripts/logistics/supply_net.gd": {"train": 6, "build_facility": 3, "men_for": 2, "men": 1, "has_men": 2, "spend_men": 2, "has_force_room": 2, "ground_y": 1, "mine_now": 1, "outpost_error": 2, "build_outpost": 5, "force_cap": 1, "force_used": 1},
		"res://scripts/logistics/army_cap.gd": {"weight_of_tool": 1},
		"res://scripts/world/trench.gd": {"plan_stroke": 5, "plan_line": 4, "next_work": 3, "cell_of": 1, "can_place_job": 2, "plan_job": 3},
		"res://scripts/vehicles/digger_work.gd": {"auto_of": 1, "set_auto": 2, "order_work": 1},
		"res://scripts/world/field_lines.gd": {"lay_stroke": 6},
		"res://scripts/logistics/outpost_link.gd": {"why_not": 4, "base": 0},
		"res://scripts/logistics/outpost_runners.gd": {"garrison_of": 0, "count": 0, "can_buy": 0, "buy": 0},
		"res://scripts/logistics/outpost_garrison.gd": {"tool_of": 1, "price": 1, "count": 1, "can_buy": 1, "buy": 1},
		"res://scripts/ui/command.gd": {"budget": 0, "charge": 1, "price_of": 1, "tool_available": 1, "_cap_weight": 1, "my_squads": 0, "held_squads": 0, "set_digger_auto": 2},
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
			if name in ["placement_error", "why_not", "weight_of_tool", "tool_of", "lay_stroke", "auto_of", "set_auto"]:
				check(m != null and (int(m["flags"]) & METHOD_FLAG_STATIC) != 0, "real %s is static" % name)
			if m != null and name in ["placement_error", "train", "build_facility", "budget", "price_of", "tool_available", "has_men"]:
				_api.log_info("INFO %s returns %s" % [name, type_string(int(m["return"]["type"]))])
	var codes: Dictionary = load("res://scripts/ui/command.gd").get_script_constant_map()
	var roles: Dictionary = load("res://scripts/logistics/outpost_garrison.gd").get_script_constant_map()["Role"]
	check(roles == {"GUNNER": 0, "OBSERVER": 1, "MORTAR": 2, "PILOT": 3}, "real outpost role codes")
	check(codes["Tool"].get("OUTPOST", -1) >= 0, "real code for OUTPOST")
	for tool in ["TRENCH", "HMG", "WIRE", "TANKTRAP", "MINE"]:
		check(codes["Tool"].get(tool, -1) >= 0, "real code for %s" % tool)
	for tool in ["HMG", "WIRE", "TANKTRAP", "MINE"]:
		check(codes["TOOL_JOB"].has(codes["Tool"][tool]), "real job for %s" % tool)
	for tool in ["BARRACKS", "SQ_MG", "SQ_RIFLES", "SQ_AT"]:
		var t = codes["Tool"].get(tool, -1)
		check(t >= 0 and (codes["TOOL_FACILITY"][t] == 0 or codes["_TOOL_TRAINER"][t] == 0), "real code for %s" % tool)