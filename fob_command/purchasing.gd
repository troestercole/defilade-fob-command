extends RefCounted

# Fills each FOB's queue and spends the shared supply, one purchase at a time.

const QUEUE_MAX := 5
const SAVE_FOR := 60.0      # wait this long for an item we cannot afford yet
const GIVE_UP_AFTER := 60.0 # drop an item blocked this long by anything else
const AVOID_FOR := 120.0    # then leave that kind of item alone for a while
const ORDER_EXPIRES := 240.0
const REPEAT_WHY := 60.0    # log a lasting hold-up again, to show supply over time
const DEFEND_SQUADS := ["SQ_MG", "SQ_RIFLES", "SQ_AT"]

const WORKS := ["OUTPOST", "CREW", "DEFENCE"]
const RINGS_MAX := 3        # a new ring of defences when the danger has moved this many times
const NEW_FRONT := 60.0     # degrees the danger must turn before another ring
const CREW_NAMES := {"RUNNER": "RUNNER", "GUNNER": "GUNNER", "OBSERVER": "OBSERVER", "MORTAR": "MORTAR CREW", "PILOT": "DRONE PILOT"}
const PLENTY := 500.0  # supply above the floor before hiring a drone pilot

var link = null
var supply_floor := 300.0
var squads_wanted := 4
var outposts_wanted := 2
var auto_barracks := true  # FOBs built during the match lay out a barracks in any mode
var fob_share := 0.25      # of the army cap, the most one FOB may hold
var fobs_share := 0.6      # of the army cap, the most all FOBs together may hold
var _fobs_used := 0.0      # what all FOBs held at the last buying pass

var _turn := 0
var _saving_for = null
var _saving_since := 0.0
var _held_by := ""  # the FOB the others are waiting for in this pass


# Wanted: a barracks, then enough squads for the ring plus one for each flag.
func fill(c, now: float, flag_count: int) -> void:
	c.squads_target = squads_wanted + flag_count
	c.orders = c.orders.filter(func(o): return is_instance_valid(o["shed"]) and now - o["since"] < ORDER_EXPIRES)
	if c.paused:
		return
	var shed = link.shed_of(c.fob, "BARRACKS")
	if shed == null:
		var wanted: bool = _builds_own_barracks(c) or c.mode != "manual"  # diggers on auto build it if no squad does
		if wanted and not c.fob.get("contested") and not _queued(c, "BARRACKS") and not _avoided(c, "BARRACKS", now):
			c.queue.push_front(_item("BARRACKS"))
		return
	if c.mode == "manual" or not shed.get("built"):
		return
	_add_work(c, now)
	var squads_queued: int = c.queue.filter(func(i): return i["tool"] not in WORKS).size()
	var coming: int = c.posts.size() + c.orders.size() + squads_queued
	var room := army_room(c)
	for i in c.queue:
		room -= _weight(i)
	var tries := 0
	while coming < c.squads_target and c.queue.size() < QUEUE_MAX and tries < DEFEND_SQUADS.size():
		var pick: String = DEFEND_SQUADS[c.next_squad % DEFEND_SQUADS.size()]
		c.next_squad += 1
		if _avoided(c, pick, now) or link.weight_of(pick) > room:
			tries += 1
			continue
		c.queue.append(_item(pick))
		room -= link.weight_of(pick)
		coming += 1


# How much more of the army cap this FOB may take; INF when the game has no cap.
func army_room(c) -> float:
	var cap: float = link.army_cap()
	if cap <= 0.0:
		return INF
	return minf(cap * fob_share - army_held(c), minf(cap * fobs_share - _fobs_used, cap - link.army_used()))


# What this FOB holds against the cap, counting squads still in training.
func army_held(c) -> float:
	var men: int = c.men()
	for o in c.orders:
		men += int(o["men"])
	return link.army_of(c.fob, men)


func _weight(item: Dictionary) -> float:
	if item["tool"] == "CREW":
		return link.crew_weight(item["role"])
	return link.weight_of(item["tool"]) if item["tool"] in DEFEND_SQUADS else 0.0


# A new FOB does not wait for orders or squads: diggers on auto build, and so do its squads.
func _builds_own_barracks(c) -> bool:
	return auto_barracks and not c.fob.get("og")


