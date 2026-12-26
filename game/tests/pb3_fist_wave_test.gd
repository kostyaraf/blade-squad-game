extends SceneTree
## RULES-17 (размещённый стенд): волна кулака Солбрайна на уровне PB2 по
## правилу 4.2 / W-1 `docs/pb3-merge-design.md` и GAP-90.  На каждый уровень
## волны 0..3: дальность, не больше двух волн, урон, дальняя цель; на этапе
## Solbrain удар кулака родной и волн нет.  Проходимость уровней стенд не
## доказывает.

const NOVA := 0
const SOL := 1
const B := 0x40
## Area 0.4: from where it opens, to the left, nothing stops a wave of 224 px.
const AREA := 4
const LEFT := 0x02

var failed := 0
var checks := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		printerr("FAIL: ", what)


func step(s: Pb3Session, pads: Array, n: int = 1) -> void:
	for _t in range(n):
		s.advance(s.tick, pads)


## A Solbrain on Power Blade area 0.4 where it opens, at the right of
## the screen, turned to face left, with the wave at `lv`.
func pb2_stand(kinds: Array, lv: int) -> Pb3Session:
	var s := Pb3Session.new(kinds)
	s.at = AREA
	s.enter()
	var idle: Array = []
	for _k in kinds:
		idle.append(0)
	step(s, idle, 40)
	var i: int = kinds.find(SOL)
	var pads := idle.duplicate()
	pads[i] = LEFT
	step(s, pads, 1)
	step(s, idle, 8)
	s.gear.wave[i] = lv
	return s


func pads_for(s: Pb3Session, i: int, pad: int) -> Array:
	var p: Array = []
	for _k in s.kinds:
		p.append(0)
	p[i] = pad
	return p


## The wave's arm entry (level numbers = Power Blade screen pixels), or [].
func wave_arm(s: Pb3Session, i: int) -> Array:
	var fr: Array = s.two.arms_from[i]
	for j in range(fr.size()):
		if int(fr[j][0]) == 3:
			return s.two.arms[i][j]
	return []


## One wave from one punch: how far it gets from the fist, in pixels.
func flight(lv: int, kinds: Array) -> void:
	var tag := "%s wave %d" % [str(kinds), lv]
	var s := pb2_stand(kinds, lv)
	var i: int = kinds.find(SOL)
	var two: Pb3Pair = s.two
	var pool: SolObjects = two.guest_pool[i]
	var fist := -1
	var last := -1
	var seen_power := -1
	var seen_reach := -1
	var max_in_air := 0
	for t in range(80):
		step(s, pads_for(s, i, B if t < 2 else 0))
		var w: Array = two.waves[i]
		max_in_air = maxi(max_in_air, w.size())
		if w.is_empty():
			if fist >= 0:
				break
			continue
		if fist < 0:
			fist = (pool.x[SolSat.LAST] >> 4) & 0xFFFF
		last = (int(w[0][0]) >> 4) & 0xFFFF
		var a: Array = wave_arm(s, i)
		if not a.is_empty():
			seen_reach = int(a[2])
			seen_power = int(a[3])
	check(fist >= 0, tag + ": a punch sends a wave")
	check(max_in_air == 1, tag + ": one punch, one wave (%d)" % max_in_air)
	var flew: int = fist - last
	check(flew == int(Pb3Pair.WAVE_RANGE[lv]),
			tag + ": reach %d px (expected %d)" % [flew, Pb3Pair.WAVE_RANGE[lv]])
	check(seen_power == int(Pb3Pair.WAVE_POWER[lv]),
			tag + ": strength %d (expected %d)" % [seen_power, Pb3Pair.WAVE_POWER[lv]])
	check(seen_reach == int(Pb3Pair.WAVE_REACH[lv]) >> 4,
			tag + ": size %d" % seen_reach)
	s.leave()


## Punching on and on: never more than two of his waves in the air.
func two_at_most(lv: int) -> void:
	var tag := "wave %d" % lv
	var s := pb2_stand([SOL], lv)
	var most := 0
	for t in range(120):
		step(s, [B if (t % 12) < 2 else 0])
		most = maxi(most, s.two.waves[0].size())
	check(most == Pb3Pair.WAVE_MAX, tag + ": at most two in the air (%d)" % most)
	s.leave()


