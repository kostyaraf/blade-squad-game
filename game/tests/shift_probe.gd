extends SceneTree
## Input-only: replays replay.json with N idle ticks inserted (N<0: that many ticks
## removed) at tick T and prints how far the hero gets (room changes, death).
## Usage: -- /abs/replay.json T n_from n_to n_step [stop_entry]
##   stop_entry: stop (success) as soon as the session enters this room.
##   exit_tick slack: success only if that room is entered by exit_tick + N + slack
##   (otherwise later input just walks through by luck and the run goes on).
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var rec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	var pads: Array = []
	for part in rec.steps:
		var w := []
		for k in range(1, part.size()): w.append(int(part[k]))
		for i in range(int(part[0])): pads.append(w)
	var t1 := int(a[1])
	var stop := int(a[5]) if a.size() > 5 else -1
	var exit_tick := int(a[6]) if a.size() > 6 else 1 << 30
	var slack := int(a[7]) if a.size() > 7 else 0
	for n in range(int(a[2]), int(a[3]) + 1, int(a[4])):
		var seq: Array = pads.slice(0, t1)
		if n >= 0:
			for i in range(n): seq.append([0])
			seq.append_array(pads.slice(t1))
		else:
			seq.append_array(pads.slice(t1 - n))
		print("N=", n, " -> ", run(rec, seq, stop, (exit_tick + n + slack) if exit_tick < (1 << 30) else 1 << 30))
	quit(0)

func run(rec: Dictionary, seq: Array, stop: int, by: int) -> String:
	Pb2Turn.exact_scan = bool(rec.get("exact_scan", false))
	var heroes: Array = []
	for h in rec.heroes: heroes.append(int(h))
	var s := Pb3Session.new(heroes)
	s.at = int(rec.entry)
	s.enter()
	var t := 0
	var rooms := ""
	for p in seq:
		var ev := s.advance(s.tick, p)
		t += 1
		if t > by and by < (1 << 30) and not rooms.contains("->%d]" % stop):
			return "LATE t=%d %s" % [t, rooms]
		if s.two == null:
			return "END %s t=%d room=%d %s" % [ev, t, s.at, rooms]
		if ev != "playing":
			rooms += " [%s t=%d ->%d]" % [ev, t, s.at]
			if stop >= 0 and s.at == stop and t <= by:
				return "REACHED" + rooms
	return "ran out t=%d %s" % [t, rooms]
