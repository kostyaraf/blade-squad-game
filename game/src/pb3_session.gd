extends Pb3List
class_name Pb3Session

## PB3's live lifecycle. Cartridge transitions are described in
## work/re/pb3_session.md; input and rendering stay outside this object.
var tick := 0
var previous: Array[int] = [0, 0]
var message := ""
var armed: Array[int] = []
## RULES-13 (C-1, T-2) -- the pair's lives besides the ones being played, one
## count for both ($071C in Solbrain, $9F in Power Blade 2: a new game puts two
## there, `SolPanels.one("tries")`).  A door keeps it; only the list resets it.
var lives := 0
## Per player: pictures left before a fallen one comes back beside his partner,
## -1 while he is up.  At nought he waits for a life and a partner on his feet.
var back_in: Array[int] = []
## C-1 "через ~3 с": three seconds of sixty pictures.  PB3's own rule, not a
## number of either cartridge.
const RETURN_WAIT := 180
## RULES-16 -- a fired burst is burning for this player: from A in his menu
## until he is out of the burst ($97D4) and the safety after it has run out.
var burst_live: Array[bool] = []


func _init(heroes: Array) -> void:
	super(heroes)


func leave() -> void:
	if two != null:
		two.release()
	super.leave()


func enter(flow: bool = true) -> bool:
	if not super.enter(flow):
		return false
	gear = Pb3Gear.new(kinds)
	prepare()
	message = ""
	lives = SolPanels.one("tries")
	back_in.fill(-1)
	return true


func prepare() -> void:
	two.live_session = true
	two.gear = gear
	gear.level_game = two.game
	if two.game == Pb3Pair.SOL:
		two.host_fade = SolFade.new()
		two.host_fade.table = PackedByteArray(two.solv.palette)
		two.host_fade.out = PackedByteArray(two.solv.palette)
		two.host_fade.at_pace(6) # $F8AD, the native stage palette clock.
	if two.game == Pb3Pair.PB2 and two.pb2v.vertical:
		var level: Pb2AsSol = two.solv
		if not level.continuous_vertical:
			level.continuous_vertical = true
			for i in range(two.who.size()):
				if two.who[i] == Pb3Pair.SOL:
					var h: SolPlayer = two.sol[i]
					h.y = (level.hero_y((h.y + SolPlayer.FOOT_DY) >> 4) << 4) + (h.y & 15) - SolPlayer.FOOT_DY
	armed.clear()
	burst_live.clear()
	for _hero in kinds:
		armed.append(-1)
		burst_live.append(false)
	if back_in.size() != kinds.size():
		back_in.clear()
		for _hero in kinds:
			back_in.append(-1)
	for i in range(two.who.size()):
		if two.who[i] == Pb3Pair.PB2:
			# $D05D: live heroes start with health and an active sprite slot.
			# The old pilot supplied life externally, hiding this omission.
			if two.game == Pb3Pair.SOL:
				two.things[i].terrain_strike = two._break_sol_terrain
			two.things[i].slots[0][Pb2Objects.F_TYPE] = 1
			two.things[i].slots[0][Pb2Objects.F_LIFE] = 0x10
			if i != two.host:
				if two.game == Pb3Pair.PB2:
					two.guest_row[i][Pb2Objects.F_LIFE] = 0x10
				else:
					two.guest_sol[i].suit = 0x10
		elif i != two.host:
			two.sol[i].pool = two.guest_pool[i]
			# RULES-16 -- on a Power Blade level $92CD banks the doubled
			# weapon for his menu instead of bursting at once.
			if two.guest_pool[i] != null:
				two.guest_pool[i].bank_burst = gear.foreign(i)
	if two.game == Pb3Pair.PB2 and two.host >= 0:
		# The host menu, pickups and native turn share one status, not two clocks.
		var status: Pb2Status = gear.st[two.host]
		for field in ["time_hi", "time_lo", "warn", "out_of_time", "clock",
				"mode", "refill_life", "refill_energy"]:
			status.set(field, two.host_status.get(field))
		two.host_status = status
		two.host_pb2.status = status
		two.turn_pb2.status = status
		two.turn_pb2.external_status = true
	two._mirror_them()
	_sync_gear()


