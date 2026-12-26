extends SceneTree
## RULES-9 / RULES-10 (размещённый стенд): предмет получает тот, кто его взял,
## по таблице перевода 4.3 `docs/pb3-merge-design.md`; общий кошелёк пары и
## панели Solbrain для Новы.  Каждая строка таблицы -- отдельная проверка.

const NOVA := 0
const SOL := 1

var failed := 0
var checks := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL: ", what)


func pb2_session(kinds: Array, at: int = 0) -> Pb3Session:
	var s := Pb3Session.new(kinds)
	s.at = at
	s.enter()
	return s


func sol_stand(kinds: Array, spots: Array) -> Pb3Session:
	var s := Pb3Session.new(kinds)
	s.at = Pb3List.records().find([Pb3Pair.SOL, 0, 0])
	s.two = Pb3Pair.new(Pb3Pair.SOL, 0, 0, kinds)
	s.two.begin(spots, true)
	s.gear = Pb3Gear.new(kinds)
	s.prepare()
	return s


func idle(s: Pb3Session, n: int, pads: Array = []) -> void:
	if pads.is_empty():
		for _k in s.kinds:
			pads.append(0)
	for _t in range(n):
		s.advance(s.tick, pads)


## A collectable of subtype `sub` laid in a free place of the area.
func lay(w: Pb2Objects, sub: int) -> int:
	for n in range(Pb2Objects.FIRST_LIVE, Pb2Objects.SLOTS):
		if w.slots[n][Pb2Objects.F_TYPE] == 0:
			w.slots[n][Pb2Objects.F_TYPE] = 0x02
			w.slots[n][Pb2Objects.F_LIFE] = sub
			w.slots[n][Pb2Objects.F_MARK] = 0x40
			return n
	return -1


func reset(s: Pb3Session) -> void:
	for i in range(s.kinds.size()):
		var st: Pb2Status = s.gear.st[i]
		st.mode = Pb2Status.PLAY
		st.refill_life = 0
		st.refill_energy = 0
		st.energy = 4
		st.tanks = 0
		st.life_tanks = 0
		st.power_level = 0
		st.second_blade = 0
		st.extra_shot = 0
		s.gear.wave[i] = 0
		if s.kinds[i] == SOL:
			s.two.sol[i].suit = 3
		else:
			s.two.things[i].slots[0][Pb2Objects.F_LIFE] = 4
			st.life = 4


func snap(s: Pb3Session, i: int) -> Array:
	var st: Pb2Status = s.gear.st[i]
	var hp: int = s.two.sol[i].suit if s.kinds[i] == SOL \
			else s.two.things[i].slots[0][Pb2Objects.F_LIFE]
	return [st.mode, st.energy, st.tanks, st.life_tanks, st.power_level,
			st.second_blade, st.extra_shot, s.gear.wave[i], hp, st.owned]


