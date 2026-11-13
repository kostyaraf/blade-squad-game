extends SceneTree
## Replays a recording with N idle ticks inserted at a tick; prints outcome.
## args: replay.json insert_tick pause_from pause_to [pause_step]
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var rec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	var at := int(a[1])
	var flat: Array = []
	for part in rec.steps:
		for i in range(int(part[0])): flat.append(int(part[1]))
	for pause in range(int(a[2]), int(a[3]) + 1, int(a[4]) if a.size() > 4 else 1):
		Pb2Turn.exact_scan = bool(rec.get("exact_scan", false)) if a.size() < 6 else a[5] == "1"
		var s := Pb3Session.new([1])
		s.at = int(rec.entry)
		s.enter()
		var evs: Array = []
		var n := 0
		var death := -1
		var seq: Array = flat.slice(0, at) + _zeros(pause) + flat.slice(at)
		for pad in seq:
			if s.two == null: break
			var e := s.advance(s.tick, [pad])
			n += 1
			if OS.get_environment("TRACE") != "" and n >= int(OS.get_environment("TRACE")) and n % int(OS.get_environment("EVERY")) == 0 and s.two != null:
				var q := s.two.world_of(0)
				print("  t=", n, " pos=", q, " st=", s.two.sol[0].state, " suit=", s.two.sol[0].suit, " view=", s.two.view_x(), " pad=", pad, " water=", s.two.host_pb2.water)
				if OS.get_environment("ENEMIES") != "":
					for k in range(Pb2Objects.FIRST_LIVE, Pb2Objects.SLOTS):
						var r: PackedByteArray = s.two.host_pb2.slots[k]
						if r[Pb2Objects.F_TYPE] != 0: print("     slot", k, " type=%02X life=%d state=%d x=%d y=%d" % [r[Pb2Objects.F_TYPE], r[Pb2Objects.F_LIFE], r[Pb2Objects.F_STATE], r[Pb2Objects.F_X], r[Pb2Objects.F_Y]])
			if e != "playing": evs.append("%d:%s:%d" % [n, e, s.at])
			if s.two != null and s.two.sol[0].state in [0x0C, 0x0E] and death < 0:
				death = n
		print("pause=", pause, " n=", n, "/", seq.size(), " death=", death, " ", evs.slice(-3))
	quit(0)

func _zeros(k: int) -> Array:
	var r: Array = []
	for i in range(k): r.append(0)
	return r
