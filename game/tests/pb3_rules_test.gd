extends SceneTree
## Stands for the PB3 merge rules adopted on 2026-12-25 (docs/pb3-merge-design.md
## section 7, RULES-n).  Each block names its rule; nothing here injects
## invulnerability or warps a recorded run -- it sets a state and checks the
## rule's own consequence.

var failed := 0
var checks := 0


func _initialize() -> void:
	call_deferred("run")


func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
		print("FAIL: ", what)


func session(kinds: Array, at: int = 0) -> Pb3Session:
	var s := Pb3Session.new(kinds)
	s.at = at
	check(s.enter(), "enter %s %d" % [kinds, at])
	return s


func run() -> void:
	own_bars()
	slow_refill()
	lift_slab()
	guest_turns_letters()
	letter_boxes()
	print("%d of %d rule checks failed" % [failed, checks])
	quit(1 if failed else 0)


## RULES-2 -- each player has his own energy bar and tanks.
func own_bars() -> void:
	var g := Pb3Gear.new([0, 0])
	g.st[0].suit = 1
	for f in range(1200):
		g.step([0, 0])
	check(g.st[0].energy < 16, "RULES-2 the suited player wears his bar")
	check(g.st[1].energy == 16, "RULES-2 the other bar is untouched")
	# A Solbrain player's gun hit takes his own cell, not his partner's.
	g = Pb3Gear.new([1, 0])
	g.hurt_gun(0, 3)
	check(g.st[0].energy == 13 and g.st[1].energy == 16, "RULES-2 gun hit costs its owner")
	# In a live session the host's capsule refills the host only, and a door
	# keeps both bars.
	var s: Pb3Session = session([0, 0], 0)
	check(s.two.host_status == s.gear.st[0], "RULES-2 host status is host bar")
	s.gear.st[0].energy = 5
	s.gear.st[1].energy = 11
	s.advance(s.tick, [0, 0])
	check(s.gear.st[0].energy == 5 and s.gear.st[1].energy == 11, "RULES-2 bars stay apart in play")
	s.two.host_pb2.area = 1
	s.two.ended = Pb2Turn.NEXT_AREA
	check(s.resolve() == "changed", "RULES-2 door taken")
	check(s.gear.st[0].energy == 5 and s.gear.st[1].energy == 11, "RULES-2 door keeps both bars")
	s.leave()
	s.at = 0
	s.enter()
	check(s.gear.st[0].energy == 16 and s.gear.st[1].energy == 16, "RULES-2 list start is full")
	s.leave()


## RULES-3 -- away from his own game's level, with nothing worn, a bar regrows
## one cell per REGEN_PACE pictures up to REGEN_CAP; never on his own level.
func slow_refill() -> void:
	var g := Pb3Gear.new([0, 1], 2)
	g.level_game = Pb3Pair.SOL
	g.gun[1] = 0
	for f in range(Pb3Gear.REGEN_PACE - 1):
		g.step([0, 0])
	check(g.st[0].energy == 2, "RULES-3 no cell before the pace")
	g.step([0, 0])
	check(g.st[0].energy == 3, "RULES-3 one cell after the pace")
	check(g.st[1].energy == 2, "RULES-3 Solbrain on his own level does not regrow")
	for f in range(Pb3Gear.REGEN_PACE * 20):
		g.step([0, 0])
	check(g.st[0].energy == Pb3Gear.REGEN_CAP, "RULES-3 stops at half")
	# Wearing a suit stops it.
	g = Pb3Gear.new([0], 2)
	g.level_game = Pb3Pair.SOL
	g.st[0].suit = 1
	g.st[0].drain_hi = 0x7F
	g.st[0].drain_lo = 0xFF
	var was: int = g.st[0].energy
	for f in range(Pb3Gear.REGEN_PACE * 2):
		g.step([0])
	check(g.st[0].energy <= was, "RULES-3 a worn suit does not regrow")
	# Nova on her own game's level: the cartridge bar, no regrowth.
	g = Pb3Gear.new([0], 2)
	g.level_game = Pb3Pair.PB2
	for f in range(Pb3Gear.REGEN_PACE * 3):
		g.step([0])
	check(g.st[0].energy == 2, "RULES-3 Nova on Power Blade keeps the cartridge bar")
	# A fallen player does not regrow; an open menu holds the count.
	g = Pb3Gear.new([0, 0], 2)
	g.level_game = Pb3Pair.SOL
	for f in range(Pb3Gear.REGEN_PACE):
		g.step([0, 0], [true, false])
	check(g.st[0].energy == 3 and g.st[1].energy == 2, "RULES-3 only the living regrow")
	# Solbrain on a Power Blade level with his gun put away regrows.
	g = Pb3Gear.new([1], 0)
	g.level_game = Pb3Pair.PB2
	g.gun[0] = 0
	for f in range(Pb3Gear.REGEN_PACE):
		g.step([0])
	check(g.st[0].energy == 1, "RULES-3 Solbrain without gun on Power Blade regrows")
	# The live session tells the gear which game the level is.
	var s: Pb3Session = session([0], 63)
	check(s.gear.level_game == Pb3Pair.SOL, "RULES-3 session names the level game")
	s.leave()


