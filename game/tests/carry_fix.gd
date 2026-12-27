extends SceneTree
## QA helper for RULES-1 (T-1): re-records an old playthrough chain whose
## later rooms were recorded with full health.  Input only: it replays the
## recorded pad words room by room and, where a room is no longer survived,
## tries small changes of the pad words in that room (a wait, a held button,
## a cut) until the room's own exit is reached again.  Never writes health,
## position or map.  Branches from deep copies (qa_clone.gd); the result is
## checked by a full replay from the entry before it is written.
## Usage: godot --headless --path game -s res://tests/carry_fix.gd -- /abs/cfg.json
## cfg: replay (folder name under docs/qa/playthrough), out (abs path),
##      step, widths, max_evals, slack, respawn_ok (bool), deadline_s,
##      fix_from (rooms before it are played as recorded).
const Clone = preload("res://tests/qa_clone.gd")
var cfg: Dictionary
var rec: Dictionary
var heroes: Array = []
var evals := 0
var depth := 0
var t0 := 0
var room_k := 0


func _initialize() -> void:
	cfg = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	t0 = Time.get_ticks_msec()
	rec = JSON.parse_string(FileAccess.get_file_as_string(
			"res://../docs/qa/playthrough/%s/replay.json" % cfg.replay))
	Pb2Turn.exact_scan = bool(rec.get("exact_scan", false))
	for h in rec.heroes:
		heroes.append(int(h))
	var pads: Array = []
	for part in rec.steps:
		var w: Array = []
		for i in range(1, part.size()):
			w.append(int(part[i]))
		for _n in range(int(part[0])):
			pads.append(w)
	var starts: Array = [0]
	var goals: Array = []
	for e in rec.events:
		if e.event == "changed":
			starts.append(int(e.tick))
			goals.append(e)
		elif e.event == "list":
			goals.append(e)
	if goals.size() < starts.size():
		goals.append(null) # chain ends inside its last room
	var s := Pb3Session.new(heroes)
	s.at = int(rec.entry)
	s.enter()
	var out: Array = []
	var ok := true
	for k in range(starts.size()):
		var a: int = starts[k]
		var b: int = starts[k + 1] if k + 1 < starts.size() else pads.size()
		var seg: Array = pads.slice(a, b)
		var goal = goals[k] if k < goals.size() else null
		if seg.is_empty() and goal == null:
			continue # the chain ends on the last door
		print("room %d: ticks %d..%d goal %s  t=%ds" % [k, a, b, str(goal), (Time.get_ticks_msec() - t0) / 1000])
		room_k = k
		var res: Dictionary = fix_room(s, seg, goal)
		if res.is_empty():
			print("RESULT FAIL room %d" % k)
			ok = false
			break
		# The copies can run a picture apart from a game played from its
		# start (seen after a new try of a boss room), so the chain goes on
		# from the one game that is never copied: it plays the room's input
		# and, if the room's exit comes a little late, the last buttons a
		# little longer; if it comes early, the rest is dropped.
		var pads_k: Array = res.pads
		var r_real: Array = play_real(s, pads_k, goal)
		var done: bool = r_real[0]
		var used: Array = r_real[1]
		if not done:
			# QA-CF-2 -- the game that sat through the search may have gone
			# apart from the copies; a game played again from the entry with
			# the rooms kept so far is tried before the room is given up.
			print("  uncopied game missed the exit (%d of %d); fresh game from the entry" % [used.size(), pads_k.size()])
			var fresh := Pb3Session.new(heroes)
			fresh.at = int(rec.entry)
			fresh.enter()
			for w0 in out:
				fresh.advance(fresh.tick, w0)
			r_real = play_real(fresh, pads_k, goal)
			done = r_real[0]
			used = r_real[1]
			print("  fresh game: %s (%d pictures)" % ["exit" if done else "missed", used.size()])
			if done:
				s = fresh
		if not done:
			print("RESULT FAIL room %d in the uncopied game (%d of %d pictures)" % [k, used.size(), pads_k.size()])
			ok = false
			break
		if used.size() != pads_k.size():
			print("  uncopied game: room %d takes %d pictures, not %d" % [k, used.size(), pads_k.size()])
		out.append_array(used)
		print("  room %d done by %s, %d ticks, health %s" % [k, res.how, res.pads.size(), str(health(s))])
		if k + 1 < starts.size():
			pass
	if not ok:
		quit(2)
		return
	# Full replay from the entry: the copies must not have drifted.
	var check := Pb3Session.new(heroes)
	check.at = int(rec.entry)
	check.enter()
	var events: Array = []
	var played := 0
	for w in out:
		if check.two == null:
			break
		played += 1
		var ev := check.advance(check.tick, w)
		if ev != "playing":
			events.append({"tick": check.tick, "entry": check.at, "event": ev, "message": check.message})
	var last_goal = goals[goals.size() - 1]
	var good: bool = played == out.size()
	if last_goal != null:
		var le: Dictionary = events[events.size() - 1] if not events.is_empty() else {}
		good = good and not le.is_empty() and le.event == last_goal.event \
				and int(le.entry) == int(last_goal.entry) and le.message == last_goal.message
	for e in events:
		if e.event == "respawn" and not bool(cfg.get("respawn_ok", false)):
			good = false
	print("verify: played %d of %d, events %s" % [played, out.size(), str(events)])
	if not good:
		print("RESULT FAIL verify")
		quit(3)
		return
	var steps: Array = []
	for w in out:
		if not steps.is_empty() and steps[-1].slice(1) == w:
			steps[-1][0] += 1
		else:
			steps.append([1] + w)
	var new_rec: Dictionary = rec.duplicate(true)
	new_rec.steps = steps
	new_rec.events = events
	var f := FileAccess.open(cfg.out, FileAccess.WRITE)
	f.store_string(JSON.stringify(new_rec))
	f.close()
	print("RESULT OK %d ticks, %d evals, %ds" % [out.size(), evals, (Time.get_ticks_msec() - t0) / 1000])
	quit(0)


