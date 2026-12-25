extends RefCounted
class_name Pb3Aim

## RULES-14 (C-3, GAP-16, GAP-50) -- whom a thing of the level is after.
##
## Neither cartridge ever had a second hero: every mind of both games asks
## where *the* hero is ($0508/$04C6 in Power Blade 2, $80:$83 in Solbrain).
## With two heroes the answer is the nearest one that is alive, and among
## those one that can still be hurt; the choice is held for half a second
## (`HOLD` steps) so that a thing does not twitch between the two.
##
## One of these belongs to a pool only while two heroes share the level; a
## pool without one asks about its own hero exactly as the cartridge does, so
## a game played alone never reaches this file.
##
## Places are whatever units the pool keeps its things in (screen pixels for
## Power Blade 2, sixteenths of the stage for Solbrain): the pair writes the
## heroes in those units, so the distance is the pool's own.

## Half a second of steps.
const HOLD := 30
## `heroes` entry flags.
const ALIVE := 1
const OPEN := 2          ## alive and not blinking after a blow

## One entry a hero, `[x, y, flags, is_host]`.  The host is the level's own
## hero (the row at $0400 / the pool's `hero`), and a pool reads him live
## instead of from here.
var heroes: Array = []

var _who := PackedInt32Array()
var _left := PackedInt32Array()
var _kind := PackedInt32Array()


func _init(slots: int) -> void:
	_who.resize(slots)
	_left.resize(slots)
	_kind.resize(slots)
	for n in range(slots):
		_who[n] = -1
		_kind[n] = -1


## Forget whatever slot `n` was after (a new thing stands in it).
func forget(n: int) -> void:
	_who[n] = -1
	_kind[n] = -1
	_left[n] = 0


## Which entry of `heroes` slot `n` (a thing of type `kind` standing at
## `x`,`y`) is after this step, or -1 when nobody is (then the pool asks its
## own hero, as the cartridge does).
func target(n: int, kind: int, x: int, y: int) -> int:
	var w: int = _who[n]
	var stale: bool = _kind[n] != kind or w < 0 or w >= heroes.size() \
			or (int(heroes[w][2]) & ALIVE) == 0
	if not stale:
		_left[n] -= 1
		if _left[n] > 0:
			return w
	w = nearest(x, y)
	_who[n] = w
	_kind[n] = kind
	_left[n] = HOLD
	return w


## GAP-50 -- nearest by |dx| + |dy| in the pool's own units; among the
## living, one that can be hurt beats one that cannot; a tie goes to the
## earlier entry (the pair lists the host first).
func nearest(x: int, y: int) -> int:
	var best := -1
	var best_d := 0
	var best_open := false
	for k in range(heroes.size()):
		var h: Array = heroes[k]
		var f: int = int(h[2])
		if (f & ALIVE) == 0:
			continue
		var open: bool = (f & OPEN) != 0
		var d: int = absi(int(h[0]) - x) + absi(int(h[1]) - y)
		if best >= 0:
			if best_open and not open:
				continue
			if open == best_open and d >= best_d:
				continue
		best = k
		best_d = d
		best_open = open
	return best