## A future authoritative server can feed the same ordered input frames.
## Reject gaps and duplicates before mutating anything.
func advance(frame: int, words: Array) -> String:
	if frame != tick or two == null or words.size() != kinds.size():
		return "rejected"
	for word in words:
		if not word is int or word < 0 or word > 255:
			return "rejected"
	var hits: Array = []
	for i in range(words.size()):
		hits.append(int(words[i]) & ~previous[i])
		previous[i] = int(words[i])
	tick += 1
	if two.turn_pb2 != null and two.turn_pb2.external_status:
		two.turn_pb2.status_context()
	var active: Array = []
	for i in range(kinds.size()):
		active.append(not two.gone[i])
	var lent: Array[int] = _lend_life()
	_spend_tanks(hits)
	gear.step(hits, active)
	_return_life(lent)
	_sync_gear()
	# A menu freezes both players, including the final suit-change frame.
	if gear.menu_held:
		two.ended = Pb2Turn.HELD
		two.latch_input(words)
		return "playing"
	two.force_hold = not gear.playing
	if two.turn_pb2 != null:
		two.turn_pb2.external_play = gear.playing
	var play_words: Array = []
	for i in range(words.size()):
		var word: int = int(words[i]) & ~(Pad.START | Pad.SELECT)
		if gear.fire[i]:
			word &= ~Pad.A              # RULES-16 -- the A was the menu's
			_fire_burst(i)
		play_words.append(word)
	var owner: Pb2Status = _bar_of_level()
	var was_energy: int = two.host_status.energy if owner != null else 0
	var was_tanks: int = two.host_status.tanks if owner != null else 0
	# RULES-13 -- $88BA, a Power Blade boss's extra life, lands in the level's
	# status; it is the pair's.
	var was_lives: int = two.host_status.lives if two.host_status != null else 0
	two.step(play_words)
	if two.host_status != null and two.host_status.lives > was_lives:
		two.lives_won += two.host_status.lives - was_lives
		two.host_status.lives = was_lives
	_gun_after()
	if owner != null:
		# With nobody of Power Blade hosting, the level's status stands for
		# the first player's bar (`_sync_gear`).  RULES-9: capsules now go
		# straight to whoever touched them (`Pb3Pair._pb2_take`), so only
		# what the native turn itself changed (suit power spent) is carried
		# back, as a difference -- a full copy would undo the pickup.
		owner.energy = clampi(owner.energy + two.host_status.energy
				- was_energy, 0, int(owner.cfg["cap_energy"]))
		owner.tanks += two.host_status.tanks - was_tanks
	return resolve()


## RULES-16 (W-3) -- the banked burst fired from his menu: what $92CD does
## when a combination doubles the gun he holds ($92F7..$9307: the satellite's
## sixteen back, the noise, state $0D and $05AB at $7F), done now.  Only a
## Solbrain on his feet, in the air or ducking, not hurt, holding a satellite
## and not waiting for one; otherwise the charge goes back and nothing burns.
func _fire_burst(i: int) -> void:
	var h: SolPlayer = two.sol[i]
	var pool: SolObjects = two.guest_pool[i] if i < two.guest_pool.size() \
			else null
	if pool == null or two.gone[i] or h.state > SolPlayer.ST_CROUCH \
			or h.hurt != 0 or pool.born_wait != 0 \
			or pool.id[SolObjects.SAT] == 0 \
			or (pool.id[SolObjects.SAT] & 0x80) != 0:
		gear.bank(i)
		return
	pool.life[SolObjects.SAT] = 0x10                    # $92F7
	SolSound.want_noise = 0x1D                          # $92FC -- $F1
	h.state = SolPlayer.ST_BURST                        # $9302
	h.burst = 0x7F                                      # $9307
	pool.hero_state = h.state
	pool.z5ab = h.burst
	burst_live[i] = true
	gear.burning[i] = true


## RULES-15/16 -- after the level's picture: a charge his letters banked goes
## to the gear, a satellite his letters gave becomes the gun he holds, and the
## burst is told whether it still burns.
func _gun_after() -> void:
	for i in range(two.who.size()):
		if not gear.foreign(i) or i >= two.guest_pool.size():
			continue
		var pool: SolObjects = two.guest_pool[i]
		if pool == null:
			continue
		while pool.banked > 0:
			pool.banked -= 1
			gear.bank(i)
		if pool.made != 0:
			gear.gun[i] = pool.made
			armed[i] = pool.made
			pool.made = 0
		if burst_live[i]:
			var h: SolPlayer = two.sol[i]
			if h.state != SolPlayer.ST_BURST and h.hurt == 0:
				burst_live[i] = false
		gear.burning[i] = burst_live[i]


