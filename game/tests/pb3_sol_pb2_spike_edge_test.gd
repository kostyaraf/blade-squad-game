extends SceneTree
## QAI-13: p2.3 (Power Blade 2 stage 2, area 3), Solbrain.  Right of the start
## the floor has a spike pit a cell deep (x 48..79).  The Power Blade rule
## ($B316, points $B520) kills a hero whose knees, waist or head are in it,
## not one standing on the edge with his side over it.  Input: the smoke
## explorer, p2.3 Solbrain seed 3, which used to end at tick 16 at x 43.

func _run(steps: Array) -> Dictionary:
	var session := Pb3Session.new([1])
	session.at = 18
	session.enter()
	for m in steps:
		for _n in range(m[0]):
			var ev: String = session.advance(session.tick, [m[1]])
			if ev != "playing":
				return {"ev": ev, "tick": session.tick, "x": -1}
	return {"ev": "playing", "tick": session.tick,
			"x": session.two.screen_of(0).x}

func _initialize() -> void:
	var failed := 0
	var edge: Dictionary = _run([[5, 65], [6, 1], [5, 65], [60, 0]])
	if edge["ev"] != "playing" or edge["x"] < 42:
		print("FAIL: at the edge of the pit he did not live: ", edge)
		failed += 1
	var into: Dictionary = _run([[5, 65], [6, 1], [5, 65], [40, 1], [60, 0]])
	if into["ev"] != "list":
		print("FAIL: walked into the spike pit he lived: ", into)
		failed += 1
	print("pb3_sol_pb2_spike_edge: ", failed, " failed")
	quit(1 if failed > 0 else 0)