## Plays a room's found input on a game that is not a copy; the last
## buttons are held up to `slack` pictures longer if the exit comes late.
func play_real(s: Pb3Session, pads_k: Array, goal) -> Array:
	var used: Array = []
	var j := 0
	var done := false
	var slack: int = int(cfg.get("slack", 240))
	while j < pads_k.size() + slack and s.two != null:
		var w: Array = pads_k[mini(j, pads_k.size() - 1)]
		if j >= pads_k.size() and goal == null:
			break
		var ev := s.advance(s.tick, w)
		used.append(w)
		j += 1
		if ev == "respawn" and not bool(cfg.get("respawn_ok", false)):
			break
		if reached(ev, s, goal):
			done = true
			break
		if ev == "changed" and goal != null and s.at != int(goal.entry):
			break
		if ev == "list" and not reached(ev, s, goal):
			break
	if goal == null:
		done = used.size() == pads_k.size()
	return [done, used]


func health(s: Pb3Session) -> Array:
	var h: Array = []
	if s.two == null:
		return h
	for i in range(heroes.size()):
		h.append(s.two.sol[i].suit if s.two.who[i] == Pb3Pair.SOL
				else s.two.things[i].slots[0][Pb2Objects.F_LIFE])
	return h


func reached(ev: String, s: Pb3Session, goal) -> bool:
	if goal == null:
		return false
	return ev == goal.event and s.at == int(goal.entry) and s.message == goal.message


## Plays `seg` from `s` (a copy is made).  Returns {state: "exit"|"bad"|"open",
## at: index of the picture where it ended, session, snaps: {index: copy}}.
func play(s: Pb3Session, seg: Array, from: int, goal, snap_every: int, stop: int) -> Dictionary:
	var snaps: Dictionary = {}
	var slack: int = int(cfg.get("slack", 240))
	var i := from
	var first_down := -1
	var tr: Dictionary = {}
	while true:
		if snap_every > 0 and i % snap_every == 0:
			snaps[i] = Clone.copy(s)
		var w: Array = seg[i] if i < seg.size() else seg[seg.size() - 1]
		if i >= seg.size() + slack or (goal == null and i >= seg.size()):
			return {"state": "open" if goal != null else "exit", "at": i, "session": s,
					"snaps": snaps, "trace": tr, "down": first_down}
		if stop >= 0 and i >= stop and first_down < 0:
			return {"state": "far", "at": i, "session": s, "snaps": snaps, "trace": tr, "down": -1}
		var ev := s.advance(s.tick, w)
		i += 1
		if snap_every > 0:
			tr[i] = hsum(s)
		if stop >= 0 and s.two != null and s.two.gone.has(true):
			return {"state": "bad", "at": i, "session": s, "snaps": snaps, "trace": tr, "down": i}
		if ev == "respawn" or (ev == "list" and not reached(ev, s, goal)) or ev == "rejected":
			return {"state": "bad", "at": i, "session": s, "snaps": snaps, "trace": tr,
					"down": first_down if first_down >= 0 else i, "event": ev}
		if reached(ev, s, goal):
			return {"state": "exit", "at": i, "session": s, "snaps": snaps, "trace": tr, "down": first_down}
		if ev == "changed":
			return {"state": "bad", "at": i, "session": s, "snaps": snaps, "trace": tr,
					"down": first_down if first_down >= 0 else i, "event": ev}
		if first_down < 0 and s.two != null and s.two.gone.has(true):
			first_down = i
	return {}


func hsum(s: Pb3Session) -> int:
	var t := 0
	for h in health(s):
		t += int(h)
	return t