## RULES-9 -- a Power Blade player whose health the level's own turn does not
## lend his status ($049A into `Pb2Status.life`, `Pb2Turn.status_context`)
## has it lent here, so that a refill he picked up pours into his own body.
func _lend_life() -> Array[int]:
	var out: Array[int] = []
	for i in range(kinds.size()):
		if two.who[i] != Pb3Pair.PB2 or two.gone[i]:
			continue
		if i == two.host and two.turn_pb2 != null:
			continue
		(gear.st[i] as Pb2Status).life = \
				two.things[i].slots[0][Pb2Objects.F_LIFE]
		out.append(i)
	return out


func _return_life(lent: Array[int]) -> void:
	for i in lent:
		var body: PackedByteArray = two.things[i].slots[0]
		var hp: int = (gear.st[i] as Pb2Status).life
		if body[Pb2Objects.F_LIFE] != hp:
			body[Pb2Objects.F_LIFE] = hp
			two.refresh_mirror(i)


## RULES-9 (table 4.3) -- SELECT drinks a spare health tank ($EE5D), for each
## player his own: a Power Blade hero refills the way his game does, a
## Solbrain hero is made whole at once (his game never had tanks).
func _spend_tanks(hits: Array) -> void:
	for i in range(kinds.size()):
		if (int(hits[i]) & Pad.SELECT) == 0 or two.gone[i]:
			continue
		var st: Pb2Status = gear.st[i]
		if two.who[i] == Pb3Pair.PB2:
			if st.mode == Pb2Status.PLAY and st.menu == 0:
				st.spend_life_tank()
			continue
		var full: int = SolPanels.one("suit_full")
		var p: SolPlayer = two.sol[i]
		if st.life_tanks != 0 and p.suit < full:
			st.life_tanks -= 1
			p.suit = full
			two.refresh_mirror(i)


## Consume the actual outcome once, rather than continuing a finished room.
func resolve() -> String:
	if two == null:
		return "list"
	for i in range(two.who.size()):
		if two.who[i] == Pb3Pair.PB2:
			if two.things[i].slots[0][Pb2Objects.F_LIFE] == 0:
				two.gone[i] = true
		else:
			# $97A7: suit zero is still a living, unarmoured hero.
			if two.sol[i].state == 0x0E:
				two.gone[i] = true
	if two.host_status != null and two.host_status.out_of_time:
		two.gone.fill(true)
	lives = mini(0xFF, lives + two.lives_won)
	two.lives_won = 0
	if not two.alive():
		if lives > 0:
			return _respawn()
		message = "TEAM DOWN - CHOOSE A LEVEL TO RETRY"
		leave()
		return "list"
	_bring_back()
	var out: Array = two.gone.duplicate()
	var event: String = _move_on()
	if event == "changed":
		_after_door(out)
	return event


## RULES-13 (C-1) -- a fallen player comes back beside his partner after
## RETURN_WAIT pictures, for one of the pair's lives, with half his health.
## With no life left he waits; a try bought later brings him back.
func _bring_back() -> void:
	for i in range(kinds.size()):
		if not two.gone[i]:
			back_in[i] = -1
			continue
		if back_in[i] < 0:
			back_in[i] = RETURN_WAIT
		if back_in[i] > 0:
			back_in[i] -= 1
			continue
		if lives <= 0:
			continue
		for mate in range(kinds.size()):
			if mate != i and two.can_take_back(mate):
				lives -= 1
				two.revive(i, mate, two.full_health(i) >> 1)
				back_in[i] = -1
				break


## RULES-13 (GAP-110) -- through a door a fallen player does not wait out his
## three seconds: he comes in with the others for a life of the pair, with
## half his health; with no life left he stays out of the new room as well.
func _after_door(out: Array) -> void:
	for i in range(kinds.size()):
		if not bool(out[i]):
			continue
		if lives > 0:
			lives -= 1
			two.set_health(i, two.full_health(i) >> 1)
			back_in[i] = -1
		else:
			two.knock_out(i)


## RULES-13 (T-2, section 4.7) -- nobody left standing and a life left: the
## pair begins the room again, everybody whole, for one life.  A Power Blade
## area is opened again at its own entrance with its clock wound up ($D063);
## a Solbrain stage is raised again from its own record, which is where the
## cartridge puts a spent try ($97A7 -> mode $1D, the stage named in $55).
## The rest of what a door keeps (bars, tanks, purse, capsules taken) is kept.
func _respawn() -> String:
	lives -= 1
	back_in.fill(-1)
	if two.hyb >= 0:
		return _raise_segment(two.hyb_seg, "respawn")
	if two.game == Pb3Pair.PB2:
		var world: Pb2Objects = two.host_pb2
		var ev: String = _travel(Pb3Pair.PB2, two.stage, two.area,
				world.phase, world.boss, true, false)
		return "respawn" if ev == "changed" else ev
	var ev2: String = _travel(Pb3Pair.SOL, two.stage, 0, 0, 0, false, false)
	return "respawn" if ev2 == "changed" else ev2


