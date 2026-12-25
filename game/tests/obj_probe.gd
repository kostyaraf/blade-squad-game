extends SceneTree
## Replays replay.json and lists live PB2 objects (type,x,y,life) every N ticks in [from,to].
## Usage: -- /abs/replay.json from to every
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var rec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	Pb2Turn.exact_scan = bool(rec.get("exact_scan", false))
	var heroes: Array = []
	for h in rec.heroes: heroes.append(int(h))
	var s := Pb3Session.new(heroes)
	s.at = int(rec.entry)
	s.enter()
	var t := 0
	for part in rec.steps:
		var pads := []
		for k in range(1, part.size()): pads.append(int(part[k]))
		for i in range(int(part[0])):
			s.advance(s.tick, pads)
			t += 1
			if s.two == null: print("END ", t); quit(0); return
			if t >= int(a[1]) and t <= int(a[2]) and (t - int(a[1])) % int(a[3]) == 0:
				var o := ""
				for n in range(Pb2Objects.FIRST_LIVE, Pb2Objects.SLOTS):
					var r: PackedByteArray = s.two.host_pb2.slots[n]
					if r[0] != 0: o += " $%02X(%d,%d|%d)" % [r[0], r[Pb2Objects.F_X], r[Pb2Objects.F_Y], r[Pb2Objects.F_LIFE]]
				print("t ", t, " pos ", s.two.world_of(0), o)
			if t > int(a[2]): quit(0); return
