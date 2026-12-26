extends RefCounted
class_name Pb3Gear

## Э5.5 -- the bar, and everything on it from the start.  RULES-2 (2026-12-25)
## gave each player his own bar; the shared-bar reading below is history.
##
## Three things had to be decided and each is named here rather than buried.
##
## **The bar is Power Blade's, and it is Power Blade's own class.**  Only one
## of the two games keeps a bar at all ($A0 with $9E behind it), so there was
## nothing to reconcile: the other game simply joins it.  Nothing about the
## wearing is rewritten -- each player is given a `Pb2Status` of his own and
## it does the whole of $CDB8 for him.  What is *his* stays his: the fraction
## a suit wears away at ($85:$86) belongs to the suit and two suits do not
## share it.  What is shared is the two numbers the cells live in, copied into
## each player before he is stepped and copied back out after, in the order
## the players come.  A second player therefore finds the bar as the first
## left it, which is what a shared bar means.
##
## **Everything is on it from the start.**  $D259 walks only the suits $56
## says he owns; here $56 is every one of them, so the ring is the whole five
## and plain Nova, which never had a bit, is still in it.  Solbrain's eight
## are not found by picking up letters either: the menu names them straight
## out of the same table $92CD reads ($8xxx `combos` and `weapon_of`), so what
## a player ends up holding is a satellite the cartridge could itself have
## given him, and not a new kind of thing.
##
## **What a Solbrain gun costs.**  Its own game charges it nothing by the
## picture: the satellite is not worn down, it is shot down.  $9347 gives it
## sixteen of life and whatever reaches it takes that off.  Sixteen is also
## how many cells the Power Blade bar holds (`cap_energy`), so a hit on the
## satellite costs one cell, one for one, and no number has to be invented
## between the two scales.  When the bar is dry each of them ends the way his
## own game ends him: $D312 takes the suit off, and $9347 without the life is
## how the satellite is taken away.
##
## `work/re/pb3_gear.md` has the reading behind it.

const PB2 := Pb3Pair.PB2
const SOL := Pb3Pair.SOL

## $D259's ring: plain Nova and the four he can own.
const SUITS := 5
## $92CD's eight combinations, which are the eight satellites.
const GUNS := 8

## Pad bits, the same in both games.
const START := 0x10
const UP := 0x08
const DOWN := 0x04

## Per player: which game he is, and the `Pb2Status` that does his wearing.
var who: Array[int] = []
var st: Array = []
## Which of the eight a Solbrain player is holding, one to eight; nought is
## none at all.
var gun: Array[int] = []
## Whether his side of the menu is open, and the pad as it stood last picture.
var open: Array[bool] = []
var last_pad: Array[int] = []

## RULES-2 (E-2, принято по рекомендации 2026-12-25) -- the bar is no longer
## shared.  Each player's $A0 and $9E are simply the ones in his own
## `Pb2Status`, so one player in a suit cannot drink the energy the other
## needs.  `energy` and `tanks` here are kept as names for the first player's
## bar, which is what a solo run and the older tools mean by them.
var energy: int:
	get:
		return (st[0] as Pb2Status).energy if not st.is_empty() else 0
	set(v):
		if not st.is_empty():
			(st[0] as Pb2Status).energy = v
var tanks: int:
	get:
		return (st[0] as Pb2Status).tanks if not st.is_empty() else 0
	set(v):
		if not st.is_empty():
			(st[0] as Pb2Status).tanks = v

## $D31D -- a change of suit empties what he has thrown.  One a player, put
## back by whoever keeps his table of things.
var clear_shots: Array[bool] = []

## RULES-3 (E-1, принято по рекомендации 2026-12-25; GAP-27) -- a PB3 rule,
## not a cartridge one: while a player away from his own game's level wears
## nothing (no suit, no gun), his bar creeps up one cell every `REGEN_PACE`
## pictures, but never past `REGEN_CAP`.  Above half only items fill it.  A
## hero on his own game's level keeps the cartridge's bar untouched.
const REGEN_PACE := 240                 # ~4 s at 60 pictures a second
const REGEN_CAP := 8                    # half of the sixteen cells
## Which game the level being played came from (`Pb3Pair.PB2`/`SOL`), set by
## the session; below nought outside a level, where nothing regrows.
var level_game := -1
var regen: Array[int] = []
## RULES-9 (table 4.3) -- what the Power Blade blade's three capsules give a
## Solbrain player: one more step of his fist's wave, up to three.  What a
## step does is `Pb3Pair.WAVE_*` (RULES-17, GAP-90).
const WAVE_CAP := 3
var wave: Array[int] = []

