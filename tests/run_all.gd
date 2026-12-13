extends SceneTree
## Headless tests for BatLab.
## Run:  /Applications/Godot.app/Contents/MacOS/Godot --headless --path ~/Projects/BatLab -s res://tests/run_all.gd

const T = preload("res://scripts/tuning.gd")
const Ball = preload("res://scripts/sim/ball.gd")
const Bat = preload("res://scripts/sim/bat.gd")
const HitTest = preload("res://scripts/sim/hit_test.gd")
const ShotMath = preload("res://scripts/sim/shot_math.gd")
const Rules = preload("res://scripts/sim/rules.gd")
const Rally = preload("res://scripts/sim/rally.gd")
const Opponent = preload("res://scripts/sim/opponent.gd")
const CamMath = preload("res://scripts/sim/camera_math.gd")
const CamRig = preload("res://scripts/sim/camera_rig.gd")
const Gestures = preload("res://scripts/sim/gestures.gd")

const P := Rally.PLAYER
const O := Rally.OPP
const LAND_Y := T.TABLE_TOP_Y + T.BALL_RADIUS

var _passed := 0
var _failed := 0


func _init() -> void:
	_test_swipe_scale()
	_test_shot_targets()
	_test_time_and_speed()
	_test_shot_grid()
	_test_bounce()
	_test_net_side_and_out()
	_test_spin_in_flight()
	_test_spin_at_the_bounce()
	_test_sidespin()
	_test_spin_from_the_player()
	_test_meeting_spin()
	_test_gestures()
	_test_hit_test()
	_test_bat_height()
	_test_bat_placement_and_swipe()
	_test_bat_hold_mode()
	_test_serve()
	_test_spin_serve()
	_test_scoring()
	_test_point_rules()
	_test_lets_volleys_and_double_hits()
	_test_camera_math()
	_test_camera_rig()
	_test_opponent_returns()
	_test_opponent_choices()
	_test_opponent_mistakes()
	_test_opponent_movement()
	_test_opponent_serves()
	_test_opponent_steering()
	_test_full_matches()
	print("")
	print("RESULT: %d passed, %d failed, %d total" % [_passed, _failed, _passed + _failed])
	quit(1 if _failed > 0 else 0)


func check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		_passed += 1
		print("PASS  ", name)
	else:
		_failed += 1
		print("FAIL  ", name, ("   -> " + detail) if detail != "" else "")


func near(a: float, b: float, tol: float = 0.001) -> bool:
	return absf(a - b) <= tol


## A ball at "from" already launched with this shot.
func _ball(from: Vector3, velocity: Vector3, spin: Vector2 = Vector2.ZERO, target = null, dir: float = 1.0):
	var b = Ball.new()
	b.pos = from
	b.launch(velocity, spin, target, dir)
	return b


## Step a ball until something happens. Returns {"ev", "t", "apex", "max_x", "min_x"}.
func _fly(b, max_seconds: float = 10.0, dt: float = T.FIXED_DT) -> Dictionary:
	var out := {"ev": Ball.EV_NONE, "t": 0.0, "apex": b.pos.y, "max_x": b.pos.x, "min_x": b.pos.x}
	for i in range(int(max_seconds / dt)):
		var ev: int = b.step(dt)
		out["t"] += dt
		out["apex"] = maxf(out["apex"], b.pos.y)
		out["max_x"] = maxf(out["max_x"], b.pos.x)
		out["min_x"] = minf(out["min_x"], b.pos.x)
		if ev != Ball.EV_NONE:
			out["ev"] = ev
			break
	return out


# ---------------------------------------------------------------- swipe scaling

func _test_swipe_scale() -> void:
	check("swipe scale k = 6 at the net (z = 0)", near(ShotMath.swipe_scale(0.0), 6.0))
	check("swipe scale k = 3.5 at z = -3", near(ShotMath.swipe_scale(-3.0), 3.5))
	check("swipe scale k = 1 at z = -6", near(ShotMath.swipe_scale(-6.0), 1.0))
	check("swipe scale k stays 1 further back (z = -7.5)", near(ShotMath.swipe_scale(-7.5), 1.0))
	var same_swipe := Vector3(0.0, 0.0, 0.6)
	var m_net := ShotMath.swipe_strength(ShotMath.scaled_swipe(same_swipe, -0.6))
	var m_deep := ShotMath.swipe_strength(ShotMath.scaled_swipe(same_swipe, -6.0))
	check("same swipe is stronger from deep than at the net", m_deep > m_net * 4.0,
		"net %f deep %f" % [m_net, m_deep])


# ---------------------------------------------------------------- shot targets

func _test_shot_targets() -> void:
	# Soft: a still bat gives a short straight block.
	var soft := ShotMath.aim_target(Vector3(0.5, 3.0, -4.0), Vector3.ZERO, 0.0, 0.5)
	check("soft shot: lands at depth 0.5, straight ahead", near(soft.z, 0.5) and near(soft.x, 0.5), str(soft))
	check("soft shot: target height is table top + ball radius", near(soft.y, LAND_Y))
	var soft_shot := ShotMath.player_shot(Vector3(0.5, 3.0, -4.0), -4.0, Vector3.ZERO)
	check("soft shot: m = 0, not marked hard", near(soft_shot["m"], 0.0) and soft_shot["hard"] == false)

	# Full: a big forward swipe from deep.
	var full := ShotMath.player_shot(Vector3(0.0, 3.0, -6.0), -6.0, Vector3(0.0, 0.0, 1.4))
	check("full shot: m = 1", near(full["m"], 1.0))
	check("full shot: lands at depth 4.275", near(full["target"].z, 4.275), str(full["target"]))
	check("full shot: straight", near(full["target"].x, 0.0))
	check("full shot: marked hard", full["hard"] == true)

	# Half strength: depth follows lerp(near, far, m^p) with p = 1.2 at CONTROL 0.5; near = lerp(0.5, 2.5, m).
	var hit := Vector3(0.0, 3.0, -6.0)
	var half := ShotMath.aim_target(hit, Vector3(0.0, 0.0, 0.5), 0.5, 0.5)
	var want_half := lerpf(1.5, 4.275, pow(0.5, 1.2))
	check("half shot: depth matches the formula (%.3f)" % want_half, near(half.z, want_half), str(half.z))
	var low_ctrl := ShotMath.aim_target(hit, Vector3(0.0, 0.0, 0.5), 0.5, 0.0)
	var high_ctrl := ShotMath.aim_target(hit, Vector3(0.0, 0.0, 0.5), 0.5, 1.0)
	check("CONTROL changes the depth curve (p 0.7 .. 1.7)",
		near(low_ctrl.z, lerpf(1.5, 4.275, pow(0.5, 0.7))) and near(high_ctrl.z, lerpf(1.5, 4.275, pow(0.5, 1.7))))
	check("a small forward swipe from deep still reaches its nearest depth (z = near)",
		near(ShotMath.aim_target(hit, Vector3(0.0, 0.0, 0.1), 0.1, 0.5).z, lerpf(0.5, 2.5, 0.1)))

	# Swipe scaling feeds the shot: same swipe at the net is 6x weaker.
	var at_net := ShotMath.player_shot(Vector3(0.0, 3.0, 0.0), 0.0, Vector3(0.0, 0.0, 0.6))
	check("swipe at the net is divided by 6", near(at_net["m"], 0.1), str(at_net["m"]))

	# Backspin shots cannot be dropped as short: near = lerp(2, 3, m).
	check("backspin: the softest shot lands at depth 2.0 instead of 0.5",
		near(ShotMath.aim_target(Vector3(0.0, 3.0, -4.0), Vector3.ZERO, 0.0, 0.5, true).z, 2.0))
	check("backspin: half swipe uses near = 2.5",
		near(ShotMath.aim_target(hit, Vector3(0.0, 0.0, 0.5), 0.5, 0.5, true).z, lerpf(2.5, 4.275, pow(0.5, 1.2))))

	# Angled: the aim line is never flatter than slope 1.4 (35.5 degrees off straight).
	var near_net := Vector3(0.0, 3.0, -1.0)
	var half_diag := ShotMath.aim_target(near_net, Vector3(0.3536, 0.0, 0.3536), 0.5, 1.0)
	var angle := rad_to_deg(atan2(half_diag.x - near_net.x, half_diag.z - near_net.z))
	check("angled shot: a 45 degree swipe is limited to 35.5 degrees", near(angle, 35.54, 0.05) and half_diag.x < 2.375, str(angle))
	var diag := ShotMath.aim_target(near_net, Vector3(0.71, 0.0, 0.71), 1.0, 1.0)
	check("angled full swipe at CONTROL 1: shortened to land exactly on the side line (x = 2.375)",
		near(diag.x, 2.375, 0.001) and diag.z > 0.0 and diag.z < 4.275, str(diag))
	var diag_low := ShotMath.aim_target(near_net, Vector3(0.71, 0.0, 0.71), 1.0, 0.0)
	check("angled shot at CONTROL 0: overshoots the side line by 15% and is out",
		diag_low.x > T.TABLE_HALF_WIDTH and near(Vector2(diag_low.x, diag_low.z + 1.0).length(),
			Vector2(2.375, 2.375 * 1.4).length() * 1.15, 0.01), str(diag_low))
	var mirrored := ShotMath.aim_target(near_net, Vector3(-0.71, 0.0, 0.71), 1.0, 1.0)
	check("angled shot: mirrored to the other side", near(mirrored.x, -diag.x) and near(mirrored.z, diag.z))
	var gentle := ShotMath.aim_target(near_net, Vector3(0.2, 0.0, 0.98), 1.0, 0.5)
	check("a gently angled swipe follows its own line (slope 4.9)",
		near((gentle.z - near_net.z) / (gentle.x - near_net.x), 4.9, 0.01) and gentle.x < 2.375, str(gentle))

	# Sideways and backward swipes aim to the side they point at, at the steepest allowed angle.
	var sideways := ShotMath.aim_target(Vector3(0.0, 3.0, -1.0), Vector3(0.5, 0.0, 0.0), 0.5, 1.0)
	check("sideways-only swipe: treated like the steepest allowed angle (35.5 degrees) towards the swipe's side",
		sideways.is_equal_approx(half_diag), "%s vs %s" % [str(sideways), str(half_diag)])
	var backwards := ShotMath.aim_target(Vector3(0.0, 3.0, -1.0), Vector3(-0.3, 0.0, -0.4), 0.5, 1.0)
	check("backward swipe: still goes forward, towards the swipe's side", backwards.x < 0.0 and backwards.z > 0.0,
		str(backwards))

	# Edge help: a deep shot a little wide is pulled back to 2.375.
	var deep_wide := ShotMath.aim_target(Vector3(1.5, 3.0, -5.0), Vector3(0.0995, 0.0, 0.995), 1.0, 0.5)
	check("edge help: a deep shot heading for x = 2.43 is pulled in to 2.375",
		near(deep_wide.x, 2.375) and deep_wide.z > 4.2, str(deep_wide))

	# Wide = out: a diagonal swipe from deep misses the table.
	var wide := ShotMath.player_shot(Vector3(0.0, 3.0, -6.0), -6.0, Vector3(0.6, 0.0, 0.6))
	check("diagonal swipe from deep: target is beyond the side line", wide["target"].x > T.TABLE_HALF_WIDTH
		and not wide["on_table"], str(wide["target"]))
	var rally = Rally.new()
	rally.start_match(P)
	rally.ball.pos = Vector3(0.0, 3.0, -6.0)
	rally.launch(P, wide["velocity"], false, wide["spin"], wide["target"])
	var result := _run_until_point(rally)
	check("diagonal swipe from deep: is out, point to the opponent",
		result["winner"] == O and result["reason"] == Rally.Reason.OUT, str(result))


# ---------------------------------------------------------------- time and speed

func _test_time_and_speed() -> void:
	check("flight time: short shots clamp to 0.4 s", near(ShotMath.flight_time(1.0, 10.0), 0.4))
	check("flight time: long shots clamp to 2.5 s", near(ShotMath.flight_time(100.0, 10.0), 2.5))
	check("flight time: in between is distance / speed", near(ShotMath.flight_time(10.0, 10.0), 1.0))
	check("speed: m = 0 gives 10", near(ShotMath.shot_speed(0.0, 0.5), 10.0))
	check("speed: m = 1 gives 22.5 at BAT_SPEED 0.5", near(ShotMath.shot_speed(1.0, 0.5), 22.5))
	check("speed: top speed is 15 at BAT_SPEED 0 and 30 at BAT_SPEED 1",
		near(ShotMath.shot_speed(1.0, 0.0), 15.0) and near(ShotMath.shot_speed(1.0, 1.0), 30.0))
	check("speed: half swipe is half way (16.25)", near(ShotMath.shot_speed(0.5, 0.5), 16.25))
	var ok := true
	for i in range(21):
		var m := i / 20.0
		var s := ShotMath.shot_speed(m, 0.5)
		if s < 10.0 - 0.0001 or s > 22.5 + 0.0001:
			ok = false
	check("speed: always inside 10 .. max", ok)
	var shot := ShotMath.player_shot(Vector3(0.0, 3.0, -1.0), -1.0, Vector3.ZERO)
	check("a short block uses the 0.4 s minimum flight time", near(shot["time"], 0.4), str(shot["time"]))
	var from := Vector3(1.0, 3.0, -4.0)
	var to := Vector3(-1.0, 2.577, 3.0)
	var v := Ball.solve_velocity(from, to, 0.8)
	check("launch formula: v = (dx/T, dy/T + 4.9 T, dz/T)",
		near(v.x, -2.0 / 0.8) and near(v.y, (2.577 - 3.0) / 0.8 + 4.9 * 0.8) and near(v.z, 7.0 / 0.8), str(v))
	var end := from + v * 0.8 + 0.5 * Vector3(0.0, T.GRAVITY, 0.0) * 0.64
	check("launch formula reaches the target at time T", end.distance_to(to) < 0.0001)


# ---------------------------------------------------------------- grid of shots

func _test_shot_grid() -> void:
	var swipes := [
		Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 0.1), Vector3(0.0, 0.0, 0.4), Vector3(0.0, 0.0, 1.0),
		Vector3(0.0, 0.0, 3.0), Vector3(0.2, 0.0, 0.3), Vector3(-0.2, 0.0, 0.3), Vector3(0.5, 0.0, 0.9),
		Vector3(-0.5, 0.0, 0.9), Vector3(1.5, 0.0, 2.0), Vector3(-1.5, 0.0, 2.0), Vector3(0.6, 0.0, 0.0),
		Vector3(0.1, 0.0, -0.5), Vector3(0.05, 0.0, 0.05), Vector3(0.1, 0.0, 0.9), Vector3(-0.15, 0.0, 1.6),
	]
	# Spin asked for: none, topspin, sidespin either way, topspin with a little sidespin, backspin (alone and with sidespin).
	var spins := [Vector2(0.0, 0.0), Vector2(0.0, 1.0), Vector2(1.0, 0.0), Vector2(-1.0, 0.0), Vector2(0.2, 0.6),
		Vector2(0.0, -1.0), Vector2(-0.7, -1.0)]
	var count := 0
	var skipped_wide := 0
	var net_hits := 0
	var wrong_half := 0
	var worst := 0.0
	var not_cleared := 0
	var back_count := 0
	var back_bad := 0
	var back_pure := 0
	var back_pure_off := 0
	var back_normal := 0
	var back_short := 0
	var detail := ""
	var back_detail := ""
	for cx in [-2.4, -1.2, 0.0, 1.2, 2.4]:
		for cz in [-0.3, -0.7, -2.0, -4.0, -5.5, -7.4]:
			for cy in [1.8, 2.62, 3.0, 3.6, 5.0]:
				if cy < LAND_Y and absf(cz) <= T.TABLE_HALF_LENGTH:
					continue      # a ball cannot be below the table top while over the table
				for si in range(swipes.size()):
					for pi in range(spins.size()):
						if pi > 0 and (si + pi) % 3 != 0:
							continue      # spin shots: a third of the swipes each
						var contact := Vector3(cx, cy, cz)
						var bat_z := Bat.clamp_z(cz - 0.2)
						var shot := ShotMath.player_shot(contact, bat_z, swipes[si], spins[pi])
						if not shot["on_table"]:
							skipped_wide += 1
							continue
						var b = _ball(contact, shot["velocity"], shot["spin"], shot["target"])
						var res := _fly(b)
						if shot["spin"].y < 0.0:
							# Backspin floats: it is not pulled onto its mark, but the net search still covers it.
							back_count += 1
							var landed: bool = res["ev"] == Ball.EV_BOUNCE and b.last_bounce.z > 0.0
							if res["ev"] == Ball.EV_NET or (res["ev"] == Ball.EV_BOUNCE and b.last_bounce.z <= 0.0):
								back_bad += 1
								back_detail = "%s swipe %s spin %s" % [str(contact), str(swipes[si]), str(shot["spin"])]
							if shot["spin"].x == 0.0 and cy >= 2.6:
								back_pure += 1
								if not landed:
									back_pure_off += 1
									back_detail = "%s swipe %s spin %s" % [str(contact), str(swipes[si]), str(shot["spin"])]
							if cy >= 2.9 and cy <= 3.7 and shot["spin"].y < -0.3:
								back_normal += 1
								if landed and b.last_bounce.z < shot["target"].z - 0.01:
									back_short += 1
							continue
						count += 1
						if not shot["cleared"]:
							not_cleared += 1
						if res["ev"] == Ball.EV_NET:
							net_hits += 1
						elif res["ev"] != Ball.EV_BOUNCE or b.last_bounce.z <= 0.0:
							wrong_half += 1
							detail = "%s swipe %s spin %s -> ev %d" % [str(contact), str(swipes[si]), str(shot["spin"]), res["ev"]]
						else:
							var miss: float = b.last_bounce.distance_to(shot["target"])
							if miss > worst:
								worst = miss
								detail = "%s swipe %s spin %s" % [str(contact), str(swipes[si]), str(shot["spin"])]
	check("shot grid: %d on-table flat, topspin and sidespin shots tried (%d wide ones skipped)" % [count, skipped_wide],
		count > 1500)
	check("shot grid: the net-clearing search always finds a launch", not_cleared == 0, str(not_cleared))
	check("shot grid: no shot hits the net", net_hits == 0, "%d hit the net" % net_hits)
	check("shot grid: every shot lands on the opponent's half", wrong_half == 0, "%d did not; %s" % [wrong_half, detail])
	check("shot grid: every flat, topspin and sidespin shot lands within 0.05 of its target (worst %.4f)" % worst,
		worst <= 0.05, detail)
	check("shot grid: none of the %d backspin shots hits the net or lands on the hitter's half" % back_count,
		back_count > 200 and back_bad == 0, "%d bad; %s" % [back_bad, back_detail])
	check("shot grid: backspin without sidespin, hit at table height or above, always lands on the opponent's half (%d shots)" % back_pure,
		back_pure > 100 and back_pure_off == 0, "%d off; %s" % [back_pure_off, back_detail])
	check("shot grid: backspin hit at a normal height floats and drops short of the aimed spot (%d of %d)" % [back_short, back_normal],
		back_normal > 50 and back_short == back_normal)

	# The net search must actually be needed sometimes, and add time when it is.
	var low := ShotMath.player_shot(Vector3(0.0, 2.62, -0.7), -0.9, Vector3.ZERO)
	check("low ball near the net: flight time is raised to clear it",
		low["tries"] > 0 and low["final_time"] > low["time"],
		"tries %d time %f -> %f" % [low["tries"], low["time"], low["final_time"]])
	var probe = Ball.new()
	probe.pos = Vector3(0.0, 2.62, -0.7)
	probe.launch(Vector3.ZERO, Vector2.ZERO, low["target"], 1.0)
	var raw := Ball.solve_velocity(probe.pos, low["target"], low["time"])
	check("low ball near the net: the unadjusted launch would have hit the net",
		probe.flight_result(raw) == Ball.FLIGHT_NET)
	check("net check: a good launch is reported as over the net",
		probe.flight_result(low["velocity"]) == Ball.FLIGHT_OVER)
	check("net check: a launch off the side is reported as out",
		probe.flight_result(Vector3(12.0, 3.0, 0.5)) == Ball.FLIGHT_OUT)
	check("avoid loop: after clearing, it steps back so no more than 0.2 s is wasted",
		probe.flight_result(Ball.solve_velocity(probe.pos, low["target"], low["final_time"] - 0.2)) != Ball.FLIGHT_OVER,
		str(low["final_time"]))


# ---------------------------------------------------------------- bounce

