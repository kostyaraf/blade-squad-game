extends SceneTree
## Replays an input recording (replay.json) and prints Nova's world position, life
## and room every `every` ticks; stops at death. Only pad words go in.
## Usage: --script res://tests/nova_trace.gd -- /abs/replay.json [every] [maxtick] [out]
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var rec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var every := int(args[1]) if args.size() > 1 else 8
	var maxt := int(args[2]) if args.size() > 2 else 1000000
	var out := FileAccess.open(args[3], FileAccess.WRITE) if args.size() > 3 else null
	Pb2Turn.exact_scan = bool(rec.get("exact_scan", false))
	var heroes: Array = []
	for h in rec.heroes: heroes.append(int(h))
	var s := Pb3Session.new(heroes)
	s.at = int(rec.entry)
	s.enter()
	var n := 0
	for part in rec.steps:
		var pad: Array = []
		for i in range(1, part.size()): pad.append(int(part[i]))
		for f in range(int(part[0])):
			if s.two == null: break
			var ev := s.advance(s.tick, pad)
			n += 1
			if s.two == null: print("DEAD/END at ", n, " ev ", ev, " ", s.message); break
			var w := s.two.world_of(0)
			var life: int = s.two.sol[0].suit if int(rec.heroes[0]) == 1 else s.two.things[0].slots[0][Pb2Objects.F_LIFE]
			var line := "%d room %d pos %d,%d life %d ev %s" % [n, s.at, w.x, w.y, life, ev]
			if args.size() > 4 and args[4] == "dbg":
				var pl = s.two.pb2[0] if int(rec.heroes[0]) == 0 else null
				if pl == null: continue
				line += " st %d sub %d vy %d ended %d msg '%s'" % [pl.state, pl.sub, pl.vy, s.two.ended, s.message]
			elif args.size() > 4:
				for k in range(Pb2Objects.FIRST_LIVE, Pb2Objects.SLOTS):
					var r: PackedByteArray = s.two.host_pb2.slots[k]
					if r[0] != 0: line += " [%d:$%02X %d,%d st%d]" % [k, r[0], r[Pb2Objects.F_X], r[Pb2Objects.F_Y], r[Pb2Objects.F_STATE]]
			if ev != "playing" or n % every == 0:
				print(line)
				if out: out.store_line(line)
			if life <= 0: print("LIFE0 at ", n); break
			if n >= maxt: quit(0); return
	print("end n=", n)
	quit(0)