## RULES-15 (W-2, принято по рекомендации 2026-12-26; GAP-100) -- on a level
## of the other game a Solbrain gun is gear the way a suit is: it is not shot
## down.  A blow on the satellite costs cells of its owner's bar
## (`hurt_gun`), the gun wears the bar while held at suit 1's own pace
## ($CDB8's `drain` against `drain_reload`, a cell in ~8.5 s), and a dry bar
## switches it off instead of losing it.  B in his open menu switches it off
## and back on.  On his own game's level all of this stays the cartridge's:
## the satellite keeps its sixteen of life and a spent one is gone.
const PACE_GUN := 1                     # the suit whose pace a held gun wears
const PACE_BURST := 4                   # and the one a burning burst wears
## The gun B brings back, and the remainder of his gun's pace ($85:$86 of it).
var kept: Array[int] = []
var gun_wear: Array[int] = []
## RULES-16 (W-3, принято по рекомендации 2026-12-26; GAP-101) -- the doubled
## weapon kept for later.  The same combination a second time ($92CD) banks
## one charge instead of bursting at once, never more than `CHARGE_CAP`; A in
## his open menu fires it.  `fire` says he fired it this picture (the session
## starts the burst); `burning` is told back by the session while the burst
## and the safety after it last, and the gun wears at suit 4's pace then.
const CHARGE_CAP := 1
var charge: Array[int] = []
var fire: Array[bool] = []
var burning: Array[bool] = []

## Result for the whole session, including the last frame of a refill/change.
var playing := true
var menu_held := false

var _sat: Dictionary


func _init(kinds: Array, energy_: int = 16, tanks_: int = 0) -> void:
	_sat = Nes._load_json(Nes.DATA + "/sol/sat.json")
	for one in kinds:
		var k: int = one if one is int else (SOL if String(one) == "sol"
				else PB2)
		who.append(k)
		open.append(false)
		last_pad.append(0)
		clear_shots.append(false)
		regen.append(0)
		wave.append(0)
		gun.append(1 if k == SOL else 0)
		kept.append(1 if k == SOL else 0)
		charge.append(0)
		fire.append(false)
		burning.append(false)
		var s := Pb2Status.new()
		gun_wear.append(int(s.cfg["drain_reload"]))
		# $56 -- every suit at once, which is the whole of Э5.5 on this side.
		for m in s.cfg["own_mask"]:
			s.owned |= int(m)
		# The clock is the level's and not the gear's, and it is stopped by
		# leaving it nothing to count: $CA3A turns back the moment $52/$53
		# are both nought, which is where `Pb2Status` starts them.
		#
		# The other way of saying it -- the last stage's nought-th area,
		# which is how $CEEC is told a stage has no clock -- cannot be used
		# here, because $D0AC shuts the menu on exactly that triple, and a
		# bar that offers everything from the start is the whole of Э5.5.
		# The stand walks the menu out itself, and that is how it was found.
		s.energy = energy_
		s.tanks = tanks_
		st.append(s)


## One picture for each of them, in the order they come.  `hits` is what each
## newly pressed this picture, which is what $D0A6 and $D259 both read.
func step(hits: Array, active: Array = []) -> void:
	playing = true
	menu_held = false
	# Read all menus first. P2 opening a menu must freeze P1's wear this frame.
	for i in range(who.size()):
		var hit: int = int(hits[i]) if i < hits.size() else 0
		var s: Pb2Status = st[i]
		if who[i] == SOL:
			_gun_menu(i, hit, s)
			menu_held = menu_held or open[i]
		else:
			var ready: bool = s.step_menu(hit)
			menu_held = menu_held or not ready
	if menu_held:
		playing = false
	else:
		# RULES-2 -- each wears his own bar ($CDB8 on his own status); a
		# refill of either still holds the whole picture, as before.
		for i in range(who.size()):
			if who[i] != PB2:
				continue
			var s: Pb2Status = st[i]
			var wears: bool = active.is_empty() or bool(active[i])
			var ready: bool = s.step_play(wears)
			playing = playing and ready
		if playing:
			for i in range(who.size()):
				var alive: bool = active.is_empty() or bool(active[i])
				_wear_gun(i, alive)
				_regrow(i, alive)
	for i in range(who.size()):
		var s: Pb2Status = st[i]
		if s.clear_shots:
			clear_shots[i] = true
			s.clear_shots = false


## RULES-3 -- one picture of the slow refill.  Anything worn, being away
## from play, or a bar already at half stops the count from building.
func _regrow(i: int, alive: bool) -> void:
	var s: Pb2Status = st[i]
	if level_game < 0 or who[i] == level_game or not alive or pick(i) != 0 \
			or s.energy >= REGEN_CAP:
		regen[i] = 0
		return
	regen[i] += 1
	if regen[i] >= REGEN_PACE:
		regen[i] = 0
		s.energy += 1