func _test_bounce() -> void:
	var rally_v := Ball.bounce_velocity(Vector3(0.0, -10.0, 20.0), T.RALLY_E, T.RALLY_MU)
	check("rally bounce keeps 71% of vertical speed", near(rally_v.y, 10.0 * sqrt(0.5)) and near(rally_v.y, 7.071, 0.001),
		str(rally_v.y))
	var serve_v := Ball.bounce_velocity(Vector3(0.0, -10.0, 20.0), T.SERVE_E, T.SERVE_MU)
	check("serve bounce keeps 84% of vertical speed", near(serve_v.y, 8.3666, 0.001), str(serve_v.y))
	var grip := 2.5 * 0.25 * (1.0 + sqrt(0.5)) * 10.0
	check("friction, fast ball (flat speed above F): loses 0.4 * F, F = 2.5*mu*(1+sqrt(1-e))*|vy|",
		near(rally_v.z, 20.0 - 0.4 * grip), "%f vs %f" % [rally_v.z, 20.0 - 0.4 * grip])
	check("serve friction is lighter than rally friction", serve_v.z > rally_v.z and serve_v.z < 20.0)
	var slow := Ball.bounce_velocity(Vector3(3.0, -10.0, 4.0), T.RALLY_E, T.RALLY_MU)
	check("friction, slow ball (flat speed below F): keeps 60% of its flat speed",
		near(slow.x, 1.8) and near(slow.z, 2.4), str(slow))
	var edge_fast := Ball.bounce_velocity(Vector3(0.0, -10.0, grip + 0.01), T.RALLY_E, T.RALLY_MU)
	var edge_slow := Ball.bounce_velocity(Vector3(0.0, -10.0, grip - 0.01), T.RALLY_E, T.RALLY_MU)
	check("friction: the two branches meet at flat speed = F", near(edge_fast.z, edge_slow.z, 0.02),
		"%f vs %f" % [edge_fast.z, edge_slow.z])
	var diag := Ball.bounce_velocity(Vector3(12.0, -4.0, 16.0), T.RALLY_E, T.RALLY_MU)
	check("friction keeps the flat direction", near(diag.x / diag.z, 12.0 / 16.0, 0.0001) and diag.z > 0.0)

	# The same through the stepping ball: drop onto the table.
	var b = Ball.new()
	b.pos = Vector3(0.5, 4.0, -2.0)
	b.vel = Vector3(0.0, 0.0, 6.0)
	var ev: int = Ball.EV_NONE
	var before := Vector3.ZERO
	for i in range(2400):
		before = b.vel
		ev = b.step(T.FIXED_DT)
		if ev != Ball.EV_NONE:
			break
	check("dropped ball bounces on the table top", ev == Ball.EV_BOUNCE
		and near(b.last_bounce.y, LAND_Y), str(b.last_bounce))
	var impact := sqrt(2.0 * 9.8 * (4.0 - LAND_Y))
	check("stepping ball: bounce speed is 71% of impact speed", near(b.vel.y, impact * sqrt(0.5), 0.06),
		"%f vs %f" % [b.vel.y, impact * sqrt(0.5)])
	check("stepping ball: flat speed is lower after the bounce", b.vel.z < before.z and b.vel.z >= 0.0)
	var fall := Ball.new()
	fall.pos = Vector3(0.0, 5.0, 0.5)
	fall.step(0.5)
	check("gravity is -9.8: falls 1.225 in half a second", near(fall.pos.y, 5.0 - 1.225) and near(fall.vel.y, -4.9))


# ---------------------------------------------------------------- net, table sides, out

func _test_net_side_and_out() -> void:
	var net_top: float = T.TABLE_TOP_Y + T.NET_HEIGHT
	var b = Ball.new()
	b.pos = Vector3(0.3, 2.8, -1.0)
	b.vel = Vector3(1.0, 0.5, 12.0)
	var res := _fly(b, 2.0)
	check("a low ball hits the net", res["ev"] == Ball.EV_NET)
	check("net: the ball comes back on the hitter's side at half its forward speed, sideways speed unchanged",
		b.pos.z < 0.0 and near(b.vel.z, -6.0, 0.01) and near(b.vel.x, 1.0), str(b.vel))
	check("net: a ball that hits it square loses nearly all its vertical speed", absf(b.vel.y) < 0.15, str(b.vel.y))

	# Net cord: a ball caught while already over the top keeps going forward.
	var cord = Ball.new()
	cord.pos = Vector3(0.0, net_top + 0.07, 0.015)
	cord.vel = Vector3(0.0, -1.0, 8.0)
	var ev: int = cord.step(T.FIXED_DT)
	check("net cord: a ball grazing the top from past the middle is pushed on over the net",
		ev == Ball.EV_NET and cord.pos.z > 0.0 and near(cord.vel.z, 4.0, 0.01), "%d %s %s" % [ev, str(cord.pos), str(cord.vel)])
	var depth: float = maxf(T.BALL_RADIUS - absf(0.015 + 8.0 * T.FIXED_DT), 0.0) / T.BALL_RADIUS
	check("net: vertical speed becomes -0.5 * vy * (how deep in the net the ball is)",
		near(cord.vel.y, -0.5 * (-1.0 + T.GRAVITY * T.FIXED_DT) * depth, 0.001), str(cord.vel.y))

	var over = Ball.new()
	over.pos = Vector3(0.0, 3.4, -1.0)
	over.vel = Vector3(0.0, 1.0, 12.0)
	var crossed := false
	for i in range(120):
		if over.step(T.FIXED_DT) == Ball.EV_NET:
			break
		if over.pos.z > 0.2:
			crossed = true
			break
	check("a ball above the net passes over it", crossed and over.passed_net)
	var beside = Ball.new()
	beside.pos = Vector3(4.0, 2.8, -1.0)
	beside.vel = Vector3(0.0, 0.5, 12.0)
	var passed := false
	for i in range(120):
		if beside.step(T.FIXED_DT) == Ball.EV_NET:
			break
		if beside.pos.z > 0.2:
			passed = true
			break
	check("a ball outside the net's width passes beside it", passed)

	# Table side: the ball bounces off the edge of the slab like a mirror, and loses its spin.
	var side = Ball.new()
	side.pos = Vector3(3.0, T.TABLE_TOP_Y - 0.1, 1.0)
	side.launch(Vector3(-6.0, 0.0, 2.0), Vector2(0.8, 0.5), Vector3(0.0, LAND_Y, 3.0), 1.0)
	side.fresh = false
	side.dip_pending = false
	var side_res := _fly(side, 1.0)
	check("table side: a ball flying into the side of the table bounces straight back off it",
		side_res["ev"] == Ball.EV_SIDE and side.vel.x > 5.5 and near(side.vel.z, 2.0, 0.01) and side.pos.x > T.TABLE_HALF_WIDTH,
		"%d %s" % [side_res["ev"], str(side.vel)])
	check("table side: all spin is gone", side.spin == Vector2.ZERO)
	var end_on = Ball.new()
	end_on.pos = Vector3(0.0, T.TABLE_TOP_Y - 0.12, -5.5)
	end_on.vel = Vector3(0.0, 0.3, 8.0)
	var end_res := _fly(end_on, 1.0)
	check("table side: a ball too low to reach the top hits the end of the table and comes back",
		end_res["ev"] == Ball.EV_SIDE and end_on.vel.z < -7.0, "%d %s" % [end_res["ev"], str(end_on.vel)])

	# Floor and out.
	var miss = Ball.new()
	miss.pos = Vector3(3.5, 3.0, 2.0)
	miss.vel = Vector3.ZERO
	var miss_res := _fly(miss)
	check("a ball beside the table falls to the floor", miss_res["ev"] == Ball.EV_FLOOR and miss.at_rest)
	var far_side = Ball.new()
	far_side.pos = Vector3(9.0, 8.0, 0.0)
	far_side.vel = Vector3(30.0, 5.0, 0.0)
	var far_res := _fly(far_side)
	check("out: a ball more than 10 to the side is out", far_res["ev"] == Ball.EV_OUT and near(absf(far_side.pos.x), 10.0, 0.2))
	var far_end = Ball.new()
	far_end.pos = Vector3(0.0, 8.0, 12.0)
	far_end.vel = Vector3(0.0, 5.0, 30.0)
	var end_out := _fly(far_end)
	check("out: a ball more than 13 past the net is out", end_out["ev"] == Ball.EV_OUT and near(far_end.pos.z, 13.0, 0.2))


# ---------------------------------------------------------------- spin in flight

func _test_spin_in_flight() -> void:
	var from := Vector3(0.0, 3.0, -5.0)
	var target := Vector3(0.0, LAND_Y, 3.0)
	var v := Ball.solve_velocity(from, target, 0.8)
	var tiny := 0.0001

	# Topspin, first moment: faster and flatter.
	var top = _ball(from, v, Vector2(0.0, 1.0), target)
	top.step(tiny)
	check("topspin, first tick: flat speed x2 and upward speed x0.6 at full topspin",
		near(top.vel.z, v.z * 2.0, 0.001) and near(top.vel.y, v.y * 0.6, 0.01), str(top.vel))
	var half_top = _ball(from, v, Vector2(0.0, 0.5), target)
	half_top.step(tiny)
	check("topspin, first tick: half topspin gives x1.5 and x0.8",
		near(half_top.vel.z, v.z * 1.5, 0.001) and near(half_top.vel.y, v.y * 0.8, 0.01), str(half_top.vel))
	top.step(T.FIXED_DT)
	check("topspin: the first-tick change happens only once", near(top.vel.z, v.z * 2.0, 0.001))
	var falling = _ball(from, Vector3(0.0, -1.0, 9.0), Vector2(0.0, 1.0), null)
	falling.step(tiny)
	check("topspin: no speed-up for a ball launched downwards", near(falling.vel.z, 9.0, 0.001))

	# Topspin dip: lands on the target, sooner and lower than the same shot hit flat.
	var flat = _ball(from, v, Vector2.ZERO, target)
	var flat_res := _fly(flat)
	var dipper = _ball(from, v, Vector2(0.0, 1.0), target)
	var dip_res := _fly(dipper)
	check("flat shot: lands on its target after its planned time",
		flat_res["ev"] == Ball.EV_BOUNCE and flat.last_bounce.distance_to(target) < 0.01 and near(flat_res["t"], 0.8, 0.01))
	check("topspin dip: the ball still lands on its target", dip_res["ev"] == Ball.EV_BOUNCE
		and dipper.last_bounce.distance_to(target) < 0.02, str(dipper.last_bounce))
	check("topspin dip: it gets there sooner (%.2f s against %.2f s) and flies lower" % [dip_res["t"], flat_res["t"]],
		dip_res["t"] < flat_res["t"] * 0.75 and dip_res["apex"] < flat_res["apex"] - 0.1)
	# The dip happens once, at the top of the flight, and quickens by the stated share.
	var watch = _ball(from, v, Vector2(0.0, 1.0), target)
	var dipped_at := -1.0
	var t := 0.0
	var speed_before := 0.0
	var dist_before := 0.0
	for i in range(600):
		var pending: bool = watch.dip_pending
		if pending:
			speed_before = Vector2(watch.vel.x, watch.vel.z).length()
			dist_before = Vector2(target.x - watch.pos.x, target.z - watch.pos.z).length()
		watch.step(T.FIXED_DT)
		t += T.FIXED_DT
		if pending and not watch.dip_pending:
			dipped_at = t
			break
	var k := lerpf(0.8, 1.0, clampf((v.y * 1.0 - 1.0) / 6.0, 0.0, 1.0))
	var speed_after := Vector2(watch.vel.x, watch.vel.z).length()
	check("topspin dip: fires when the ball stops rising", dipped_at > 0.0 and watch.vel.y < 0.0, str(dipped_at))
	check("topspin dip: the rest of the flight takes (distance / speed) * lerp(1, k, topspin), k from the launch's upward speed",
		near(speed_after, speed_before / k, speed_before * 0.03), "%f vs %f (k %f)" % [speed_after, speed_before / k, k])
	var behind = _ball(Vector3(0.0, 3.2, 3.5), Vector3(0.0, 1.0, 4.0), Vector2(0.0, 1.0), target)
	behind.step(tiny)
	var vz_then: float = behind.vel.z
	_fly(behind, 0.3)
	check("topspin dip: skipped when the target is already behind the ball", not behind.dip_pending and near(behind.vel.z, vz_then, 0.001))

	# Backspin, first moment: slower and floatier.
	var back = _ball(from, v, Vector2(0.0, -1.0), target)
	back.step(tiny)
	check("backspin, first tick: flat speed x0.7 and vertical speed x1.3 at full backspin",
		near(back.vel.z, v.z * 0.7, 0.001) and near(back.vel.y, v.y * 1.3, 0.01), str(back.vel))
	var back_res := _fly(back)
	check("backspin: the ball hangs longer and drops short of the flat shot's mark",
		back_res["ev"] == Ball.EV_BOUNCE and back_res["t"] > flat_res["t"] and back.last_bounce.z < target.z - 0.3
		and back_res["apex"] > flat_res["apex"], "%s t %f" % [str(back.last_bounce), back_res["t"]])

	# Spin is steady in the air and fades only after the first bounce.
	var spinner = _ball(from, v, Vector2(0.0, -0.6), target)
	_fly(spinner, 0.3)
	check("spin does not fade before the first bounce", near(spinner.spin.y, -0.6))


# ---------------------------------------------------------------- spin at the bounce

## Two balls dropping onto the table with the same speed, one spinning, so their bounces can be compared.
func _bounce_pair(spin: Vector2, vel: Vector3) -> Array:
	var out: Array = []
	for s in [Vector2.ZERO, spin]:
		var b = Ball.new()
		b.pos = Vector3(0.0, LAND_Y + 0.2, -0.5 if vel.z > 0.0 else 0.5)
		b.launch(vel, s, null, 1.0 if vel.z > 0.0 else -1.0)
		b.fresh = false
		b.pos.z += 2.0 * signf(vel.z)
		for i in range(240):
			if b.step(0.0005) == Ball.EV_BOUNCE:
				break
		out.append(b)
	return out


func _test_spin_at_the_bounce() -> void:
	var drop := Vector3(0.0, -6.0, 9.0)
	var pair := _bounce_pair(Vector2(0.0, 1.0), drop)
	check("topspin, first bounce: flat speed x0.7 and upward speed x0.7 at full topspin (after the normal bounce)",
		near(pair[1].vel.z / pair[0].vel.z, 0.7, 0.001) and near(pair[1].vel.y / pair[0].vel.y, 0.7, 0.01),
		"%s vs %s" % [str(pair[1].vel), str(pair[0].vel)])
	pair = _bounce_pair(Vector2(0.0, 0.5), drop)
	check("topspin, first bounce: half topspin still takes flat speed x0.7, upward speed x0.85",
		near(pair[1].vel.z / pair[0].vel.z, 0.7, 0.001) and near(pair[1].vel.y / pair[0].vel.y, 0.85, 0.01))
	pair = _bounce_pair(Vector2(0.0, -1.0), drop)
	check("backspin, first bounce, ball going to +z: flat speed x0.2 and upward speed x0.8 at full backspin",
		near(pair[1].vel.z / pair[0].vel.z, 0.2, 0.001) and near(pair[1].vel.y / pair[0].vel.y, 0.8, 0.01),
		"%s vs %s" % [str(pair[1].vel), str(pair[0].vel)])
	pair = _bounce_pair(Vector2(0.0, -0.5), drop)
	check("backspin, first bounce: half backspin gives x0.6 and x0.9",
		near(pair[1].vel.z / pair[0].vel.z, 0.6, 0.001) and near(pair[1].vel.y / pair[0].vel.y, 0.9, 0.01))
	pair = _bounce_pair(Vector2(0.0, -1.0), Vector3(0.0, -6.0, -9.0))
	check("backspin, first bounce, ball going to -z: flat speed x-0.2 (it checks and comes back towards the net)",
		near(pair[1].vel.z / pair[0].vel.z, T.BACKSPIN_KEEP_TOWARDS_NEAR, 0.001) and pair[1].vel.z > 0.0, str(pair[1].vel))

	# Fading: x0.8 at each bounce, then x0.99 per 0.01 s, off below 0.01.
	var b = pair[1]
	check("spin is cut to 80% by the bounce", near(b.spin.y, -0.8, 0.005), str(b.spin))
	var fade = Ball.new()
	fade.pos = Vector3(5.0, 6.0, 2.0)
	fade.spin = Vector2(0.5, -0.8)
	fade.spin_fading = true
	for i in range(240):
		fade.step(T.FIXED_DT)
	check("after the bounce spin fades by 1% per hundredth of a second (0.99^100 after one second)",
		near(fade.spin.y, -0.8 * pow(0.99, 100.0), 0.002) and near(fade.spin.x, 0.5 * pow(0.99, 100.0), 0.002), str(fade.spin))
	var coarse = Ball.new()
	coarse.pos = Vector3(5.0, 6.0, 2.0)
	coarse.spin = Vector2(0.5, -0.8)
	coarse.spin_fading = true
	for i in range(100):
		coarse.step(0.01)
	check("fading does not depend on the step size (0.01 s steps give the same)", near(coarse.spin.y, fade.spin.y, 0.002))
	var tiny_spin = Ball.new()
	tiny_spin.pos = Vector3(5.0, 6.0, 2.0)
	tiny_spin.spin = Vector2(0.0101, 0.5)
	tiny_spin.spin_fading = true
	for i in range(24):
		tiny_spin.step(T.FIXED_DT)
	check("spin below 0.01 is switched off", tiny_spin.spin.x == 0.0 and tiny_spin.spin.y > 0.4, str(tiny_spin.spin))

	# Second bounce: no more spin kicks.
	var again = Ball.new()
	again.pos = Vector3(0.0, 3.2, -3.5)
	again.launch(Vector3(0.0, 0.0, 3.0), Vector2(0.0, 1.0), null, 1.0)
	again.fresh = false
	again.dip_pending = false
	var plain = Ball.new()
	plain.pos = Vector3(0.0, 3.2, -3.5)
	plain.launch(Vector3(0.0, 0.0, 3.0), Vector2.ZERO, null, 1.0)
	var first_ratio := 0.0
	var second_ratio := 0.0
	var bounces := 0
	for i in range(2400):
		var ev: int = again.step(T.FIXED_DT)
		plain.step(T.FIXED_DT)
		if ev == Ball.EV_BOUNCE:
			bounces += 1
			if bounces == 1:
				first_ratio = again.vel.z / plain.vel.z
				plain.vel = again.vel       # line them up again for the next bounce
				plain.pos = again.pos
			else:
				second_ratio = again.vel.z / plain.vel.z
				break
	check("the spin kick happens on the first bounce only", near(first_ratio, 0.7, 0.01) and near(second_ratio, 1.0, 0.01),
		"%f %f" % [first_ratio, second_ratio])


# ---------------------------------------------------------------- sidespin

func _test_sidespin() -> void:
	var from := Vector3(0.0, 3.0, -5.0)
	var target := Vector3(0.0, LAND_Y, 3.0)
	var time := 0.8
	var v := Ball.solve_velocity(from, target, time)
	var left = _ball(from, v, Vector2(1.0, 0.0), target)
	var res := _fly(left)
	var widest := 6.0 * (time * 0.5) * 0.5
	check("sidespin +1: swerves towards +x by S*H/2 = %.2f ft and never crosses to the other side" % widest,
		near(res["max_x"], widest, 0.02) and res["min_x"] > -0.01, "max %f min %f" % [res["max_x"], res["min_x"]])
	check("sidespin: the ball comes back and lands on its target", res["ev"] == Ball.EV_BOUNCE
		and left.last_bounce.distance_to(target) < 0.02, str(left.last_bounce))
	var right = _ball(from, v, Vector2(-0.5, 0.0), target)
	var res_r := _fly(right)
	check("sidespin -0.5: swerves half as far the other way and lands on target",
		near(res_r["min_x"], -widest * 0.5, 0.02) and right.last_bounce.distance_to(target) < 0.02,
		"min %f land %s" % [res_r["min_x"], str(right.last_bounce)])
	var mid = _ball(from, v, Vector2(1.0, 0.0), target)
	_fly(mid, time * 0.5)
	check("sidespin: half way there the ball is at its widest and moving straight", near(mid.pos.x, widest, 0.03)
		and near(mid.vel.x, 0.0, 0.1), "%f %f" % [mid.pos.x, mid.vel.x])
	var start = _ball(from, v, Vector2(1.0, 0.0), target)
	start.step(0.0001)
	check("sidespin: starts with 6 ft/s of sideways speed at full spin", near(start.vel.x, 6.0, 0.01), str(start.vel.x))

	# After the bounce the ball kicks the other way.
	var pair: Array = []
	for swerving in [false, true]:
		var pb = Ball.new()
		pb.pos = Vector3(0.0, LAND_Y + 0.2, 1.5)
		pb.launch(Vector3(-2.0, -6.0, 9.0), Vector2(1.0, 0.0) if swerving else Vector2.ZERO, null, 1.0)
		pb.fresh = false
		if swerving:
			pb.curve_state = Ball.CURVE_DONE     # as if its swerve had just finished
			pb.curve_x = 1.0
		for i in range(240):
			if pb.step(0.0005) == Ball.EV_BOUNCE:
				break
		pair.append(pb)
	check("sidespin bounce (no backspin): the whole velocity is cut to 80% (after the normal bounce)",
		near(pair[1].vel.z / pair[0].vel.z, 0.8, 0.002) and near(pair[1].vel.y / pair[0].vel.y, 0.8, 0.002)
		and near(pair[1].vel.x / pair[0].vel.x, 0.8, 0.01), "%s vs %s" % [str(pair[1].vel), str(pair[0].vel)])
	var vx0: float = left.vel.x
	for i in range(72):
		left.step(T.FIXED_DT)
	check("sidespin bounce: then it is pushed towards -x by 0.1 ft/s per tick (3 ft/s after 0.3 s)",
		near(left.vel.x - vx0, -3.0, 0.1), str(left.vel.x - vx0))
	for i in range(120):
		left.step(T.FIXED_DT)
	check("sidespin bounce: the push lasts 0.5 s at full spin (5 ft/s in all)", near(left.vel.x - vx0, -5.0, 0.15),
		str(left.vel.x - vx0))
	var half_push = _ball(from, v, Vector2(0.5, 0.0), target)
	_fly(half_push)
	var hx0: float = half_push.vel.x
	for i in range(240):
		half_push.step(T.FIXED_DT)
	check("sidespin bounce: half the spin gives a push half as long (0.25 s, 2.5 ft/s; spin is measured before the bounce cuts it)",
		near(half_push.vel.x - hx0, -2.5, 0.15), str(half_push.vel.x - hx0))

	# With backspin the kick is a fading one.
	var chop = _ball(from, v, Vector2(1.0, -0.5), target)
	var chop_res := _fly(chop)
	var cx0: float = chop.vel.x
	for i in range(480):
		chop.step(T.FIXED_DT)
		if chop.pos.y < LAND_Y + 0.001 and i > 10:
			break
	check("sidespin + backspin bounce: a fading kick towards -x (starts at 0.5 per tick, fades 7% per tick)",
		chop_res["ev"] == Ball.EV_BOUNCE and chop.vel.x - cx0 < -3.0 and chop.vel.x - cx0 > -0.5 * 0.93 / 0.07 - 0.2,
		str(chop.vel.x - cx0))

	# Cancelled swerves.
	var netted = _ball(Vector3(0.0, 2.8, -1.0), Vector3(0.0, 0.5, 12.0), Vector2(1.0, 0.0), target)
	_fly(netted, 1.0)
	var vx_after_net: float = netted.vel.x
	_fly(netted, 0.2)
	check("sidespin: the swerve stops when the ball hits the net", near(netted.vel.x, vx_after_net, 0.001))
	var with_top = _ball(from, v, Vector2(0.25, 0.8), target)
	var top_res := _fly(with_top)
	check("sidespin + topspin: the swerve starts again at the dip and the ball still lands on target",
		top_res["ev"] == Ball.EV_BOUNCE and with_top.last_bounce.distance_to(target) < 0.03, str(with_top.last_bounce))


