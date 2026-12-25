extends SceneTree
## Prints a coarse ASCII map (one char per 8x8) of the entry room as Solbrain sees it.
## Usage: --script res://tests/sol_pb2_map.gd -- entry x0 x1 y0 y1
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	Pb2Turn.exact_scan = true
	var s := Pb3Session.new([1])
	s.at = int(a[0])
	s.enter()
	var x0 := int(a[1]); var x1 := int(a[2]); var y0 := int(a[3]); var y1 := int(a[4])
	print("w ", s.two.pb2v.width_tiles * 8, " h ", s.two.pb2v.height_tiles * 8)
	for y in range(y0, y1, 8):
		var line := "%3d " % y
		for x in range(x0, x1, 8):
			var c: int = s.two.solv.collision_at(x, y)
			line += "#" if c >= Pb2AsSol.SOLID else ("H" if c == 1 else ("^" if c > 0 else "."))
		print(line)
	quit(0)
