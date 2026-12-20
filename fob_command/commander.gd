extends RefCounted

# One FOB's commander. Defend: squads hold a ring around the FOB, the first one
# facing the danger, and spare squads guard nearby flags, one each. They go back to
# their posts after a fight.

const MANUAL := "manual"
const DEFEND := "defend"

const POST_ANGLES := [0.0, 60.0, -60.0, 120.0, -120.0, 180.0]
const CONTESTED_RADIUS := 12.0
const THREAT_REACH := 200.0
const TURN_DEGREES := 45.0
const WAIT_BETWEEN_ORDERS := 30.0
const POST_MOVED := 10.0
const STRAYED := 40.0
const STRAYED_FROM_FLAG := 20.0
const FLAG_STANDOFF := 5.0  # a flag counts men within 9 m
const SAME_POINT := 3.0
const WORK_AREA := 30.0  # a digging squad moves about its site

var link = null
var fob = null
var title := ""
var mode := MANUAL
var radius := 30.0
# {squad, target, order_at, sent_at, slot, flag}. sent_at is -1 before the first order.
# slot is the place in the ring (0 faces the danger); flag is a flag id, or 0 for the ring.
var posts: Array = []  # also work: digging the FOB's unfinished building

# Purchasing (see purchasing.gd)
var queue: Array = []     # {tool, note, blocked_since, site_try}
var orders: Array = []    # paid squads still in training: {shed, since, men}
var avoid := {}           # tool -> time until which not to queue it
var priority := 2         # 1 low, 2 normal, 3 high
var paused := false
var next_squad := 0
var squads_target := 0    # squads this FOB wants, counting its flags
var why := ""             # last logged reason for not buying, without its details
var why_at := 0.0

var _bearing := Vector3.ZERO
var _turned_at := -1000.0


func has_squad(sq) -> bool:
	return posts.any(func(p): return is_same(p["squad"], sq))


func add_squad(sq) -> void:
	if not has_squad(sq):
		posts.append({"squad": sq, "target": Vector3.ZERO, "order_at": Vector3.ZERO, "sent_at": -1.0, "slot": -1, "flag": 0, "work": false})


func remove_squad(sq) -> void:
	posts = posts.filter(func(p): return not is_same(p["squad"], sq))


func set_mode(new_mode: String) -> void:
	mode = new_mode
	queue.clear()
	for p in posts:
		p["sent_at"] = -1.0


# The side of the FOB away from danger, where buildings go.
func rear() -> Vector3:
	return -_bearing if _bearing != Vector3.ZERO else Vector3.BACK


func flags_guarded() -> int:
	return posts.filter(func(p): return p["flag"] != 0).size()


func men() -> int:
	var total := 0
	for p in posts:
		total += link.strength(p["squad"])
	return total


# flags: {id: position} of those this FOB should guard.
# Returns what happened, in words, for the log and on-screen notes.
func think(now: float, all_squads: Array, default_bearing: Vector3, flags := {}) -> Array:
	var events := []
	var kept := []
	for p in posts:
		if link.strength(p["squad"]) == 0:
			events.append("%s lost a squad" % title)
		elif mode != MANUAL and _taken_over(p):
			events.append("You took a squad back from %s" % title)
		else:
			kept.append(p)
	posts = kept
	if mode != DEFEND:
		return events

	_turn_to_danger(now, all_squads, default_bearing)
	var contested := bool(fob.get("contested"))
	_share_out({} if contested else flags)
	var site = null if contested else link.unfinished_shed(fob)
	_pick_digger(site)
	for p in posts:
		if p["work"]:
			if _needs_work_order(p, site, now):
				link.send_to_work(p["squad"], site.global_position)
				p["target"] = site.global_position
				p["order_at"] = link.order_point(p["squad"])
				p["sent_at"] = now
				events.append("%s sent a squad to build" % title)
			continue
		var direction: Vector3
		var target: Vector3
		if p["flag"] != 0:
			var flag_at: Vector3 = flags[p["flag"]]
			direction = _flag_facing(all_squads, flag_at)
			target = flag_at + direction * FLAG_STANDOFF
		else:
			var slot: int = p["slot"]
			direction = _bearing.rotated(Vector3.UP, deg_to_rad(POST_ANGLES[slot % POST_ANGLES.size()]))
			var ring := CONTESTED_RADIUS if contested else radius + 15.0 * (slot / POST_ANGLES.size())
			target = fob.global_position + direction * ring
		target.y = 0.0
		if _needs_order(p, target, now):
			link.send(p["squad"], target, direction)
			p["target"] = target
			p["order_at"] = link.order_point(p["squad"])
			p["sent_at"] = now
			events.append("%s sent a squad to %s" % [title, "a flag" if p["flag"] != 0 else "its post"])
	return events


