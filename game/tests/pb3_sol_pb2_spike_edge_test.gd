extends SceneTree
## QAI-13: p2.3 (Power Blade 2 stage 2, area 3), Solbrain.  Right of the start
## the floor has a spike pit a cell deep (x 48..79).  The Power Blade rule
## ($B316, points $B520) kills a hero whose knees, waist or head are in it,
## not one standing on the edge with his side over it.  Input: the smoke
## explorer, p2.3 Solbrain seed 3, which used to end at tick 16 at x 43.
## Walking on into the pit is RULES-6's: the storm grab catches him there.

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
	# Walking on into the pit he is now caught by the storm grab, as Nova is
	# (RULES-6, `pb3_sol_pb2_storm_grab_test`), so the pit itself is asked:
	# there are spikes in it below the edge line, and standing on the edge
	# none of his three points ($B520: -5, -15, -31) is in them.
	var session := Pb3Session.new([1])
	session.at = 18
	session.enter()
	session.advance(session.tick, [0])
	var lvl: Pb2AsSol = session.two.solv
	# His own map line of the feet (`SolPlayer.y` is 16 lines above them).
	var floor_y: int = (session.two.sol[0].y >> 4) + 16
	var spikes := -1
	for dy in range(1, 65):
		if lvl.hurts_at(56, floor_y + dy):
			spikes = dy
			break
	if spikes < 0:
		print("FAIL: no spikes in the pit below the edge line")
		failed += 1
	for dy in [-5, -15, -31]:
		if lvl.hurts_at(43 + 5, floor_y + dy):
			print("FAIL: on the edge the point ", dy, " is hurt")
			failed += 1
	print("pb3_sol_pb2_spike_edge: ", failed, " failed")
	quit(1 if failed > 0 else 0)
