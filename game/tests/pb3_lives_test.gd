extends SceneTree
## RULES-13 (C-1, T-2; GAP-82, GAP-110) -- the pair's shared lives, a fallen
## player coming back beside his partner, and a single player's new life by
## section 4.7 of docs/pb3-merge-design.md.  A placed stand: it sets a state
## (health nought, the count of lives) and checks the rule's own consequence;
## it proves nothing about a level being passable.

const NOVA := 0
const SOL := 1
const S0 := 63      # the first Solbrain record, after Power Blade's 63 areas

var failed := 0
var checks := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL: ", what)


func session(kinds: Array, at: int) -> Pb3Session:
	var s := Pb3Session.new(kinds)
	s.at = at
	check(s.enter(), "enter %s %d" % [kinds, at])
	# A few pictures so that both stand on the floor.
	idle(s, 8)
	return s


func idle(s: Pb3Session, n: int) -> String:
	var pads := []
	for _k in s.kinds:
		pads.append(0)
	var ev := "playing"
	for _t in range(n):
		if s.two == null:
			return "list"
		ev = s.advance(s.tick, pads)
		if ev != "playing":
			return ev
	return ev


func kill(s: Pb3Session, i: int) -> void:
	if s.two.who[i] == Pb3Pair.SOL:
		s.two.sol[i].state = 0x0E
	else:
		s.two.things[i].slots[0][Pb2Objects.F_LIFE] = 0


func hp(s: Pb3Session, i: int) -> int:
	if s.two.who[i] == Pb3Pair.SOL:
		return s.two.sol[i].suit
	return s.two.things[i].slots[0][Pb2Objects.F_LIFE]


## Both up: the pair starts with the cartridges' two spare lives and nobody
## spends one.
func both_alive() -> void:
	for kinds in [[NOVA, SOL], [SOL, NOVA], [NOVA, NOVA], [SOL, SOL]]:
		for at in [0, S0]:
			var s := session(kinds, at)
			var tag := "%s %s" % [str(kinds), Pb3List.say(Pb3List.records()[at])]
			check(s.lives == 2, tag + ": two spare lives (%d)" % s.lives)
			check(idle(s, 60) == "playing" and s.lives == 2, tag + ": nobody falls, nothing spent")
			check(s.back_in == [-1, -1], tag + ": nobody waits")
			s.leave()


## One falls: the other plays on; after RETURN_WAIT pictures the fallen one is
## back where his partner stands, with half his health, for one life.
func one_falls_and_returns() -> void:
	for kinds in [[NOVA, SOL], [SOL, NOVA], [NOVA, NOVA], [SOL, SOL]]:
		for at in [0, S0]:
			for i in range(2):
				var s := session(kinds, at)
				var mate: int = 1 - i
				var tag := "%s %s P%d" % [str(kinds),
						Pb3List.say(Pb3List.records()[at]), i + 1]
				kill(s, i)
				check(s.resolve() == "playing" and s.two.gone[i],
						tag + ": partner plays on")
				check(s.lives == 2, tag + ": no life spent on the fall")
				var ev := idle(s, Pb3Session.RETURN_WAIT - 10)
				check(ev == "playing" and s.two.gone[i],
						tag + ": still out before three seconds (%s)" % ev)
				# The partner may need a moment to land.
				for _t in range(60):
					if not s.two.gone[i] or s.two == null:
						break
					idle(s, 1)
				if s.two == null:
					check(false, tag + ": " + s.message)
					continue
				check(not s.two.gone[i], tag + ": back after three seconds")
				check(s.lives == 1, tag + ": one life spent (%d)" % s.lives)
				var full: int = s.two.full_health(i)
				check(hp(s, i) == full >> 1 or (hp(s, i) < full >> 1 and hp(s, i) > 0),
						tag + ": half health (%d of %d)" % [hp(s, i), full])
				var d: Vector2i = s.two.world_of(i) - s.two.world_of(mate)
				check(absi(d.x) <= 16 and absi(d.y) <= 16,
						tag + ": beside his partner (%s)" % str(d))
				check(idle(s, 30) == "playing" and not s.two.gone[i],
						tag + ": plays on after coming back")
				# And his buttons move him again.
				var was: int = s.two.world_of(i).x
				var pads := [0, 0]
				pads[i] = Pad.LEFT if s.two.world_of(i).x > 128 else Pad.RIGHT
				for _t in range(24):
					if s.two == null:
						break
					s.advance(s.tick, pads)
				check(s.two != null and s.two.world_of(i).x != was,
						tag + ": walks again (%d)" % was)
				s.leave()


## The count runs out: a fallen player waits; a try brings him back; both
## down with nothing left is the end.
func lives_run_out() -> void:
	var s := session([NOVA, SOL], S0)
	s.lives = 0
	kill(s, 1)
	idle(s, Pb3Session.RETURN_WAIT + 30)
	check(s.two != null and s.two.gone[1], "no life: the fallen one stays out")
	s.two.lives_won = 1                    # a try bought by the one still up
	idle(s, 30)
	check(not s.two.gone[1] and s.lives == 0, "a try brings him back at once (%d)" % s.lives)
	kill(s, 0)
	kill(s, 1)
	check(s.resolve() == "list" and s.two == null, "both down, no life: list")
	check(s.message.begins_with("TEAM DOWN"), "TEAM DOWN said")