## Table 4.3, every row of a Power Blade collectable, for every player of
## every pair: the one who took it gets it, nobody else is touched.
func pb2_table() -> void:
	for kinds in [[NOVA], [SOL], [NOVA, SOL], [SOL, NOVA], [NOVA, NOVA], [SOL, SOL]]:
		var s := pb2_session(kinds)
		idle(s, 3)
		var w: Pb2Objects = s.two.host_pb2
		for i in range(kinds.size()):
			for k in range(8):
				reset(s)
				var other: Array = []
				for j in range(kinds.size()):
					other.append(snap(s, j))
				var purse: int = s.two.purse()
				var n := lay(w, k)
				w._pick_up(n, -1 if i == s.two.host else i)
				var tag := "%s P%d row %d" % [str(kinds), i + 1, k]
				check(w.slots[n][Pb2Objects.F_TYPE] == 0, tag + ": the thing is gone")
				var st: Pb2Status = s.gear.st[i]
				if kinds[i] == NOVA:
					match k:
						0: check(st.mode == Pb2Status.REFILL_LIFE, tag + ": her own health refill")
						1: check(st.mode == Pb2Status.REFILL_ENERGY, tag + ": her own energy refill")
						2: check(st.life_tanks == 1, tag + ": health tank")
						3: check(st.tanks == 1, tag + ": energy tank")
						4:
							check(st.energy == 16, tag + ": suit capsule -> full energy (%d)" % st.energy)
							check(st.owned == other[i][9], tag + ": no suit taken away")
						5: check(st.second_blade == 1, tag + ": second blade")
						6: check(st.power_level == 1, tag + ": blade raised")
						7: check(st.extra_shot == 1, tag + ": one more throw")
				else:
					var p: SolPlayer = s.two.sol[i]
					match k:
						0: check(p.suit == 5, tag + ": health, the same share (3 -> %d of 8)" % p.suit)
						1: check(st.energy == 8, tag + ": his own bar +4 (%d)" % st.energy)
						2: check(st.life_tanks == 1, tag + ": health tank")
						3: check(st.tanks == 1, tag + ": energy tank")
						4: check(st.energy == 16, tag + ": suit capsule -> full energy")
						5, 6, 7: check(s.gear.wave[i] == 1, tag + ": wave +1")
					check(s.two.purse() == purse, tag + ": no points for a useful thing")
				for j in range(kinds.size()):
					if j != i:
						check(snap(s, j) == other[j], tag + ": P%d untouched" % (j + 1))
		# I-4 -- what a Solbrain can no longer use is worth points.
		for i in range(kinds.size()):
			if kinds[i] != SOL:
				continue
			reset(s)
			s.two.sol[i].suit = 8
			s.gear.st[i].energy = 16
			s.gear.st[i].life_tanks = 8
			s.gear.st[i].tanks = 8
			s.gear.wave[i] = 3
			for k in range(8):
				var purse: int = s.two.purse()
				w._pick_up(lay(w, k), i if i != s.two.host else -1)
				check(s.two.purse() == purse + Pb3Pair.SPARE_POINTS,
						"%s P%d row %d at cap: +5 to the purse (%d)" % [str(kinds), i + 1, k, s.two.purse()])
		s.leave()


## A guest Nova's health refill pours into her own body, and SELECT drinks a
## spare health tank for whoever presses it.
func refills_and_tanks() -> void:
	var s := pb2_session([NOVA, NOVA])
	idle(s, 3)
	reset(s)
	var w: Pb2Objects = s.two.host_pb2
	w._pick_up(lay(w, 0), 1)
	idle(s, 40)
	var hp: int = s.two.things[1].slots[0][Pb2Objects.F_LIFE]
	check(hp == 8, "[N,N] P2 health capsule fills her own body 4 -> %d" % hp)
	check(s.two.things[0].slots[0][Pb2Objects.F_LIFE] == 4, "[N,N] P1 health untouched")
	s.leave()
	for kinds in [[NOVA], [SOL], [NOVA, NOVA], [NOVA, SOL]]:
		s = pb2_session(kinds)
		idle(s, 3)
		var i: int = kinds.size() - 1
		reset(s)
		s.gear.st[i].life_tanks = 1
		var pads := []
		for _k in kinds:
			pads.append(0)
		pads[i] = Pad.SELECT
		idle(s, 1, pads)
		pads[i] = 0
		idle(s, 80, pads)
		var tag := "%s P%d SELECT" % [str(kinds), i + 1]
		check(s.gear.st[i].life_tanks == 0, tag + ": the tank is drunk")
		if kinds[i] == SOL:
			check(s.two.sol[i].suit == 8, tag + ": Solbrain whole (%d)" % s.two.sol[i].suit)
		else:
			check(s.two.things[i].slots[0][Pb2Objects.F_LIFE] == 16,
					tag + ": Nova whole (%d)" % s.two.things[i].slots[0][Pb2Objects.F_LIFE])
		s.leave()


## The real touch: a capsule laid over the guest is his, not the host's.
func pb2_touch() -> void:
	for kinds in [[NOVA, SOL], [NOVA, NOVA]]:
		var s := pb2_session(kinds)
		idle(s, 3)
		s.two.place_at(1, s.two.world_of(1) + Vector2i(24, 0))
		idle(s, 12)
		reset(s)
		var w: Pb2Objects = s.two.host_pb2
		var at: Vector2i = s.two.screen_of(1)
		var n := lay(w, 3)
		w.slots[n][Pb2Objects.F_X] = at.x & 0xFF
		w.slots[n][Pb2Objects.F_Y] = (at.y - 8) & 0xFF
		var tag := "%s touch" % str(kinds)
		idle(s, 3)
		check(w.slots[n][Pb2Objects.F_TYPE] == 0, tag + ": taken")
		check(s.gear.st[1].tanks == 1, tag + ": by P2 (%d)" % s.gear.st[1].tanks)
		check(s.gear.st[0].tanks == 0, tag + ": not by P1")
		s.leave()


