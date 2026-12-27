extends SceneTree
## GAP-121 / GAP-130 (RULES-18): on a Power Blade 2 area Solbrain draws his
## head in when down is held in a jump, crawls while crouched where he cannot
## stand, and does not straighten up there.  Where he can stand, and on his
## own stages, his crouch stays the cartridge's ($9C7D: he keeps his place).
##
## p2.6 (Power Blade 2 stage 3, area 7): at x 512-543 a pillar hangs from the
## ceiling over a 32-pixel block, and the 32-pixel gap between them is where
## Nova walks through.  He fits it standing, but before the rule got into it
## from the floor on one jump timing out of thirty (his head met the hanging
## part); with down held in the jump he gets in and walks out the far side.

const PB2_GAP_RIGHT := 543

func _area(n: String) -> int:
	var recs: Array = Pb3List.records()
	for k in range(recs.size()):
		if Pb3List.say(recs[k]) == n:
			return k
	return -1

## p2.6 with the hero alone, standing on the floor at `x` (the view is walked
## there one step at a time so it scrolls as in play).
func _p26_at(x: int) -> Pb3Session:
	var s := Pb3Session.new([1])
	s.at = _area("p2.6")
	s.enter()
	var t: Pb3Pair = s.two
	s.advance(s.tick, [0])
	for n in range(200):
		var gx: int = mini(x, t.view_x() + 180)
		t.place_at(0, Vector2i(gx, 128))
		s.advance(s.tick, [0])
		if gx == x and n > 60:
			break
	t.place_at(0, Vector2i(x, 128))
	for _k in range(4):
		s.advance(s.tick, [0])
	return s

## From the floor at x 492: A for 20 pictures, `down` from the 3rd picture to
## the 41st (down with a fresh A on the ground is Nova's slide; he is on the
## block by the 39th), right from picture 14 on.  Answers the farthest x.
func _jump(down: int) -> Dictionary:
	var s := _p26_at(492)
	var t: Pb3Pair = s.two
	var far := 0
	var in_gap := false
	for k in range(160):
		var p := 0x80 if k < 20 else 0
		if k >= 3 and k <= 41:
			p |= down
		if k >= 14:
			p |= 0x01
		var ev: String = s.advance(s.tick, [p])
		var w: Vector2i = t.world_of(0)
		far = maxi(far, w.x)
		in_gap = in_gap or (w.x >= 516 and w.x <= 540 and w.y == 96)
		if ev != "playing":
			break
	return {"far": far, "in_gap": in_gap}

func _initialize() -> void:
	var failed := 0

	# 1. Into the gap and out the other side, down held in the jump.
	var tucked := _jump(0x04)
	if not tucked["in_gap"] or tucked["far"] <= PB2_GAP_RIGHT + 4:
		print("FAIL: tucked jump did not get through: ", tucked)
		failed += 1
	# ... and the same jump without down does not (his head meets the pillar).
	var upright := _jump(0)
	if upright["far"] > PB2_GAP_RIGHT:
		print("FAIL: the same jump standing got through: ", upright)
		failed += 1

	# 2. Where he cannot stand.  No Power Blade 2 map has a passage lower than
	# 24 and higher than 20 (they come in 16 and 32; the p0.4 ledge over the
	# lift leaves 27, where he may stand as before), so the ceiling here is a
	# platform box laid over the p2.6 floor 22 pixels above his feet -- the
	# same kind of box a moving platform hands him every picture.
	var s4 := _p26_at(300)
	var p4: Pb3Pair = s4.two
	var h4: SolPlayer = p4.sol[0]
	var feet: int = h4.y + SolPlayer.FOOT_DY
	h4.bridge_solids = [[h4.x - (40 << 4), h4.x + (40 << 4),
			feet - (40 << 4), feet - (22 << 4)]]
	h4.state = SolPlayer.ST_GROUND          # his own step let go of down
	p4._sol_crawl(h4, true, 0)
	if h4.state != SolPlayer.ST_CROUCH:
		print("FAIL: stood up under a 22-pixel ceiling")
		failed += 1
	# ... and there left or right crawls, SOL_CRAWL sixteenths a picture.
	var x0: int = h4.x
	for _k in range(16):
		p4._sol_crawl(h4, true, Pad.LEFT)
	if h4.x != x0 - 16 * Pb3Pair.SOL_CRAWL or not h4.face_left:
		print("FAIL: crawl under the ceiling: ", h4.x - x0, " sixteenths in 16 pictures")
		failed += 1
	# In the open (p2.6 floor) he straightens up as before.
	var s5 := _p26_at(300)
	var h5: SolPlayer = s5.two.sol[0]
	h5.state = SolPlayer.ST_GROUND
	s5.two._sol_crawl(h5, true, 0)
	if h5.state != SolPlayer.ST_GROUND:
		print("FAIL: could not stand up in the open")
		failed += 1

	# 3. In the open a PB2 crouch is still the cartridge's: on the p2.6 floor,
	# down+right for 30 pictures, he keeps his place.
	var s8 := _p26_at(300)
	var h8: SolPlayer = s8.two.sol[0]
	for _k in range(10):
		s8.advance(s8.tick, [0x04])
	var ox: int = h8.x
	for _k in range(30):
		s8.advance(s8.tick, [0x05])
	if h8.state != SolPlayer.ST_CROUCH or h8.x != ox:
		print("FAIL: crawled in the open: state ", h8.state, " dx ", h8.x - ox)
		failed += 1

	# 4. His own stage: crouched, right held, he keeps his place (s0.0), and
	# down in a jump changes nothing there.
	var s7 := Pb3Session.new([1])
	s7.at = _area("s0.0")
	s7.enter()
	var p7: Pb3Pair = s7.two
	for _k in range(120):
		s7.advance(s7.tick, [0])
	for _k in range(10):
		s7.advance(s7.tick, [0x04])
	var h7: SolPlayer = p7.sol[0]
	var sx: int = h7.x
	var st: int = h7.state
	for _k in range(30):
		s7.advance(s7.tick, [0x05])
	if st != SolPlayer.ST_CROUCH or h7.state != SolPlayer.ST_CROUCH or h7.x != sx:
		print("FAIL: on his own stage the crouch moved: state ", st, "/", h7.state,
				" dx ", h7.x - sx)
		failed += 1
	s7.advance(s7.tick, [0x80])
	for _k in range(10):
		s7.advance(s7.tick, [0x84])
		if h7.bridge_low:
			print("FAIL: head drawn in on his own stage")
			failed += 1
			break

	print("pb3_sol_pb2_crawl: ", failed, " failed")
	quit(1 if failed > 0 else 0)
