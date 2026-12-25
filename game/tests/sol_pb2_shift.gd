extends SceneTree
## Inserts N idle ticks at tick T1 of a recorded input and replays the whole thing;
## prints how far it got.  Usage: -- steps.json t1_from t1_to t1_step n_from n_to n_step
func run(rec: Dictionary, pads: Array, t1: int, n: int) -> String:
	Pb2Turn.exact_scan = true
	var s := Pb3Session.new([1])
	s.at = int(rec.entry)
	s.enter()
	var seq: Array = pads.slice(0, t1) + _rep(0, n) + pads.slice(t1)
	var t := 0
	var minhp := 8
	for p in seq:
		var ev := s.advance(s.tick, [int(p)])
		t += 1
		if s.two == null:
			return "end %s t=%d minhp=%d" % [ev, t, minhp]
		minhp = mini(minhp, s.two.sol[0].suit)
		if ev == "changed":
			return "CHANGED t=%d minhp=%d" % [t, minhp]
	return "ran out t=%d pos=%s minhp=%d" % [t, str(s.two.world_of(0)), minhp]
func _rep(p: int, n: int) -> Array:
	var a := []
	for i in range(n): a.append(p)
	return a
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var rec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	var pads := []
	for part in rec.steps:
		for i in range(int(part[0])): pads.append(int(part[1]))
	for t1 in range(int(a[1]), int(a[2]) + 1, int(a[3])):
		for n in range(int(a[4]), int(a[5]) + 1, int(a[6])):
			print("T1=", t1, " N=", n, " -> ", run(rec, pads, t1, n))
	quit(0)
