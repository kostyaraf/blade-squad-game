extends SceneTree
## QAI-14 / M-2: Power Blade 2 mud holds the Solbrain hero by Nova's rule
## ($B44E): a quarter of every move, `sink`/256 of a line a picture, the end
## only on the drowning line or $C7.  p6.5 (Power Blade 2 stage 6, area 5)
## opens with the hero standing in a strip of mud that runs to the foot of
## the map.  Before the fix he fell through it and died on tick 17.

func _area() -> int:
	var recs: Array = Pb3List.records()
	for k in range(recs.size()):
		if Pb3List.say(recs[k]) == "p6.5":
			return k
	return -1

## Plays [[ticks, pad], ...] with the Solbrain hero alone; answers where his
## feet are on the screen after each block, and how it ended.
func _run(plan: Array) -> Dictionary:
	var session := Pb3Session.new([1])
	session.at = _area()
	session.enter()
	var seen: Array = [session.two.screen_of(0)]
	for m in plan:
		for _n in range(m[0]):
			var ev: String = session.advance(session.tick, [m[1]])
			if ev != "playing":
				return {"ev": ev, "tick": session.tick, "seen": seen}
		seen.append(session.two.screen_of(0))
	return {"ev": "playing", "tick": session.tick, "seen": seen}

func _initialize() -> void:
	var failed := 0
	# Standing 40 ticks: 40 * 32 / 256 = 5 lines down, and alive.
	# The first picture puts him down where the area opens; count from there.
	var stand: Dictionary = _run([[1, 0], [40, 0]])
	var sunk: int = stand["seen"][-1].y - stand["seen"][1].y if stand["ev"] == "playing" else -1
	if stand["ev"] != "playing" or sunk != 5:
		print("FAIL: 40 ticks in mud: ", stand, " sank ", sunk)
		failed += 1
	# Walking left 16 ticks: a quarter of his pace, a few pixels at most.
	var walk: Dictionary = _run([[1, 0], [16, 0x02]])
	var went: int = walk["seen"][1].x - walk["seen"][-1].x if walk["ev"] == "playing" else -1
	if walk["ev"] != "playing" or went < 1 or went > 8:
		print("FAIL: walking in mud: ", walk, " went ", went)
		failed += 1
	# Jumping out after sinking for twenty ticks: his own jump, clear of it.
	var jump: Dictionary = _run([[20, 0], [16, 0x80]])
	if jump["ev"] != "playing" or jump["seen"][-1].y > jump["seen"][1].y - 24:
		print("FAIL: no jump out of mud: ", jump)
		failed += 1
	# Left in it, the mud takes him -- not before Nova's line ($C7).
	var drown: Dictionary = _run([[600, 0]])
	if drown["ev"] == "playing" or drown["tick"] < 400:
		print("FAIL: drowning: ", drown)
		failed += 1
	print("pb3_sol_pb2_mud: ", failed, " failed")
	quit(1 if failed > 0 else 0)