## Where the room goes from here when somebody is still standing.
func _move_on() -> String:
	if two.hyb >= 0:
		return _hybrid_resolve()
	if two.game == Pb3Pair.PB2:
		var world: Pb2Objects = two.host_pb2
		if two.ended == Pb2Turn.NEXT_AREA:
			if world.beat and two.stage == Pb2Objects.BOSS_STAGE:
				return _cleared()
			return _travel(Pb3Pair.PB2,
					Pb2Objects.BOSS_STAGE if world.boss != 0 else two.stage,
					world.area, world.phase, world.boss)
		if two.ended == Pb2Turn.INTERLUDE:
			return _travel(Pb3Pair.PB2, two.stage, world.area,
					world.phase, world.boss, true)
	else:
		# $CAA0 / $ACB1 name the destination in $55. The free-level
		# mode uses an immediate transition instead of the solo cutscene.
		var mode: int = two.host_script.g(0x02)
		if mode == SolFlow.DOOR or mode == 0x40:
			return _travel(Pb3Pair.SOL, two.host_sol.stage, 0)
		if mode == SolFlow.CLEAR or mode == SolFlow.END_PAY:
			return _cleared()
	return "playing"


## A hybrid segment ends wherever its own game would leave the level: a
## Power Blade door to the next area, a Solbrain door, or a beaten stage.
## The next segment is raised the way a door raises a level; after the last
## one the hybrid level is cleared.
func _hybrid_resolve() -> String:
	var done := false
	if two.game == Pb3Pair.PB2:
		done = two.ended == Pb2Turn.NEXT_AREA or two.ended == Pb2Turn.INTERLUDE
	else:
		var mode: int = two.host_script.g(0x02)
		done = mode == SolFlow.DOOR or mode == 0x40 or mode == SolFlow.CLEAR \
				or mode == SolFlow.END_PAY
	if not done:
		return "playing"
	var seg: int = two.hyb_seg + 1
	if seg >= Pb3Pair.hybrid_segments(two.hyb):
		return _cleared()
	return _raise_segment(seg, "changed")


## One segment of a hybrid level raised the way a door raises a level.
func _raise_segment(seg: int, event: String) -> String:
	var level: int = two.hyb
	var old_world: Pb2Objects = two.host_pb2
	var purse: int = two.purse()
	var kept: Dictionary = _keep() if event == "changed" else {}
	two.release()
	two = Pb3Pair.new(Pb3Pair.HYB, level, seg, kinds)
	two.begin(entry_spots(), true)
	two.set_purse(purse)
	if old_world != null and two.host_pb2 != null:
		two.host_pb2.got = old_world.got
		two.host_pb2.drop_clock = old_world.drop_clock
	if two.host_pb2 != null:
		two.host_status.restart_time(two.came, 0)
	_wake_menu()
	prepare()
	_carry(kept)
	return event


## HYB-04 -- a Power Blade door leaves $27 at 4 (leaving) in the gear's
## status, and only a Power Blade area writes it back.  Into a Solbrain stage
## nothing would, and the suit menu ($D25F, mode PLAY only) stayed shut for
## Nova for the rest of the level.
func _wake_menu() -> void:
	if two.game != Pb3Pair.SOL:
		return
	for st in gear.st:
		if (st as Pb2Status).mode < Pb2Status.REFILL_LIFE:
			(st as Pb2Status).mode = Pb2Status.PLAY


func _cleared() -> String:
	message = "STAGE CLEAR - CHOOSE A LEVEL"
	leave()
	return "list"