# One outpost or crew hire waits at a time, behind the first squad, so they alternate.
func _add_work(c, now: float) -> void:
	c.queue = c.queue.filter(func(i): return i["tool"] != "CREW" or is_instance_valid(i["post"]))
	if not c.build_outposts:
		c.queue = c.queue.filter(func(i): return i["tool"] not in ["OUTPOST", "CREW"])
	if not c.build_defences:
		c.queue = c.queue.filter(func(i): return i["tool"] != "DEFENCE")
	if c.queue.any(func(i): return i["tool"] in WORKS) or c.posts.is_empty():
		return
	var item := {}
	var outposts: Array = link.outposts_of(c.fob)
	if c.build_outposts and not _avoided(c, "CREW", now):
		for post in outposts:
			var role: String = link.crew_gap(post, link.supply_left() >= supply_floor + PLENTY)
			if not role.is_empty() and link.crew_weight(role) <= army_room(c):
				item = _item("CREW")
				item["post"] = post
				item["role"] = role
				break
	var outpost_wanted: bool = c.build_outposts and outposts.size() < outposts_wanted and not c.fob.get("contested") and not _avoided(c, "OUTPOST", now)
	if item.is_empty() and outpost_wanted and outposts.is_empty():
		item = _item("OUTPOST")  # the best sites first: what is near changes
	if item.is_empty() and _defence_due(c, now):
		item = _item("DEFENCE")
		item["step"] = c.defence_step
	if item.is_empty() and outpost_wanted:
		item = _item("OUTPOST")
	if not item.is_empty():
		var first_outpost: bool = item["tool"] == "OUTPOST" and outposts.is_empty()
		c.queue.insert(0 if first_outpost else mini(1, c.queue.size()), item)


# The next piece of the defence ring, once the last one has been dug and the FOB is quiet.
func _defence_due(c, now: float) -> bool:
	if not c.build_defences or c.posts.size() < 2 or c.fob.get("contested") or _avoided(c, "DEFENCE", now):
		return false
	if c.front() == Vector3.ZERO or link.work_near(c.fob) != null:
		return false
	if c.defence_step >= link.DEFENCES.size():
		var turned: bool = rad_to_deg(c.defence_front.angle_to(c.front())) >= NEW_FRONT
		if c.defence_rings >= RINGS_MAX or not turned:
			return false
		c.defence_step = 0
	return true


func item_name(item: Dictionary) -> String:
	if item["tool"] == "CREW":
		return CREW_NAMES[item["role"]]
	if item["tool"] == "DEFENCE":
		return link.defence_name(item["step"])
	return link.tool_name(item["tool"])


func _cost(item: Dictionary) -> float:
	if item["tool"] == "CREW":
		return link.crew_price(item["post"], item["role"])
	if item["tool"] == "DEFENCE":
		return link.defence_price(item["step"])
	return link.price(item["tool"])


# FOBs take turns: high priority gets three a round, normal two, low one.
func buy(commanders: Array, now: float) -> Array:
	_held_by = ""
	_fobs_used = 0.0
	if link.army_cap() > 0.0:
		for c in commanders:
			if c.mode != "manual":
				_fobs_used += army_held(c)
	var turns := []
	for pass_number in 3:
		for c in commanders:
			if c.priority > pass_number:
				turns.append(c)
	# A FOB without a barracks has first claim: nobody else buys until it has one.
	var first := commanders.filter(func(c): return not c.paused and not c.queue.is_empty() and c.queue[0]["tool"] == "BARRACKS")
	if not first.is_empty():
		first.sort_custom(func(a, b): return a.priority > b.priority)
		turns = first
	var events := []
	var blocked := []  # try each FOB once a pass, however many turns it has
	for i in turns.size():
		var c = turns[_turn % turns.size()]
		if c.paused or c.queue.is_empty() or c in blocked or (c.mode == "manual" and c.queue[0]["tool"] != "BARRACKS"):
			_turn += 1
			continue
		var item: Dictionary = c.queue[0]
		var cost := _cost(item)
		if cost > 0.0 and link.supply_left() - cost < supply_floor:
			if not is_same(_saving_for, item):
				_saving_for = item
				_saving_since = now
			item["note"] = "saving up"
			_held_by = c.title
			if now - _saving_since >= SAVE_FOR and item["tool"] != "BARRACKS":
				_saving_for = null
				_turn += 1
			return events
		_turn += 1
		var problem := "army share full" if _weight(item) > army_room(c) else _purchase(c, item, now)
		if problem.is_empty():
			c.queue.erase(item)
			events.append("%s bought %s" % [c.title, item_name(item)])
			return events
		blocked.append(c)
		item["note"] = problem
		if item["blocked_since"] < 0.0:
			item["blocked_since"] = now
		elif now - item["blocked_since"] >= GIVE_UP_AFTER:
			c.queue.erase(item)
			c.avoid[item["tool"]] = now + AVOID_FOR
			if item["tool"] == "DEFENCE":
				c.defence_step = item["step"] + 1  # skip what the ground will not take
			events.append("%s gave up on %s: %s" % [c.title, item_name(item), problem])
			continue
		if item["tool"] in WORKS and c.queue.size() > 1:
			c.queue.erase(item)
			c.queue.insert(1, item)  # squads need not wait for it
	return events