## Both down with a life left: the room again, everybody whole, one life.
func both_down_with_lives() -> void:
	var s := session([NOVA, SOL], 2)
	kill(s, 0)
	idle(s, 20)
	kill(s, 1)
	var ev := s.resolve()
	check(ev == "respawn" and s.two != null, "pair down, a life left: the room again (%s)" % ev)
	check(s.lives == 1, "one life for both (%d)" % s.lives)
	check(s.two.alive() and not s.two.gone[0] and not s.two.gone[1], "both up")
	check(hp(s, 0) == 16 and hp(s, 1) == 8, "both whole (%d, %d)" % [hp(s, 0), hp(s, 1)])
	check(s.back_in == [-1, -1], "nobody waiting after the new life")
	s.leave()


## A single player (section 4.7): a Power Blade area opens again at its own
## entrance, a Solbrain stage is raised from its own record; with no life
## left -- the list.
func solo() -> void:
	for case in [[NOVA, 2], [SOL, 2], [NOVA, S0 + 4], [SOL, S0 + 4],
			[SOL, 9], [NOVA, S0 + 15]]:
		var kind: int = int(case[0])
		var at: int = int(case[1])
		var s := session([kind], at)
		var tag := "[%s] %s" % ["N" if kind == NOVA else "S",
				Pb3List.say(Pb3List.records()[at])]
		var home: Vector2i = s.two.world_of(0)
		var rec: Array = Pb3List.records()[at]
		var purse := 7
		s.two.set_purse(purse)
		s.gear.st[0].energy = 3
		if s.two.host_status != null:
			s.two.host_status.time_hi = 0
		kill(s, 0)
		var ev := s.resolve()
		check(ev == "respawn", tag + ": a new life (%s)" % ev)
		if s.two == null:
			continue
		check(s.lives == 1, tag + ": one life spent (%d)" % s.lives)
		check(Pb3List.records()[s.at] == rec, tag + ": the same room")
		check(hp(s, 0) == s.two.full_health(0), tag + ": whole (%d)" % hp(s, 0))
		check(s.two.world_of(0) == home or s.two.world_of(0) == s.two.home(),
				tag + ": at the room's own start (%s vs %s)" % [str(s.two.world_of(0)), str(home)])
		check(s.two.purse() == purse, tag + ": purse kept (%d)" % s.two.purse())
		check(s.gear.st[0].energy == 3, tag + ": bar kept (%d)" % s.gear.st[0].energy)
		if s.two.host_status != null:
			check(s.two.host_status.time_hi != 0, tag + ": the clock wound up again ($D063)")
		check(idle(s, 30) == "playing", tag + ": plays on")
		s.lives = 0
		kill(s, 0)
		check(s.resolve() == "list" and s.message.begins_with("TEAM DOWN"),
				tag + ": no life left: the list")


## GAP-110 -- through a door a fallen player comes in for a life, with half
## his health; with nothing left he stays out of the new room too.
func through_a_door() -> void:
	var s := session([NOVA, SOL], 0)
	kill(s, 0)
	check(s.resolve() == "playing", "door: Nova down")
	s.two.host_pb2.area = 1
	s.two.ended = Pb2Turn.NEXT_AREA
	check(s.resolve() == "changed", "door: taken by Solbrain")
	check(not s.two.gone[0] and hp(s, 0) == 8 and hp(s, 1) == 8,
			"door: Nova in with half health, Solbrain whole (%d, %d)" % [hp(s, 0), hp(s, 1)])
	check(s.lives == 1, "door: one life spent (%d)" % s.lives)
	s.lives = 0
	kill(s, 1)
	check(s.resolve() == "playing", "door: Solbrain down")
	s.two.host_pb2.area = 2
	s.two.ended = Pb2Turn.NEXT_AREA
	check(s.resolve() == "changed", "door: taken by Nova")
	check(s.two.gone[1] and not s.two.gone[0], "door: no life, Solbrain stays out")
	check(idle(s, 30) == "playing" and s.two.gone[1], "door: still out")
	s.two.lives_won = 1
	idle(s, Pb3Session.RETURN_WAIT + 60)
	check(s.two != null and not s.two.gone[1], "door: a life later brings him back")
	s.leave()


## The try panel of a Solbrain stage, bought by Solbrain ($9E30): a life of
## the pair, through the hook outside the cartridge's own count.
func sol_try() -> void:
	var s := session([SOL], S0)
	s.two.set_purse(250)
	s.two.sol[0]._buy_try(0)
	idle(s, 1)
	check(s.lives == 3, "[S] try panel: a life for the pair (%d)" % s.lives)
	s.leave()


func run() -> void:
	both_alive()
	one_falls_and_returns()
	lives_run_out()
	both_down_with_lives()
	solo()
	through_a_door()
	sol_try()
	print("pb3_lives_test: %d of %d checks failed" % [failed, checks])
	quit(1 if failed else 0)
