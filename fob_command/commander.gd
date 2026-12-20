extends RefCounted

# One FOB's commander. Defend: squads hold a ring around the FOB, the first one
# facing the danger, and spare squads guard nearby flags, one each. They go back to
# their posts after a fight.
# Secure: one squad holds the FOB; the others hunt enemies seen within range of it,
# and while none are seen, one of them walks a patrol round the FOB looking for them.

const MANUAL := "manual"
const DEFEND := "defend"
const SECURE := "secure"
const HUNT_REORDER := 10.0  # follow a moving enemy this often
const PATROL_STOPS := 6
const PATROL_OUT := 0.6     # patrol at this share of the secure range
const ARRIVED := 15.0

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
var secure_range := 150.0
var hunting := 0          # squads sent after enemies at the last think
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
var build_outposts := true
var build_defences := true
var defence_step := 0     # the next step of the defence ring
var defence_front := Vector3.ZERO  # the front the ring was laid toward
var defence_rings := 0    # rings finished, each toward a different front
var why := ""             # last logged reason for not buying, without its details
var why_at := 0.0

var _bearing := Vector3.ZERO
var _turned_at := -1000.0
var _patrol_stop := 0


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


# Toward the danger, or zero before the first look around.
func front() -> Vector3:
	return _bearing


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
		elif (mode != MANUAL or p["work"]) and _taken_over(p):
			events.append("You took a squad back from %s" % title)
		else:
			kept.append(p)
	posts = kept
	if mode == MANUAL:
		_work_orders(null if bool(fob.get("contested")) else _site(false), now, events)
	if mode != DEFEND and mode != SECURE:
		return events

	_turn_to_danger(now, all_squads, default_bearing)
	var contested := bool(fob.get("contested"))
	_share_out({} if contested or mode == SECURE else flags)
	_work_orders(null if contested else _site(build_defences), now, events)
	var securing := mode == SECURE and not contested
	var threats: Array = link.threats(all_squads, fob.global_position, secure_range) if securing else []
	var patrol_given := false
	hunting = 0
	for p in posts:
		if p["work"]:
			continue
		var direction: Vector3
		var target: Vector3
		var job := "its post"
		var free: bool = securing and p["slot"] != 0  # slot 0 always holds the FOB
		if free and not threats.is_empty():
			var at: Vector3 = link.position_of(p["squad"])
			target = _nearest(threats, at)
			direction = target - at
			direction.y = 0.0
			direction = direction.normalized() if direction.length() > 1.0 else _bearing
			job = "hunt enemies"
			hunting += 1
		elif free and not patrol_given:
			patrol_given = true
			target = _patrol_point(link.position_of(p["squad"]), p)
			direction = (target - fob.global_position).normalized()
			job = "patrol"
		elif p["flag"] != 0:
			var flag_at: Vector3 = flags[p["flag"]]
			direction = _flag_facing(all_squads, flag_at)
			target = flag_at + direction * FLAG_STANDOFF
			job = "a flag"
		else:
			var slot: int = p["slot"]
			direction = _bearing.rotated(Vector3.UP, deg_to_rad(POST_ANGLES[slot % POST_ANGLES.size()]))
			var ring := CONTESTED_RADIUS if contested else radius + 15.0 * (slot / POST_ANGLES.size())
			target = fob.global_position + direction * ring
		target.y = 0.0
		var chasing := job == "hunt enemies"
		if _needs_order(p, target, now, chasing):
			var new_job: bool = p.get("job", "") != job or not chasing
			link.send(p["squad"], target, direction)
			p["target"] = target
			p["order_at"] = link.order_point(p["squad"])
			p["sent_at"] = now
			if new_job:
				events.append("%s sent a squad to %s" % [title, job])
		p["job"] = job
	return events


func _nearest(points: Array, at: Vector3) -> Vector3:
	var best: Vector3 = points[0]
	for pt in points:
		if link.flat_distance(pt, at) < link.flat_distance(best, at):
			best = pt
	return best


# Stops on a ring round the FOB; the patrol moves on once it reaches one.
func _patrol_point(squad_at: Vector3, p: Dictionary) -> Vector3:
	var stop := _patrol_target()
	if p.get("job", "") == "patrol" and link.flat_distance(squad_at, stop) < ARRIVED:
		_patrol_stop += 1
		stop = _patrol_target()
	return stop


func _patrol_target() -> Vector3:
	var turn := deg_to_rad(360.0 / PATROL_STOPS * (_patrol_stop % PATROL_STOPS))
	var out: Vector3 = fob.global_position + _bearing.rotated(Vector3.UP, turn) * maxf(radius + 20.0, secure_range * PATROL_OUT)
	out.y = 0.0
	return out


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


# The FOB's unfinished building, else (when asked) where its planned defences need digging.
func _site(with_defences: bool):
	var shed = link.unfinished_shed(fob)
	if shed != null or not with_defences:
		return shed
	return link.work_near(fob)


# One squad builds the site. In Manual mode this is the only order given.
func _work_orders(site, now: float, events: Array) -> void:
	_pick_digger(site)
	for p in posts:
		if p["work"] and _needs_work_order(p, site, now):
			var at: Vector3 = site if site is Vector3 else site.global_position
			link.send_to_work(p["squad"], at)
			p["target"] = at
			p["order_at"] = link.order_point(p["squad"])
			if p["sent_at"] < 0.0 or p.get("job", "") != "build":
				events.append("%s sent a squad to %s" % [title, "dig defences" if site is Vector3 else "build"])
			p["sent_at"] = now
			p["job"] = "build"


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
	if site is Vector3:
		return (
			now - p["sent_at"] >= WAIT_BETWEEN_ORDERS
			and not link.is_busy(p["squad"])
			and (not link.has_order(p["squad"]) or link.flat_distance(p["target"], site) > POST_MOVED)
		)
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


func _needs_order(p: Dictionary, target: Vector3, now: float, chasing := false) -> bool:
	var sent_at: float = p["sent_at"]
	if sent_at < 0.0 or (p.get("job", "") == "hunt enemies") != chasing:
		return true
	if link.is_busy(p["squad"]) or now - sent_at < (HUNT_REORDER if chasing else WAIT_BETWEEN_ORDERS):
		return false
	if chasing:
		return not link.has_order(p["squad"]) or link.flat_distance(p["target"], target) > POST_MOVED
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
