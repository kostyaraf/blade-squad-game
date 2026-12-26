extends SceneTree
## RULES-4 / T-3 (GAP-NS2-01, принято по рекомендации А): at the end of s19
## the stage's script lifts its hero off the top of the screen ($9FC4 ->
## $A026) and waits for him to be gone ($83 < $21) before the stage clears.
## Nova alone used to stand there for ever ($58 stayed $12).  Now she goes
## up with the same lift, leaves the screen at its top, and the stage clears.
## Played from the record docs/qa/playthrough/s19-nova (ordinary presses).

const RECORD := "res://../docs/qa/playthrough/s19-nova/replay.json"


func _initialize() -> void:
	var r: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
			ProjectSettings.globalize_path(RECORD)))
	var kinds: Array = []
	for h in r.heroes:
		kinds.append(int(h))
	var s := Pb3Session.new(kinds)
	s.at = int(r.entry)
	s.enter()
	var steps: Array = r.steps.duplicate()
	steps.append([200, 0])
	var t := 0
	var failed := 0
	var lift_start := -1
	var top := 999
	var gone_seen := false
	var cleared := -1
	var last58 := 0
	for part in steps:
		for _n in range(int(part[0])):
			var pads: Array = []
			for k in range(1, part.size()):
				pads.append(int(part[k]))
			var ev: String = s.advance(s.tick, pads)
			t += 1
			if s.two == null:
				if s.message.begins_with("STAGE CLEAR"):
					cleared = t
				break
			if s.two.gone[0]:
				gone_seen = true
			last58 = s.two.host_script.g(0x58)
			if s.two.host_script.lifting and lift_start < 0:
				lift_start = s.two.screen_of(0).y
			if lift_start >= 0 and not s.two.lifted[0]:
				top = mini(top, s.two.screen_of(0).y)
			if ev != "playing" and ev != "":
				pass
		if cleared >= 0 or s.two == null:
			break
	if lift_start < 0:
		failed += 1
		print("FAIL: the ending's lift never ran")
	elif top > lift_start - 100 or top > 40:
		failed += 1
		print("FAIL: Nova was not carried up: from ", lift_start, " to ", top)
	if gone_seen:
		failed += 1
		print("FAIL: Nova was lost on the way")
	if cleared < 0:
		failed += 1
		print("FAIL: no STAGE CLEAR, the script stopped at $58=", last58)
	print("pb3_sol_ending_lift: ", failed, " failed (lift from ", lift_start,
			" to ", top, ", clear at ", cleared, ")")
	quit(1 if failed > 0 else 0)
