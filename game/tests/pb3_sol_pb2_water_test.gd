extends SceneTree
## RULES-5 / M-1: Power Blade 2 water moves the Solbrain hero by Nova's rule
## ($B4AF, $91EF, $B16D): half of every movement, a push towards the surface
## while his waist is under, and her weight on top of it -- so he sinks
## slowly, and a jump from the floor held on A carries him up through the
## water as far as it carries her.  p1.2 (Power Blade 2 stage 1, area 2) is
## the room the rule was asked for: its door stands in a niche under water,
## floor 288, ledge 144.  Before the fix his own water ($95AD) dropped him
## five times as fast and his best jump from the floor stopped short of the
## ledge.

func _area(name: String = "p1.2") -> int:
	var recs: Array = Pb3List.records()
	for k in range(recs.size()):
		if Pb3List.say(recs[k]) == name:
			return k
	return -1

## RULES-5a: the same plan from the room's own walk-on, nobody placed.
func _walk_on(kind: int, name: String, plan: Array) -> Dictionary:
	var s := Pb3Session.new([kind])
	s.at = _area(name)
	s.enter()
	var seen: Array = [s.two.world_of(0)]
	for m in plan:
		for _n in range(m[0]):
			var ev: String = s.advance(s.tick, [m[1]])
			if ev != "playing":
				return {"ev": ev, "seen": seen}
			seen.append(s.two.world_of(0))
	return {"ev": "playing", "seen": seen}

## Puts one hero (0 Nova, 1 Solbrain) at `at` and plays [[ticks, pad], ...];
## answers his feet after every tick, and how it ended.
func _run(kind: int, at: Vector2i, plan: Array) -> Dictionary:
	var s := Pb3Session.new([kind])
	s.at = _area()
	s.enter()
	s.advance(s.tick, [0])
	s.two.place_at(0, at)
	var seen: Array = [s.two.flat_of(0)]
	for m in plan:
		for _n in range(m[0]):
			var ev: String = s.advance(s.tick, [m[1]])
			if ev != "playing":
				return {"ev": ev, "seen": seen}
			seen.append(s.two.flat_of(0))
	return {"ev": "playing", "seen": seen}

func _top(seen: Array, from: int) -> int:
	var best := 0x7FFF
	for k in range(from, seen.size()):
		best = mini(best, seen[k].y)
	return best

func _initialize() -> void:
	var failed := 0
	# 1. Let go in the middle of the pool: forty ticks, and he sinks the way
	#    Nova does (seventeen lines), not his own way (fifty).
	var nova: Dictionary = _run(0, Vector2i(100, 200), [[40, 0]])
	var sol: Dictionary = _run(1, Vector2i(100, 200), [[40, 0]])
	var nf: int = nova["seen"][-1].y - nova["seen"][0].y
	var sf: int = sol["seen"][-1].y - sol["seen"][0].y
	if sol["ev"] != "playing" or sf < 5 or sf > 24 or absi(sf - nf) > 6:
		print("FAIL: sinking: Solbrain ", sf, " lines, Nova ", nf, " ", sol["ev"])
		failed += 1
	# 2. From the floor of the pool, A held: up past the ledge (line 144),
	#    as Nova goes (she reaches 138).
	var rise: Dictionary = _run(1, Vector2i(80, 270), [[120, 0], [150, 0x80]])
	var top: int = _top(rise["seen"], 121)
	if rise["ev"] != "playing" or rise["seen"][120].y != 288 or top > 143:
		print("FAIL: rising from the floor: from ", rise["seen"][120], " to line ", top)
		failed += 1
	# 3. Walking: on the floor of the pool (under water) half of what the
	#    same twenty eight ticks take him on the dry floor of the shaft.
	var dry: Dictionary = _run(1, Vector2i(215, 304), [[100, 0], [28, 0x02]])
	var wet: Dictionary = _run(1, Vector2i(92, 270), [[100, 0], [28, 0x02]])
	var dd: int = dry["seen"][100].x - dry["seen"][-1].x if dry["ev"] == "playing" else -1
	var wd: int = wet["seen"][100].x - wet["seen"][-1].x if wet["ev"] == "playing" else -1
	if dd <= 0 or absi(wd * 2 - dd) > 3:
		print("FAIL: walking in water: ", wd, " against ", dd, " dry")
		failed += 1
	# 4. RULES-5a, p1.4: from the walk-on block (water to his waist, the
	#    ceiling ending one pixel to his left) A and left together.  Nova
	#    rises out of the water to line 43; he went no higher than 95 while
	#    the whole width of his chest was asked going up.
	var plan := [[60, 0], [40, 0x82]]
	var n14: int = _top(_walk_on(0, "p1.4", plan)["seen"], 60)
	var s14r: Dictionary = _walk_on(1, "p1.4", plan)
	var s14: int = _top(s14r["seen"], 60)
	if s14r["ev"] != "playing" or s14 > n14 + 8:
		print("FAIL: p1.4 walk-on jump: Solbrain to line ", s14, ", Nova ", n14)
		failed += 1
	print("pb3_sol_pb2_water: ", failed, " failed (sank ", sf, "/", nf,
			", rose to ", top, ", walked ", wd, "/", dd, ", p1.4 jump ", s14, "/", n14, ")")
	quit(1 if failed > 0 else 0)
