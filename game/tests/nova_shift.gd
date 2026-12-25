extends SceneTree
## Replays a recording up to tick T, then for each idle-pause length k tries the
## rest of the input after k ticks without presses (snapshots, input only).
## Usage: -- /abs/replay.json T kmin kmax kstep [pad_during_pause=0]
const Snap = preload("res://tests/sol_pb2_snap.gd")
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var rec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	var T := int(a[1]); var k0 := int(a[2]); var k1 := int(a[3]); var kst := int(a[4])
	var padp := int(a[5]) if a.size() > 5 else 0
	var pads: Array = []
	for part in rec.steps:
		for i in range(int(part[0])): pads.append(int(part[1]))
	Pb2Turn.exact_scan = bool(rec.get("exact_scan", false))
	var s := Pb3Session.new([int(rec.heroes[0])])
	s.at = int(rec.entry)
	s.enter()
	for i in range(T): s.advance(s.tick, [pads[i]])
	var snap = Snap.take(s)
	var want: Array = rec.events
	for k in range(k0, k1 + 1, kst):
		Snap.put(snap)
		var evs := []
		var dead := -1
		var n := T
		for i in range(k):
			var ev := s.advance(s.tick, [padp]); n += 1
			if s.two == null: dead = n; break
		if dead < 0:
			for i in range(T, pads.size()):
				var ev2 := s.advance(s.tick, [pads[i]]); n += 1
				if ev2 != "playing": evs.append("%d:%s" % [n, ev2 + s.message])
				if s.two == null: dead = n; break
				if a.size() > 6 and ev2 == "changed": break
		print("k=", k, " dead=", dead, " end=", n, " life=", (s.two.things[0].slots[0][Pb2Objects.F_LIFE] if s.two != null else -1), " ev=", evs)
	quit(0)
