extends RefCounted

# Smart Auto. A digger the player switches to auto build joins Smart Auto: the game's own
# auto is turned off for it, and each unfinished job gets the nearest free digger instead
# of every digger heading for the same one. A digger stays on its job until it is done.
# Giving a Smart Auto digger a move order of your own takes it back.

const REORDER_IDLE := 15.0  # nudge an idle digger with its job again after this long
const JOB_MOVED := 10.0     # a job this far from where we sent it is a new place
const TAKEN_BACK := 25.0    # a move order this far from its job is the player's

var link = null
var _api = null
var managed := {}  # digger instance id -> {digger, job, sent_at}


func think(now: float) -> Array:
	var events := []
	var diggers: Array = link.my_diggers()
	for v in diggers:
		var id: int = v.get_instance_id()
		if link.digger_auto(v):
			if not managed.has(id):
				events.append("A digger joined Smart Auto")
			link.set_digger_auto(v, false)  # the game's auto would send it with all the others
			managed[id] = managed.get(id, {"digger": v, "job": null, "sent_at": -1000.0})
	for id in managed.keys():
		var m: Dictionary = managed[id]
		var v = m["digger"]
		if not is_instance_valid(v) or not diggers.has(v):
			managed.erase(id)
		elif m["job"] != null and link.digger_moved_away(v, m["job"], TAKEN_BACK):
			managed.erase(id)
			events.append("You took a digger off Smart Auto")
	_share_jobs(link.digger_jobs(managed.values().map(func(m): return m["digger"])))
	for id in managed:
		var m: Dictionary = managed[id]
		if m["job"] == null:
			continue
		var fresh: bool = m.get("sent_to") == null or link.flat_distance(m["sent_to"], m["job"]) > JOB_MOVED
		if fresh or (link.digger_idle(m["digger"]) and now - m["sent_at"] >= REORDER_IDLE):
			link.order_digger(m["digger"], m["job"])
			m["sent_to"] = m["job"]
			m["sent_at"] = now
	return events


# Each job keeps its digger if it still has one; the rest go to the nearest free digger.
func _share_jobs(jobs: Array) -> void:
	var free := []
	var open := jobs.duplicate()
	for id in managed:
		var m: Dictionary = managed[id]
		var kept = null
		if m["job"] != null:
			for j in open:
				if link.flat_distance(j, m["job"]) <= JOB_MOVED * 2.0:
					kept = j
					break
		m["job"] = kept
		if kept == null:
			free.append(m)
		else:
			open.erase(kept)
	for j in open:
		var best = null
		var best_d := INF
		for m in free:
			var d: float = link.flat_distance(link.digger_at(m["digger"]), j)
			if d < best_d:
				best_d = d
				best = m
		if best == null:
			return
		best["job"] = j
		free.erase(best)


func working() -> int:
	return managed.values().filter(func(m): return m["job"] != null).size()


# Hands every Smart Auto digger back to the game's own auto, as the player left them.
func release() -> void:
	for id in managed:
		var v = managed[id]["digger"]
		if is_instance_valid(v):
			link.set_digger_auto(v, true)
	managed.clear()