func _travel(game: int, stage: int, area: int, phase: int = 0,
		boss: int = 0, restart_clock: bool = false, carry: bool = true) -> String:
	var rec: Array = [game, stage, area]
	var index: int = records().find(rec)
	if index < 0:
		message = "INVALID LEVEL TRANSITION"
		leave()
		return "list"
	var came: int = two.came
	var old_clock: Pb2Status = two.host_status
	# ITM-02 -- $2B:$2C (the capsules already taken) and $98 (which drop the
	# next death gives) belong to the game, not to the area: a door keeps them
	# and only a new game ($86C5) or the end of it ($D06C) wipes them.
	var old_world: Pb2Objects = two.host_pb2
	# RULES-10 (GAP-80) -- the pair's purse goes through the door with them.
	var purse: int = two.purse()
	var kept: Dictionary = _keep() if carry else {}
	two.release()
	two = Pb3Pair.new(game, stage, area, kinds)
	two.came = came if game == Pb3Pair.PB2 else stage
	two.begin(entry_spots(), true)
	two.set_purse(purse)
	if old_world != null and two.host_pb2 != null:
		# Set before the first picture: that is when the screen's things
		# come out (`fill`) and ask `got` whether they are still there.
		two.host_pb2.got = old_world.got
		two.host_pb2.drop_clock = old_world.drop_clock
	if two.host_pb2 != null:
		two.host_pb2.phase = phase
		two.host_pb2.boss = boss
		if restart_clock or old_clock == null:
			two.host_status.restart_time(two.came, phase)
		else:
			# $CE45 is not called by ordinary doors, including boss entrances.
			for field in ["time_hi", "time_lo", "warn", "out_of_time", "clock"]:
				two.host_status.set(field, old_clock.get(field))
	_wake_menu()
	at = index
	came_from = index
	prepare()
	_carry(kept)
	return "changed"


## RULES-1 (T-1, GAP-13: принято по рекомендации 2026-12-25) -- a door is not
## a new game.  Both cartridges keep the hero's health ($049A Power Blade,
## $05C5 Solbrain suit), the Solbrain score $05FD and the letters $05C4 in RAM
## across a door; the port raised a fresh pair for every room and so gave
## everyone full health again.  Each hero keeps his own scale (sixteen /
## eight).  Only a start from the list (`enter`) and a new try of the room
## (`_respawn`, everybody whole) begin full.  Energy bars and tanks
## (RULES-2/3/15) already live in `gear`, the purse in `purse()`: a door does
## not rebuild either.  A hero who is down when the door opens is not carried
## here: `_after_door` decides how he comes in (RULES-13, GAP-110).
func _keep() -> Dictionary:
	var life: Array = []
	var pools: Array = []
	for i in range(two.who.size()):
		if two.gone[i]:
			life.append(-1)
		elif two.who[i] == Pb3Pair.PB2:
			life.append(int(two.things[i].slots[0][Pb2Objects.F_LIFE]))
		else:
			life.append(int(two.sol[i].suit))
		var pool: SolObjects = _sol_pool(i)
		pools.append([pool.score, pool.letters] if pool != null else null)
	return {"life": life, "pools": pools}


func _carry(kept: Dictionary) -> void:
	if kept.is_empty():
		return
	for i in range(two.who.size()):
		var v: int = int(kept["life"][i])
		if v >= 0 and not two.gone[i]:
			two.set_health(i, v)
		var was = kept["pools"][i]
		var pool: SolObjects = _sol_pool(i)
		if was != null and pool != null:
			pool.score = int(was[0])
			pool.letters = int(was[1])


## The Solbrain objects that hold player `i`'s own score and letters: the
## level's on a Solbrain level he hosts, his own pool as a guest.
func _sol_pool(i: int) -> SolObjects:
	if two.who[i] != Pb3Pair.SOL:
		return null
	if i == two.host:
		return two.host_sol
	return two.guest_pool[i] if i < two.guest_pool.size() else null


func _sync_gear() -> void:
	for i in range(two.who.size()):
		if two.who[i] == Pb3Pair.SOL:
			if armed[i] != gear.gun[i]:
				gear.arm(two.host_sol if i == two.host
						else two.guest_pool[i], i)
				armed[i] = gear.gun[i]
			continue
		var status: Pb2Status = gear.st[i]
		var pool: Pb2Objects = two.things[i]
		two.pb2[i].suit = status.suit
		pool.suit = status.suit
		pool.power = status.power_level
		pool.second = status.second_blade
		pool.extra = status.extra_shot
		if gear.clear_shots[i]:
			for k in range(1, Pb2Objects.FIRST_LIVE):
				pool.clear(k)
			gear.clear_shots[i] = false

	var owner: Pb2Status = _bar_of_level()
	if owner != null:
		two.host_status.energy = owner.energy
		two.host_status.tanks = owner.tanks


## RULES-2 -- whose bar the level's own status has to follow.  A Power Blade
## host's status *is* his bar (`prepare`), so nothing is copied; an area with
## no Nova in it keeps a status of its own, and its capsules feed player one.
func _bar_of_level() -> Pb2Status:
	if two.host_status == null or gear.st.has(two.host_status):
		return null
	return gear.st[0]
