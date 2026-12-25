extends SceneTree
## Replays a steps file (as the beam writes it, or a replay.json) and prints
## hero position, health, lava line and platform objects. Input only.
## Usage: --script res://tests/sol_pb2_trace.gd -- /abs/steps.json [every]
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var rec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	var every := int(a[1]) if a.size() > 1 else 10
	Pb2Turn.exact_scan = bool(rec.get("exact_scan", true))
	var s := Pb3Session.new([int(rec.get("heroes", [1])[0])])
	s.at = int(rec.entry)
	s.enter()
	var t := 0
	for part in rec.steps:
		for i in range(int(part[0])):
			var pads := []
			for k in range(1, part.size()): pads.append(int(part[k]))
			var ev := s.advance(s.tick, pads)
			t += 1
			if s.two == null:
				print("END ", ev, " tick ", t)
				quit(0)
				return
			if t % every == 0 or ev != "playing":
				var w := s.two.world_of(0)
				var is_sol: bool = s.two.who[0] == 1
				var objs := ""
				for n in range(Pb2Objects.FIRST_LIVE, Pb2Objects.SLOTS):
					var r: PackedByteArray = s.two.host_pb2.slots[n]
					if r[0] != 0 and (r[0] == 0x0A or every == 1000): objs += " O%d:$%02X(%d,%d)" % [n, r[0], r[Pb2Objects.F_X], r[Pb2Objects.F_Y]]
				print("t ", t, " pos ", w, " view ", s.two.view_x(), " st ", s.two.sol[0].state, " sol " if is_sol else " nova ", " hp ", (s.two.sol[0].suit if is_sol else s.two.things[0].slots[0][Pb2Objects.F_LIFE]), " water ", s.two.host_pb2.water, objs, " ", ev)
	print("DONE ", t)
	quit(0)
