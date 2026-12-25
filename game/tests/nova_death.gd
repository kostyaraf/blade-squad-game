extends SceneTree
## Replays up to tick N-1 then steps once and explains why the hero is gone.
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var rec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	var N := int(a[1])
	var pads: Array = []
	for part in rec.steps:
		for i in range(int(part[0])): pads.append(int(part[1]))
	Pb2Turn.exact_scan = bool(rec.get("exact_scan", false))
	var s := Pb3Session.new([int(rec.heroes[0])])
	s.at = int(rec.entry)
	s.enter()
	for i in range(N - 1): s.advance(s.tick, [pads[i]])
	var two = s.two
	s.advance(s.tick, [pads[N - 1]])
	var p = two.pb2[0]
	print("dead=", p.dead, " life=", two.things[0].slots[0][Pb2Objects.F_LIFE], " off_foot=", two._off_foot(0), " below=", two._below_area(0), " gone=", two.gone, " world=", two.world_of(0), " screen=", two.screen_of(0), " state=", p.state, " ended=", two.ended)
	quit(0)
