extends SceneTree
## Replays a replay.json (input only) and prints hero position/health changes,
## room changes and the end. Works for Nova and Solbrain.
## Usage: --script res://tests/replay_probe.gd -- /abs/replay.json [every] [max_ticks]
func _hp(s: Pb3Session) -> int:
	if s.two == null: return -1
	if s.two.who[0] == 1: return s.two.sol[0].suit
	return s.two.things[0].slots[0][Pb2Objects.F_LIFE]
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var rec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	var every := int(a[1]) if a.size() > 1 else 0
	var maxt := int(a[2]) if a.size() > 2 else 1 << 30
	Pb2Turn.exact_scan = bool(rec.get("exact_scan", false))
	var heroes: Array = []
	for h in rec.heroes: heroes.append(int(h))
	var s := Pb3Session.new(heroes)
	s.at = int(rec.entry)
	s.enter()
	var t := 0
	var last := _hp(s)
	for part in rec.steps:
		var pads := []
		for k in range(1, part.size()): pads.append(int(part[k]))
		for i in range(int(part[0])):
			var ev := s.advance(s.tick, pads)
			t += 1
			if s.two == null:
				print("END ", ev, " tick ", t, " room ", s.at)
				quit(0); return
			var hp := _hp(s)
			var w := s.two.world_of(0)
			if hp != last or ev != "playing" or (every > 0 and t % every == 0):
				print("t ", t, " room ", s.at, " pos ", w, " view ", s.two.view_x(), " hp ", hp, " ", ev)
			last = hp
			if t >= maxt:
				quit(0); return
	print("DONE ", t)
	quit(0)