## Solbrain letters: energy for a Nova (I-2), his own boxes for a second
## Solbrain (table 4.3); the stage's own hero is not asked.
func sol_letters() -> void:
	for kinds in [[NOVA], [SOL, NOVA], [SOL, SOL], [NOVA, SOL]]:
		var spots := []
		for k in kinds:
			spots.append(Vector2i(590, 415 if k == NOVA else 416))
		var s := sol_stand(kinds, spots)
		idle(s, 5)
		var o: SolObjects = s.two.host_sol
		for i in range(kinds.size()):
			if i == s.two.host:
				check(not s.two._sol_take(s.two.sol[i], 0, 5),
						"%s P%d: the stage's own hero takes letters natively" % [str(kinds), i + 1])
				continue
			var tag := "%s P%d" % [str(kinds), i + 1]
			var carrier: SolPlayer = s.two.guest_sol[i]
			var host_letters: int = o.letters
			if kinds[i] == NOVA:
				s.gear.st[i].energy = 4
				o.id[0] = 0x80
				check(s.two._sol_take(carrier, 0, 5), tag + ": alpha given out")
				check(s.gear.st[i].energy == 8, tag + ": alpha -> +4 energy (%d)" % s.gear.st[i].energy)
				check(o.id[0] == 0, tag + ": the letter is gone")
				s.gear.st[i].energy = 16
				var purse: int = s.two.purse()
				o.id[0] = 0x80
				s.two._sol_take(carrier, 0, 6)
				check(s.two.purse() == purse + Pb3Pair.SPARE_POINTS, tag + ": beta at full bar -> points")
			else:
				var g: SolObjects = s.two.guest_pool[i]
				g.letters = 0
				o.id[0] = 0x80
				check(s.two._sol_take(carrier, 0, 5), tag + ": alpha given out")
				o.id[0] = 0x80
				s.two._sol_take(carrier, 0, 6)
				check(g.letters == 0x09, tag + ": alpha, beta in his own boxes (%X)" % g.letters)
				check(o.id[0] == 0, tag + ": the letter is gone")
			check(o.letters == host_letters, tag + ": the host's boxes untouched")
			check(not s.two._sol_take(carrier, 0, 1), tag + ": a coin is the stage's own")
		s.leave()


## RULES-10 -- Nova ducks on the panels of s0.
func nova_panels() -> void:
	for kinds in [[NOVA], [NOVA, SOL], [SOL, NOVA]]:
		var i: int = kinds.find(NOVA)
		# The shield, for ten.
		var spots := []
		for k in range(kinds.size()):
			spots.append(Vector2i(1224, 399) if k == i else Vector2i(1180, 416))
		var s := sol_stand(kinds, spots)
		s.two.set_purse(20)
		idle(s, 20)
		var tag := "%s Nova shield" % str(kinds)
		var pads := []
		for _k in kinds:
			pads.append(0)
		pads[i] = Pad.DOWN
		idle(s, 30, pads)
		check(s.two.shield_left[i] == SolPanels.one("shield_full"), tag + ": bought (%d)" % s.two.shield_left[i])
		check(s.two.purse() == 10, tag + ": ten paid (%d)" % s.two.purse())
		idle(s, 30, pads)
		check(s.two.purse() == 10, tag + ": the used panel sells nothing more")
		# Three blows are the shield's, the fourth is hers.
		var body: PackedByteArray = s.two.things[i].slots[0]
		var hp: int = body[Pb2Objects.F_LIFE]
		for blow in range(4):
			s.two.guest_sol[i].suit = s.two._health_sol(i) - 2
			s.two._harvest()
		check(body[Pb2Objects.F_LIFE] == hp - 2, tag + ": three blows taken by the shield (%d -> %d)" % [hp, body[Pb2Objects.F_LIFE]])
		s.leave()
		# Not enough in the purse: nothing.
		s = sol_stand(kinds, spots)
		s.two.set_purse(5)
		idle(s, 20)
		idle(s, 30, pads)
		check(s.two.shield_left[i] == 0 and s.two.purse() == 5, str(kinds) + " Nova shield: five is not enough")
		s.leave()
		# Standing, not ducking: nothing.
		s = sol_stand(kinds, spots)
		s.two.set_purse(20)
		idle(s, 50)
		check(s.two.shield_left[i] == 0, str(kinds) + " Nova shield: only a duck buys")
		s.leave()