## RULES-8 -- the Solbrain lift is a 16-line slab ($D059) under Nova too, and
## she bumps her head on it from below instead of taking hold.
func lift_slab() -> void:
	var s: Pb3Session = session([0], 65)
	var down: SolAsPb2 = s.two.down
	down.ride_line = 3000
	var y0: int = 3000 - down.cam_y
	check(down.class_byte(100, y0 - 1) == 0x00, "RULES-8 above the line is free")
	check(down.class_byte(100, y0) == 0x80, "RULES-8 the line is solid")
	check(down.class_byte(100, y0 + SolAsPb2.RIDE_DEPTH - 1) == 0x80, "RULES-8 slab is 16 lines")
	check(down.class_byte(100, y0 + SolAsPb2.RIDE_DEPTH) == 0x00, "RULES-8 under the slab is free")
	var p: Pb2Player = s.two.pb2[0]
	var row: int = int(p._desc(0x0C)[0])
	down.ride_line = (p.y >> 8) + row - int(p.cfg["view_top"]) + down.cam_y
	check(p._head_kind(0x0C) == 0x82, "RULES-8 no hold under the lift slab")
	down.ride_line = -1
	check(p._head_kind(0x0C) != 0x82, "RULES-8 ordinary map keeps its ceilings")
	s.leave()


## RULES-11 -- a guest's weapon turns alpha/beta and opens "?" (the three
## effects of $8027 for the hero's own slots), with a nine-picture rest.
func guest_turns_letters() -> void:
	var s: Pb3Session = session([1, 0], 63)
	var o: SolObjects = s.two.host_sol
	var slot := 3
	var spent := [0]
	o.guest_arms = [[[[0x1080, 0x1080, 0, 1]], func(_j, _n): spent[0] += 1]]
	o.z61 = 0x1000
	o.z63 = 0x1000
	o.z65 = 0x100
	o.z67 = 0x100
	o.z60 = 0x85
	o.mind[slot] = 0x08
	o.cool[slot] = 0x10
	o.arms_hit(slot)
	check(o.mind[slot] == 0x09 and spent[0] == 1, "RULES-11 guest shot turns alpha to beta")
	o.z60 = 0x86
	o.arms_hit(slot)
	check(o.mind[slot] == 0x09, "RULES-11 a thing just turned rests nine pictures")
	o.cool[slot] = 0x09
	o.arms_hit(slot)
	check(o.mind[slot] == 0x08, "RULES-11 and turns back afterwards")
	o.z60 = 0x83
	o.kind[slot] = 0
	o.cool[slot] = 0x10
	o.arms_hit(slot)
	check(o.kind[slot] == 0x02, "RULES-11 guest shot opens the question mark")
	o.z60 = 0x81
	o.cool[slot] = 0x10
	var before: int = o.mind[slot]
	o.arms_hit(slot)
	check(o.mind[slot] == before and spent[0] == 3, "RULES-11 other pick-ups ignore a guest shot")
	o.z60 = 0x85
	o.cool[slot] = 0x10
	o.guest_arms = [[[[0x3000, 0x3000, 0, 1]], func(_j, _n): pass]]
	o.mind[slot] = 0x08
	o.arms_hit(slot)
	check(o.mind[slot] == 0x08, "RULES-11 a shot elsewhere turns nothing")
	s.leave()


## RULES-12 -- the three letter boxes ($9264) are drawn in the strip corner.
func letter_boxes() -> void:
	var s: Pb3Session = session([1, 1], 63)
	var o: SolObjects = s.two.host_sol
	o.letters = 0x01 | 0x08             # alpha, beta, empty
	var draw := Pb3Draw.new(s.two)
	draw.after_step(s.gear)
	var oam: PackedByteArray = draw.oam
	check(oam[5] == 0x23 and oam[7] == 96 and oam[4] == 15, "RULES-12 alpha box at 96")
	check(oam[9] == 0x25 and oam[11] == 104, "RULES-12 alpha right half")
	check(oam[13] == 0x27 and oam[15] == 120, "RULES-12 beta box at 120")
	check(oam[21] == 0x21 and oam[25] == 0x21 and oam[26] == 0x41, "RULES-12 empty box, right half turned")
	var g: PackedByteArray = draw.guest_oam
	check(g[7] == 96 + Pb3Draw.BOX_SHIFT and g[5] == 0x21, "RULES-12 the second Solbrain has his own boxes")
	o.hero_state = 0x0D
	draw.after_step(s.gear)
	check(draw.oam[4] == SolSprites.HIDDEN, "RULES-12 no boxes in state $0D")
	s.leave()