## Before a room is lost: blow by blow, a small change of the buttons just
## before each blow that leaves more health a moment later is kept.
func avoid_hits(s: Pb3Session, seg: Array, goal) -> Array:
	var step: int = int(cfg.get("step", 16))
	var margin: int = int(cfg.get("avoid_margin", 90))
	var cur: Array = seg
	var base: Dictionary = play(Clone.copy(s), cur, 0, goal, step, -1)
	var snaps: Dictionary = base.snaps
	var tr: Dictionary = base.trace
	var top: int = base.at
	var from := 1
	var budget: int = int(cfg.get("avoid_evals", 500))
	var used := 0
	var kept := 0
	while used < budget and Time.get_ticks_msec() - t0 < int(cfg.get("deadline_s", 1500)) * 1000:
		var h := -1
		for i in range(maxi(from, 2), top + 1):
			if tr.has(i) and tr.has(i - 1) and int(tr[i]) < int(tr[i - 1]):
				h = i
				break
		if h < 0:
			break
		var ref_i: int = mini(h + margin, top)
		var best: Array = []
		var best_sc: int = int(tr.get(ref_i, 0))
		var best_p := -1
		var p: int = maxi(0, (h - 2) / step * step)
		var lo: int = maxi(0, h - int(cfg.get("avoid_back", 64)))
		while p >= lo and best.is_empty():
			for w in [8, 16, 32]:
				for kind in ["wait", "hold", "back", "cut", "jump"]:
					var mod: Array = edit(cur, p, w, kind)
					if mod.is_empty() or not snaps.has(p):
						continue
					used += 1
					evals += 1
					var shift: int = mod.size() - cur.size()
					var r: Dictionary = play(Clone.copy(snaps[p]), mod, p, goal, 0,
							ref_i + maxi(shift, 0))
					if r.state == "exit" or r.state == "far":
						var sc: int = hsum(r.session) + (1000 if r.state == "exit" else 0)
						if sc > best_sc:
							best_sc = sc
							best = mod
							best_p = p
			p -= step
		if best.is_empty():
			from = h + 1
			continue
		var again: Dictionary = play(Clone.copy(snaps[best_p]), best, best_p, goal, step, -1)
		if again.state != "exit" and base.state == "exit":
			from = h + 1
			continue
		kept += 1
		cur = best
		var ks: Dictionary = {}
		for q in snaps:
			if q <= best_p:
				ks[q] = snaps[q]
		for q in again.snaps:
			ks[q] = again.snaps[q]
		snaps = ks
		var kt: Dictionary = {}
		for q in tr:
			if q <= best_p:
				kt[q] = tr[q]
		for q in again.trace:
			kt[q] = again.trace[q]
		tr = kt
		top = again.at
		from = best_p + 1
	print("  avoid: %d changes kept, %d tries, health at end %d -> %d (t=%ds)" % [kept, used,
			int(base.trace.get(base.at, -1)), int(tr.get(top, -1)), (Time.get_ticks_msec() - t0) / 1000])
	return cur


