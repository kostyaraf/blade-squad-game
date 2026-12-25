extends SceneTree
## Replays steps.json cut at tick N, then plays extra pad runs and prints every tick.
## Usage: --script res://tests/sol_pb2_probe.gd -- steps.json cut_tick "pad:n,pad:n,..." [every]
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var rec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	var cut := int(a[1])
	var every := int(a[3]) if a.size() > 3 else 4
	Pb2Turn.exact_scan = true
	var s := Pb3Session.new([1])
	s.at = int(rec.entry)
	s.enter()
	var t := 0
	for part in rec.steps:
		for i in range(int(part[0])):
			if t >= cut: break
			s.advance(s.tick, [int(part[1])])
			t += 1
	print("at cut ", t, " pos ", s.two.world_of(0), " water ", s.two.host_pb2.water)
	for run in a[2].split(","):
		var pn := run.split(":")
		for i in range(int(pn[1])):
			var ev := s.advance(s.tick, [int(pn[0])])
			t += 1
			if s.two == null:
				print("END ", ev, " t ", t); quit(0); return
			if t % every == 0:
				print("t ", t, " pos ", s.two.world_of(0), " st ", s.two.sol[0].state, " hp ", s.two.sol[0].suit, " water ", s.two.host_pb2.water, " view ", s.two.view_x())
	quit(0)
