extends SceneTree
## QAI-03 / GAP-20 (owner, option 1): p4.1 (Power Blade 2 stage 5, area 2)
## climbs by itself ($2E).  Solbrain who drops to a lower girder is left
## behind by the screen; like Nova ($A17A) he dies when his feet reach
## screen line $C7, instead of hanging pinned at line $EF for ever.
## Input: the first 324 ticks of the smoke explorer, p4.1 Solbrain seed 3.
const FALL := [[5, 66], [6, 2], [6, 66], [6, 2], [6, 66], [4, 2], [13, 130],
		[1, 2], [6, 66], [6, 2], [6, 66], [6, 2], [6, 66], [6, 2], [6, 66],
		[6, 2], [5, 66], [1, 0], [9, 130], [3, 66], [6, 2], [5, 66], [1, 0],
		[28, 130], [2, 2], [6, 66], [6, 2], [5, 66], [1, 0], [24, 130], [6, 2],
		[6, 66], [1, 0], [24, 130], [1, 2], [1, 0], [30, 130], [10, 2],
		[2, 66], [1, 0], [13, 130], [1, 66], [1, 0], [30, 130]]

func _go(entry: int, pads: Array) -> Dictionary:
	var session := Pb3Session.new([1])
	session.at = entry
	session.enter()
	session.lives = 0  # RULES-13: no spare life, so the death ends the run
	var lowest := -9999
	for m in pads:
		for _n in range(m[0]):
			var ev: String = session.advance(session.tick, [m[1]])
			if ev == "playing" and session.two != null and not session.two.gone[0]:
				lowest = maxi(lowest, session.two.screen_of(0).y)
			if ev != "playing":
				return {"ev": ev, "tick": session.tick, "lowest": lowest, "gone": true}
	return {"ev": "playing", "tick": session.tick, "lowest": lowest,
			"gone": session.two.gone[0]}

func _initialize() -> void:
	var failed := 0
	# Dropped behind: the screen leaves him, he dies at line $C7.
	var fell: Dictionary = _go(30, FALL + [[600, 0]])
	if fell["ev"] != "list" or fell["tick"] > 400:
		print("FAIL: left behind in p4.1 he did not die: ", fell)
		failed += 1
	elif fell["lowest"] >= 0xC7:
		print("FAIL: alive with feet on screen line ", fell["lowest"])
		failed += 1
	# Same rule must not end a Solbrain standing on the floor of a sideways
	# Power Blade room (p0.0) or at the foot of a climbing one before the
	# screen has left him (p4.1, first ticks).
	var stood: Dictionary = _go(0, [[300, 0]])
	if stood["ev"] != "playing" or stood["gone"]:
		print("FAIL: Solbrain standing at the start of p0.0 is gone: ", stood)
		failed += 1
	var early: Dictionary = _go(30, [[60, 0]])
	if early["ev"] != "playing" or early["gone"]:
		print("FAIL: Solbrain at the start of p4.1 is gone at once: ", early)
		failed += 1
	print("pb3 sol pb2 left behind: ", failed, " failed ", [fell, stood, early])
	quit(1 if failed else 0)