# ---------------------------------------------------------------- how the player makes spin

func _test_spin_from_the_player() -> void:
	check("topspin comes by itself from the swipe: 0 up to m = 0.3, 0.5 at 0.65, 1 at m = 1",
		near(ShotMath.auto_topspin(0.2), 0.0) and near(ShotMath.auto_topspin(0.3), 0.0)
		and near(ShotMath.auto_topspin(0.65), 0.5) and near(ShotMath.auto_topspin(1.0), 1.0))
	check("stats: a stat of 0.8 lets 84% of the spin through (lerp(0.2, 1, stat))",
		near(ShotMath.stat_share(0.8), 0.84) and near(ShotMath.stat_share(1.0), 1.0))
	check("stats: a stat of 0 gives no spin at all", near(ShotMath.stat_share(0.0), 0.0))
	var s := ShotMath.apply_stats(Vector2(1.0, -1.0), false)
	check("stats are applied to both parts of the spin", near(s.x, 0.84) and near(s.y, -0.84), str(s))
	check("fixed stats: control 0.5, speed 0.5, serve power 0.5, the four spin stats 0.8",
		near(T.CONTROL, 0.5) and near(T.BAT_SPEED, 0.5) and near(T.SERVE_POWER, 0.5) and near(T.SPIN_STAT, 0.8)
		and near(T.TOPSPIN_STAT, 0.8) and near(T.CHOP_STAT, 0.8) and near(T.SERVE_SPIN_STAT, 0.8))

	# Spin lost to where the ball is hit.
	var comfy: float = T.TABLE_TOP_Y + 1.0
	var deep := Vector3(0.0, comfy, -5.0)
	check("attenuation: from deep at a comfortable height nothing is lost",
		ShotMath.attenuate(Vector2(0.0, 1.0), deep).is_equal_approx(Vector2(0.0, 1.0))
		and ShotMath.attenuate(Vector2(1.0, 0.0), deep).is_equal_approx(Vector2(1.0, 0.0)))
	var close := ShotMath.attenuate(Vector2(1.0, 0.0), Vector3(0.0, comfy, -1.0))
	check("attenuation: 1 ft from the net only (1 + 0.5) / 4.5 of the sidespin is left", near(close.x, 1.5 / 4.5), str(close))
	var close_top := ShotMath.attenuate(Vector2(0.0, 1.0), Vector3(0.0, comfy, -1.0))
	check("attenuation: 1 ft from the net only (1 + 0.5) / 2.25 of the topspin is left", near(close_top.y, 1.5 / 2.25), str(close_top))
	check("attenuation: sidespin of 0.3 or more removes all topspin",
		near(ShotMath.attenuate(Vector2(0.3, 1.0), deep).y, 0.0) and near(ShotMath.attenuate(Vector2(0.15, 1.0), deep).y, 0.5))
	check("attenuation: any sidespin cuts backspin to 40%", near(ShotMath.attenuate(Vector2(0.5, -1.0), deep).y, -0.4))
	check("attenuation: backspin is lost quickly on high balls (half a foot too high = none left)",
		near(ShotMath.attenuate(Vector2(0.0, -1.0), Vector3(0.0, comfy + 0.25, -5.0)).y, -0.5)
		and near(ShotMath.attenuate(Vector2(0.0, -1.0), Vector3(0.0, comfy + 0.5, -5.0)).y, 0.0))
	check("attenuation: backspin is not lost on low balls", near(ShotMath.attenuate(Vector2(0.0, -1.0), Vector3(0.0, 1.6, -5.0)).y, -1.0))
	check("attenuation: topspin fades on low balls (gone at 1 ft above the floor)",
		near(ShotMath.attenuate(Vector2(0.0, 1.0), Vector3(0.0, 1.0, -6.0)).y, 0.0)
		and near(ShotMath.attenuate(Vector2(0.0, 1.0), Vector3(0.0, (comfy + 1.0) * 0.5, -6.0)).y, 0.5))
	check("attenuation: topspin fades on high balls but never below 30%",
		near(ShotMath.attenuate(Vector2(0.0, 1.0), Vector3(0.0, (comfy + 4.5) * 0.5, -5.0)).y, 0.5)
		and near(ShotMath.attenuate(Vector2(0.0, 1.0), Vector3(0.0, 5.5, -5.0)).y, 0.3))

	# Through the whole player shot.
	var contact := Vector3(0.0, comfy, -5.5)
	var hard := ShotMath.player_shot(contact, -5.7, Vector3(0.0, 0.0, 0.65), Vector2(0.0, 0.5))
	check("player shot: asked-for topspin 0.5 arrives as 0.5 * 0.84", near(hard["spin"].y, 0.42, 0.001), str(hard["spin"]))
	var chop := ShotMath.player_shot(contact, -5.7, Vector3(0.0, 0.0, 0.3), Vector2(0.0, -1.0))
	check("player shot: full backspin arrives as -0.84 and aims no shorter than depth 2",
		near(chop["spin"].y, -0.84, 0.001) and chop["aim"].z >= 2.0, str(chop))
	check("spin label text", ShotMath.spin_text(Vector2(0.0, 0.62)) == "topspin 0.6"
		and ShotMath.spin_text(Vector2.ZERO) == "flat" and ShotMath.spin_text(Vector2(0.8, 0.0)) == "side L 0.8"
		and ShotMath.spin_text(Vector2(-0.5, -0.84)) == "backspin 0.8 + side R 0.5",
		ShotMath.spin_text(Vector2(-0.5, -0.84)))


# ---------------------------------------------------------------- meeting the other player's spin

func _test_meeting_spin() -> void:
	var max_turn := deg_to_rad(T.SIDE_TURN_MAX_DEG)
	var a := ShotMath.meet_sidespin(0.0, 0.5)
	check("incoming sidespin 0.5 against a flat hit: the shot is turned by half the maximum angle",
		near(a["angle"], max_turn * 0.5) and near(a["own_x"], 0.0), str(a))
	a = ShotMath.meet_sidespin(0.0, -1.0)
	check("incoming sidespin -1: turned the full angle the other way (the dial starts at 20 degrees)",
		near(a["angle"], -max_turn) and near(T.SIDE_TURN_MAX_DEG, 20.0))
	a = ShotMath.meet_sidespin(-0.5, 0.5)
	check("countering with equal opposite sidespin: no turn, and your own sidespin is used up",
		near(a["angle"], 0.0) and near(a["own_x"], 0.0), str(a))
	a = ShotMath.meet_sidespin(-1.0, 0.4)
	check("countering with more: no turn and the rest of your sidespin stays", near(a["angle"], 0.0) and near(a["own_x"], -0.6), str(a))
	a = ShotMath.meet_sidespin(0.6, 0.6)
	check("spinning the same way as the incoming ball: still turned (by the average of the two)",
		near(a["angle"], max_turn * 0.6) and near(a["own_x"], 0.0), str(a))
	a = ShotMath.meet_sidespin(-0.2, 0.6)
	check("countering with too little: turned by what is left over", near(a["angle"], max_turn * 0.4) and near(a["own_x"], 0.0), str(a))

	var hit := Vector3(0.0, 3.0, -5.0)
	var aim := Vector3(0.0, LAND_Y, 3.0)
	var turned := ShotMath.turn_target(aim, hit, deg_to_rad(10.0))
	check("turning a target: same distance from the hit point, swung 10 degrees",
		near(Vector2(turned.x, turned.z + 5.0).length(), 8.0) and near(absf(turned.x), 8.0 * sin(deg_to_rad(10.0)), 0.001),
		str(turned))
	check("turning: incoming 'side L' (+) pushes the player's shot towards -x (screen right), 'side R' the other way",
		turned.x < 0.0 and ShotMath.turn_target(aim, hit, deg_to_rad(-10.0)).x > 0.0)
	var opp_turn := ShotMath.turn_target(Vector3(0.0, LAND_Y, -3.0), Vector3(0.0, 3.0, 5.0), deg_to_rad(10.0))
	check("turning: the same rule turns the opponent's shot the same way round (seen from above)", opp_turn.x > 0.0)

	# Backspin against topspin.
	var b := ShotMath.meet_backspin(Vector2(0.3, 0.0), -1.0)
	check("incoming backspin: a flat hit keeps its aim, speed and sidespin (it only picks up a trace of backspin, -0.05)",
		near(b["own"].x, 0.3) and near(b["own"].y, -0.05) and near(b["travel"], 1.0) and near(b["speed"], 1.0), str(b))
	b = ShotMath.meet_backspin(Vector2(0.0, -0.5), -1.0)
	check("incoming backspin: a backspin reply is not affected", near(b["travel"], 1.0) and near(b["own"].y, -0.5))
	b = ShotMath.meet_backspin(Vector2(0.4, 0.5), -1.0)
	check("heavy backspin against topspin: the shot goes half as far, at 15% speed, with its spin cancelled",
		near(b["travel"], 0.5) and near(b["speed"], 0.15) and near(b["own"].y, -0.05) and near(b["own"].x, 0.4 * 0.3), str(b))
	b = ShotMath.meet_backspin(Vector2(0.0, 0.4), -0.2)
	check("light backspin against strong topspin: little is lost (p = 0.2) and most of the topspin gets through",
		near(b["travel"], 0.9) and near(b["speed"], lerpf(1.0, 0.15, 0.2)) and near(b["own"].y, 0.75), str(b))
	b = ShotMath.meet_backspin(Vector2(0.0, 0.1), -1.0)
	check("heavy backspin against a little topspin: a little is lost (p = 0.3)", near(b["travel"], 0.85), str(b))
	b = ShotMath.meet_backspin(Vector2(0.0, 0.5), 0.8)
	check("incoming topspin changes nothing", near(b["travel"], 1.0) and near(b["own"].y, 0.5))

	# Through the whole player shot.
	var contact := Vector3(0.0, T.TABLE_TOP_Y + 1.0, -5.5)
	var clean := ShotMath.player_shot(contact, -5.7, Vector3(0.0, 0.0, 0.25))
	var spun := ShotMath.player_shot(contact, -5.7, Vector3(0.0, 0.0, 0.25), Vector2.ZERO, Vector2(0.8, 0.0))
	check("player shot against incoming sidespin 0.8: lands 16 degrees off line",
		near(clean["target"].x, 0.0) and near(rad_to_deg(atan2(-spun["target"].x, spun["target"].z + 5.5)), 16.0, 0.05), str(spun["target"]))
	var countered := ShotMath.player_shot(contact, -5.7, Vector3(0.0, 0.0, 0.25), Vector2(-1.0, 0.0), Vector2(0.8, 0.0))
	check("player shot countering the sidespin (opposite key): goes straight", near(countered["target"].x, 0.0, 0.001), str(countered["target"]))
	var drive := ShotMath.player_shot(contact, -5.7, Vector3(0.0, 0.0, 1.0), Vector2(0.0, 1.0), Vector2(0.0, -0.6))
	var flat_reply := ShotMath.player_shot(contact, -5.7, Vector3(0.0, 0.0, 1.0), Vector2.ZERO, Vector2(0.0, -0.6))
	check("player topspin drive into backspin: aimed shorter and much slower than a flat hit",
		drive["target"].z < flat_reply["target"].z - 2.0 and drive["speed"] < flat_reply["speed"] * 0.6,
		"%s %f vs %s %f" % [str(drive["target"]), drive["speed"], str(flat_reply["target"]), flat_reply["speed"]])


# ---------------------------------------------------------------- spin gestures (scripted pointer paths)

## Move a pretend pointer round a circle. turns: how many turns. ccw: counter-clockwise as seen on screen.
func _draw_circle(g, centre: Vector2, radius: float, turns: float, ccw: bool, steps_per_turn: int = 24) -> void:
	var steps := int(turns * steps_per_turn)
	for i in range(steps + 1):
		var a := TAU * i / steps_per_turn
		# Screen y grows downwards, so counter-clockwise on screen means y falls as the angle grows.
		var p := centre + Vector2(cos(a), -sin(a) if ccw else sin(a)) * radius
		g.update(1.0 / 60.0, p, 0.0)


func _test_gestures() -> void:
	var dt := 1.0 / 60.0
	var centre := Vector2(900.0, 1000.0)

	# --- circle = sidespin ---
	var g = Gestures.new()
	g.screen_height = 1920.0
	_draw_circle(g, centre, 120.0, 1.25, true)
	check("circle gesture: a counter-clockwise circle gives full sidespin +1 (side L) while still circling",
		g.circling and near(g.circle_spin(), 1.0) and near(g.side_spin(), 1.0), str(g.circle_spin()))
	var cw = Gestures.new()
	cw.screen_height = 1920.0
	_draw_circle(cw, centre, 120.0, 1.25, false)
	check("circle gesture: a clockwise circle gives -1 (side R)", cw.circling and near(cw.circle_spin(), -1.0))
	var part = Gestures.new()
	part.screen_height = 1920.0
	_draw_circle(part, centre, 120.0, 0.5, true)
	check("circle gesture: half a circle is not enough", not part.circling and near(part.side_spin(), 0.0))
	var line = Gestures.new()
	line.screen_height = 1920.0
	for i in range(60):
		line.update(dt, Vector2(300.0 + i * 20.0, 1000.0 - i * 12.0), 0.0)
	check("circle gesture: a straight swipe gives no sidespin", not line.circling and near(line.side_spin(), 0.0))
	var zig = Gestures.new()
	zig.screen_height = 1920.0
	for i in range(60):
		zig.update(dt, Vector2(600.0 + (40.0 if i % 2 == 0 else -40.0), 1000.0 - i * 15.0), 0.0)
	check("circle gesture: a zig-zag gives no sidespin", not zig.circling and near(zig.side_spin(), 0.0))
	var tiny = Gestures.new()
	tiny.screen_height = 1920.0
	_draw_circle(tiny, centre, 2.0, 2.0, true)
	check("circle gesture: a wobble smaller than 5 px across is ignored", not tiny.circling)
	var small_window = Gestures.new()
	small_window.screen_height = 720.0
	_draw_circle(small_window, centre * 0.375, 120.0 * 0.375, 1.25, true)
	check("circle gesture: works the same in a smaller window (sizes scale with window height)", small_window.circling)

	# After the circle stops: full for a moment, then fading over 1.5 s.
	var stop_at: Vector2 = centre + Vector2(0.0, -120.0)
	g.update(dt, stop_at, 0.0)
	for i in range(2):
		g.update(dt, stop_at, 0.0)
	check("circle gesture: still counts for the first instants after the pointer stops", g.circling)
	for i in range(3):
		g.update(dt, stop_at, 0.0)
	check("circle gesture: 0.06 s without movement ends the circling", not g.circling and g.circle_spin() > 0.9)
	for i in range(45):
		g.update(dt, stop_at, 0.0)
	check("circle gesture: half way through the 1.5 s fade the sidespin is about half",
		near(g.circle_spin(), 0.5, 0.05), str(g.circle_spin()))
	for i in range(50):
		g.update(dt, stop_at, 0.0)
	check("circle gesture: gone after 1.5 s", near(g.circle_spin(), 0.0))
	var swipe_after = Gestures.new()
	swipe_after.screen_height = 1920.0
	_draw_circle(swipe_after, centre, 120.0, 1.25, true)
	for i in range(12):
		swipe_after.update(dt, centre + Vector2(0.0, -120.0 - i * 40.0), 0.0)
	check("circle gesture: swiping straight at the ball after the circle keeps most of the sidespin",
		swipe_after.side_spin() > 0.8, str(swipe_after.side_spin()))
	swipe_after.clear_after_hit()
	check("circle gesture: used up by the hit", near(swipe_after.side_spin(), 0.0))

	# --- keys = sidespin ---
	var k = Gestures.new()
	for i in range(9):
		k.update(dt, Vector2.ZERO, 1.0)
	check("A key: half charged after 0.15 s", near(k.key_spin(), 0.5, 0.02), str(k.key_spin()))
	for i in range(12):
		k.update(dt, Vector2.ZERO, 1.0)
	check("A key: full sidespin +1 (side L) after 0.3 s", near(k.key_spin(), 1.0) and near(k.side_spin(), 1.0))
	for i in range(45):
		k.update(dt, Vector2.ZERO, 0.0)
	check("A key: fades after letting go (half left after 0.75 s)", near(k.key_spin(), 0.5, 0.02), str(k.key_spin()))
	for i in range(50):
		k.update(dt, Vector2.ZERO, 0.0)
	check("A key: gone 1.5 s after letting go", near(k.key_spin(), 0.0))
	var d = Gestures.new()
	for i in range(30):
		d.update(dt, Vector2.ZERO, -1.0)
	check("D key: full sidespin -1 (side R)", near(d.side_spin(), -1.0))
	for i in range(6):
		d.update(dt, Vector2.ZERO, 1.0)
	check("switching key starts charging the other way from zero", d.key_spin() > 0.0 and d.key_spin() < 0.5, str(d.key_spin()))

	# --- slowing the pointer down at contact = backspin ---
	var steps_slow := [70.0, 70.0, 60.0, 40.0, 25.0, 10.0]
	check("backspin gesture: pointer moving up the screen and slowing right down (… 40, 25, 10 px) is backspin",
		_pointer_run(steps_slow, 1920.0, -1.0).slowing_down())
	check("backspin gesture: the same slowing down while moving down the screen also counts",
		_pointer_run(steps_slow, 1920.0, 1.0).slowing_down())
	check("backspin gesture: steady speed is not backspin",
		not _pointer_run([40.0, 40.0, 40.0, 40.0, 40.0, 40.0], 1920.0, -1.0).slowing_down())
	check("backspin gesture: speeding up is not backspin",
		not _pointer_run([10.0, 20.0, 30.0, 45.0, 60.0, 80.0], 1920.0, -1.0).slowing_down())
	check("backspin gesture: slowing only a little (newest / third newest above 0.75) is not backspin",
		not _pointer_run([14.0, 14.0, 14.0, 14.0, 13.0, 12.0], 1920.0, -1.0).slowing_down())
	check("backspin gesture: still moving fast at the end (newest move 20 px) is not backspin",
		not _pointer_run([90.0, 90.0, 80.0, 60.0, 40.0, 20.0], 1920.0, -1.0).slowing_down())
	check("backspin gesture: a pointer that is not moving is not backspin",
		not _pointer_run([0.0, 0.0, 0.0, 0.0, 0.0, 0.0], 1920.0, -1.0).slowing_down())
	check("backspin gesture: the same hand movement in a 720 px window (all pixels x0.375) is still backspin",
		_pointer_run([26.0, 26.0, 22.5, 15.0, 9.4, 3.75], 720.0, -1.0).slowing_down())
	check("backspin gesture: in a 720 px window the limits are smaller (40, 25, 10 px there is too fast)",
		not _pointer_run(steps_slow, 720.0, -1.0).slowing_down())
	var turn_back = _pointer_run([60.0, 40.0, 25.0], 1920.0, -1.0)
	turn_back.update(dt, turn_back._pointer + Vector2(0.0, 10.0), 0.0)
	check("backspin gesture: reversing direction is not a slow-down", not turn_back.slowing_down())

	# --- what the player asks for at the hit ---
	var slow_g = _pointer_run(steps_slow, 1920.0, -1.0)
	check("spin request: slowing down gives backspin -1 even on a strong swipe", near(slow_g.spin_request(0.9, false).y, -1.0))
	var plain = Gestures.new()
	check("spin request: right mouse button held gives backspin -1", near(plain.spin_request(0.9, true).y, -1.0))
	check("spin request: otherwise topspin comes from the swipe strength",
		near(plain.spin_request(0.65, false).y, 0.5) and near(plain.spin_request(0.2, false).y, 0.0))
	check("spin request: sidespin from the keys is passed on", near(k.spin_request(0.1, false).x, 0.0)
		and near(d.spin_request(0.1, false).x, d.key_spin()))
	var both = Gestures.new()
	both.screen_height = 1920.0
	_draw_circle(both, centre, 120.0, 1.25, false)
	for i in range(6):
		both.update(dt, centre + Vector2(120.0, 0.0), 1.0)
	check("circle and key together: the stronger one wins", near(both.side_spin(), both.circle_spin()) and both.side_spin() < -0.8,
		str(both.side_spin()))


