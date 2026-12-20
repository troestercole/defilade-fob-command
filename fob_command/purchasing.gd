extends RefCounted

# Fills each FOB's queue and spends the shared supply, one purchase at a time.

const QUEUE_MAX := 5
const SAVE_FOR := 60.0      # wait this long for an item we cannot afford yet
const GIVE_UP_AFTER := 60.0 # drop an item blocked this long by anything else
const AVOID_FOR := 120.0    # then leave that kind of item alone for a while
const ORDER_EXPIRES := 240.0
const REPEAT_WHY := 60.0    # log a lasting hold-up again, to show supply over time
const DEFEND_SQUADS := ["SQ_MG", "SQ_RIFLES", "SQ_AT"]

var link = null
var supply_floor := 300.0
var squads_wanted := 4

var _turn := 0
var _saving_for = null
var _saving_since := 0.0
var _held_by := ""  # the FOB the others are waiting for in this pass


# Wanted: a barracks, then enough squads for the ring plus one for each flag.
func fill(c, now: float, flag_count: int) -> void:
	c.squads_target = squads_wanted + flag_count
	c.orders = c.orders.filter(func(o): return is_instance_valid(o["shed"]) and now - o["since"] < ORDER_EXPIRES)
	if c.paused or c.mode == "manual":
		return
	var shed = link.shed_of(c.fob, "BARRACKS")
	if shed == null:
		if not c.posts.is_empty() and not _queued(c, "BARRACKS") and not _avoided(c, "BARRACKS", now):
			c.queue.push_front(_item("BARRACKS"))
		return
	if not shed.get("built"):
		return
	var coming: int = c.posts.size() + c.orders.size() + c.queue.size()
	var tries := 0
	while coming < c.squads_target and c.queue.size() < QUEUE_MAX and tries < DEFEND_SQUADS.size():
		var pick: String = DEFEND_SQUADS[c.next_squad % DEFEND_SQUADS.size()]
		c.next_squad += 1
		if _avoided(c, pick, now):
			tries += 1
			continue
		c.queue.append(_item(pick))
		coming += 1


# FOBs take turns: high priority gets three a round, normal two, low one.
func buy(commanders: Array, now: float) -> Array:
	_held_by = ""
	var turns := []
	for pass_number in 3:
		for c in commanders:
			if c.priority > pass_number:
				turns.append(c)
	var events := []
	var blocked := []  # try each FOB once a pass, however many turns it has
	for i in turns.size():
		var c = turns[_turn % turns.size()]
		if c.paused or c.mode == "manual" or c.queue.is_empty() or c in blocked:
			_turn += 1
			continue
		var item: Dictionary = c.queue[0]
		if link.supply_left() - link.price(item["tool"]) < supply_floor:
			if not is_same(_saving_for, item):
				_saving_for = item
				_saving_since = now
			item["note"] = "saving up"
			_held_by = c.title
			if now - _saving_since >= SAVE_FOR:
				_saving_for = null
				_turn += 1
			return events
		_turn += 1
		var problem := _purchase(c, item, now)
		if problem.is_empty():
			c.queue.erase(item)
			events.append("%s bought %s" % [c.title, link.tool_name(item["tool"])])
			return events
		blocked.append(c)
		item["note"] = problem
		if item["blocked_since"] < 0.0:
			item["blocked_since"] = now
		elif now - item["blocked_since"] >= GIVE_UP_AFTER:
			c.queue.erase(item)
			c.avoid[item["tool"]] = now + AVOID_FOR
			events.append("%s gave up on %s: %s" % [c.title, link.tool_name(item["tool"]), problem])
	return events


# Why this FOB is not buying, or "" if nothing holds it up.
# Text after a colon is detail that may change without the reason changing.
func reason(c, now: float) -> String:
	if c.mode == "manual":
		return "Manual mode"
	if c.paused:
		return "buying paused"
	if not c.queue.is_empty():
		var item: Dictionary = c.queue[0]
		var name: String = link.tool_name(item["tool"])
		if item["note"] == "saving up":
			return "saving up for %s: costs %.0f, keeping %.0f" % [name, link.price(item["tool"]), supply_floor]
		if item["note"] != "":
			return "%s blocked, %s" % [name, item["note"]]
		if _held_by != "" and _held_by != c.title:
			return "waiting while %s saves up" % _held_by
		return ""
	var shed = link.shed_of(c.fob, "BARRACKS")
	if shed == null:
		if c.posts.is_empty():
			return "needs a squad to build a barracks"
		return "could not place a barracks, will retry" if _avoided(c, "BARRACKS", now) else ""
	if not shed.get("built"):
		return "waiting for its barracks to be built"
	if c.posts.size() + c.orders.size() >= c.squads_target:
		return "has enough squads: %d here, %d in training, wants %d" % [c.posts.size(), c.orders.size(), c.squads_target]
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
