extends SceneTree
## RULES-14 (C-3, GAP-16, GAP-50) -- with two heroes a thing of the level goes
## for the nearer living one that can be hurt, and holds that choice for half
## a second.  With one hero nothing changes: the pools have no `aim` at all.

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
	return s


func run() -> void:
	rule()
	alone()
	pb2_pool()
	sol_pool()
	print("%d of %d aim checks failed" % [failed, checks])
	quit(1 if failed else 0)


## The choice itself.
func rule() -> void:
	var a := Pb3Aim.new(4)
	var both := Pb3Aim.ALIVE | Pb3Aim.OPEN
	a.heroes = [[0, 0, both, true], [100, 0, both, false]]
	check(a.nearest(30, 0) == 0, "nearer is the host")
	check(a.nearest(70, 0) == 1, "nearer is the guest")
	check(a.nearest(50, 0) == 0, "a tie goes to the host")
	check(a.nearest(60, -10) == 1, "distance is across plus down")
	a.heroes[1][2] = Pb3Aim.ALIVE
	check(a.nearest(90, 0) == 0, "a blinking hero is passed over for one who can be hurt")
	a.heroes[0][2] = Pb3Aim.ALIVE
	check(a.nearest(90, 0) == 1, "with both blinking the nearer one")
	a.heroes[0][2] = 0
	a.heroes[1][2] = both
	check(a.nearest(0, 0) == 1, "a dead hero is never chosen")
	a.heroes[1][2] = 0
	check(a.nearest(0, 0) == -1, "nobody alive: the pool asks its own hero")
	# Holding the choice: half a second, then the nearer one again.
	a.heroes = [[0, 0, both, true], [100, 0, both, false]]
	check(a.target(2, 0x30, 90, 0) == 1, "first look picks the guest")
	var held := true
	for f in range(Pb3Aim.HOLD - 1):
		held = held and a.target(2, 0x30, 10, 0) == 1
	check(held, "the choice is held for HOLD - 1 more steps")
	check(a.target(2, 0x30, 10, 0) == 0, "and then looked at again")
	check(a.target(2, 0x31, 90, 0) == 1, "a new thing in the place looks at once")
	a.heroes[1][2] = 0
	check(a.target(2, 0x31, 90, 0) == 0, "a dead target is dropped at once")


## One hero: no aim anywhere, so every mind reads its own hero as before.
func alone() -> void:
	var s: Pb3Session = session([0], 0)
	check(s.two.foe_aim == null and s.two.host_pb2.foe_aim == null, "one Nova: no aim")
	s.leave()
	s = session([1], 63)
	check(s.two.foe_aim == null and s.two.host_sol.foe_aim == null, "one Solbrain: no aim")
	s.leave()


## A Power Blade 2 area with Nova at home and Solbrain as the guest.
func pb2_pool() -> void:
	var s: Pb3Session = session([0, 1], 0)
	var two: Pb3Pair = s.two
	var o: Pb2Objects = two.host_pb2
	check(two.foe_aim != null and o.foe_aim == two.foe_aim, "two heroes: the area has an aim")
	var y: int = two.world_of(0).y
	two.place_at(0, Vector2i(two.view_x() + 0x20, y))
	two.place_at(1, Vector2i(two.view_x() + 0xA0, y))
	two._mirror_them()
	var h: Array = two.foe_aim.heroes
	check(h.size() == 2 and bool(h[0][3]) and not bool(h[1][3]), "host listed first")
	check(int(h[1][0]) == 0xA0, "guest in screen pixels (%d)" % int(h[1][0]))
	var n := 10
	var t: PackedByteArray = o.slots[n]
	t[Pb2Objects.F_TYPE] = 0x30
	t[Pb2Objects.F_XHI] = 0
	t[Pb2Objects.F_YHI] = 0
	t[Pb2Objects.F_X] = 0x80
	t[Pb2Objects.F_Y] = o.slots[0][Pb2Objects.F_Y]
	check(o.hero_is_left(t), "outside a turn: the host, to the left")
	o._aim_at(n, t)
	check(o._ax() == 0xA0 and not o.hero_is_left(t), "in its turn: the nearer guest, to the right")
	check(o.facing_hero(t)[1] == 0x20, "and its distance is the guest's")
	o.aim_x = -1
	# He walks off; the thing keeps after him for the rest of the half second.
	two.place_at(1, Vector2i(two.view_x() + 0xF0, y))
	two._mirror_them()
	for f in range(Pb3Aim.HOLD - 1):
		o._aim_at(n, t)
	check(o._ax() == 0xF0, "held on the guest for half a second")
	o._aim_at(n, t)
	check(o.aim_x == -1 and o._ax() == o.slots[0][Pb2Objects.F_X], "then back to the nearer host")
	o.aim_x = -1
	# A blinking host is passed over for the guest who can be hurt.
	two.things[0].slots[0][Pb2Objects.F_STUN] = 0x20
	two._mirror_them()
	o.foe_aim.forget(n)
	o._aim_at(n, t)
	check(o._ax() == 0xF0, "the host is blinking: the guest")
	o.aim_x = -1
	two.things[0].slots[0][Pb2Objects.F_STUN] = 0
	s.leave()


## A Solbrain stage with Solbrain at home and Nova as the guest.
func sol_pool() -> void:
	var s: Pb3Session = session([1, 0], 63)
	var two: Pb3Pair = s.two
	var o: SolObjects = two.host_sol
	check(two.foe_aim != null and o.foe_aim == two.foe_aim, "two heroes: the stage has an aim")
	two._mirror_them()
	var h: Array = two.foe_aim.heroes
	check(o.shot_aim != null and o.shot_aim.heroes == h, "shots share the list")
	check(int(h[0][0]) == two.sol[0].x and int(h[0][1]) == two.sol[0].y, "host in his own sixteenths")
	var w: Vector2i = two.world_of(1)
	check(absi((int(h[1][0]) >> 4) - w.x) <= 1, "guest in the stage's sixteenths")
	var host_x: int = o.hero_x
	var slot := 3
	o.id[slot] = 0x21
	# Put the thing just beside the guest and far from the host.
	two.foe_aim.heroes = [[0x1000, 0x800, Pb3Aim.ALIVE | Pb3Aim.OPEN, true],
			[0x3000, 0x800, Pb3Aim.ALIVE | Pb3Aim.OPEN, false]]
	o.x[slot] = 0x3100
	o.y[slot] = 0x800
	check(o.aim_on(slot) and o.hero_x == 0x3000, "in its turn $80:$81 is the guest's")
	o.carry = 1
	o.far_x(slot)
	check(o.z94 < 0x80, "and the guest is to its left")
	o.aim_off()
	check(o.hero_x == host_x, "after its turn the host's again")
	o.x[slot] = 0x1100
	o.foe_aim.forget(slot)
	check(not o.aim_on(slot) and o.hero_x == host_x, "beside the host nothing changes")
	o.aim_off()
	# Shots of the second pool ($B2E9) keep their own choices.
	o.shot_aim.heroes = two.foe_aim.heroes
	o.s_kind[5] = 0x8A
	o.s_x[5] = 0x2F00
	o.s_y[5] = 0x800
	check(o.shot_aim_on(5) and o.hero_x == 0x3000, "a shot near the guest leans to him")
	o.aim_off()
	check(o.hero_x == host_x, "and the host is back after it")
	s.leave()