# Keep existing assignments, so squads do not shuffle. The FOB always keeps one squad.
func _share_out(flags: Dictionary) -> void:
	for p in posts:
		if p["flag"] != 0 and not flags.has(p["flag"]):
			p["flag"] = 0
	for p in posts:
		if p["flag"] == 0 and p["slot"] < 0:
			p["slot"] = _free_slot()
	if not posts.is_empty() and not posts.any(func(p): return p["slot"] == 0):
		var front = posts[0]
		for p in posts:
			if p["flag"] == 0:
				front = p
				break
		front["flag"] = 0
		front["slot"] = 0
	for id in flags:
		if posts.any(func(p): return p["flag"] == id):
			continue
		var nearest = null
		var nearest_d := INF
		for p in posts:
			if p["slot"] <= 0 or p["work"] or link.is_busy(p["squad"]):
				continue
			var d: float = link.flat_distance(link.position_of(p["squad"]), flags[id])
			if d < nearest_d:
				nearest_d = d
				nearest = p
		if nearest == null:
			return
		nearest["flag"] = id
		nearest["slot"] = -1


func _pick_digger(site) -> void:
	for p in posts:
		if p["work"] and site == null:
			p["work"] = false
			p["sent_at"] = -1.0
	if site == null or posts.any(func(p): return p["work"]):
		return
	for p in posts:
		if p["flag"] == 0 and not link.is_busy(p["squad"]):
			p["work"] = true
			p["sent_at"] = -1.0
			return


func _needs_work_order(p: Dictionary, site, now: float) -> bool:
	if p["sent_at"] < 0.0:
		return true
	return (
		int(site.get("builders")) == 0
		and now - p["sent_at"] >= WAIT_BETWEEN_ORDERS
		and not link.is_busy(p["squad"])
	)


func _free_slot() -> int:
	var slot := 0
	while posts.any(func(p): return p["slot"] == slot):
		slot += 1
	return slot


func _flag_facing(all_squads: Array, flag_at: Vector3) -> Vector3:
	var threat = link.nearest_threat(all_squads, flag_at, THREAT_REACH)
	var toward: Vector3 = threat - flag_at if threat != null else flag_at - fob.global_position
	toward.y = 0.0
	return toward.normalized() if toward.length() > 1.0 else _bearing


func _needs_order(p: Dictionary, target: Vector3, now: float) -> bool:
	var sent_at: float = p["sent_at"]
	if sent_at < 0.0:
		return true
	if link.is_busy(p["squad"]) or now - sent_at < WAIT_BETWEEN_ORDERS:
		return false
	return (
		not link.has_order(p["squad"])
		or link.flat_distance(p["target"], target) > POST_MOVED
		or link.flat_distance(link.position_of(p["squad"]), target) > (STRAYED_FROM_FLAG if p["flag"] != 0 else STRAYED)
	)


# An order we did not give means the player wants the squad.
func _taken_over(p: Dictionary) -> bool:
	if p["sent_at"] < 0.0 or not link.has_order(p["squad"]):
		return false
	var current: Vector3 = link.order_point(p["squad"])
	if p["work"] and link.flat_distance(current, p["target"]) < WORK_AREA:
		return false
	return (
		link.flat_distance(current, p["order_at"]) > SAME_POINT
		and link.flat_distance(current, p["target"]) > SAME_POINT
	)


# Turn only for a clear change of direction, so posts do not shuffle constantly.
func _turn_to_danger(now: float, all_squads: Array, default_bearing: Vector3) -> void:
	if _bearing == Vector3.ZERO:
		_bearing = default_bearing
	if now - _turned_at < WAIT_BETWEEN_ORDERS:
		return
	var threat = link.nearest_threat(all_squads, fob.global_position, THREAT_REACH)
	if threat == null:
		return
	var toward: Vector3 = threat - fob.global_position
	toward.y = 0.0
	if toward.length() > 1.0 and rad_to_deg(_bearing.angle_to(toward)) > TURN_DEGREES:
		_bearing = toward.normalized()
		_turned_at = now
