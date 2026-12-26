extends SceneTree

## QAI-16 -- the copy of a running game that route searches branch from
## (tests/qa_clone.gd) must go on exactly like the game it was copied from.
## For each case: run A straight for N+M turns; run B for N turns, copy it to
## C, then give B and C the same pads for M more turns. A, B and C must agree
## on everything script-owned (heroes, things, RNG, Solbrain's memory ...)
## at every probe. A catches a copy that writes into the original.

const C := preload("res://tests/qa_clone.gd")

var failed := 0


func _initialize() -> void:
	call_deferred("run")


## Pads for turn t: a replay's own presses where given, else a fixed walk
## (right, jump and fire on an integer pattern) for every hero.
func pads_at(t: int, heroes: int, rec: Array) -> Array:
	var out: Array = []
	for i in range(heroes):
		if t < rec.size():
			out.append(int(rec[t][min(i, rec[t].size() - 1)]))
			continue
		var x := (t * 37 + i * 101) % 97
		var p := 0x01
		if x < 20:
			p |= 0x80
		if (t / 3 + i) % 2 == 0:
			p |= 0x40
		if x > 85:
			p = 0x02 | 0x40
		out.append(p)
	return out


func expand(path: String) -> Array:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var out: Array = []
	for part in d.steps:
		var w: Array = []
		for k in range(1, part.size()):
			w.append(int(part[k]))
		for f in range(int(part[0])):
			out.append(w)
	return out


func flat(v: Variant, path: String, memo: Dictionary, out: Dictionary) -> void:
	match typeof(v):
		TYPE_OBJECT:
			if v == null:
				out[path] = "null"
				return
			var o: Object = v
			var sc: Script = o.get_script()
			if sc == null or not (o is RefCounted):
				out[path] = "native:" + o.get_class()
				return
			var id := o.get_instance_id()
			if memo.has(id):
				out[path] = "ref:" + memo[id]
				return
			memo[id] = path
			for p in o.get_property_list():
				if p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
					flat(o.get(p.name), path + "." + p.name, memo, out)
		TYPE_ARRAY:
			var a: Array = v
			out[path + ".#"] = str(a.size())
			for i in range(a.size()):
				flat(a[i], path + "[%d]" % i, memo, out)
		TYPE_DICTIONARY:
			var d: Dictionary = v
			out[path + ".#"] = str(d.size())
			for k in d:
				flat(d[k], path + "{%s}" % str(k), memo, out)
		TYPE_CALLABLE:
			var c: Callable = v
			if c.is_null():
				out[path] = "callable:null"
				return
			out[path] = "callable:" + str(c.get_method())
			flat(c.get_object(), path + "@obj", memo, out)
			flat(c.get_bound_arguments(), path + "@args", memo, out)
		TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, \
		TYPE_PACKED_STRING_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, \
		TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_COLOR_ARRAY:
			out[path] = "%d:%d" % [v.size(), hash(v)]
		_:
			out[path] = str(v)


## Number of differences between two states; the first few printed.
func diff(a: Object, b: Object, label: String) -> int:
	var fa := {}
	var fb := {}
	flat(a, "s", {}, fa)
	flat(b, "s", {}, fb)
	var n := 0
	for k in fa:
		if not fb.has(k) or fa[k] != fb[k]:
			n += 1
			if n <= 8:
				print("  ", label, " ", k, ": ", str(fa[k]).substr(0, 50), " vs ", str(fb.get(k, "<missing>")).substr(0, 50))
	for k in fb:
		if not fa.has(k):
			n += 1
			if n <= 8:
				print("  ", label, " extra ", k)
	return n


func session(at: int, kinds: Array) -> Pb3Session:
	var s := Pb3Session.new(kinds)
	s.at = at
	s.enter()
	return s


func step(s: Pb3Session, t: int, heroes: int, rec: Array) -> void:
	if s.two == null:
		return
	s.advance(s.tick, pads_at(t, heroes, rec))


func case(name: String, at: int, kinds: Array, n: int, m: int, rec: Array = []) -> void:
	Pb2Turn.exact_scan = true
	var a := session(at, kinds)
	var b := session(at, kinds)
	for t in range(n):
		step(a, t, kinds.size(), rec)
		step(b, t, kinds.size(), rec)
	var bad := diff(a, b, name + " A/B@%d" % n)
	var c: Pb3Session = C.copy(b)
	bad += diff(b, c, name + " copy@%d" % n)
	var probes := [m / 4, m / 2, m - 1]
	for t in range(n, n + m):
		step(a, t, kinds.size(), rec)
		step(b, t, kinds.size(), rec)
		step(c, t, kinds.size(), rec)
		if (t - n) in probes:
			bad += diff(a, b, name + " A/B@%d" % (t + 1))
			bad += diff(a, c, name + " A/C@%d" % (t + 1))
	if bad > 0:
		failed += 1
		print("FAIL: %s -- copy and game part (%d differences)" % [name, bad])
	else:
		print("ok: %s (%d+%d turns, heroes %s)" % [name, n, m, kinds])
	for s in [a, b, c]:
		s.leave()


func run() -> void:
	var only := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="):
			only = arg.substr(7)
	var s10 := expand("res://../docs/qa/playthrough/s10-s14-sol/replay.json")
	var cases := [
		["s10-sol", 73, [1], 600, 600, s10],
		["s10-coop", 73, [0, 1], 300, 400, []],
		["p2.3-nova", 18, [0], 300, 400, []],
		["p2.3-coop", 18, [0, 1], 300, 400, []],
		["h3-coop", 85, [0, 1], 300, 400, []],
	]
	for k in cases:
		if only == "" or only == k[0]:
			case(k[0], k[1], k[2], k[3], k[4], k[5])
	print("pb3_clone_test: %d failed" % failed)
	quit(1 if failed > 0 else 0)
