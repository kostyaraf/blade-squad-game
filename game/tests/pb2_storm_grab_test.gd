extends SceneTree
## QAI-12: p2.3 (Power Blade 2 stage 2, area 3), Nova.  The thing that waits
## in the storm ($0B, $A50B) grabs him and carries him up.  It writes straight
## into his row ($0534:$054A speed, $0610:$05FA shift) before his step runs
## ($CF1C before $CF20); the port used to drop that and he fell to his death.
## Input: the smoke explorer, p2.3 Nova seed 3.  Expected values are the
## cartridge's (nesemu, the same area entered with the storm stopped at the
## same moment as here), joined on the frame counter $1C.
const STEPS := [[5, 65], [5, 1], [4, 0], [5, 136], [5, 202], [5, 72], [6, 1],
		[7, 65], [6, 193], [18, 65], [40, 0]]

func _initialize() -> void:
	var failed := 0
	var session := Pb3Session.new([0])
	session.at = 18
	session.enter()
	var t := 0
	for m in STEPS:
		for _n in range(m[0]):
			var ev: String = session.advance(session.tick, [m[1]])
			t += 1
			if ev != "playing" or session.two == null:
				print("FAIL: run ended at tick ", t, " (", ev, ")")
				failed += 1
				break
			var at: Vector2i = session.two.screen_of(0)
			var want := -1
			if t >= 53 and t <= 76:
				want = 140 - 2 * (t - 53)
			elif t > 76 and t <= 86:
				want = 94
			if want >= 0 and at.y != want:
				print("FAIL: tick ", t, " y ", at.y, " cartridge ", want)
				failed += 1
			if t >= 67 and t <= 86 and at.x != 64:
				print("FAIL: tick ", t, " x ", at.x, " cartridge 64")
				failed += 1
		if failed > 0:
			break
	print("pb2_storm_grab: ", failed, " failed")
	quit(1 if failed > 0 else 0)