## A pointer moving straight up (dir -1) or down (dir 1) the screen by the given pixels each 1/60 s.
func _pointer_run(steps: Array, height: float, dir: float):
	var g = Gestures.new()
	g.screen_height = height
	var p := Vector2(500.0, 900.0)
	g.update(1.0 / 60.0, p, 0.0)
	for s in steps:
		p.y += dir * s
		g.update(1.0 / 60.0, p, 0.0)
	return g


# ---------------------------------------------------------------- hit test

func _test_hit_test() -> void:
	check("hit radius: still bat is 0.38", near(HitTest.hit_radius(0.0, 2.0), 0.38))
	check("hit radius: bat that moved 0.5 is 0.76", near(HitTest.hit_radius(0.5, 2.0), 0.76))
	check("hit radius: capped at 1.5", near(HitTest.hit_radius(10.0, 2.0), 1.5))
	check("hit radius: SPEED_MULT dial starts at 2.0", near(T.HIT_SPEED_MULT, 2.0))

	var bat := Vector3(0.0, 3.0, -3.0)
	check("still bat, ball 0.3 away: hit",
		HitTest.is_hit(bat, bat, Vector3(0.3, 3.0, -3.0), Vector3(0.3, 3.0, -3.0)))
	check("still bat, ball 0.5 away: miss",
		not HitTest.is_hit(bat, bat, Vector3(0.5, 3.0, -3.0), Vector3(0.5, 3.0, -3.0)))
	check("still bat, ball 0.3 away in height only: hit (3D distance)",
		HitTest.is_hit(bat, bat, Vector3(0.0, 3.3, -3.0), Vector3(0.0, 3.3, -3.0)))
	check("moving bat is more forgiving: ball 0.6 away is hit after a 0.5 move",
		HitTest.is_hit(Vector3(-0.5, 3.0, -3.0), bat, Vector3(0.6, 3.0, -3.0), Vector3(0.6, 3.0, -3.0)))

	# Fast swipe: the bat jumps from one side of the ball to the other in one frame.
	var ball := Vector3(0.0, 3.0, -3.0)
	var from := Vector3(-2.0, 3.0, -3.0)
	var to := Vector3(2.0, 3.0, -3.0)
	check("fast swipe: both end positions are outside the hit radius",
		from.distance_to(ball) > T.HIT_MAX_RADIUS and to.distance_to(ball) > T.HIT_MAX_RADIUS)
	check("fast swipe through the ball: hit (no tunnelling)", HitTest.is_hit(from, to, ball, ball))
	check("fast swipe forwards through a ball flying the other way: hit",
		HitTest.is_hit(Vector3(0.0, 3.0, -5.0), Vector3(0.0, 3.0, -2.6),
			Vector3(0.0, 3.0, -3.6), Vector3(0.0, 3.0, -3.9)))
	check("last frame's positions count: touching at the start of the frame is a hit",
		HitTest.is_hit(Vector3(0.0, 3.0, -3.0), Vector3(0.0, 3.0, -3.0),
			Vector3(0.2, 3.0, -3.0), Vector3(2.0, 3.0, -3.0)))

	check("clear miss: ball far away",
		not HitTest.is_hit(bat, bat, Vector3(2.0, 3.0, 3.0), Vector3(2.0, 3.0, 2.9)))
	check("clear miss: fast swipe that passes 2 units in front of the ball",
		not HitTest.is_hit(Vector3(-2.0, 3.0, -1.0), Vector3(2.0, 3.0, -1.0), ball, ball))
	check("clear miss: ball passes well above the bat",
		not HitTest.is_hit(bat, bat, Vector3(0.0, 5.0, -2.0), Vector3(0.0, 5.0, -4.0)))
	check("frame-rate scaling: a 60 fps frame is used as it is", near(HitTest.frame_move(0.5, 1.0 / 60.0), 0.5))
	check("frame-rate scaling: the same bat speed gives the same radius at 120 fps",
		near(HitTest.frame_move(0.25, 1.0 / 120.0), 0.5))
	check("still bat with an explicit zero move: radius stays 0.38",
		HitTest.is_hit(bat, bat, Vector3(0.3, 3.0, -3.0), Vector3(0.3, 3.0, -3.0), 2.0, 0.0)
		and not HitTest.is_hit(bat, bat, Vector3(0.5, 3.0, -3.0), Vector3(0.5, 3.0, -3.0), 2.0, 0.0))
	check("range gate: nothing is tested beyond 2.5",
		not HitTest.in_range(bat, bat, Vector3(0.0, 3.0, 0.0), Vector3(0.0, 3.0, -0.2)))


# ---------------------------------------------------------------- bat height

func _test_bat_height() -> void:
	var dt := 1.0 / 60.0
	var bat = Bat.new()
	bat.place(0.0, -4.0)
	bat.pos.y = T.BAT_REST_Y

	# Ball in front, on the player's side, within range, incoming: follow.
	var ball := Vector3(0.5, 4.2, -2.5)
	check("should follow: incoming ball in front within 3.0", Bat.should_follow(bat.pos, ball, true))
	bat.update_height(dt, ball, true)
	check("bat height snaps to the ball's height (rate 120)", near(bat.pos.y, 4.2), str(bat.pos.y))

	check("no follow: ball not heading to the player", not Bat.should_follow(bat.pos, ball, false))
	check("no follow: ball still on the opponent's side",
		not Bat.should_follow(Vector3(0.0, 3.37, -0.8), Vector3(0.0, 3.5, 0.6), true))
	check("no follow: ball already behind the bat",
		not Bat.should_follow(bat.pos, Vector3(0.0, 3.5, -4.5), true))
	check("no follow: ball more than 3.0 away (flat)",
		not Bat.should_follow(bat.pos, Vector3(0.0, 3.5, -0.9), true))
	check("follow ignores height: a very high ball 2.9 away flat still counts",
		Bat.should_follow(bat.pos, Vector3(0.0, 5.9, -1.1), true))

	# Back to rest at rate 5: one step closes dt*5 of the gap, and it settles.
	bat.update_height(dt, ball, false)
	var want := 4.2 - (4.2 - T.BAT_REST_Y) * dt * T.BAT_REST_RATE
	check("return to rest: first step moves dt * 5 * gap", near(bat.pos.y, want, 0.0001), "%f vs %f" % [bat.pos.y, want])
	for i in range(180):
		bat.update_height(dt, ball, false)
	check("return to rest: settles at 3.37", near(bat.pos.y, T.BAT_REST_Y, 0.005), str(bat.pos.y))

	# Minimum over the table: table top + 0.4.
	bat.update_height(dt, Vector3(0.0, 2.6, -3.0), true)
	check("minimum over the table is table top + 0.4", near(bat.pos.y, T.TABLE_TOP_Y + 0.4), str(bat.pos.y))
	# Minimum behind the table: 1.5.
	bat.place(0.0, -6.0)
	bat.update_height(dt, Vector3(0.0, 0.9, -5.0), true)
	check("minimum behind the table is 1.5", near(bat.pos.y, 1.5), str(bat.pos.y))
	check("min height switches at |z| = 4.8",
		near(Bat.min_height(-4.8), T.TABLE_TOP_Y + 0.4) and near(Bat.min_height(-4.81), 1.5))
	# Maximum.
	bat.update_height(dt, Vector3(0.0, 9.0, -5.0), true)
	check("maximum height is 6.0", near(bat.pos.y, 6.0), str(bat.pos.y))

	check("tilt: 0 at the centre, 45 at x = 0.75, 90 from x = 1.5, mirrored",
		near(Bat.tilt_deg(0.0), 0.0) and near(Bat.tilt_deg(0.75), 45.0) and near(Bat.tilt_deg(4.0), 90.0)
		and near(Bat.tilt_deg(-0.75), -45.0))


func _test_bat_placement_and_swipe() -> void:
	# Ray from the rest camera straight down the view axis must land on the plane.
	var origin: Vector3 = T.CAM_REST_POS
	var pitch := deg_to_rad(CamMath.pitch_deg(T.CAM_REST_POS, T.CAM_LOOK_TARGET))
	var dir := Vector3(0.0, -sin(pitch), cos(pitch))
	var spot = Bat.ray_to_plane(origin, dir, T.BAT_PLANE_Y)
	var want_z := origin.z + (origin.y - T.BAT_PLANE_Y) / tan(pitch)
	check("mouse ray lands on the plane at y = 3.37",
		spot != null and near(spot.y, T.BAT_PLANE_Y) and near(spot.z, want_z, 0.001) and near(spot.x, 0.0), str(spot))
	check("a ray pointing up never reaches the plane", Bat.ray_to_plane(origin, Vector3(0.0, 0.3, 1.0), T.BAT_PLANE_Y) == null)
	check("bat z is clamped to -7.5 .. -0.6",
		near(Bat.clamp_z(2.0), -0.6) and near(Bat.clamp_z(-9.0), -7.5) and near(Bat.clamp_z(-3.0), -3.0))
	# Screen: x = 0 at pixel 640, each world unit is -100 pixels (the view is mirrored).
	check("bat is held at the window edge sideways",
		near(Bat.clamp_x_to_screen(8.0, 640.0, 540.0, 1280.0), 6.4)
		and near(Bat.clamp_x_to_screen(-8.0, 640.0, 540.0, 1280.0), -6.4)
		and near(Bat.clamp_x_to_screen(2.0, 640.0, 540.0, 1280.0), 2.0))

	# Swipe = position now minus position 0.05 s ago, flat.
	var bat = Bat.new()
	var t := 0.0
	for i in range(30):
		t = i / 60.0
		bat.begin_frame()
		bat.place(0.02 * i, -6.0 + 0.1 * i)     # 6 units/s forward, 1.2 units/s sideways
		bat.pos.y = 3.0 + 0.05 * i
		bat.record(t)
	var d: Vector3 = bat.swipe(t)
	check("swipe covers the last 0.05 s (0.3 forward, 0.06 sideways, no height)",
		near(d.z, 0.3, 0.002) and near(d.x, 0.06, 0.002) and near(d.y, 0.0), str(d))
	check("flat move this frame is read from the last two positions", near(bat.frame_move_flat(), sqrt(0.1 * 0.1 + 0.02 * 0.02), 0.0001))
	for i in range(10):
		t += 1.0 / 60.0
		bat.begin_frame()
		bat.record(t)
	check("swipe of a bat that has stopped is zero", bat.swipe(t).length() < 0.0001)


func _test_bat_hold_mode() -> void:
	check("REQUIRE_HOLD is off by default (the bat always follows the mouse)", T.REQUIRE_HOLD == false)
	var bat = Bat.new()
	bat.place(2.0, -3.0)
	bat.pos.y = 4.0
	check("a bat starts active", bat.active)
	bat.set_active(false)
	var start: Vector3 = bat.pos
	bat.glide_home(0.1)
	check("released bat: on its way home after 0.1 s", bat.pos.distance_to(T.BAT_HOME) < start.distance_to(T.BAT_HOME)
		and bat.pos.distance_to(T.BAT_HOME) > 0.05, str(bat.pos))
	bat.glide_home(0.2)
	check("released bat: home after 0.3 s", bat.pos.distance_to(T.BAT_HOME) < 0.0001, str(bat.pos))
	bat.glide_home(1.0)
	check("released bat: stays home", bat.pos.distance_to(T.BAT_HOME) < 0.0001)
	bat.set_active(true)
	bat.begin_frame()
	bat.place(1.0, -4.0)
	bat.record(1.0)
	check("pressed again: the bat is active and goes where it is put, with its swipe memory cleared",
		bat.active and near(bat.pos.x, 1.0) and bat.swipe(1.0).length() < 0.0001)


# ---------------------------------------------------------------- serve

## Play one serve through the match rules with nobody returning it.
## Returns {"bounces", "winner", "reason", "replayed", "max_x", "min_x"}.
func _serve_through_rules(server: int, from: Vector3, serve: Dictionary) -> Dictionary:
	var rally = Rally.new()
	rally.start_match(server)
	rally.ball.pos = from
	var out := {"bounces": [], "winner": 0, "reason": -1, "replayed": false, "max_x": from.x, "min_x": from.x, "net": false}
	rally.ball_bounced.connect(func(where: Vector3) -> void: out["bounces"].append(where))
	rally.point_ended.connect(func(winner: int, reason: int) -> void:
		out["winner"] = winner
		out["reason"] = reason)
	rally.point_replayed.connect(func(_reason: int) -> void: out["replayed"] = true)
	rally.launch(server, serve["velocity"], true, serve["spin"], serve["target"], serve["spin_serve"])
	for i in range(900):
		rally.step(1.0 / 60.0)
		out["max_x"] = maxf(out["max_x"], rally.ball.pos.x)
		out["min_x"] = minf(out["min_x"], rally.ball.pos.x)
		if rally.touched_net:
			out["net"] = true
		if out["winner"] != 0 or out["replayed"]:
			break
	return out


## A serve nobody touches is good if it bounced once on the server's half, then on the other, and the server won.
func _serve_was_good(res: Dictionary, server: int) -> bool:
	var b: Array = res["bounces"]
	return b.size() >= 2 and b[0].z * server > 0.0 and b[1].z * server < 0.0 and res["winner"] == server \
		and (res["reason"] == Rally.Reason.NOT_RETURNED or res["reason"] == Rally.Reason.DOUBLE_BOUNCE)


func _test_serve() -> void:
	var k := ShotMath.swipe_scale(-5.0)
	var plan := ShotMath.player_serve(Vector3(1.0, 3.5, -5.0), -5.0, Vector3(0.0, 0.0, 0.5))
	check("plain serve: first bounce at (ball x, table top, -3.0) for a straight swipe",
		near(plan["target"].x, 1.0) and near(plan["target"].z, -3.0) and plan["spin_serve"] == false, str(plan["target"]))
	check("plain serve: strength uses the scaled swipe", near(plan["m"], 0.5 / k), str(plan["m"]))
	check("plain serve: speed = lerp(10, 25, m) at SERVE_POWER 0.5", near(plan["speed"], lerpf(10.0, 25.0, 0.5 / k)))
	check("serve speed range: 10 .. 20 at power 0, 10 .. 30 at power 1",
		near(ShotMath.serve_speed(0.0, 0.0), 10.0) and near(ShotMath.serve_speed(1.0, 0.0), 20.0)
		and near(ShotMath.serve_speed(1.0, 1.0), 30.0))
	var side_plan := ShotMath.player_serve(Vector3(0.0, 3.5, -5.0), -5.0, Vector3(0.2 * k, 0.0, 0.5))
	check("plain serve: sideways aim = swipe x * 1.5 (half as touchy as before)", near(side_plan["target"].x, 0.3), str(side_plan["target"]))
	check("plain serve: the raw sideways aim is limited to 1 ft",
		near(ShotMath.serve_side_aim(Vector3(-9.0, 0.0, 0.5)), -1.0) and near(ShotMath.serve_side_aim(Vector3(9.0, 0.0, 0.5)), 1.0))
	var grow := (2.0 + 3.0 + T.SERVE_MAX_DEPTH) / 2.0
	var big_side := ShotMath.player_serve(Vector3(0.0, 3.5, -5.0), -5.0, Vector3(-9.0, 0.0, 0.5))
	check("plain serve: the aim is held back so the serve's line still meets the table at full depth (%.2f ft from the centre)" % (2.375 / grow),
		T.SERVE_KEEP_ON_TABLE and near(big_side["target"].x, -2.375 / grow), str(big_side["target"]))
	var from_wide := ShotMath.player_serve(Vector3(3.2, 3.5, -5.0), -5.0, Vector3(1.0 * k, 0.0, 0.5))
	check("serve from wide of the table: the bounce is pulled in to the table edge (2.375) and the line points inwards",
		near(from_wide["target"].x, 2.375), str(from_wide["target"]))

	# Player serves: every strength, straight and angled, from several places.
	var all_ok := true
	var detail := ""
	var count := 0
	for x in [-3.2, -2.0, -1.0, 0.0, 1.0, 2.0, 3.2]:
		for forward in [0.02, 0.2, 0.6, 1.2, 2.5]:
			for sideways in [-1.5, -0.4, 0.0, 0.4, 1.5]:
				var from := Vector3(x, T.SERVE_BALL_Y, -T.SERVE_BALL_Z)
				var serve := ShotMath.player_serve(from, -5.1, Vector3(sideways, 0.0, forward))
				var res := _serve_through_rules(P, from, serve)
				count += 1
				var ok: bool = serve["legal"] and not res["net"] and _serve_was_good(res, P)
				if ok:
					ok = res["bounces"][0].distance_to(serve["target"]) < 0.05 and res["bounces"][1].z <= T.SERVE_MAX_DEPTH + 0.01
				if not ok:
					all_ok = false
					detail = "x %f forward %f sideways %f -> %s" % [x, forward, sideways, str(res)]
	check("plain player serve (%d tried, straight and angled): bounces on own half at the target, clears the net, lands in" % count,
		all_ok, detail)

	# Waiting, arming and tossing.
	var rally = Rally.new()
	rally.start_match(P)
	rally.hold_serve_ball(0.5)
	check("serve wait: ball hangs at (bat x, 3.5, -5.0)", rally.ball.pos.is_equal_approx(Vector3(0.5, 3.5, -5.0)))
	rally.hold_serve_ball(9.0)
	check("serve wait: ball x is clamped to 3.5", near(rally.ball.pos.x, 3.5))
	rally.hold_serve_ball(0.5)
	check("serve cannot be hit in the first moments", not rally.serve_armed())
	for i in range(40):
		rally.step(1.0 / 60.0)
	check("serve can be hit after the arm delay, ball still hanging",
		rally.serve_armed() and rally.ball.pos.is_equal_approx(Vector3(0.5, 3.5, -5.0)))
	rally.toss_serve()
	check("toss: the ball goes up at 4.5 ft/s", rally.tossed and near(rally.ball.vel.y, 4.5))
	var top := 0.0
	var air_frames := 0
	for i in range(120):
		rally.hold_serve_ball(2.0)          # moving the bat does not drag a tossed ball sideways
		rally.step(1.0 / 60.0)
		top = maxf(top, rally.ball.pos.y)
		if rally.tossed:
			air_frames += 1
	check("toss: rises about one foot (4.5^2 / 19.6) straight up, for just under a second",
		near(top, 3.5 + 4.5 * 4.5 / 19.6, 0.01) and near(air_frames / 60.0, 2.0 * 4.5 / 9.8, 0.04), "%f %d" % [top, air_frames])
	check("toss: a ball nobody hits hangs again where it was", not rally.tossed and rally.phase == Rally.Phase.SERVE_READY
		and near(rally.ball.pos.y, 3.5) and near(rally.ball.pos.x, 2.0))
	rally.toss_serve()
	for i in range(20):
		rally.step(1.0 / 60.0)
	var tossed_from: Vector3 = rally.ball.pos
	var s := ShotMath.player_serve(tossed_from, -5.1, Vector3(0.0, 0.0, 0.6))
	rally.launch(P, s["velocity"], true, s["spin"], s["target"], s["spin_serve"])
	var saw_legal := false
	for i in range(600):
		rally.step(1.0 / 60.0)
		if rally.phase == Rally.Phase.IN_PLAY and rally.own_bounces == 1 and rally.other_bounces == 1:
			saw_legal = true
		if rally.phase != Rally.Phase.IN_PLAY:
			break
	check("a tossed ball can be served from the air (%.2f high): legal, and the server wins the point" % tossed_from.y,
		tossed_from.y > 4.0 and saw_legal and rally.rules.points[P] == 1 and rally.rules.points[O] == 0, str(rally.rules.points))


