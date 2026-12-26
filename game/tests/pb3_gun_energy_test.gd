extends SceneTree
## RULES-15 / RULES-16 (размещённый стенд): пушка Солбрайна на энергии и
## супер-заряд по правилам W-2 и W-3 `docs/pb3-merge-design.md` (GAP-100,
## GAP-101).  Стенд ставит состояние и проверяет следствие правила; он не
## доказывает проходимость уровней.

const NOVA := 0
const SOL := 1
const START := 0x10
const UP := 0x08
## Area 0.4 of Power Blade 2, as the fist-wave stand uses it.
const AREA := 4

var failed := 0
var checks := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL: ", what)


func run() -> void:
	gear_wear()
	gear_menu()
	gear_dry()
	live_pb2_hits()
	live_sol_native()
	bank_make()
	live_burst()
	print("pb3_gun_energy_test: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)


func cfg() -> Dictionary:
	return Pb2Status.new().cfg


## Pictures until a held gun takes its first cell, from the pace in the data.
func pace(suit: int) -> int:
	var c: Dictionary = cfg()
	return int(c["drain_reload"]) / int(c["drain"][suit - 1]) + 1


func step(g: Pb3Gear, hit: int, n: int = 1) -> void:
	for _t in range(n):
		g.step([hit])


## RULES-15 -- a held gun wears its owner's bar at suit 1's pace, only on a
## level of the other game; a gun switched off does not.
func gear_wear() -> void:
	var g := Pb3Gear.new([SOL])
	g.level_game = Pb3Pair.PB2
	step(g, 0, pace(Pb3Gear.PACE_GUN) - 1)
	check(g.st[0].energy == 16, "RULES-15 no cell before suit 1's pace")
	step(g, 0)
	check(g.st[0].energy == 15, "RULES-15 one cell at suit 1's pace")
	g = Pb3Gear.new([SOL])
	g.level_game = Pb3Pair.SOL
	step(g, 0, pace(Pb3Gear.PACE_GUN) * 3)
	check(g.st[0].energy == 16, "RULES-15 his own level: the gun is free")
	g = Pb3Gear.new([SOL])
	g.level_game = Pb3Pair.PB2
	g.burning[0] = true
	step(g, 0, pace(Pb3Gear.PACE_BURST))
	check(g.st[0].energy == 15, "RULES-16 a burning burst wears at suit 4's pace")
	check(pace(Pb3Gear.PACE_BURST) < pace(Pb3Gear.PACE_GUN), "RULES-16 suit 4 is the faster pace")


## RULES-15 -- B in the open menu switches the gun off and back on; the ring
## of eight is as before; A without a charge does nothing.
func gear_menu() -> void:
	var g := Pb3Gear.new([SOL])
	g.level_game = Pb3Pair.PB2
	g.gun[0] = 5
	step(g, START)
	check(g.menu_open(0), "RULES-15 START opens his menu")
	step(g, Pad.B)
	check(g.gun[0] == 0 and g.kept[0] == 5, "RULES-15 B switches the gun off")
	step(g, Pad.A)
	check(g.menu_open(0) and not g.fire[0], "RULES-16 A without a charge does nothing")
	step(g, START)
	check(not g.menu_open(0) and g.pick(0) == 0, "RULES-15 the gun stays off")
	var was: int = g.st[0].energy
	step(g, 0, pace(Pb3Gear.PACE_GUN) * 2)
	check(g.st[0].energy == was, "RULES-15 a gun switched off wears nothing")
	step(g, START)
	step(g, Pad.B)
	check(g.gun[0] == 5, "RULES-15 B brings the same gun back")
	step(g, Pad.B)
	step(g, UP)
	check(g.gun[0] == 6, "RULES-15 a turn of the ring from off walks on from the kept gun")
	g.gun[0] = 1
	step(g, Pad.DOWN)
	check(g.gun[0] == Pb3Gear.GUNS, "RULES-15 the ring of eight is unchanged (1 down is 8)")
	step(g, START)


## RULES-15 -- on an empty bar the gun is switched off, not lost: a spare tank
## is drunk first; it comes back with B once the bar has a cell, and the slow
## refill (RULES-3) runs while it is off.
func gear_dry() -> void:
	var g := Pb3Gear.new([SOL], 3, 1)
	g.level_game = Pb3Pair.PB2
	g.gun[0] = 4
	g.hurt_gun(0, 3)
	check(g.st[0].energy == int(cfg()["refill_tank"]) and g.st[0].tanks == 0 and g.gun[0] == 4,
			"RULES-15 a dry bar drinks his own tank first")
	g.hurt_gun(0, 16)
	check(g.st[0].energy == 0 and g.gun[0] == 0 and g.kept[0] == 4,
			"RULES-15 dry with no tank: the gun is off and kept")
	step(g, START)
	step(g, Pad.B)
	step(g, START)
	check(g.gun[0] == 0, "RULES-15 no cell: switching it on does not hold")
	step(g, 0, Pb3Gear.REGEN_PACE)
	check(g.st[0].energy == 1, "RULES-15 the slow refill runs while it is off")
	step(g, START)
	step(g, Pad.B)
	step(g, START)
	check(g.gun[0] == 4, "RULES-15 with a cell it switches back on")
	g = Pb3Gear.new([SOL], 1, 0)
	g.level_game = Pb3Pair.PB2
	step(g, 0, pace(Pb3Gear.PACE_GUN))
	check(g.st[0].energy == 0 and g.gun[0] == 0, "RULES-15 worn dry: the gun goes off")


func pb2_session(kinds: Array) -> Pb3Session:
	var s := Pb3Session.new(kinds)
	s.at = AREA
	s.enter()
	var idle: Array = []
	for _k in kinds:
		idle.append(0)
	for _t in range(40):
		s.advance(s.tick, idle)
	return s


func idle_of(s: Pb3Session) -> Array:
	var p: Array = []
	for _k in s.kinds:
		p.append(0)
	return p


func pads_of(s: Pb3Session, i: int, pad: int) -> Array:
	var p: Array = idle_of(s)
	p[i] = pad
	return p


## A blow on his satellite as the level reports it (`Pb3Pair._arm_spent`).
func hit_sat(s: Pb3Session, i: int, cost: int) -> void:
	s.two.arms_from[i] = [[1, SolObjects.SAT]]
	s.two._arm_spent(0, cost, i)


## RULES-15 -- on a Power Blade level a blow on the satellite costs a cell of
## its owner's bar and leaves the satellite whole; a dry bar switches it off.
func live_pb2_hits() -> void:
	for kinds in [[SOL], [NOVA, SOL]]:
		var tag := str(kinds)
		var s := pb2_session(kinds)
		var i: int = kinds.find(SOL)
		var pool: SolObjects = s.two.guest_pool[i]
		check(pool.id[SolObjects.SAT] != 0, tag + " RULES-15 he starts with a gun")
		check(pool.bank_burst, tag + " RULES-16 the pool banks bursts on a PB2 level")
		var e: int = s.gear.st[i].energy
		var other: int = s.gear.st[1 - i].energy if kinds.size() > 1 else -1
		for _k in range(20):
			hit_sat(s, i, 1)
		check(s.gear.st[i].energy == e - 1 or s.gear.st[i].energy < e,
				tag + " RULES-15 the blow came off his bar")
		check(s.gear.st[i].energy == e - 20 or e < 20, tag + " RULES-15 one cell a blow")
		s.gear.st[i].energy = 2
		hit_sat(s, i, 1)
		check(pool.life[SolObjects.SAT] == 0x10 and pool.id[SolObjects.SAT] != 0
				and (pool.id[SolObjects.SAT] & 0x80) == 0,
				tag + " RULES-15 the satellite is not shot down")
		if other >= 0:
			check(s.gear.st[1 - i].energy == other, tag + " RULES-15 the partner's bar is untouched")
		hit_sat(s, i, 1)
		check(s.gear.gun[i] == 0, tag + " RULES-15 dry bar: gun off")
		s.advance(s.tick, idle_of(s))
		check(pool.id[SolObjects.SAT] == 0, tag + " RULES-15 an off gun has no satellite")
		check(s.gear.kept[i] != 0, tag + " RULES-15 and is kept for B")
		for _t in range(Pb3Gear.REGEN_PACE + 2):
			s.advance(s.tick, idle_of(s))
		check(s.gear.st[i].energy >= 1, tag + " RULES-15 the bar refills slowly while off")
		s.advance(s.tick, pads_of(s, i, START))
		s.advance(s.tick, idle_of(s))
		s.advance(s.tick, pads_of(s, i, Pad.B))
		s.advance(s.tick, idle_of(s))
		s.advance(s.tick, pads_of(s, i, START))
		s.advance(s.tick, idle_of(s))
		check(s.gear.gun[i] == s.gear.kept[i] and pool.id[SolObjects.SAT] != 0,
				tag + " RULES-15 B in the menu puts the satellite back")
		s.leave()


## On a Solbrain stage a Solbrain is as on his cartridge: the gun wears
## nothing, and his letters do not bank.
func live_sol_native() -> void:
	var s := Pb3Session.new([SOL])
	s.at = Pb3List.records().find([Pb3Pair.SOL, 0, 0])
	s.enter()
	check(not s.gear.foreign(0), "native: a Solbrain stage is his own")
	for _t in range(pace(Pb3Gear.PACE_GUN) + 10):
		s.advance(s.tick, [0])
	check(s.gear.st[0].energy == 16, "native: the gun wears nothing on his own stage")
	check(not s.two.host_sol.bank_burst, "native: his stage pool never banks")
	s.leave()


## RULES-16 -- $92CD with the combination of the gun he holds: a pool that
## banks keeps a charge; the cartridge's own pool bursts at once.
func bank_make() -> void:
	var s := pb2_session([SOL])
	var pool: SolObjects = s.two.guest_pool[0]
	var at: int = pool.mind[SolObjects.SAT] & 0x7F
	pool.letters = int(pool.sat_table["combos"][at])
	var before: int = pool.hero_state
	SolSat._make(pool)
	check(pool.banked == 1 and pool.hero_state == before and pool.z5ab != 0x7F,
			"RULES-16 the doubled weapon is banked, not burst")
	s.advance(s.tick, [0])
	check(s.gear.charge[0] == 1 and pool.banked == 0, "RULES-16 the charge is the gear's")
	s.gear.bank(0)
	check(s.gear.charge[0] == Pb3Gear.CHARGE_CAP, "RULES-16 never more than one charge")
	# A new combination gives a new satellite, and the gear follows it.
	var other: int = (at + 1) % Pb3Gear.GUNS
	pool.letters = int(pool.sat_table["combos"][other])
	SolSat._make(pool)
	s.advance(s.tick, [0])
	check(s.gear.gun[0] == other + 1, "RULES-16 a satellite from letters is the gun he holds")
	s.leave()
	# The cartridge's path: no bank, the burst at once.
	var n := Pb3Session.new([SOL])
	n.at = Pb3List.records().find([Pb3Pair.SOL, 0, 0])
	n.enter()
	var h: SolObjects = n.two.host_sol
	n.gear.gun[0] = 1
	if h.id[SolObjects.SAT] != 0:
		h.letters = int(h.sat_table["combos"][h.mind[SolObjects.SAT] & 0x7F])
		SolSat._make(h)
		check(h.hero_state == SolPlayer.ST_BURST and h.z5ab == 0x7F and h.banked == 0,
				"native: the doubled weapon bursts at once, as on the cartridge")
	else:
		check(false, "native: a satellite to double")
	n.leave()


## RULES-16 -- A in his open menu fires the charge: the native burst (state
## $0D, $05AB at $7F, the satellite's sixteen), the gun wearing at suit 4's
## pace while it burns, and it ends with the burst and its safety.
func live_burst() -> void:
	var s := pb2_session([SOL])
	var h: SolPlayer = s.two.sol[0]
	s.advance(s.tick, [Pad.A])
	s.advance(s.tick, [0])
	check(h.state != SolPlayer.ST_BURST, "RULES-16 A outside the menu is not a burst")
	s.gear.charge[0] = 1
	s.advance(s.tick, [START])
	s.advance(s.tick, [0])
	check(s.gear.menu_open(0), "RULES-16 menu open")
	s.advance(s.tick, [Pad.A])
	check(s.gear.charge[0] == 0 and not s.gear.menu_open(0), "RULES-16 A spends the charge and shuts the menu")
	check(h.state == SolPlayer.ST_BURST, "RULES-16 the native burst state")
	check(s.gear.burning[0], "RULES-16 burning")
	var frames := 0
	while h.state == SolPlayer.ST_BURST and frames < 200:
		s.advance(s.tick, [0])
		frames += 1
	check(frames >= 0x7F / 4 - 1 and frames < 200, "RULES-16 the burst state ends (%d)" % frames)
	check(h.hurt != 0 and s.gear.burning[0], "RULES-16 the safety after it still burns")
	var e: int = s.gear.st[0].energy
	for _t in range(pace(Pb3Gear.PACE_BURST)):
		s.advance(s.tick, [0])
	check(s.gear.st[0].energy == e - 1, "RULES-16 burning wears a cell in suit 4's pace")
	# The safety is spent (blows take it off eight at a time, $9FA5).
	h.hurt = 0
	s.advance(s.tick, [0])
	check(not s.gear.burning[0], "RULES-16 the safety gone, the burst no longer burns")
	s.leave()