## A thing of the area held at `ahead` pixels in front of the fist, on the
## wave's line: how much health the wave takes off it, and whether the wave is
## spent on it.
func strike(lv: int, ahead: int) -> Array:
	var s := pb2_stand([SOL], lv)
	var two: Pb3Pair = s.two
	var w: Pb2Objects = two.host_pb2
	var n := -1
	for k in range(Pb2Objects.FIRST_LIVE, Pb2Objects.SLOTS):
		if w.slots[k][Pb2Objects.F_TYPE] == 0:
			n = k
			break
	var sl: PackedByteArray = w.slots[n]
	sl.fill(0)
	sl[Pb2Objects.F_TYPE] = 18
	sl[Pb2Objects.F_LIFE] = 0x10
	sl[Pb2Objects.F_MARK] = 0x01
	sl[Pb2Objects.F_BITS] = 0x40
	w.slots[n] = sl
	var at := Vector2i(-100, -100)
	var hit_at := -1
	for t in range(80):
		if at.x >= 0:
			w.slots[n][Pb2Objects.F_X] = at.x
			w.slots[n][Pb2Objects.F_Y] = at.y
			w.slots[n][Pb2Objects.F_VX] = 0
			w.slots[n][Pb2Objects.F_VY] = 0
		else:
			w.slots[n][Pb2Objects.F_Y] = 0xF0   # out of the way until placed
			w.slots[n][Pb2Objects.F_LIFE] = 0x10    # its birth sets one
		var life0: int = w.slots[n][Pb2Objects.F_LIFE]
		step(s, [B if t < 2 else 0])
		if at.x < 0:
			var a: Array = wave_arm(s, 0)
			if not a.is_empty():
				var mid: int = w._middle_of(w.slots[n]) - w.slots[n][Pb2Objects.F_Y]
				at = Vector2i(int(a[0]) - ahead + 4, (int(a[1]) - mid) & 0xFF)
		elif hit_at < 0 and w.slots[n][Pb2Objects.F_LIFE] != life0:
			hit_at = t
			break
	var out := [0x10 - int(w.slots[n][Pb2Objects.F_LIFE]), hit_at,
			s.two.waves[0].size()]
	s.leave()
	return out


func pb2_cases() -> void:
	for lv in range(4):
		flight(lv, [SOL])
		two_at_most(lv)
		var near := strike(lv, 40)
		check(near[0] == int(Pb3Pair.WAVE_POWER[lv]),
				"wave %d: a near thing loses %d (expected %d)" % [lv, near[0], Pb3Pair.WAVE_POWER[lv]])
		check(near[2] == 0, "wave %d: the wave is spent on it" % lv)
		var far := strike(lv, 150)
		if int(Pb3Pair.WAVE_RANGE[lv]) > 150:
			check(far[0] == int(Pb3Pair.WAVE_POWER[lv]), "wave %d: reaches a thing 150 px off" % lv)
		else:
			check(far[0] == 0, "wave %d: falls short of a thing 150 px off" % lv)
	# A thing right at the fist takes the fist's own blow, whatever the
	# wave's level: the wave must not steal the punch (p0-sol-SPB2-clear).
	var at0 := strike(0, 0)
	var at3 := strike(3, 0)
	check(at0[0] > 0 and at0[0] == at3[0],
			"a thing at the fist loses the punch's blow (%d / %d)" % [at0[0], at3[0]])
	# A Solbrain beside the area's own Nova flies the same.
	flight(3, [NOVA, SOL])


## On a Solbrain stage his fist is the cartridge's: nothing flies, as host or
## as a second Solbrain.
func sol_cases() -> void:
	for kinds in [[SOL], [SOL, SOL], [NOVA, SOL]]:
		var s := Pb3Session.new(kinds)
		s.at = Pb3List.records().find([Pb3Pair.SOL, 0, 0])
		s.enter()
		var idle: Array = []
		for _k in kinds:
			idle.append(0)
		step(s, idle, 60)
		for i in range(kinds.size()):
			if kinds[i] == SOL:
				s.gear.wave[i] = 3
		var punch: Array = []
		for k in kinds:
			punch.append(B if k == SOL else 0)
		for t in range(60):
			step(s, punch if (t % 12) < 2 else idle)
		var sent := 0
		for i in range(kinds.size()):
			sent += s.two.waves_sent[i] + s.two.waves[i].size()
		check(sent == 0, "%s Solbrain stage: no wave (%d)" % [str(kinds), sent])
		s.leave()


func run() -> void:
	pb2_cases()
	sol_cases()
	print("pb3_fist_wave_test: %d checks, %d failed" % [checks, failed])
	quit(1 if failed > 0 else 0)