func _test_spin_serve() -> void:
	var from := Vector3(0.5, T.SERVE_BALL_Y, -T.SERVE_BALL_Z)
	var power: float = T.SERVE_POWER

	# The first leg.
	var top := ShotMath.spin_serve(from, 0.0, 0.5, Vector2(0.0, 0.5), power, 1.0)
	check("spin serve: any top/backspin gets +0.1", near(top["spin"].y, 0.6))
	check("topspin serve: first bounce lerp(3, 3.8, topspin) from the net", near(top["first_bounce"].z, -lerpf(3.0, 3.8, 0.6))
		and near(top["first_bounce"].x, 0.5), str(top["first_bounce"]))
	var top_speed := lerpf(4.0, lerpf(4.0, 16.0, power), 0.5)
	var top_time: float = (lerpf(3.0, 3.8, 0.6) - 5.0) * -1.0 / top_speed / lerpf(1.0, 1.5, 0.6)
	check("topspin serve: first-leg speed lerp(4, lerp(4, 16, power), m), time divided by lerp(1, 1.5, topspin)",
		near(top["time"], top_time, 0.001), "%f vs %f" % [top["time"], top_time])
	var back := ShotMath.spin_serve(from, 0.0, 0.5, Vector2(0.0, -0.5), power, 1.0)
	check("backspin serve: first bounce lerp(2, 1, backspin) from the net, speed lerp(7, lerp(7, 5, power), m)",
		near(back["first_bounce"].z, -lerpf(2.0, 1.0, 0.6)) and near(back["time"], (5.0 - lerpf(2.0, 1.0, 0.6)) / lerpf(7.0, 6.0, 0.5), 0.001),
		str(back))
	var side := ShotMath.spin_serve(from, 0.6, 0.5, Vector2(0.8, 0.0), power, 1.0)
	check("sidespin serve: first bounce x = ball x + aim + 0.3 * sidespin, no bonus on zero top/backspin",
		near(side["first_bounce"].x, 0.5 + 0.6 + 0.24) and near(side["spin"].y, 0.0) and near(side["first_bounce"].z, -3.0), str(side))
	var opp_leg := ShotMath.spin_serve(Vector3(0.0, 3.5, 5.0), 0.0, 0.5, Vector2(0.0, 0.9), power, -1.0)
	check("spin serve works from the far end too (first bounce on +z)", near(opp_leg["first_bounce"].z, 3.8))

	# Which serve the player gets.
	var soft := ShotMath.player_serve(from, -5.1, Vector3(0.0, 0.0, 0.3), Vector2.ZERO)
	check("no spin asked for: the plain serve is used", soft["spin_serve"] == false and soft["spin"] == Vector2.ZERO)
	var keyed := ShotMath.player_serve(from, -5.1, Vector3(0.0, 0.0, 0.3), Vector2(1.0, 0.0))
	check("sidespin key held: the spin serve is used, with the serve-spin stat applied (0.84)",
		keyed["spin_serve"] == true and near(keyed["spin"].x, 0.84), str(keyed["spin"]))
	check("automatic topspin on strong serve swipes can be switched off with a dial (default on)", T.SERVE_AUTO_TOPSPIN == true)

	# The second leg, flown through the real ball.
	var res_top := _serve_through_rules(P, from, ShotMath.player_serve(from, -5.1, Vector3(0.0, 0.0, 0.8), Vector2(0.0, 1.0)))
	var y_top := minf(0.84 + 0.1, 1.0)
	check("topspin serve: second bounce lerp(2.5, 4.2, topspin) past the net, straight on",
		res_top["bounces"].size() >= 2 and near(res_top["bounces"][1].z, lerpf(2.5, 4.2, y_top), 0.02)
		and near(res_top["bounces"][1].x, 0.5, 0.02), str(res_top["bounces"]))
	var res_flat := _serve_through_rules(P, from, ShotMath.player_serve(from, -5.1, Vector3(0.0, 0.0, 0.8), Vector2(0.0, 0.3)))
	var res_back := _serve_through_rules(P, from, ShotMath.player_serve(from, -5.1, Vector3(0.0, 0.0, 0.8), Vector2(0.0, -1.0)))
	check("backspin serve: second bounce lerp(2, 1.5, backspin) past the net, shorter than a topspin serve",
		res_back["bounces"].size() >= 2 and near(res_back["bounces"][1].z, lerpf(2.0, 1.5, y_top), 0.02)
		and res_back["bounces"][1].z < res_flat["bounces"][1].z, str(res_back["bounces"]))
	check("backspin serve: dies after its bounce (a second bounce within a foot)",
		res_back["bounces"].size() >= 3 and res_back["bounces"][2].z - res_back["bounces"][1].z < 1.0, str(res_back["bounces"]))
	var straight := ShotMath.player_serve(Vector3(0.0, 3.5, -5.0), -5.1, Vector3(0.0, 0.0, 0.8), Vector2(0.2, 0.0))
	var res_side := _serve_through_rules(P, Vector3(0.0, 3.5, -5.0), straight)
	var first_x: float = res_side["bounces"][0].x
	var carry: float = first_x + first_x / 2.0 * (2.5 + 3.0)
	check("sidespin serve: the second bounce is moved 5 ft * sidespin to the side the first leg leaned to",
		near(res_side["bounces"][1].x, carry + 5.0 * straight["spin"].x, 0.03), "%s want %f" % [str(res_side["bounces"]), carry + 5.0 * straight["spin"].x])
	var res_side_l := _serve_through_rules(P, from, ShotMath.player_serve(from, -5.1, Vector3(0.0, 0.0, 0.8), Vector2(1.0, 0.0)))
	var res_side_r := _serve_through_rules(P, from, ShotMath.player_serve(from, -5.1, Vector3(0.0, 0.0, 0.8), Vector2(-1.0, 0.0)))
	check("sidespin serves: 'side L' ends up on the +x side (screen left), 'side R' on the other, both on the table",
		near(res_side_l["bounces"][1].x, 2.375, 0.03) and near(res_side_r["bounces"][1].x, -2.375, 0.03), 
		"%s %s" % [str(res_side_l["bounces"]), str(res_side_r["bounces"])])

	# Every mix of spin, strength, place and aim must be a legal serve.
	var count := 0
	var bad := 0
	var detail := ""
	for raw in [Vector2(0.0, 1.0), Vector2(0.0, 0.4), Vector2(0.0, -1.0), Vector2(0.0, -0.4), Vector2(1.0, 0.0), Vector2(-1.0, 0.0),
			Vector2(0.5, 1.0), Vector2(-1.0, 0.6), Vector2(1.0, -1.0), Vector2(-0.4, -0.7)]:
		for x in [-3.0, -1.2, 0.0, 1.2, 3.0]:
			for swipe in [Vector3(0.0, 0.0, 0.05), Vector3(0.0, 0.0, 0.6), Vector3(0.0, 0.0, 2.5), Vector3(0.5, 0.0, 0.8), Vector3(-1.5, 0.0, 1.0)]:
				var at := Vector3(x, T.SERVE_BALL_Y, -T.SERVE_BALL_Z)
				var serve := ShotMath.player_serve(at, -5.1, swipe, raw)
				var res := _serve_through_rules(P, at, serve)
				count += 1
				if not (serve["spin_serve"] and serve["legal"] and _serve_was_good(res, P)):
					bad += 1
					detail = "spin %s x %f swipe %s -> %s" % [str(raw), x, str(swipe), str(res)]
	check("spin serves (%d tried: topspin, backspin, sidespin and mixes): every one is a legal serve" % count, bad == 0,
		"%d bad; %s" % [bad, detail])
	var high := Vector3(0.0, 4.4, -5.0)
	var res_high := _serve_through_rules(P, high, ShotMath.player_serve(high, -5.1, Vector3(0.0, 0.0, 0.8), Vector2(1.0, 1.0)))
	check("spin serve hit from the top of a toss is legal too", _serve_was_good(res_high, P), str(res_high))


# ---------------------------------------------------------------- scoring

func _test_scoring() -> void:
	var rules = Rules.new()
	rules.reset(P)
	var order: Array = []
	for i in range(8):
		order.append(rules.server())
		rules.add_point(P if i % 2 == 0 else O)
	check("serve changes every 2 points", order == [P, P, O, O, P, P, O, O], str(order))

	rules.reset(O)
	check("first server can be the opponent", rules.server() == O)

	rules.reset(P)
	for i in range(10):
		rules.add_point(P)
		rules.add_point(O)
	check("10-10: not over", not rules.is_over() and rules.points[P] == 10 and rules.points[O] == 10)
	var deuce_order: Array = []
	for i in range(4):
		deuce_order.append(rules.server())
		rules.add_point(P if i % 2 == 0 else O)
	check("from 10-10 the serve changes every point", deuce_order == [P, O, P, O], str(deuce_order))
	check("12-12: still not over", not rules.is_over())
	rules.add_point(O)
	check("12-13: not over (must win by 2)", not rules.is_over() and rules.winner() == 0)
	rules.add_point(O)
	check("12-14: over, opponent wins", rules.is_over() and rules.winner() == O)

	rules.reset(P)
	for i in range(9):
		rules.add_point(O)
	for i in range(10):
		rules.add_point(P)
	check("10-9: not over", not rules.is_over())
	rules.add_point(P)
	check("11-9: over, player wins", rules.is_over() and rules.winner() == P)
	rules.reset(P)
	for i in range(11):
		rules.add_point(P)
	check("11-0: over", rules.is_over() and rules.winner() == P)

	# Sudden death and match point.
	rules.reset(P)
	for i in range(14):
		rules.add_point(P)
		rules.add_point(O)
	check("14-14: no sudden death yet, serve still changes every point", not rules.sudden_death() and not rules.is_over())
	rules.add_point(P)
	check("15-14: match point for the leader only", rules.match_point(P) and not rules.match_point(O))
	rules.add_point(O)
	check("15-15: sudden death, the next point wins for either player",
		rules.sudden_death() and rules.match_point(P) and rules.match_point(O) and not rules.is_over())
	rules.add_point(O)
	check("15-16: over, opponent wins without a two point lead", rules.is_over() and rules.winner() == O)
	rules.reset(P)
	for i in range(10):
		rules.add_point(P)
	check("10-0: match point", rules.match_point(P) and not rules.match_point(O))


# ---------------------------------------------------------------- point rules

func _run_until_point(rally, max_frames: int = 1200) -> Dictionary:
	var out := {"winner": 0, "reason": -1, "replayed": false}
	var catcher := func(winner: int, reason: int) -> void:
		out["winner"] = winner
		out["reason"] = reason
	var replay_catcher := func(reason: int) -> void:
		out["replayed"] = true
		out["reason"] = reason
	rally.point_ended.connect(catcher)
	rally.point_replayed.connect(replay_catcher)
	for i in range(max_frames):
		rally.step(1.0 / 60.0)
		if out["winner"] != 0 or out["replayed"]:
			break
	rally.point_ended.disconnect(catcher)
	rally.point_replayed.disconnect(replay_catcher)
	return out


func _rally_with_ball(pos: Vector3, vel: Vector3, hitter: int):
	var rally = Rally.new()
	rally.start_match(P)
	rally.ball.pos = pos
	rally.launch(hitter, vel, false)
	return rally


func _test_point_rules() -> void:
	var from := Vector3(0.0, 3.2, -3.0)

	var good := Ball.solve_velocity(from, Vector3(0.0, LAND_Y, 3.0), 0.9)
	var r1 = _rally_with_ball(from, good, P)
	check("player may not hit their own shot", not r1.can_hit(P) and not r1.can_hit(O))
	for i in range(60):
		r1.step(1.0 / 60.0)
		if r1.other_bounces == 1:
			break
	check("after one bounce on their half the opponent may hit, the player may not",
		r1.can_hit(O) and not r1.can_hit(P))
	check("the landing spot of the shot is remembered", r1.landings[P].size() == 1 and r1.landings[P][0].distance_to(Vector3(0.0, LAND_Y, 3.0)) < 0.01)
	var res1 := _run_until_point(r1)
	check("ball bounces twice on the receiver's half: hitter wins",
		res1["winner"] == P and (res1["reason"] == Rally.Reason.DOUBLE_BOUNCE or res1["reason"] == Rally.Reason.NOT_RETURNED),
		str(res1))

	var fast := Ball.solve_velocity(from, Vector3(0.0, LAND_Y, 4.2), 0.45)
	var res_nr := _run_until_point(_rally_with_ball(from, fast, P))
	check("ball bounces once then leaves the table: not returned, hitter wins",
		res_nr["winner"] == P and res_nr["reason"] == Rally.Reason.NOT_RETURNED, str(res_nr))

	var into_net := Vector3(0.0, 0.3, 12.0)
	var res2 := _run_until_point(_rally_with_ball(Vector3(0.0, 2.8, -2.0), into_net, P))
	check("ball in the net: hitter loses", res2["winner"] == O and res2["reason"] == Rally.Reason.NET, str(res2))

	var long := Ball.solve_velocity(from, Vector3(0.0, LAND_Y, 6.0), 0.8)
	var res3 := _run_until_point(_rally_with_ball(from, long, P))
	check("ball off the end of the table: hitter loses", res3["winner"] == O and res3["reason"] == Rally.Reason.OUT, str(res3))

	var short := Ball.solve_velocity(from, Vector3(0.0, LAND_Y, -1.0), 0.6)
	var res4 := _run_until_point(_rally_with_ball(from, short, P))
	check("ball lands on the hitter's own half: hitter loses",
		res4["winner"] == O and res4["reason"] == Rally.Reason.OWN_HALF, str(res4))

	var opp_from := Vector3(0.5, 3.2, 3.0)
	var opp_shot := Ball.solve_velocity(opp_from, Vector3(0.5, LAND_Y, -3.0), 0.9)
	var r5 = _rally_with_ball(opp_from, opp_shot, O)
	for i in range(90):
		r5.step(1.0 / 60.0)
		if r5.other_bounces == 1:
			break
	check("player may hit an opponent shot after exactly one bounce",
		r5.can_hit(P) and r5.touch_kind(P) == Rally.Touch.GOOD)
	var reply := ShotMath.player_shot(r5.ball.pos, -4.0, Vector3(0.0, 0.0, 0.5))
	r5.launch(P, reply["velocity"], false, reply["spin"], reply["target"])
	check("after hitting, the player may not hit again until the opponent has", not r5.can_hit(P))
	var res5 := _run_until_point(r5)
	check("an unreturned player shot wins the point", res5["winner"] == P, str(res5))

	var r6 = _rally_with_ball(opp_from, opp_shot, O)
	var res6 := _run_until_point(r6)
	check("player does not return it: opponent wins", res6["winner"] == O, str(res6))

	# A serve that lands straight on the far half without bouncing on the server's half.
	var r7 = Rally.new()
	r7.start_match(P)
	r7.ball.pos = Vector3(0.0, 3.5, -5.0)
	r7.launch(P, Ball.solve_velocity(r7.ball.pos, Vector3(0.0, LAND_Y, 3.0), 0.9), true)
	var res7 := _run_until_point(r7)
	check("serve that misses the server's own half is a fault: one fault loses the point",
		res7["winner"] == O and res7["reason"] == Rally.Reason.SERVE_FAULT, str(res7))
	var r7b = Rally.new()
	r7b.start_match(P)
	r7b.ball.pos = Vector3(0.0, 3.5, -5.0)
	r7b.launch(P, Ball.solve_velocity(r7b.ball.pos, Vector3(0.0, LAND_Y, -3.0), 0.5), true)
	var res7b := _run_until_point(r7b)
	check("serve that bounces on the server's half and then drops into the net is a fault",
		res7b["winner"] == O and res7b["reason"] == Rally.Reason.SERVE_FAULT, str(res7b))
	var r7c = Rally.new()
	r7c.start_match(P)
	r7c.ball.pos = Vector3(0.0, 3.5, -5.0)
	r7c.launch(P, Ball.solve_velocity(r7c.ball.pos, Vector3(0.0, LAND_Y, -1.5), 0.25), true)
	var res7c := _run_until_point(r7c)
	check("serve that bounces on the server's half and then flies off the far end is a fault",
		res7c["winner"] == O and res7c["reason"] == Rally.Reason.SERVE_FAULT, str(res7c))

	# After a point there is a short pause, then the next serve is set up.
	var r8 = _rally_with_ball(from, long, P)
	_run_until_point(r8)
	check("after a point: pause", r8.phase == Rally.Phase.POINT_OVER)
	for i in range(int(T.POINT_PAUSE * 60.0) + 5):
		r8.step(1.0 / 60.0)
	check("after the pause: next serve is ready", r8.phase == Rally.Phase.SERVE_READY and r8.point_index == 2)
	check("winning streaks are counted", r8.streak_side == O and r8.streak_len == 1)


# ---------------------------------------------------------------- lets, volleys, double hits

func _test_lets_volleys_and_double_hits() -> void:
	var net_top: float = T.TABLE_TOP_Y + T.NET_HEIGHT
	check("volleys lose the point by default (dial)", T.VOLLEY_LOSES_POINT == true)

	# --- let: a serve that bounces on the server's half, clips the net and lands in is replayed ---
	var r = Rally.new()
	r.start_match(P)
	r.ball.pos = Vector3(0.0, 3.5, -5.0)
	r.launch(P, Ball.solve_velocity(r.ball.pos, Vector3(0.0, LAND_Y, -3.0), 0.25), true)
	for i in range(120):
		r.step(1.0 / 240.0)
		if r.own_bounces == 1:
			break
	# Put the served ball where it clips the top of the net on its way over.
	r.ball.pos = Vector3(0.0, net_top + 0.07, 0.015)
	r.ball.vel = Vector3(0.0, -0.5, 6.0)
	var res := _run_until_point(r)
	check("let: served ball bounced on the server's half, touched the net and landed in: replayed, nobody scores",
		r.touched_net and res["replayed"] and res["reason"] == Rally.Reason.LET and res["winner"] == 0
		and r.rules.points[P] == 0 and r.rules.points[O] == 0, str(res))
	for i in range(int(T.POINT_PAUSE * 60.0) + 5):
		r.step(1.0 / 60.0)
	check("let: the same player serves again", r.phase == Rally.Phase.SERVE_READY and r.server == P and r.rules.total() == 0)

	var r_net = Rally.new()
	r_net.start_match(P)
	r_net.ball.pos = Vector3(0.0, 3.5, -5.0)
	r_net.launch(P, Ball.solve_velocity(r_net.ball.pos, Vector3(0.0, LAND_Y, -3.0), 0.25), true)
	for i in range(120):
		r_net.step(1.0 / 240.0)
		if r_net.own_bounces == 1:
			break
	r_net.ball.pos = Vector3(0.0, net_top - 0.2, -0.3)
	r_net.ball.vel = Vector3(0.0, 0.0, 6.0)
	var res_net := _run_until_point(r_net)
	check("serve into the net that stays on the server's side is a fault, not a let",
		res_net["winner"] == O and res_net["reason"] == Rally.Reason.SERVE_FAULT, str(res_net))

	# --- net cord in a rally: good, play goes on ---
	var r_cord = _rally_with_ball(Vector3(0.0, 3.2, -3.0), Vector3(0.0, 1.0, 6.0), P)
	r_cord.ball.pos = Vector3(0.0, net_top + 0.07, 0.015)
	r_cord.ball.vel = Vector3(0.0, -0.5, 6.0)
	for i in range(240):
		r_cord.step(1.0 / 60.0)
		if r_cord.other_bounces == 1 or r_cord.phase != Rally.Phase.IN_PLAY:
			break
	check("net cord in a rally that lands in is good: the receiver may play it",
		r_cord.touched_net and r_cord.phase == Rally.Phase.IN_PLAY and r_cord.can_hit(O))
	var res_cord := _run_until_point(r_cord)
	check("net cord in a rally: left alone, it is the hitter's point", res_cord["winner"] == P, str(res_cord))

	# --- volley ---
	var opp_from := Vector3(0.5, 3.2, 3.0)
	var opp_shot := Ball.solve_velocity(opp_from, Vector3(0.5, LAND_Y, -3.0), 0.9)
	var r_v = _rally_with_ball(opp_from, opp_shot, O)
	check("volley: no foul while the ball is still on the opponent's side", r_v.touch_kind(P) == Rally.Touch.NOTHING)
	for i in range(200):
		r_v.step(1.0 / 240.0)
		if r_v.ball.pos.z < -1.0:
			break
	check("volley: touching the ball over your half before it bounces is a volley",
		r_v.other_bounces == 0 and r_v.touch_kind(P) == Rally.Touch.VOLLEY and not r_v.can_hit(P))
	var caught := {"winner": 0, "reason": -1}
	r_v.point_ended.connect(func(w: int, why: int) -> void:
		caught["winner"] = w
		caught["reason"] = why)
	r_v.foul(P, Rally.Reason.VOLLEY)
	check("volley loses the point", caught["winner"] == O and caught["reason"] == Rally.Reason.VOLLEY
		and r_v.rules.points[O] == 1, str(caught))
	var r_long = _rally_with_ball(opp_from, Ball.solve_velocity(opp_from, Vector3(0.5, LAND_Y, -6.5), 0.9), O)
	for i in range(400):
		r_long.step(1.0 / 240.0)
		if r_long.ball.pos.z < -5.0:
			break
	check("a ball already flying past the end of the table may be touched (it is going out anyway)",
		T.VOLLEY_ONLY_OVER_TABLE and r_long.touch_kind(P) == Rally.Touch.NOTHING)
	var r_serve = Rally.new()
	r_serve.start_match(O)
	r_serve.ball.pos = Vector3(0.0, 3.5, 5.0)
	r_serve.launch(O, Ball.solve_velocity(r_serve.ball.pos, Vector3(0.0, LAND_Y, 3.0), 0.25), true)
	for i in range(400):
		r_serve.step(1.0 / 240.0)
		if r_serve.ball.pos.z < -0.8:
			break
	check("volleying a serve is a volley too", r_serve.own_bounces == 1 and r_serve.touch_kind(P) == Rally.Touch.VOLLEY)

	# --- double hit ---
	var r_d = _rally_with_ball(Vector3(0.0, 3.2, -5.0), Vector3(0.0, 5.0, 1.5), P)
	check("double hit: no foul in the first instants after your own hit", r_d.touch_kind(P) == Rally.Touch.NOTHING)
	for i in range(30):
		r_d.step(1.0 / 60.0)
	check("double hit: touching your own shot again on your side is a double hit",
		r_d.ball.pos.z < 0.0 and r_d.touch_kind(P) == Rally.Touch.DOUBLE_HIT and r_d.touch_kind(O) == Rally.Touch.NOTHING)
	var caught2 := {"winner": 0, "reason": -1}
	r_d.point_ended.connect(func(w: int, why: int) -> void:
		caught2["winner"] = w
		caught2["reason"] = why)
	r_d.foul(P, Rally.Reason.DOUBLE_HIT)
	check("double hit loses the point", caught2["winner"] == O and caught2["reason"] == Rally.Reason.DOUBLE_HIT, str(caught2))
	var r_d2 = _rally_with_ball(Vector3(0.0, 3.2, -3.0), Ball.solve_velocity(Vector3(0.0, 3.2, -3.0), Vector3(0.0, LAND_Y, 3.0), 0.9), P)
	for i in range(40):
		r_d2.step(1.0 / 60.0)
	check("no double hit once the ball is over the net", r_d2.ball.pos.z > 0.0 and r_d2.touch_kind(P) == Rally.Touch.NOTHING)

	# --- a point that never ends is replayed ---
	var r_stuck = _rally_with_ball(Vector3(0.0, 3.2, -3.0), Vector3(0.0, 70.0, 0.05), P)
	var res_stuck := _run_until_point(r_stuck, 60 * 14)
	check("a ball still in the air after %d s: the point is replayed" % int(T.RALLY_TIMEOUT),
		res_stuck["replayed"] and res_stuck["reason"] == Rally.Reason.TIMEOUT and r_stuck.rules.total() == 0, str(res_stuck))