## Whether this player is a Solbrain on a level of the other game, where
## RULES-15 and RULES-16 hold.  Outside a level (`level_game` below nought)
## nothing is foreign.
func foreign(i: int) -> bool:
	return who[i] == SOL and level_game >= 0 and level_game != SOL


## RULES-15 -- one picture of a held gun wearing its owner's bar, the way
## $CDB8 wears a suit: the pace is taken off the remainder, and when that runs
## under it is wound up again and a cell goes.  A burning burst (RULES-16)
## wears at suit 4's pace instead.
func _wear_gun(i: int, alive: bool) -> void:
	if not foreign(i) or gun[i] == 0 or not alive:
		return
	var s: Pb2Status = st[i]
	if s.energy != 0:
		var suit: int = PACE_BURST if burning[i] else PACE_GUN
		var v: int = gun_wear[i] - int(s.cfg["drain"][suit - 1])
		if v >= 0:
			gun_wear[i] = v
			return
		gun_wear[i] = int(s.cfg["drain_reload"])     # $D2ED
		s.energy -= 1
		if s.energy != 0:
			return
	_dry(i)


## $D2FD and $D312 for a gun: an empty bar drinks his own spare tank, and with
## none left the gun is switched off -- on a level of the other game it is
## kept, and B or a turn of the ring brings it back once there is a cell.
func _dry(i: int) -> void:
	var s: Pb2Status = st[i]
	if s.tanks != 0:
		s.tanks -= 1
		s.energy = int(s.cfg["refill_tank"])
		return
	if gun[i] != 0:
		kept[i] = gun[i]
	gun[i] = 0
	gun_wear[i] = int(s.cfg["drain_reload"])


## The Solbrain side of the menu.  There is no cartridge for it -- his game
## never had one -- so it is the Power Blade menu's own shape: START opens and
## shuts it, UP and DOWN walk the ring, and the ring is the eight.  RULES-15:
## B switches the gun off and back on (the ring itself is unchanged, so a
## turn of it from off brings back the gun he had and walks on from there).
## RULES-16: A fires a banked burst, if he holds a gun and a cell, and shuts
## the menu.
func _gun_menu(i: int, hit: int, s: Pb2Status) -> void:
	fire[i] = false
	if (hit & START) != 0:
		open[i] = not open[i]
		return
	if not open[i]:
		return
	if (hit & Pad.A) != 0:
		if charge[i] > 0 and gun[i] != 0 and s.energy != 0 and foreign(i):
			charge[i] -= 1
			fire[i] = true
			open[i] = false
		return
	if (hit & Pad.B) != 0:
		if gun[i] != 0:
			kept[i] = gun[i]
			gun[i] = 0
		else:
			gun[i] = maxi(kept[i], 1)
		return
	var g: int = gun[i] if gun[i] != 0 else maxi(kept[i], 1)
	if (hit & UP) != 0:
		gun[i] = 1 if g >= GUNS else g + 1
	elif (hit & DOWN) != 0:
		gun[i] = GUNS if g <= 1 else g - 1


## RULES-16 -- the same combination a second time, banked rather than burst.
func bank(i: int) -> void:
	if who[i] == SOL:
		charge[i] = mini(charge[i] + 1, CHARGE_CAP)


## $9347 -- something reached his satellite and took `n` off its sixteen.  The
## bar is the sixteen, so it is the bar that pays.  What is left of the blow
## once the bar is empty is dropped, the way a suit that has already come off
## is not taken off twice.
func hurt_gun(i: int, n: int) -> void:
	if who[i] != SOL or gun[i] == 0 or n <= 0:
		return
	var s: Pb2Status = st[i]
	var took: int = mini(n, s.energy)
	s.energy -= took
	if s.energy != 0:
		return
	_dry(i)                                 # RULES-15: off, not lost


## Which suit a Power Blade player is wearing, and which gun a Solbrain one is
## holding.  Nought either way is none.
func pick(i: int) -> int:
	if who[i] == SOL:
		return gun[i]
	return (st[i] as Pb2Status).suit


## Put the chosen gun into a pool of things, as $92CD's own two numbers: which
## of the eight combinations it was, and what that combination gives.  A gun of
## nought takes the satellite away instead, which is $9347 without the life.
func arm(pool: SolObjects, i: int) -> void:
	if who[i] != SOL or pool == null:
		return
	var at: int = gun[i] - 1
	if at < 0:
		SolSat.lose(pool)               # $9359 and $A4FD, his own game's door
		return
	pool.mind[SolObjects.SAT] = at
	pool.id[SolObjects.SAT] = int(_sat["weapon_of"][at])
	pool.life[SolObjects.SAT] = 0x10


## Whether his side of the menu is open.  For a Power Blade player that is
## $4D; for a Solbrain one it is the same thing kept here.
func menu_open(i: int) -> bool:
	if who[i] == SOL:
		return open[i]
	return (st[i] as Pb2Status).menu != 0