## The suit panel (s0, 2240..) for Nova -- health and bar -- and for Solbrain,
## whose native refill now fills his bar too.
func suit_panel() -> void:
	for kinds in [[NOVA], [SOL], [NOVA, SOL]]:
		for i in range(kinds.size()):
			var spots := []
			for k in range(kinds.size()):
				spots.append(Vector2i(2248, 975 if kinds[k] == NOVA else 976) if k == i
						else Vector2i(2200, 975 if kinds[k] == NOVA else 976))
			var s := sol_stand(kinds, spots)
			s.two.set_purse(40)
			idle(s, 1)
			if s.two == null:
				check(false, "%s P%d suit panel stand: %s" % [str(kinds), i + 1, s.message])
				continue
			var st: Pb2Status = s.gear.st[i]
			st.energy = 2
			if kinds[i] == NOVA:
				s.two.things[i].slots[0][Pb2Objects.F_LIFE] = 5
			else:
				# The floor there runs left: one last step of the native
				# refill is all the stand waits for.
				s.two.sol[i].suit = 7
			var pads := []
			for _k in kinds:
				pads.append(0)
			pads[i] = Pad.DOWN
			var tag := "%s P%d suit panel" % [str(kinds), i + 1]
			for t in range(10):
				s.advance(s.tick, pads)
				if s.two == null:
					break
			if s.two == null:
				check(false, tag + ": " + s.message)
				continue
			if kinds[i] == NOVA:
				check(s.two.things[i].slots[0][Pb2Objects.F_LIFE] == 16, tag + ": health full (%d)" % s.two.things[i].slots[0][Pb2Objects.F_LIFE])
			else:
				check(s.two.sol[i].suit == 8, tag + ": suit full (%d)" % s.two.sol[i].suit)
			check(st.energy == 16, tag + ": energy full (%d)" % st.energy)
			check(s.two.purse() == 10, tag + ": thirty paid (%d)" % s.two.purse())
			s.leave()


## RULES-13 (GAP-82 closed) -- the try panel sells Nova a life of the pair.
func try_panel() -> void:
	var s := sol_stand([NOVA], [Vector2i(2312, 1215)])
	s.two.set_purse(250)
	idle(s, 20)
	var before: int = s.lives
	idle(s, 30, [Pad.DOWN])
	check(s.two.purse() == 50, "[N] try panel: two hundred paid (%d)" % s.two.purse())
	check(s.lives == before + 1, "[N] try panel: a life for the pair (%d -> %d)" % [before, s.lives])
	s.leave()


## GAP-80 -- the purse goes through doors, and a Power Blade area keeps it.
func purse_through_doors() -> void:
	var s := pb2_session([SOL])
	idle(s, 3)
	s.two.add_points(5)
	check(s.two.purse() == 5, "PB2: points wait in the pair's purse")
	check(s._travel(Pb3Pair.PB2, 0, 1) == "changed", "PB2 door")
	check(s.two.purse() == 5, "PB2 door keeps the purse (%d)" % s.two.purse())
	s.leave()
	s = sol_stand([SOL], [Vector2i(590, 416)])
	s.two.set_purse(37)
	check(s.two.host_sol.hero_bonus == 37, "Solbrain: the purse is the stage pool's $05C6")
	var next: int = -1
	for st in range(1, 20):
		if Pb3List.records().has([Pb3Pair.SOL, st, 0]):
			next = st
			break
	check(s._travel(Pb3Pair.SOL, next, 0) == "changed", "Solbrain door")
	check(s.two.purse() == 37, "Solbrain door keeps the purse (%d)" % s.two.purse())
	s.leave()


func run() -> void:
	pb2_table()
	refills_and_tanks()
	pb2_touch()
	sol_letters()
	nova_panels()
	suit_panel()
	try_panel()
	purse_through_doors()
	if failed == 0:
		print("pb3_pickup_rules_test: ok (%d)" % checks)
	else:
		print("pb3_pickup_rules_test: %d of %d failed" % [failed, checks])
	quit(1 if failed else 0)