# ---------------------------------------------------------------- camera maths

func _test_camera_math() -> void:
	var from := Vector3(0.0, 3.0, 4.0)
	check("camera slide: straight shot gives 0", near(CamMath.slide_target(from, Vector3(0.0, 2.0, -9.0)), 0.0))
	# Line crossing z = -9.37 at x = 2.5: 2.5 * (2.5/5)^1.5.
	var got := CamMath.slide_target(from, Vector3(2.5, -1.0, -13.37))
	check("camera slide: x 2.5 is shrunk to 2.5 * 0.5^1.5", near(got, 2.5 * pow(0.5, 1.5), 0.001), str(got))
	check("camera slide: x 5 stays 5", near(CamMath.slide_target(from, Vector3(5.0, 0.0, -13.37)), 5.0, 0.001))
	var far := CamMath.slide_target(from, Vector3(20.0, 0.0, -13.37))
	check("camera slide: the line is limited to 6 BEFORE shaping, so the most is 6 * 1.2^1.5 = 7.89",
		near(far, 6.0 * pow(1.2, 1.5), 0.001) and near(far, 7.887, 0.001), str(far))
	check("camera slide: mirrored", near(CamMath.slide_target(from, Vector3(-20.0, 0.0, -13.37)), -far))
	check("camera slide: no strike position known: the line starts at (0, 0, 1.5)",
		near(CamMath.slide_target(null, Vector3(3.0, 0.0, -10.87)), 3.0 * pow(0.6, 1.5), 0.001))
	var spun := CamMath.slide_target(from, Vector3(0.0, 2.0, -9.0), 1.0)
	check("camera slide: full sidespin shifts the line by 3 * CAM_AGILITY (1.5 ft) before limiting and shaping",
		near(absf(spun), 1.5 * pow(0.3, 1.5), 0.001), str(spun))
	check("camera slide: 'side L' spin (ball swerves to +x, then breaks to -x off the bounce) leans the camera to -x, where the ball ends up",
		spun < 0.0 and CamMath.slide_target(from, Vector3(0.0, 2.0, -9.0), -1.0) > 0.0)
	check("camera slide: time 0.75 s at CAM_AGILITY 0.5, start delay 0.2 s at CAM_GRIP 0.5",
		near(CamMath.slide_time(), lerpf(1.0, 0.5, T.CAM_AGILITY)) and near(CamMath.slide_delay(), lerpf(0.4, 0.0, T.CAM_GRIP))
		and near(CamMath.slide_time(), 0.75) and near(CamMath.slide_delay(), 0.2))
	check("camera pull back: none for slow shots, capped for fast ones",
		near(CamMath.pull_back_amount(5.0), 0.0) and near(CamMath.pull_back_amount(200.0), T.CAM_PULL_MAX))
	check("camera pull back: never beyond z = -26.5",
		near(CamMath.pull_back_z(100.0), -26.5) and near(CamMath.pull_back_z(0.0), T.CAM_REST_POS.z))
	check("camera pull back: ease time between 0.3 and 0.6 s",
		near(CamMath.pull_back_time(0.0), 0.6) and near(CamMath.pull_back_time(T.CAM_PULL_MAX), 0.3))
	var x := 0.0
	var v := 0.0
	var overshoot := false
	var at_time := 0.0
	for i in range(240):
		var r := CamMath.smooth_damp(x, 4.0, v, 0.6, 1.0 / 60.0)
		x = r.x
		v = r.y
		if x > 4.0001:
			overshoot = true
		if i == 35:
			at_time = x
	check("smooth damp: reaches the target without overshooting", near(x, 4.0, 0.01) and not overshoot, str(x))
	check("smooth damp: about 60% of the way after the smooth time", at_time > 2.0 and at_time < 3.4, str(at_time))

	# Zones: sticky thresholds, both ways.
	check("zones: middle until the pointer is left of 15% of the width",
		CamMath.next_zone(0, 0.5) == 0 and CamMath.next_zone(0, 0.15) == 0 and CamMath.next_zone(0, 0.149) == -1)
	check("zones: once left, stays left until the pointer reaches 55%",
		CamMath.next_zone(-1, 0.3) == -1 and CamMath.next_zone(-1, 0.549) == -1 and CamMath.next_zone(-1, 0.55) == 0)
	check("zones: middle until the pointer reaches 85% of the width",
		CamMath.next_zone(0, 0.849) == 0 and CamMath.next_zone(0, 0.85) == 1)
	check("zones: once right, stays right until the pointer is back below 45%",
		CamMath.next_zone(1, 0.7) == 1 and CamMath.next_zone(1, 0.45) == 1 and CamMath.next_zone(1, 0.449) == 0)
	check("zones: a jump right across the window changes sides in one go",
		CamMath.next_zone(-1, 0.9) == 1 and CamMath.next_zone(1, 0.1) == -1)


# ---------------------------------------------------------------- camera position and aim

const VIEW := Vector2(1280.0, 720.0)


func _on_screen(cam_pos: Vector3, point: Vector3, margin: float = 0.0) -> bool:
	var s := CamMath.to_screen(cam_pos, T.CAM_LOOK_TARGET, T.CAM_FOV, VIEW, point)
	return s.x >= margin and s.x <= VIEW.x - margin and s.y >= margin and s.y <= VIEW.y - margin


## Everything that must be in view: table corners, net ends, and the area the bat plays in.
func _framing_ok(cam_pos: Vector3) -> String:
	var points: Array = []
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			points.append(Vector3(sx * T.TABLE_HALF_WIDTH, T.TABLE_TOP_Y, sz * T.TABLE_HALF_LENGTH))
		points.append(Vector3(sx * T.NET_WIDTH * 0.5, T.TABLE_TOP_Y + T.NET_HEIGHT, 0.0))
		points.append(Vector3(sx * 3.0, T.BAT_PLANE_Y, -7.0))       # behind the table, wide
		points.append(Vector3(sx * 3.0, T.BAT_PLANE_Y, T.BAT_Z_MAX))
		points.append(Vector3(sx * 2.0, T.BAT_REST_Y + 1.0, T.TABLE_HALF_LENGTH + 1.5))   # the opponent's bat
	for p in points:
		if not _on_screen(cam_pos, p):
			return "%s is off screen with the camera at %s" % [str(p), str(cam_pos)]
	return ""


func _test_camera_rig() -> void:
	var dt := 1.0 / 60.0
	var rest: Vector3 = T.CAM_REST_POS
	var look: Vector3 = T.CAM_LOOK_TARGET

	# --- always aiming at the fixed point ---
	var axes := CamMath.look_axes(rest, look)
	var forward: Vector3 = axes[2]
	check("camera at rest: its forward direction passes through the look target (0, 0.38, 4)",
		look.is_equal_approx(Vector3(0.0, 0.38, 4.0)) and (look - rest).cross(forward).length() < 0.00001 and forward.z > 0.0)
	check("camera at rest: that is 26.32 degrees down", near(CamMath.pitch_deg(rest, look), 26.32, 0.01), str(CamMath.pitch_deg(rest, look)))
	check("camera: no roll (screen-right stays level) and screen-left is world +x",
		near(axes[0].y, 0.0) and axes[0].x < 0.0 and axes[1].y > 0.0)
	check("camera at rest: the look target is drawn at the screen centre",
		CamMath.to_screen(rest, look, T.CAM_FOV, VIEW, look).distance_to(VIEW * 0.5) < 0.001)
	var worst_centre := 0.0
	for off in [Vector3(2.0, 0.0, -2.0), Vector3(-2.0, 0.0, -2.0), Vector3(7.9, 0.0, 0.0), Vector3(-5.0, 0.0, -3.0)]:
		worst_centre = maxf(worst_centre, CamMath.to_screen(rest + off, look, T.CAM_FOV, VIEW, look).distance_to(VIEW * 0.5))
		var a2 := CamMath.look_axes(rest + off, look)
		if absf(a2[0].y) > 0.00001:
			worst_centre = 999.0
	check("camera moved sideways and back: the look target still sits at the screen centre, no roll", worst_centre < 0.001, str(worst_centre))
	var table_mid_rest := CamMath.to_screen(rest, look, T.CAM_FOV, VIEW, Vector3(0.0, T.TABLE_TOP_Y, 0.0))
	var far_end_side := CamMath.to_screen(rest + Vector3(2.0, 0.0, -2.0), look, T.CAM_FOV, VIEW, Vector3(0.0, T.TABLE_TOP_Y, T.TABLE_HALF_LENGTH))
	var near_end_side := CamMath.to_screen(rest + Vector3(2.0, 0.0, -2.0), look, T.CAM_FOV, VIEW, Vector3(0.0, T.TABLE_TOP_Y, -T.TABLE_HALF_LENGTH))
	check("at rest the table is centred on the screen", near(table_mid_rest.x, VIEW.x * 0.5, 0.001))
	check("a sideways move swings the view around the far end: the far end stays near the middle, the near end moves more",
		absf(far_end_side.x - VIEW.x * 0.5) < 10.0 and absf(near_end_side.x - VIEW.x * 0.5) > 60.0,
		"%f %f" % [far_end_side.x, near_end_side.x])

	# --- framing (16:9) ---
	check("framing at rest: whole table, net, the bat's area and the opponent's bat are in view", _framing_ok(rest) == "", _framing_ok(rest))
	check("framing at rest: the bat plane is in view almost to its back limit (z = -7.4) and 3.5 ft out to each side",
		_on_screen(rest, Vector3(0.0, T.BAT_PLANE_Y, -7.4)) and _on_screen(rest, Vector3(3.5, T.BAT_PLANE_Y, -7.0))
		and _on_screen(rest, Vector3(-3.5, T.BAT_PLANE_Y, -7.0)))
	var zone_l := rest + Vector3(T.CAM_ZONE_SIDE, 0.0, -T.CAM_ZONE_BACK)
	var zone_r := rest + Vector3(-T.CAM_ZONE_SIDE, 0.0, -T.CAM_ZONE_BACK)
	check("framing in the side zones: everything still in view", _framing_ok(zone_l) == "" and _framing_ok(zone_r) == "",
		_framing_ok(zone_l) + _framing_ok(zone_r))
	var slide_max := 6.0 * pow(1.2, 1.5)
	check("framing at the biggest ball slide (7.9 ft either way): everything still in view",
		_framing_ok(rest + Vector3(slide_max, 0.0, 0.0)) == "" and _framing_ok(rest + Vector3(-slide_max, 0.0, 0.0)) == "",
		_framing_ok(rest + Vector3(slide_max, 0.0, 0.0)))

	# --- zones mode ---
	check("camera mode dial starts on zones", T.CAM_MODE == "zones")
	var rig = CamRig.new()
	rig.mode = "zones"
	rig.set_pointer(0.5, true)
	for i in range(60):
		rig.update(dt, false)
	check("zones: pointer in the middle: camera at rest", rig.position().distance_to(rest) < 0.001)
	rig.set_pointer(0.1, true)
	for i in range(90):
		rig.update(dt, false)
	check("zones: pointer at the left edge: camera 2 ft towards screen-left (world +x) and 2 ft further back",
		rig.zone == -1 and rig.position().distance_to(rest + Vector3(2.0, 0.0, -2.0)) < 0.01, str(rig.position()))
	rig.set_pointer(0.5, true)
	for i in range(30):
		rig.update(dt, false)
	check("zones: back at 50% the camera is still in the left zone (sticky until 55%)",
		rig.zone == -1 and rig.position().distance_to(rest + Vector3(2.0, 0.0, -2.0)) < 0.01)
	rig.set_pointer(0.56, true)
	rig.update(dt, false)
	var one_step: float = rig.position().x
	for i in range(12):
		rig.update(dt, false)
	var after_02: float = rig.position().x
	for i in range(80):
		rig.update(dt, false)
	check("zones: past 55% it eases back to the middle (smooth, about 0.2 s)",
		rig.zone == 0 and one_step > 1.9 and after_02 < 1.2 and after_02 > 0.3 and rig.position().distance_to(rest) < 0.01,
		"%f %f %s" % [one_step, after_02, str(rig.position())])
	rig.set_pointer(0.9, true)
	for i in range(90):
		rig.update(dt, false)
	check("zones: pointer at the right edge: camera 2 ft towards screen-right (world -x) and 2 ft back",
		rig.zone == 1 and rig.position().distance_to(rest + Vector3(-2.0, 0.0, -2.0)) < 0.01, str(rig.position()))
	rig.set_pointer(0.5, true)
	rig.update(dt, false)
	check("zones: stays right at 50% (sticky until below 45%)", rig.zone == 1)
	rig.set_pointer(0.9, false)
	for i in range(90):
		rig.update(dt, false)
	check("zones: when the point is not live or the mouse is released the camera goes to the middle",
		rig.zone == 0 and rig.position().distance_to(rest) < 0.01)
	# The ball slide is not applied in zones mode.
	rig.set_pointer(0.5, true)
	rig.on_opponent_hit(Vector3(0.0, 3.0, 4.0), Vector3(8.0, 1.0, -10.0), 1.0)
	var moved := 0.0
	for i in range(120):
		rig.update(dt, true)
		moved = maxf(moved, rig.position().distance_to(rest))
	check("zones mode ignores the ball slide: a wide opponent shot does not move the camera", moved < 0.0001, str(moved))

	# --- pull back ---
	check("pull back is off by default (dial)", T.CAM_PULL_ENABLED == false)
	var rig_p = CamRig.new()
	rig_p.mode = "ball_slide"
	rig_p.on_opponent_hit(Vector3(0.0, 3.0, 4.0), Vector3(0.0, 1.0, -40.0), 0.0)
	var z_moved := 0.0
	for i in range(120):
		rig_p.update(dt, true)
		z_moved = maxf(z_moved, absf(rig_p.position().z - rest.z))
	check("pull back off: a very fast opponent shot leaves the camera's z unchanged", z_moved < 0.0001, str(z_moved))

	# --- ball slide mode ---
	var rig_s = CamRig.new()
	rig_s.mode = "ball_slide"
	var shot_from := Vector3(0.0, 3.0, 4.0)
	var shot_vel := Vector3(5.0, 1.0, -13.37)       # line reaches x = 5 at the slide line
	rig_s.on_opponent_hit(shot_from, shot_vel, 0.0)
	rig_s.set_pointer(0.05, true)
	for i in range(11):
		rig_s.update(dt, true)
	check("ball slide: nothing happens for the first 0.2 s after the opponent's hit (and the pointer zone is ignored)",
		absf(rig_s.position().x) < 0.0001 and near(rig_s.position().z, rest.z), str(rig_s.position()))
	for i in range(45):
		rig_s.update(dt, true)
	var part_way: float = rig_s.position().x
	for i in range(240):
		rig_s.update(dt, true)
	check("ball slide: then the camera eases to the shot's line (5 ft) over about 0.75 s",
		part_way > 1.5 and part_way < 4.0 and near(rig_s.position().x, 5.0, 0.02), "%f %f" % [part_way, rig_s.position().x])
	rig_s.update(dt, false)
	for i in range(240):
		rig_s.update(dt, false)
	check("ball slide: once the ball is no longer flying at the player the camera returns to the middle",
		absf(rig_s.position().x) < 0.02, str(rig_s.position().x))
	rig_s.on_opponent_hit(shot_from, shot_vel, 0.0)
	for i in range(30):
		rig_s.update(dt, true)
	rig_s.to_rest()
	var x_at_hit: float = rig_s.position().x
	for i in range(240):
		rig_s.update(dt, true)
	check("ball slide: the player's hit (or the end of the point) sends the camera back to the middle and it rests there, table centred",
		x_at_hit > 0.05 and absf(rig_s.position().x) < 0.01 and near(rig_s.position().z, rest.z, 0.001), str(rig_s.position()))
	rig_s.toggle_mode()
	check("the C key swaps the mode", rig_s.mode == "zones")
	rig_s.toggle_mode()
	check("and swaps it back", rig_s.mode == "ball_slide")

	# --- the bat stays under the pointer after the camera has moved and turned ---
	for mode in ["zones", "ball_slide"]:
		var rig_b = CamRig.new()
		rig_b.mode = mode
		rig_b.set_pointer(0.05, true)
		rig_b.on_opponent_hit(Vector3(-1.0, 3.0, 4.0), Vector3(8.0, 1.0, -12.0), 0.5)
		var worst := 0.0
		var cam_moved := 0.0
		for i in range(90):
			rig_b.update(dt, true)
			var cam_pos: Vector3 = rig_b.position()
			cam_moved = maxf(cam_moved, cam_pos.distance_to(rest))
			for pointer in [Vector2(100.0, 650.0), Vector2(640.0, 500.0), Vector2(1200.0, 700.0), Vector2(900.0, 420.0)]:
				var ray := CamMath.screen_ray(cam_pos, look, T.CAM_FOV, VIEW, pointer)
				var spot = Bat.ray_to_plane(cam_pos, ray, T.BAT_PLANE_Y)
				if spot == null:
					worst = 999.0
				else:
					worst = maxf(worst, CamMath.to_screen(cam_pos, look, T.CAM_FOV, VIEW, spot).distance_to(pointer))
					worst = maxf(worst, absf(spot.y - T.BAT_PLANE_Y) * 1000.0)
		check("%s mode: with the camera moved (%.1f ft) and turned, the bat's spot on the plane is still exactly under the pointer" % [mode, cam_moved],
			cam_moved > 1.0 and worst < 0.01, str(worst))


# ---------------------------------------------------------------- opponent: its returns

## An opponent with its own copy of a level's attributes, so a test can change them.
func _opp(level: int, seed_: int, changes: Dictionary = {}, side: int = O):
	var o = Opponent.new(side, level, seed_)
	o.level = o.level.duplicate(true)
	for key in changes:
		o.level[key] = changes[key]
	return o


