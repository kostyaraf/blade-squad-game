extends SceneTree
## RULES-6 / M-3: the storm grab of Power Blade 2 ($A50B, thing $0B, slot 18
## of p2.3) takes hold of the Solbrain hero the way it takes hold of Nova
## (QAI-12): it writes into the hero's row before he steps, and he reads it.
## Solbrain alone walks off the edge of the first spike pit (x 48..79) into
## the grab's box; Nova there is lifted two lines a tick to line 94 and
## hangs on it.  Before RULES-6 he fell into the spikes and died.

func _initialize() -> void:
	var failed := 0
	var session := Pb3Session.new([1])
	session.at = 18
	session.enter()
	var plan := [[5, 65], [6, 1], [5, 65], [40, 1], [60, 0]]
	var ev := "playing"
	var lowest_line := 999
	var caught_at := -1
	for m in plan:
		for _n in range(m[0]):
			ev = session.advance(session.tick, [m[1]])
			if ev != "playing":
				break
			var y: int = session.two.screen_of(0).y
			lowest_line = mini(lowest_line, y)
			if caught_at < 0 and y <= 136:
				caught_at = session.tick
		if ev != "playing":
			break
	if ev != "playing":
		print("FAIL: he did not live over the pit: ", ev, " tick ", session.tick)
		failed += 1
	if caught_at < 0 or caught_at > 40:
		print("FAIL: the grab did not lift him early: caught at ", caught_at)
		failed += 1
	if lowest_line > 100:
		print("FAIL: he was not lifted to the grab: highest line ", lowest_line)
		failed += 1
	print("pb3_sol_pb2_storm_grab: ", failed, " failed (caught tick ",
			caught_at, ", highest line ", lowest_line, ")")
	quit(1 if failed > 0 else 0)