# Why this FOB is not buying, or "" if nothing holds it up.
# Text after a colon is detail that may change without the reason changing.
func reason(c, now: float) -> String:
	if c.mode == "manual" and not _queued(c, "BARRACKS"):
		return "Manual mode"
	if c.paused:
		return "buying paused"
	if not c.queue.is_empty():
		var item: Dictionary = c.queue[0]
		var name := item_name(item)
		if item["note"] == "saving up":
			return "saving up for %s: costs %.0f, keeping %.0f" % [name, _cost(item), supply_floor]
		if item["note"] != "":
			return "%s blocked, %s" % [name, item["note"]]
		if _held_by != "" and _held_by != c.title:
			return "waiting while %s saves up" % _held_by
		return ""
	var shed = link.shed_of(c.fob, "BARRACKS")
	if shed == null:
		return "could not place a barracks, will retry" if _avoided(c, "BARRACKS", now) else ""
	if not shed.get("built"):
		return "waiting for its barracks to be built"
	if c.posts.size() + c.orders.size() >= c.squads_target:
		return "has enough squads: %d here, %d in training, wants %d" % [c.posts.size(), c.orders.size(), c.squads_target]
	if army_room(c) < link.weight_of("SQ_MG"):
		return "holds its share of the army cap: %.0f of %.0f" % [army_held(c), link.army_cap()]
	return "cancelled or blocked squads, will retry"


# The reason as a log line when it is new or has lasted another minute, otherwise "".
func explain(c, now: float) -> String:
	var full := reason(c, now)
	var short := full.get_slice(":", 0)
	var lasting: bool = not c.queue.is_empty() and now - c.why_at >= REPEAT_WHY
	if short == c.why and not lasting:
		return ""
	c.why = short
	c.why_at = now
	return "" if short.is_empty() else "%s is not buying: %s (supply %.0f)" % [c.title, full, link.supply_left()]


# Returns "" when bought, otherwise what is in the way.
func _purchase(c, item: Dictionary, now: float) -> String:
	if item["tool"] == "BARRACKS":
		return link.build_near(c.fob, "BARRACKS", item, c.rear())
	if item["tool"] == "CREW":
		return link.hire(item["post"], item["role"])
	if item["tool"] == "OUTPOST":
		return link.build_outpost(c.fob, item, c.front())
	if item["tool"] == "DEFENCE":
		if item["step"] == 0:
			c.defence_front = c.front()  # the whole ring faces one way
		var problem: String = link.build_defence(c.fob, item["step"], c.defence_front)
		if problem.is_empty():
			c.defence_step = item["step"] + 1
			if c.defence_step >= link.DEFENCES.size():
				c.defence_rings += 1
		return problem
	var shed = link.shed_of(c.fob, item["tool"])
	if shed == null or not shed.get("built"):
		return "no barracks"
	var problem: String = link.train_squad(item["tool"], shed)
	if problem.is_empty():
		c.orders.append({"shed": shed, "since": now, "men": link.squad_size(item["tool"])})
	return problem


func _item(tool: String) -> Dictionary:
	return {"tool": tool, "note": "", "blocked_since": -1.0, "site_try": 0}


func _queued(c, tool: String) -> bool:
	return c.queue.any(func(i): return i["tool"] == tool)


func _avoided(c, tool: String, now: float) -> bool:
	return now < float(c.avoid.get(tool, -1.0))