func _test_opponent_returns() -> void:
	check("three opponent levels are defined, weakest first", T.OPP_LEVELS.size() == 3
		and T.OPP_LEVELS[0]["rating"] < T.OPP_LEVELS[1]["rating"] and T.OPP_LEVELS[1]["rating"] < T.OPP_LEVELS[2]["rating"])
	var contact := Vector3(-1.2, 3.3, 5.0)       # where the opponent meets the ball
	var from := Vector3(1.0, 3.2, -3.5)          # where the player hit it from
	var kinds := ["back_at_you", "deep", "line", "cross", "drop", "safe", "overhead", "net_putaway", "float_back",
		"finish_line", "finish_cross"]
	for level in range(3):
		var opp = _opp(level, 100 + level)
		var rating: float = opp.attr("rating")
		var touch: float = opp.attr("touch")
		var bad: Array = []
		var worst_landing := 0.0
		var shots := 0
		for kind in kinds:
			for i in range(25):
				var at := contact
				if kind == "float_back":
					at = Vector3(-1.2, 3.0, 8.0)
				elif kind == "net_putaway":
					at = Vector3(-0.6, 3.6, 1.2)
				var shot: Dictionary = opp.make_return(kind, at, from, Vector2.ZERO, 1.0, 1, false)
				var t: Vector3 = shot["clean_target"]
				var depth: float = -t.z                     # feet past the net on the player's half
				var ss: float = absf(shot["spin"].x) / maxf(ShotMath.attenuate(Vector2(1.0, 0.0), at).x, 0.001)
				var wide: float = T.TABLE_HALF_WIDTH * (0.9 - 0.2 * ss)        # x of "side 1"
				var deep: float = 3.1 - 0.5 * ss                               # extra depth of "depth 1"
				var ok: bool = absf(t.x) <= 2.25 + 0.0001 and depth >= 1.0 - 0.0001 and depth <= 4.1 + 0.0001
				var speed: float = shot["speed"]
				var lo: float = opp.ball_speed(lerpf(0.5, 1.0, opp.effective_power()))
				match kind:
					"back_at_you":
						ok = ok and near(t.x, clampf(1.0 / 2.25, -1.0, 1.0) * wide, 0.01) and near(depth, 1.0 + (2.5 / 3.1) * deep, 0.01) \
							and near(speed, lo, 0.01)
					"deep":
						ok = ok and near(depth, minf(1.0 + lerpf(0.8, 1.0, rating) * deep, 4.1), 0.01) and near(speed, lo, 0.01)
					"line":
						ok = ok and t.x < 0.0 and near(t.x, maxf(-1.2 / 2.25 * wide, -2.25), 0.01) and near(depth, minf(1.0 + 1.0 * deep, 4.1), 0.01)
					"cross":
						ok = ok and t.x > 0.0 and near(t.x, minf(lerpf(0.8, 1.0, rating) * wide, 2.25), 0.01) \
							and depth >= 1.0 + 0.5 * deep - 0.01
					"drop":
						ok = ok and absf(t.x) >= lerpf(0.1, 0.3, touch) * wide - 0.01 and absf(t.x) <= lerpf(0.6, 1.0, touch) * wide + 0.01 \
							and depth >= 1.0 + lerpf(0.4, 0.0, touch) * deep - 0.01 and depth <= 1.0 + lerpf(0.6, 0.1, touch) * deep + 0.01 \
							and speed <= opp.ball_speed(lerpf(0.4, 0.1, touch)) + 0.01 and speed >= opp.ball_speed(lerpf(0.2, 0.0, touch)) - 0.01
					"safe":
						ok = ok and absf(t.x) >= 0.2 * wide - 0.01 and absf(t.x) <= 0.5 * wide + 0.01 \
							and depth >= 1.0 + 0.4 * deep - 0.01 and depth <= 1.0 + 0.7 * deep + 0.01 and near(speed, lo, 0.01)
					"overhead":
						ok = ok and depth >= 1.0 + 0.6 * deep - 0.01 and depth <= 1.0 + 0.85 * deep + 0.01 \
							and near(speed, opp.ball_speed(lerpf(0.2, 0.7, opp.effective_power())), 0.01)
					"net_putaway":
						ok = ok and absf(t.x) <= 0.6 * wide + 0.01 and depth >= 1.0 + 0.35 * deep - 0.01 and depth <= 1.0 + 0.55 * deep + 0.01 \
							and near(speed, lo, 0.01)
					"float_back":
						ok = ok and depth >= 1.0 + 0.5 * deep - 0.01 and depth <= 1.0 + 0.85 * deep + 0.01 \
							and near(speed, opp.ball_speed(lerpf(0.0, 0.4, 8.0 / 13.0)), 0.01) and shot["spin"].y == 0.0
					"finish_line":
						ok = ok and t.x < 0.0 and near(speed, opp.ball_speed(1.3), 0.01)
					"finish_cross":
						ok = ok and t.x > 0.0 and near(speed, opp.ball_speed(1.0), 0.01)
				if not ok:
					bad.append("%s -> %s speed %.2f" % [kind, str(t), speed])
				# Fly it: it must clear the net and land on its spot (backspin never happens here).
				var b = _ball(at, shot["velocity"], shot["spin"], shot["target"], -1.0)
				var res := _fly(b)
				shots += 1
				if res["ev"] != Ball.EV_BOUNCE or b.last_bounce.z >= 0.0:
					bad.append("%s did not land: ev %d from %s to %s" % [kind, res["ev"], str(at), str(shot["target"])])
				else:
					worst_landing = maxf(worst_landing, b.last_bounce.distance_to(shot["target"]))
		check("%s opponent: every return type aims inside its own range of side, depth and power (%d shots)" % [opp.level_name(), shots],
			bad.is_empty(), str(bad.slice(0, 3)))
		check("%s opponent: every return clears the net and lands within 0.05 of where it aimed (worst %.4f)" % [opp.level_name(), worst_landing],
			worst_landing <= 0.05)

	# Aim point and speed formulas.
	var opp = _opp(1, 7)
	var p: Vector3 = opp.aim_point(1.0, 1.0, 0.0)
	check("aim point: side 1 / depth 1 without sidespin is x 2.25 (0.9 of the half width), 4.1 past the net",
		near(p.x, 2.25) and near(p.z, -4.1) and near(p.y, LAND_Y), str(p))
	p = opp.aim_point(-1.0, 0.5, 1.0)
	check("aim point: full sidespin pulls the aim in (x 2.5 * 0.7, depth 1 + 0.5 * 2.6)", near(p.x, -1.75) and near(p.z, -2.3), str(p))
	check("aim point: depth 0 lands 1 ft past the net", near(opp.aim_point(0.0, 0.0, 0.0).z, -1.0))
	check("ball speed: lerp(6, 40, power) times the level's pace", near(opp.ball_speed(0.5), 23.0 * opp.attr("pace")))
	check("mirror side: an opponent built for the near end aims at the far half", _opp(1, 7, {}, P).aim_point(0.5, 0.5, 0.0).z > 0.0)

	# Spin on its returns.
	var spinner = _opp(2, 11, {"sidespin_use": 1.0, "topspin_use": 1.0})
	var with_side := 0
	var early_side := 0
	var low_side := 0
	var top_ok := true
	for i in range(200):
		var s1: Dictionary = spinner.make_return("deep", Vector3(0.0, 3.4, 5.0), from, Vector2.ZERO, 1.0, 1, false)
		if absf(s1["spin"].x) > 0.0:
			with_side += 1
			if not near(absf(s1["spin"].x), 1.0, 0.001) or s1["spin"].y != 0.0:
				top_ok = false
		elif not near(s1["spin"].y, 1.0 * ShotMath.attenuate(Vector2(0.0, 1.0), Vector3(0.0, 3.4, 5.0)).y, 0.001):
			top_ok = false
		var s2: Dictionary = spinner.make_return("deep", Vector3(0.0, 3.4, 5.0), from, Vector2.ZERO, 0.4, 1, false)
		if absf(s2["spin"].x) > 0.0:
			early_side += 1
		var s3: Dictionary = spinner.make_return("deep", Vector3(0.0, 2.7, 5.0), from, Vector2.ZERO, 1.0, 1, false)
		if absf(s3["spin"].x) > 0.0:
			low_side += 1
	check("sidespin on returns: about every other time when it has time, height and room (%d of 200)" % with_side,
		with_side > 70 and with_side < 130)
	check("sidespin on returns: never when rushed (under 0.5 s) or when the ball is too low", early_side == 0 and low_side == 0)
	check("spin on returns: drives carry topspin lerp(0.1, 1, topspin_use); sidespin of 0.3 or more wipes it out (same rule as the player)", top_ok)
	var no_spin = _opp(0, 3)
	var any_side := false
	for i in range(100):
		if absf(no_spin.make_return("deep", Vector3(0.0, 3.4, 5.0), from, Vector2.ZERO, 1.0, 1, false)["spin"].x) > 0.0:
			any_side = true
	check("the Easy opponent (sidespin_use 0) never adds sidespin", not any_side)


# ---------------------------------------------------------------- opponent: what it chooses

func _test_opponent_choices() -> void:
	var net_top: float = T.TABLE_TOP_Y + T.NET_HEIGHT
	var normal_apex := Vector3(0.0, 3.6, 4.0)
	var opp = _opp(1, 21)
	check("a bounce rising above 4.5: overhead put-away", opp.choose_kind(Vector3(0.0, 4.6, 3.5), Vector3(0.0, 4.6, 3.5)) == "overhead")
	check("a pop-up near the net (within 1.8, more than 0.5 above it): net put-away",
		opp.choose_kind(Vector3(0.0, net_top + 0.6, 1.5), Vector3(0.0, net_top + 0.6, 1.5)) == "net_putaway")
	check("a ball met far behind the table: floated back", opp.choose_kind(normal_apex, Vector3(0.0, 3.0, 7.5)) == "float_back")
	var drops := 0
	for i in range(400):
		var fresh = _opp(1, 1000 + i)
		if fresh.choose_kind(Vector3(0.0, net_top + 0.2, 1.5), Vector3(0.0, net_top + 0.2, 1.5)) == "drop":
			drops += 1
	check("a low ball near the net starts a run of drop shots about 60%% of the time (%d of 400)" % drops, drops > 200 and drops < 280)
	var runner = _opp(1, 5)
	var low_near := Vector3(0.0, net_top + 0.2, 1.5)
	var tries := 0
	while runner._drop_run == 0 and tries < 50:
		runner.choose_kind(low_near, low_near)
		tries += 1
	var run_len := 1
	while runner._drop_run > 0 and run_len < 20:
		if runner.choose_kind(low_near, low_near) != "drop":
			break
		run_len += 1
	check("a run of drop shots lasts 5 to 9 shots (%d)" % run_len, run_len >= 5 and run_len <= 9)
	var runner2 = _opp(1, 6)
	tries = 0
	while runner2._drop_run == 0 and tries < 50:
		runner2.choose_kind(low_near, low_near)
		tries += 1
	var ender: String = runner2.choose_kind(normal_apex, normal_apex)
	check("a deep ball during a drop-shot run is answered with a finisher", ender == "finish_line" or ender == "finish_cross", ender)

	# Rally pattern: back at you 3-5 times, then one finisher.
	var pat = _opp(1, 31)
	pat._pattern = true
	pat._pattern_left = 4
	var seq: Array = []
	for i in range(6):
		seq.append(pat.choose_kind(normal_apex, normal_apex))
	check("pattern rally: 'back at you' the set number of times, then a finisher, then the pattern starts again",
		seq.slice(0, 4) == ["back_at_you", "back_at_you", "back_at_you", "back_at_you"]
		and (seq[4] == "finish_line" or seq[4] == "finish_cross") and seq[5] == "back_at_you", str(seq))
	var line_count := 0
	for i in range(600):
		if pat._finisher() == "finish_line":
			line_count += 1
	check("finishers: down the line 5 times in 6 (%d of 600), at power 1.3 against 1.0 for the cross one" % line_count,
		line_count > 460 and line_count < 540 and near(T.OPP_FINISH_LINE_POWER, 1.3) and near(T.OPP_FINISH_CROSS_POWER, 1.0))
	var lengths_ok := true
	for i in range(100):
		var o2 = _opp(1, 2000 + i)
		var fake = Rally.new()
		fake.start_match(P)
		o2.update(1.0 / 60.0, fake)
		if o2._pattern_left < 3 or o2._pattern_left > 5:
			lengths_ok = false
	check("pattern rally: the count is 3 to 5", lengths_ok)

	# Free mix: the weights 2 / 2 / 1 / 1 / 1.
	var mix = _opp(1, 41)
	mix._pattern = false
	var tally := {}
	for i in range(1400):
		var kind: String = mix.choose_kind(normal_apex, normal_apex)
		tally[kind] = tally.get(kind, 0) + 1
	check("free mix: back at you and deep twice as often as line, cross and drop",
		tally.size() == 5 and absi(tally.get("back_at_you", 0) - 400) < 70 and absi(tally.get("deep", 0) - 400) < 70
		and absi(tally.get("line", 0) - 200) < 60 and absi(tally.get("cross", 0) - 200) < 60 and absi(tally.get("drop", 0) - 200) < 60,
		str(tally))

	# After its own serve.
	var attacker = _opp(2, 51)          # Hard: finisher on its first return after serving
	attacker._pattern = false
	attacker._i_served = true
	attacker._my_returns = 0
	var first: String = attacker.choose_kind(normal_apex, normal_apex)
	check("after serving, the Hard opponent's first return is a finisher", first.begins_with("finish_"), first)
	var second_attacker = _opp(1, 52)   # Medium: one normal return, then the finisher
	second_attacker._pattern = false
	second_attacker._i_served = true
	second_attacker._my_returns = 0
	var a1: String = second_attacker.choose_kind(normal_apex, normal_apex)
	second_attacker._my_returns = 1
	var a2: String = second_attacker.choose_kind(normal_apex, normal_apex)
	check("after serving, the Medium opponent plays one normal return and then a finisher",
		not a1.begins_with("finish_") and a2.begins_with("finish_"), "%s %s" % [a1, a2])
	var easy = _opp(0, 53)
	easy._pattern = false
	easy._i_served = true
	check("the Easy opponent has no after-serve attack", not easy.choose_kind(normal_apex, normal_apex).begins_with("finish_"))


# ---------------------------------------------------------------- opponent: how it misses

func _count_errors(opp, shot_number: int, n: int) -> Dictionary:
	var out := {"errors": 0, "big": 0, "all_off_table": true, "big_deep": true}
	for i in range(n):
		var shot: Dictionary = opp.make_return("deep", Vector3(0.5, 3.3, 5.0), Vector3(0.0, 3.2, -4.0), Vector2.ZERO, 1.0, shot_number, true)
		if shot["error"] != "":
			out["errors"] += 1
			var past: float = absf(shot["target"].x) - T.TABLE_HALF_WIDTH
			if shot["error"] == "big":
				out["big"] += 1
				if past < 0.5 - 0.001 or past > 1.0 + 0.001 or not near(shot["target"].z, -4.1):
					out["big_deep"] = false
			elif past < 0.1 - 0.001 or past > 0.3 + 0.001:
				out["all_off_table"] = false
	return out


func _test_opponent_mistakes() -> void:
	# Focus errors.
	var sharp = _opp(1, 61, {"focus": 0.95})
	var dull = _opp(1, 62, {"focus": 0.1})
	var n := 1000
	var e_sharp := _count_errors(sharp, 3, n)
	var e_dull := _count_errors(dull, 3, n)
	var want_sharp := lerpf(0.5, 0.2, 0.95) * n
	var want_dull := lerpf(0.5, 0.2, 0.1) * n
	check("focus errors: an opponent with low focus misses far more often (%d against %d per 1000 shots)" % [e_dull["errors"], e_sharp["errors"]],
		e_dull["errors"] > e_sharp["errors"] * 1.6 and absf(e_dull["errors"] - want_dull) < 60.0 and absf(e_sharp["errors"] - want_sharp) < 60.0)
	check("focus errors: a small error is aimed 0.1 to 0.3 past the side of the table",
		e_dull["all_off_table"] and e_sharp["all_off_table"])
	check("focus errors: some are big ones, 0.5 to 1 past the side at full depth (more of them at low focus)",
		e_dull["big"] > 0 and e_dull["big_deep"] and e_sharp["big_deep"]
		and float(e_dull["big"]) / e_dull["errors"] > float(e_sharp["big"]) / maxf(e_sharp["errors"], 1.0))
	check("focus errors: never on its first two shots of a rally",
		_count_errors(dull, 1, 300)["errors"] == 0 and _count_errors(dull, 2, 300)["errors"] == 0)
	check("focus errors: never with perfect focus", _count_errors(_opp(1, 63, {"focus": 1.0}), 5, 300)["errors"] == 0)
	var err_shot: Dictionary = {}
	for i in range(200):
		err_shot = dull.make_return("deep", Vector3(0.5, 3.3, 5.0), Vector3(0.0, 3.2, -4.0), Vector2.ZERO, 1.0, 4, true)
		if err_shot["error"] != "":
			break
	var r = Rally.new()
	r.start_match(P)
	r.ball.pos = Vector3(0.5, 3.3, 5.0)
	r.launch(O, err_shot["velocity"], false, err_shot["spin"], err_shot["target"])
	var res := _run_until_point(r)
	check("focus errors: such a shot really goes out and loses the point", err_shot["error"] != "" and res["winner"] == P
		and res["reason"] == Rally.Reason.OUT, str(res))

	# Misreading the player's sidespin.
	var deft = _opp(2, 71, {"spin_reading": 1.0, "touch": 1.0, "focus": 1.0, "sidespin_use": 0.0})
	var clumsy = _opp(0, 72, {"spin_reading": 0.3, "touch": 0.2, "focus": 0.5, "sidespin_use": 0.0})
	var blind = _opp(0, 73, {"spin_reading": 0.0, "touch": 0.0, "sidespin_use": 0.0})
	var incoming := Vector2(0.6, 0.0)
	var miss_deft := 0
	var miss_clumsy := 0
	var drift_right := true
	var straight_ok := true
	for i in range(400):
		for o in [deft, clumsy]:
			o.last_ball_speed = 14.0
			var shot: Dictionary = o.make_return("deep", Vector3(0.0, 3.3, 5.0), Vector3(0.0, 3.2, -4.0), incoming, 0.4, 1, false)
			var drift: float = shot["target"].distance_to(shot["clean_target"])
			if shot["misread"]:
				if o == deft:
					miss_deft += 1
				else:
					miss_clumsy += 1
				if drift < 0.8:
					drift_right = false
			elif drift > 0.001:
				straight_ok = false
	check("spin reading: a deft opponent misreads the player's sidespin far less often (%d against %d of 400)" % [miss_deft, miss_clumsy],
		miss_deft < miss_clumsy * 0.5 and miss_clumsy > 200)
	check("spin reading: a correct read counters the spin and the shot goes where it was aimed", straight_ok)
	check("spin reading: a misread spins the wrong way and the shot drifts well off its aim", drift_right)
	blind.last_ball_speed = 14.0
	var blind_shot: Dictionary = blind.make_return("deep", Vector3(0.0, 3.3, 5.0), Vector3(0.0, 3.2, -4.0), incoming, 0.4, 1, false)
	var hit_at := Vector3(0.0, 3.3, 5.0)
	var clean_dir: Vector3 = blind_shot["clean_target"] - hit_at
	var real_dir: Vector3 = blind_shot["target"] - hit_at
	var turn := rad_to_deg(absf(Vector2(clean_dir.x, clean_dir.z).angle_to(Vector2(real_dir.x, real_dir.z))))
	check("spin reading: with no skill it does not correct at all (shot turned by 20 degrees x 0.6 = 12)",
		blind_shot["misread"] and near(turn, 12.0, 0.05), str(turn))
	deft.last_ball_speed = 14.0
	check("spin reading: no sidespin on the ball, nothing to misread",
		deft.make_return("deep", Vector3(0.0, 3.3, 5.0), Vector3(0.0, 3.2, -4.0), Vector2.ZERO, 0.4, 1, false)["misread"] == false)

	# Tiredness.
	var fresh = _opp(1, 81)
	var tired = _opp(1, 81)
	tired.tiredness = 1.0
	var shot_fresh: Dictionary = fresh.make_return("deep", Vector3(0.0, 3.3, 5.0), Vector3(0.0, 3.2, -4.0), Vector2.ZERO, 0.4, 1, false)
	var shot_tired: Dictionary = tired.make_return("deep", Vector3(0.0, 3.3, 5.0), Vector3(0.0, 3.2, -4.0), Vector2.ZERO, 0.4, 1, false)
	check("tiredness: a worn-out opponent has half the effective power", near(tired.effective_power(), fresh.effective_power() * 0.5))
	check("tiredness lowers the power of its shots (%.1f against %.1f ft/s)" % [shot_tired["speed"], shot_fresh["speed"]],
		shot_tired["speed"] < shot_fresh["speed"] - 1.0)
	check("tiredness slows its reactions", tired.reaction_delay() > fresh.reaction_delay() + 0.1)
	var weak = _opp(1, 82, {"stamina": 0.0})
	var fit = _opp(1, 83, {"stamina": 1.0})
	for o in [weak, fit]:
		for i in range(4):
			o._tire()
	check("tiredness: each shot costs 0.185 at stamina 0 and 0.05 at stamina 1", near(weak.tiredness, 0.74) and near(fit.tiredness, 0.2))
	var rr = Rally.new()
	rr.start_match(P)
	weak.update(1.0 / 60.0, rr)
	fit.update(1.0 / 60.0, rr)
	check("tiredness: between points it gets back 72.5% of that point's cost at stamina 0, all of it at stamina 1",
		near(weak.tiredness, 0.74 * (1.0 - 0.725), 0.001) and near(fit.tiredness, 0.0, 0.001), "%f %f" % [weak.tiredness, fit.tiredness])
	for i in range(10):
		weak._tire()
	check("tiredness never goes above 1", near(weak.tiredness, 1.0))

	# Reading backspin (our addition, on a dial).
	var smart = _opp(2, 91, {"rating": 1.0, "topspin_use": 1.0, "sidespin_use": 0.0})
	var naive = _opp(2, 92, {"rating": 0.0, "topspin_use": 1.0, "sidespin_use": 0.0})
	var s_smart: Dictionary = smart.make_return("deep", Vector3(0.0, 3.3, 5.0), Vector3(0.0, 3.2, -4.0), Vector2(0.0, -0.6), 0.4, 1, false)
	var s_naive: Dictionary = naive.make_return("deep", Vector3(0.0, 3.3, 5.0), Vector3(0.0, 3.2, -4.0), Vector2(0.0, -0.6), 0.4, 1, false)
	check("backspin: an opponent that drives topspin into the player's backspin drops the ball short; a clever one hits flat instead",
		T.OPP_READS_BACKSPIN and absf(s_naive["target"].z) < absf(s_smart["target"].z) - 1.0 and s_naive["speed"] < s_smart["speed"],
		"%s vs %s" % [str(s_naive["target"]), str(s_smart["target"])])


# ---------------------------------------------------------------- opponent: reading the ball and moving

## The player hits one shot at the opponent; run until the point ends or the opponent has returned it.
## Returns {"returned", "winner", "counts"}.
func _one_exchange(opp, from: Vector3, target: Vector3, time: float, spin: Vector2 = Vector2.ZERO) -> Dictionary:
	var rally = Rally.new()
	rally.start_match(P)
	opp.update(1.0 / 60.0, rally)
	rally.ball.pos = from
	var go := ShotMath.launch(from, target, time, 1.0, spin)
	rally.launch(P, go["velocity"], false, spin, target)
	var out := {"returned": false, "winner": 0}
	rally.point_ended.connect(func(w: int, _r: int) -> void: out["winner"] = w)
	for i in range(600):
		opp.update(1.0 / 60.0, rally)
		rally.step(1.0 / 60.0)
		if rally.last_hitter == O:
			out["returned"] = true
			break
		if out["winner"] != 0:
			break
	out["counts"] = opp.counts
	out["hit_pos"] = rally.last_hit_pos
	out["hit_time"] = rally.last_hit_time
	return out