func fix_room(s: Pb3Session, seg: Array, goal) -> Dictionary:
	var step: int = int(cfg.get("step", 16))
	var orig_seg: Array = seg
	if room_k < int(cfg.get("fix_from", 0)):
		# cfg fix_from: rooms before it already work; their input is kept
		var kept: Dictionary = play(Clone.copy(s), seg, 0, goal, 0, -1)
		if kept.state == "exit":
			return {"pads": seg.slice(0, kept.at), "session": kept.session, "how": "kept"}
	if bool(cfg.get("avoid", false)):
		seg = avoid_hits(s, seg, goal)
	var margin: int = int(cfg.get("margin", 150))
	var cur: Array = seg
	var base: Dictionary = play(Clone.copy(s), cur, 0, goal, step, -1)
	if base.state != "exit" and orig_seg != seg:
		# the blows taken out cost the way out: the room's own input may still do
		var plain: Dictionary = play(Clone.copy(s), orig_seg, 0, goal, step, -1)
		if plain.state == "exit":
			print("  avoid lost the exit; the room's own input kept")
			seg = orig_seg
			cur = orig_seg
			base = plain
	var base0: Dictionary = base
	var snaps: Dictionary = base.snaps
	var hows: Array = []
	var widths: Array = cfg.get("widths", [8, 16, 32, 64])
	var max_evals: int = int(cfg.get("max_evals", 400))
	var deadline: int = int(cfg.get("deadline_s", 1500)) * 1000
	var tried := 0
	var rounds := 0
	while base.state != "exit":
		rounds += 1
		var fail_at: int = base.down if base.down >= 0 else base.at
		print("  fails at %d (%s, down %d), health %s" % [base.at,
				base.get("event", base.state), base.down, str(health(base.session))])
		if rounds > int(cfg.get("rounds", 12)):
			return fallback(s, orig_seg, goal, base0, hows, seg)
		var found := false
		var p: int = maxi(0, (mini(fail_at, cur.size()) - 4) / step * step)
		while p >= 0 and not found:
			# every edit at this moment; the one that leaves the most health wins
			var best: Array = []
			var best_score := -1
			for w in widths:
				for kind in ["wait", "hold", "back", "cut", "jump"]:
					if tried >= max_evals or Time.get_ticks_msec() - t0 > deadline:
						if best.is_empty():
							return fallback(s, orig_seg, goal, base0, hows, seg)
						continue
					var mod: Array = edit(cur, p, w, kind)
					if mod.is_empty() or not snaps.has(p):
						continue
					tried += 1
					evals += 1
					if tried % 50 == 0:
						print("    %d tries, at %d, t=%ds" % [tried, p, (Time.get_ticks_msec() - t0) / 1000])
					var shift: int = mod.size() - cur.size()
					var r: Dictionary = play(Clone.copy(snaps[p]), mod, p, goal, 0,
							fail_at + maxi(shift, 0) + margin)
					if r.state == "exit" or r.state == "far":
						var sc := 1000 if r.state == "exit" else 0
						for h in health(r.session):
							sc += int(h)
						if sc > best_score:
							best_score = sc
							best = [mod, kind, w]
						if not bool(cfg.get("best", true)):
							break
			if not best.is_empty():
				var mod2: Array = best[0]
				print("  round %d: %s %d at %d (score %d, %d tries, t=%ds)" % [rounds, best[1], best[2], p,
						best_score, tried, (Time.get_ticks_msec() - t0) / 1000])
				hows.append("%s %d at %d" % [best[1], best[2], p])
				cur = mod2
				var keep: Dictionary = {}
				for q in snaps:
					if q <= p:
						keep[q] = snaps[q]
				var again: Dictionary = play(Clone.copy(snaps[p]), cur, p, goal, step, -1)
				for q in again.snaps:
					keep[q] = again.snaps[q]
				snaps = keep
				base = again
				found = true
			p -= step
		if not found:
			return fallback(s, orig_seg, goal, base0, hows, seg)
	return {"pads": cur.slice(0, base.at), "session": base.session,
			"how": "same input" if hows.is_empty() else ", ".join(hows)}


## The room lost: with a life left the pair begins it again whole, and the
## room's own recorded input (made from a whole start) is played once more,
## repaired the same way if it has to be.
func fallback(s: Pb3Session, seg: Array, goal, base: Dictionary, hows: Array, played: Array = []) -> Dictionary:
	print("  no fix found (%s)" % ", ".join(hows))
	# `base` was played with `played` (the room's input after the blows were
	# taken out), so the picture up to the loss is that input, not `seg`.
	if played.is_empty():
		played = seg
	if depth > 0 or not bool(cfg.get("respawn_ok", false)):
		return {}
	if base.get("event", "") != "respawn":
		# the room's own recorded input, unchanged, to the blow that ends it
		base = play(Clone.copy(s), seg, 0, goal, 0, -1)
		played = seg
		if base.get("event", "") != "respawn":
			return {}
	var lost: Array = played.slice(0, base.at)
	depth += 1
	print("  -> respawned (lives %d), room again" % base.session.lives)
	var r: Dictionary = fix_room(base.session, seg, goal)
	depth -= 1
	if r.is_empty():
		return {}
	return {"pads": lost + r.pads, "session": r.session, "how": "respawn, " + r.how}


func edit(seg: Array, p: int, w: int, kind: String) -> Array:
	if p >= seg.size():
		return []
	var n: Array = seg.slice(0, p)
	var zero: Array = []
	for _h in heroes:
		zero.append(0)
	match kind:
		"wait":
			for _i in range(w):
				n.append(zero)
			n.append_array(seg.slice(p))
		"hold":
			for _i in range(w):
				n.append(seg[p])
			n.append_array(seg.slice(p))
		"cut":
			if p + w >= seg.size():
				return []
			n.append_array(seg.slice(p + w))
		"jump":
			# the same buttons with A (jump) held for a moment
			var o2: Array = []
			for word in seg[p]:
				o2.append(int(word) | 128)
			for _i in range(w):
				n.append(o2)
			n.append_array(seg.slice(p + w) if p + w < seg.size() else [])
		"back":
			# step away from the way the hero is going for a moment
			var o: Array = []
			for word in seg[p]:
				var v: int = int(word)
				if v & 1:
					v = (v & ~1) | 2
				elif v & 2:
					v = (v & ~2) | 1
				else:
					v = 0
				o.append(v)
			for _i in range(w):
				n.append(o)
			n.append_array(seg.slice(p))
	return n