func _test_opponent_movement() -> void:
	var from := Vector3(0.0, 3.2, -4.0)
	var mid := Vector3(0.5, LAND_Y, 3.0)

	# Prediction at the player's hit.
	var opp = _opp(1, 101)
	var b = _ball(from, Ball.solve_velocity(from, mid, 0.8), Vector2.ZERO, mid)
	var pred: Dictionary = opp.predict(b)
	check("prediction: it knows where and when the player's shot will bounce on its half",
		pred["ok"] and pred["bounce"].distance_to(mid) < 0.01 and near(pred["bounce_t"], 0.8, 0.01), str(pred.get("bounce")))
	check("prediction: it follows the ball to the top of its bounce", pred["apex"].z > mid.z and pred["apex"].y > LAND_Y + 0.3
		and pred["apex_t"] > pred["bounce_t"])
	var contact: Dictionary = opp.pick_contact(pred)
	check("contact: within its reach and no later than 0.5 s after the bounce",
		contact["ok"] and opp.in_reach(contact["pos"]) and contact["t"] - pred["bounce_t"] <= 0.5 + 0.01, str(contact))
	var curved = _ball(from, Ball.solve_velocity(from, mid, 0.8), Vector2(1.0, 0.0), mid)
	var pred_c: Dictionary = opp.predict(curved)
	check("prediction: uses the real spin physics (a swerving ball still bounces on its target, then kicks sideways)",
		pred_c["ok"] and pred_c["bounce"].distance_to(mid) < 0.02 and pred_c["apex"].x < pred["apex"].x - 0.3, str(pred_c.get("apex")))
	var into_net = _ball(Vector3(0.0, 2.8, -2.0), Vector3(0.0, 0.3, 12.0))
	check("prediction: a ball going into the net is read as a miss (no swing)", opp.predict(into_net)["ok"] == false)
	var going_long = _ball(from, Ball.solve_velocity(from, Vector3(0.0, LAND_Y, 6.0), 0.8))
	check("prediction: a ball going long is read as a miss (no swing)", opp.predict(going_long)["ok"] == false)

	# Reach grows with agility.
	var stiff = _opp(1, 102, {"agility": 0.0})
	var supple = _opp(1, 103, {"agility": 1.0})
	check("reach at agility 0: up to 5 high, 6 from the net, 3 wide",
		stiff.in_reach(Vector3(2.9, 4.9, 5.9)) and not stiff.in_reach(Vector3(3.1, 4.0, 5.0))
		and not stiff.in_reach(Vector3(0.0, 5.1, 5.0)) and not stiff.in_reach(Vector3(0.0, 4.0, 6.1)))
	check("reach at agility 1: up to 7 high, 9 from the net, 7 wide",
		supple.in_reach(Vector3(6.9, 6.9, 8.9)) and not supple.in_reach(Vector3(7.1, 4.0, 5.0))
		and not supple.in_reach(Vector3(0.0, 7.1, 5.0)) and not supple.in_reach(Vector3(0.0, 4.0, 9.1)))
	check("reach: never across the net", not supple.in_reach(Vector3(0.0, 4.0, -0.5)))
	check("bat speed 7 .. 40 ft/s, reaction delay 0.95 .. 0.05 s, swing time 0.1 .. 0.03 s",
		near(_opp(1, 1, {"speed": 0.0}).bat_speed(), 7.0) and near(_opp(1, 1, {"speed": 1.0}).bat_speed(), 40.0)
		and near(_opp(1, 1, {"reactions": 0.0}).reaction_delay(), 0.95) and near(_opp(1, 1, {"reactions": 1.0}).reaction_delay(), 0.05)
		and near(opp.swing_time(0.0), 0.1) and near(opp.swing_time(1.0), 0.03))

	# A whole exchange: quick opponents return the ball, slow ones are late.
	var quick = _opp(1, 111, {"reactions": 1.0, "speed": 1.0})
	var res_quick := _one_exchange(quick, from, mid, 0.8)
	check("a quick opponent returns an ordinary shot", res_quick["returned"] and quick.counts["returns"] == 1 and quick.counts["late"] == 0,
		str(quick.counts))
	check("its return starts from where the ball really was, a moment after the bounce",
		res_quick["hit_pos"].z > mid.z and res_quick["hit_time"] > 0.8)
	var slow = _opp(1, 112, {"reactions": 0.0, "speed": 1.0})
	var res_slow := _one_exchange(slow, from, Vector3(0.5, LAND_Y, 4.0), 0.5)
	check("an opponent with very slow reactions is too late for a fast shot and loses the point",
		not res_slow["returned"] and res_slow["winner"] == P and slow.counts["late"] + slow.counts["gave_up"] == 1, str(slow.counts))
	var crawler = _opp(1, 113, {"reactions": 1.0, "speed": 0.0})
	crawler.pos = Vector3(-5.5, 3.4, 6.5)
	crawler._glide_from = crawler.pos
	crawler._glide_to = crawler.pos
	var res_crawl := _one_exchange(crawler, from, Vector3(2.2, LAND_Y, 3.5), 0.45)
	var runner_bat = _opp(1, 113, {"reactions": 1.0, "speed": 1.0})
	runner_bat.pos = Vector3(-5.5, 3.4, 6.5)
	runner_bat._glide_from = runner_bat.pos
	runner_bat._glide_to = runner_bat.pos
	check("the same ball from the same spot with a fast bat is returned",
		_one_exchange(runner_bat, from, Vector3(2.2, LAND_Y, 3.5), 0.45)["returned"])
	check("an opponent with a slow bat cannot get across to a wide ball in time", T.OPP_TRAVEL_COUNTS and not res_crawl["returned"]
		and res_crawl["winner"] == P, str(crawler.counts))
	var far_pred := {"ok": true, "bounce": Vector3(3.4, LAND_Y, 2.0), "bounce_t": 0.5, "apex": Vector3(4.5, 3.6, 3.0), "apex_t": 0.8,
		"points": [[0.6, Vector3(3.6, 3.0, 2.2)], [0.7, Vector3(4.0, 3.3, 2.6)]]}
	check("a bounce that stays outside its reach gives it nothing to hit", stiff.pick_contact(far_pred)["ok"] == false
		and supple.pick_contact(far_pred)["ok"] == true)
	var late_apex := {"ok": true, "bounce": Vector3(0.0, LAND_Y, 3.0), "bounce_t": 0.5, "apex": Vector3(0.0, 4.2, 6.5), "apex_t": 1.2,
		"points": [[0.6, Vector3(0.0, 3.0, 3.5)], [0.9, Vector3(0.0, 3.8, 5.0)], [1.0, Vector3(0.0, 4.0, 5.5)]]}
	var late_pick: Dictionary = stiff.pick_contact(late_apex)
	check("contact: when the top of the bounce comes too late it takes the last reachable point inside 0.5 s",
		late_pick["ok"] and not late_pick["at_apex"] and near(late_pick["t"], 1.0), str(late_pick))
	var res_out := _one_exchange(_opp(1, 115), from, Vector3(0.0, LAND_Y, 6.5), 0.8)
	check("a ball going out is left alone and the opponent takes the point", not res_out["returned"] and res_out["winner"] == O)

	# Where it waits.
	var here = _opp(1, 121, {"positioning": 1.0})
	var spots: Array = [Vector3(2.0, LAND_Y, 3.0), Vector3(1.0, LAND_Y, 4.0), Vector3(2.0, LAND_Y, 3.5), Vector3(1.0, LAND_Y, 3.5)]
	var wait: Vector3 = here.waiting_spot(spots)
	check("waiting spot at positioning 1: at the player's average landing spot, give or take 0.2 to 0.5 sideways",
		absf(wait.x - 1.5) >= 0.2 - 0.001 and absf(wait.x - 1.5) <= 0.5 + 0.001 and near(wait.z, 3.5), str(wait))
	var nowhere = _opp(1, 122, {"positioning": 0.0})
	wait = nowhere.waiting_spot(spots)
	check("waiting spot at positioning 0: centre line (give or take), 1 ft behind its end of the table",
		absf(wait.x) >= 0.2 - 0.001 and absf(wait.x) <= 0.5 + 0.001 and near(wait.z, 5.5), str(wait))
	check("waiting spot with nothing to go on: behind its end of the table", near(here.waiting_spot([]).z, 5.5))
	var glider = _opp(1, 123)
	var rg = Rally.new()
	rg.start_match(P)
	glider.pos = Vector3(3.0, 4.0, 8.0)
	glider.update(1.0 / 60.0, rg)
	var start_gap: float = glider.pos.distance_to(glider._glide_to)
	for i in range(12):
		glider.update(1.0 / 60.0, rg)
	var gap_02: float = glider.pos.distance_to(glider._glide_to)
	for i in range(120):
		glider.update(1.0 / 60.0, rg)
	check("between shots it glides to its waiting spot, fast at first then easing in (at least 0.4 s)",
		gap_02 < start_gap * 0.7 and gap_02 > 0.05 and glider.pos.distance_to(glider._glide_to) < 0.001 and glider._glide_time >= 0.4,
		"%f -> %f" % [start_gap, gap_02])

	# Giving up.
	var quitter = _opp(1, 131, {"agility": 0.0, "rating": 0.0})
	var rq = Rally.new()
	rq.start_match(P)
	quitter.update(1.0 / 60.0, rq)
	rq.ball.pos = from
	rq.launch(P, Ball.solve_velocity(from, mid, 0.8), false, Vector2.ZERO, mid)
	quitter.update(1.0 / 60.0, rq)
	var had_plan: bool = not quitter._plan.is_empty()
	rq.ball.pos = Vector3(4.5, 3.0, 3.0)        # the ball is suddenly far out wide
	for i in range(6):
		quitter.update(1.0 / 60.0, rq)
	check("giving up: a ball wider than it can cover (4 ft at agility 0) is abandoned", had_plan and quitter._plan.is_empty()
		and quitter.counts["gave_up"] == 1, str(quitter.counts))


# ---------------------------------------------------------------- opponent: serves

func _test_opponent_serves() -> void:
	for level in range(3):
		var opp = _opp(level, 200 + level)
		var bad: Array = []
		var count := 0
		for kind in T.OPP_SERVES.keys():
			for i in range(20):
				var s: Dictionary = opp.make_serve(kind)
				var res := _serve_through_rules(O, s["from"], s)
				count += 1
				var ok: bool = s["legal"] and _serve_was_good(res, O) and near(s["from"].z, 5.0) and near(s["from"].y, 3.5)
				if ok:
					var first: Vector3 = res["bounces"][0]
					var back_spin: bool = s["spin"].y < 0.0
					if back_spin:
						ok = first.z >= 1.0 - 0.02 and first.z <= 2.0 + 0.02
					else:
						ok = first.z >= 3.0 - 0.02 and first.z <= 3.8 + 0.02
				if not ok:
					bad.append("%s %s -> %s" % [kind, str(s), str(res["bounces"])])
		check("%s opponent: all %d serves of every kind are legal: own half first (3-3.8 from the net, 1-2 with backspin), then the player's half" % [
			opp.level_name(), count], bad.is_empty(), str(bad.slice(0, 2)))

	var opp = _opp(2, 211)
	var wide: Dictionary = opp.make_serve("wide_sidespin")
	check("wide sidespin serve: starts 2.2 off centre with sidespin close to its sidespin_use (0.8), no backspin",
		near(absf(wide["from"].x), 2.2) and absf(wide["spin"].x) >= 0.6 - 0.001 and absf(wide["spin"].x) <= 0.8 + 0.001
		and wide["spin_serve"] and wide["spin"].y == 0.0, str(wide))
	var plus_side := 0
	var stays_wide := 0
	for i in range(300):
		var w: Dictionary = opp.make_serve("wide_sidespin")
		if w["from"].x > 0.0:
			plus_side += 1
		var res := _serve_through_rules(O, w["from"], w)
		if res["bounces"].size() >= 2 and signf(res["bounces"][1].x) == signf(w["from"].x) and absf(res["bounces"][1].x) > 1.8:
			stays_wide += 1
	check("wide sidespin serve: from the same side 70%% of the time (%d of 300)" % plus_side, plus_side > 180 and plus_side < 240)
	check("wide sidespin serve: lands wide on the side it started from (%d of 300)" % stays_wide, stays_wide == 300)
	var heavy: Dictionary = opp.make_serve("heavy_backspin")
	check("heavy backspin serve: full backspin from 2.2 off centre", near(heavy["spin"].y, -1.0) and near(absf(heavy["from"].x), 2.2))
	var plain: Dictionary = opp.make_serve("long_plain")
	check("long plain serve: from within 1 ft of the centre, no spin, plain serve rules",
		absf(plain["from"].x) <= 1.0 and plain["spin"] == Vector2.ZERO and plain["spin_serve"] == false)
	var crossing := 0
	for i in range(50):
		var c: Dictionary = opp.make_serve("cross_plain")
		var res := _serve_through_rules(O, c["from"], c)
		if absf(c["from"].x) >= 2.0 and res["bounces"].size() >= 2 and signf(res["bounces"][1].x) == -signf(c["from"].x):
			crossing += 1
	check("cross serve: starts 2 to 2.5 off centre and lands on the other side of the table (%d of 50)" % crossing, crossing == 50)
	var tired = _opp(2, 212)
	tired.tiredness = 1.0
	var fresh_serve: Dictionary = _opp(2, 212).make_serve("wide_sidespin")
	var tired_serve: Dictionary = tired.make_serve("wide_sidespin")
	var fresh_speed := Vector2(fresh_serve["velocity"].x, fresh_serve["velocity"].z).length()
	var tired_speed := Vector2(tired_serve["velocity"].x, tired_serve["velocity"].z).length()
	check("serve speed follows its power: a tired opponent serves slower (%.1f against %.1f ft/s on the first leg)" % [tired_speed, fresh_speed],
		tired_speed < fresh_speed - 1.0 and near(fresh_speed, lerpf(4.0, lerpf(4.0, 16.0, T.OPP_SERVE_STAT), _opp(2, 212).effective_power()), 0.01))
	check("levels use different serves: Easy only plain ones, Hard mostly the wide sidespin serve",
		T.OPP_LEVELS[0]["serves"].keys() == ["long_plain", "cross_plain"]
		and T.OPP_LEVELS[2]["serves"]["wide_sidespin"] > T.OPP_LEVELS[2]["serves"]["long_plain"])

	# In a match: it serves by itself after a pause.
	var legal_count := 0
	var kinds_seen := {}
	for seed_ in range(1, 31):
		var r2 = Rally.new()
		r2.start_match(O)
		var server = Opponent.new(O, seed_ % 3, seed_)
		var served_at := -1.0
		var good := false
		for i in range(900):
			server.update(1.0 / 60.0, r2)
			r2.step(1.0 / 60.0)
			if served_at < 0.0 and r2.phase == Rally.Phase.IN_PLAY:
				served_at = r2.time
				kinds_seen[server.last_shot["kind"]] = true
			if r2.phase == Rally.Phase.IN_PLAY and r2.own_bounces == 1 and r2.other_bounces >= 1:
				good = true
			if r2.phase == Rally.Phase.POINT_OVER:
				break
		if good and served_at >= T.OPP_SERVE_DELAY - 0.02 and r2.rules.points[O] == 1:
			legal_count += 1
	check("opponent serves by itself after a pause, legally (30 of 30 serves, %d different kinds seen)" % kinds_seen.size(),
		legal_count == 30 and kinds_seen.size() >= 4, "%d %s" % [legal_count, str(kinds_seen.keys())])


# ---------------------------------------------------------------- opponent: steering who wins

func _rules_at(player_points: int, opp_points: int):
	var rules = Rules.new()
	rules.reset(P)
	for i in range(player_points):
		rules.add_point(P)
	for i in range(opp_points):
		rules.add_point(O)
	return rules


func _test_opponent_steering() -> void:
	check("steering dial starts on 'default'", T.OPP_STEER_MODE == "default")
	var opp = _opp(1, 301)
	var even = _rules_at(3, 3)
	opp.steer_mode = "default"
	check("default: no steering, whatever the score", near(opp.steer(even, 5, 0), 0.0) and near(opp.steer(_rules_at(10, 2), 4, 0), 0.0))
	opp.steer_mode = "leans_to_win"
	check("leans to win: +0.2 after losing 2 or more in a row, -0.1 after winning 2 or more",
		near(opp.steer(even, 2, 0), 0.2) and near(opp.steer(even, 1, 0), 0.0) and near(opp.steer(even, 0, 2), -0.1))
	check("leans to win: at least 0.3 on the player's match point, +0.2 in sudden death",
		near(opp.steer(_rules_at(10, 5), 0, 1), 0.3) and near(opp.steer(_rules_at(15, 15), 0, 0), 0.3)
		and near(opp.steer(_rules_at(15, 15), 2, 0), 0.4))
	opp.steer_mode = "should_win"
	check("should win: +0.15 for each point lost in a row, flat out on the player's match point and in sudden death",
		near(opp.steer(even, 2, 0), 0.3) and near(opp.steer(_rules_at(10, 5), 0, 0), 1.0) and near(opp.steer(_rules_at(15, 15), 0, 0), 1.0))
	opp.steer_mode = "leans_to_lose"
	check("leans to lose: -0.1 / -0.15 / -0.3 after winning 1 / 2 / 3 or more in a row, -0.3 on its own match point",
		near(opp.steer(even, 0, 1), -0.1) and near(opp.steer(even, 0, 2), -0.15) and near(opp.steer(even, 0, 5), -0.3)
		and near(opp.steer(_rules_at(5, 10), 0, 0), -0.3) and near(opp.steer(even, 3, 0), 0.0))
	opp.steer_mode = "should_lose"
	check("should lose: gives up completely on its own match point and in sudden death",
		near(opp.steer(_rules_at(5, 10), 0, 0), -1.0) and near(opp.steer(_rules_at(15, 15), 0, 0), -1.0) and near(opp.steer(even, 0, 3), 0.0))
	opp.steer_mode = "training"
	check("training: always plays a little below itself", near(opp.steer(even, 0, 0), T.OPP_STEER_TRAINING) and opp.intent < 0.0)

	# What the intent does.
	var keen = _opp(1, 302)
	var plain = _opp(1, 302)
	var slack = _opp(1, 302)
	keen.intent = 1.0
	slack.intent = -1.0
	check("wanting to win raises focus, power, reactions and positioning; wanting to lose lowers them",
		keen.focus() > plain.focus() and plain.focus() > slack.focus()
		and keen.effective_power() > plain.effective_power() and plain.effective_power() > slack.effective_power()
		and keen.reaction_delay() < plain.reaction_delay() and plain.reaction_delay() < slack.reaction_delay()
		and keen.positioning() > plain.positioning() and plain.positioning() > slack.positioning())
	check("the steered values stay between 0 and 1", keen.focus() <= 1.0 and slack.focus() >= 0.0 and slack.positioning() >= 0.0)


# ---------------------------------------------------------------- full matches

func _play_match(level_near: int, level_far: int, seed_: int, far_mode: String = "default") -> Dictionary:
	var rally = Rally.new()
	var near_player = Opponent.new(P, level_near, seed_)
	var far_player = Opponent.new(O, level_far, seed_ + 1000)
	far_player.steer_mode = far_mode
	var stats := {"hits": 0, "points": 0, "finished": false, "frames": 0, "reasons": {}, "replays": 0}
	rally.ball_hit.connect(func(_side: int, _is_serve: bool) -> void: stats["hits"] += 1)
	rally.point_ended.connect(func(_winner: int, reason: int) -> void:
		stats["points"] += 1
		stats["reasons"][reason] = stats["reasons"].get(reason, 0) + 1)
	rally.point_replayed.connect(func(_reason: int) -> void: stats["replays"] += 1)
	rally.start_match(P)
	var dt := 1.0 / 60.0
	for frame in range(60 * 60 * 40):
		near_player.update(dt, rally)
		far_player.update(dt, rally)
		rally.step(dt)
		stats["frames"] = frame
		if rally.phase == Rally.Phase.MATCH_OVER:
			stats["finished"] = true
			break
	stats["score"] = [rally.rules.points[P], rally.rules.points[O]]
	stats["winner"] = rally.rules.winner()
	stats["near"] = near_player.counts
	stats["far"] = far_player.counts
	stats["tired"] = [near_player.tiredness, far_player.tiredness]
	return stats


func _valid_final(score: Array) -> bool:
	var top: int = maxi(score[0], score[1])
	var lead: int = absi(score[0] - score[1])
	if top == T.SUDDEN_DEATH_AT + 1 and lead == 1:
		return true          # won on the sudden-death point
	return top >= 11 and lead >= 2 and (top == 11 or lead == 2)


func _test_full_matches() -> void:
	var names := ["Easy", "Medium", "Hard"]
	# Same level both ends: the match must finish with a proper score.
	for level in range(3):
		var s := _play_match(level, level, 11 * (level + 1))
		var rally_len := float(s["hits"]) / maxf(float(s["points"]), 1.0)
		check("full match, %s against %s: finishes %d-%d (%d points, %.1f hits per point, %d replays, %.0f s)" % [
				names[level], names[level], s["score"][0], s["score"][1], s["points"], rally_len, s["replays"], s["frames"] / 60.0],
			s["finished"] and _valid_final(s["score"]) and s["winner"] != 0 and s["points"] == s["score"][0] + s["score"][1],
			str(s))
		check("full match at %s: there are real rallies (more than 2 hits per point on average)" % names[level], rally_len > 2.0, str(rally_len))
		check("full match at %s: both ends served and returned" % names[level],
			s["near"]["serves"] > 2 and s["far"]["serves"] > 2 and s["near"]["returns"] > 5 and s["far"]["returns"] > 5, str(s["near"]))

	# The stronger level should win.
	var pairs := [[0, 1], [1, 2], [0, 2]]
	var need := [5, 5, 6]
	for i in range(pairs.size()):
		var weak: int = pairs[i][0]
		var strong: int = pairs[i][1]
		var strong_wins := 0
		var all_finished := true
		for seed_ in range(1, 7):
			# Swap ends every other match so neither end is favoured.
			var s: Dictionary
			if seed_ % 2 == 0:
				s = _play_match(weak, strong, seed_ * 7 + i)
				if s["winner"] == O:
					strong_wins += 1
			else:
				s = _play_match(strong, weak, seed_ * 7 + i)
				if s["winner"] == P:
					strong_wins += 1
			if not (s["finished"] and _valid_final(s["score"])):
				all_finished = false
		check("level matters: %s beats %s in at least %d of 6 matches (%d), all of them finishing properly" % [
			names[strong], names[weak], need[i], strong_wins], strong_wins >= need[i] and all_finished, str(strong_wins))

	# Steering: an opponent told to lose its match points takes longer to close out, or loses.
	var easy_tired := _play_match(0, 0, 77)
	check("tiredness builds up over a match for a low-stamina opponent", easy_tired["tired"][0] > 0.2 and easy_tired["tired"][1] > 0.2,
		str(easy_tired["tired"]))
