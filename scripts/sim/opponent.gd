extends RefCounted
## The opponent. At the moment the player hits, it flies a copy of the ball
## ahead, decides where it will meet it and what return to play, then has to
## get there in time. It can be late, out of reach, give up, aim wide when its
## focus slips, misread sidespin and get tired.
## Plain script, no scene tree needed.

const T = preload("res://scripts/tuning.gd")
const Ball = preload("res://scripts/sim/ball.gd")
const Rules = preload("res://scripts/sim/rules.gd")
const Rally = preload("res://scripts/sim/rally.gd")
const ShotMath = preload("res://scripts/sim/shot_math.gd")

const DRIVES := ["back_at_you", "deep", "line", "cross", "safe", "finish_line", "finish_cross"]

var side: int = Rules.OPP
var level_index := 0
var level: Dictionary = {}          # the attribute set in use (see OPP_LEVELS)
var rng := RandomNumberGenerator.new()
var pos := Vector3.ZERO             # where its bat is
var stroke := 0.0                   # looks only: + drawn back, - following through (feet)
var tiredness := 0.0                # 0 fresh .. 1 worn out
var steer_mode: String = T.OPP_STEER_MODE
var intent := 0.0                   # -1 wants to lose .. 1 wants to win (from steer_mode)
var last_shot: Dictionary = {}      # details of its latest return or serve
var counts := {"returns": 0, "serves": 0, "errors": 0, "late": 0, "gave_up": 0, "no_reach": 0, "misreads": 0}

var _seen_point := -1
var _seen_hit := -1
var _plan: Dictionary = {}          # the return it is trying to play
var _point_cost := 0.0              # tiredness added during this point
var _my_returns := 0                # returns made this point
var _i_served := false
var _pattern := false               # this rally: "back at you" a few times, then a finisher
var _pattern_left := 0
var _drop_run := 0                  # drop shots left in a run at the net
var _serve: Dictionary = {}
var _drift := false                 # no swing planned: just lean towards the ball
var _glide_from := Vector3.ZERO
var _glide_to := Vector3.ZERO
var _glide_time := 0.0
var _glide_t := 0.0
var _check_acc := 0.0
var _last_gap := 0.0
var _grow_count := 0


func _init(side_: int = Rules.OPP, level_: int = T.OPP_START_LEVEL, seed_: int = 1) -> void:
	side = side_
	rng.seed = seed_
	set_level(level_)
	pos = Vector3(0.0, T.BAT_REST_Y, side * (T.TABLE_HALF_LENGTH + T.OPP_WAIT_BEHIND_TABLE))
	_glide_to = pos
	_glide_from = pos


func set_level(index: int) -> void:
	level_index = clampi(index, 0, T.OPP_LEVELS.size() - 1)
	level = T.OPP_LEVELS[level_index]


func level_name() -> String:
	return str(level.get("name", "?"))


# ---------------------------------------------------------------- attributes

func attr(key: String) -> float:
	return float(level.get(key, 0.0))


func _steered(key: String, gain: float) -> float:
	return clampf(attr(key) + intent * gain, 0.0, 1.0)


func focus() -> float:
	return _steered("focus", T.OPP_STEER_GAIN)


func positioning() -> float:
	return _steered("positioning", T.OPP_STEER_POSITION_GAIN)


## 1 when fresh, OPP_TIRED_FLOOR when worn out.
func fresh_share() -> float:
	return lerpf(T.OPP_TIRED_FLOOR, 1.0, 1.0 - tiredness)


func effective_power() -> float:
	return fresh_share() * lerpf(T.OPP_POWER_FLOOR, 1.0, _steered("power", T.OPP_STEER_GAIN))


func reaction_delay() -> float:
	var r := fresh_share() * _steered("reactions", T.OPP_STEER_GAIN)
	return lerpf(T.OPP_REACT_SLOW, T.OPP_REACT_FAST, r)


func bat_speed() -> float:
	return lerpf(T.OPP_BAT_SPEED_LOW, T.OPP_BAT_SPEED_HIGH, attr("speed"))


func swing_time(shot_power: float) -> float:
	return lerpf(T.OPP_SWING_TIME_SOFT, T.OPP_SWING_TIME_HARD, clampf(shot_power, 0.0, 1.0))


func in_reach(p: Vector3) -> bool:
	var a := attr("agility")
	return p.y <= T.OPP_REACH_HEIGHT + T.OPP_REACH_HEIGHT_GAIN * a \
		and p.z * side > 0.3 \
		and absf(p.z) <= T.OPP_REACH_DEPTH + T.OPP_REACH_DEPTH_GAIN * a \
		and absf(p.x) <= T.OPP_REACH_WIDTH + T.OPP_REACH_WIDTH_GAIN * a


func _sign() -> float:
	return 1.0 if rng.randf() < 0.5 else -1.0


func _between(pair) -> float:
	return rng.randf_range(float(pair[0]), float(pair[1]))


func _weighted(weights: Dictionary) -> String:
	var total := 0.0
	for k in weights:
		total += float(weights[k])
	if total <= 0.0:
		return ""
	var roll := rng.randf() * total
	for k in weights:
		roll -= float(weights[k])
		if roll <= 0.0:
			return k
	return weights.keys()[-1]


# ---------------------------------------------------------------- steering who wins

## Work out how much it wants this point (-1..1) from the steering mode and the score.
func steer(rules, lost_running: int, won_running: int) -> float:
	var v := 0.0
	var my_mp: bool = rules.match_point(side)
	var their_mp: bool = rules.match_point(-side)
	var sudden: bool = rules.sudden_death()
	match steer_mode:
		"training":
			v = T.OPP_STEER_TRAINING
		"leans_to_win":
			if lost_running >= 2:
				v += 0.2
			if won_running >= 2:
				v -= 0.1
			if sudden:
				v += 0.2
			if their_mp:
				v = maxf(v, 0.3)
		"should_win":
			v = 0.15 * lost_running
			if their_mp or sudden:
				v = 1.0
		"leans_to_lose":
			if won_running >= 3:
				v = -0.3
			elif won_running == 2:
				v = -0.15
			elif won_running == 1:
				v = -0.1
			if my_mp:
				v = minf(v, -0.3)
		"should_lose":
			if my_mp or sudden:
				v = -1.0
	intent = clampf(v, -1.0, 1.0)
	return intent


# ---------------------------------------------------------------- reading the ball

## Fly a copy of the ball and report its bounce on this side and what follows.
## Returns {"ok", "bounce", "bounce_t", "apex", "apex_t", "points": [[t, pos], ...]}.
func predict(ball, is_serve: bool = false) -> Dictionary:
	var out := {"ok": false, "points": []}
	var b = ball.copy()
	var t := 0.0
	var bounced := false
	var own_bounce_ok := is_serve
	var have_apex := false
	for i in range(int(8.0 / T.FIXED_DT)):
		var ev: int = b.step(T.FIXED_DT)
		t += T.FIXED_DT
		if not bounced:
			if ev == Ball.EV_BOUNCE:
				if b.last_bounce.z * side > 0.0:
					bounced = true
					out["ok"] = true
					out["bounce"] = b.last_bounce
					out["bounce_t"] = t
				elif own_bounce_ok:
					own_bounce_ok = false
				else:
					break
			elif ev == Ball.EV_FLOOR or ev == Ball.EV_OUT:
				break
		else:
			if ev == Ball.EV_BOUNCE or ev == Ball.EV_FLOOR or ev == Ball.EV_OUT:
				break
			var since: float = t - out["bounce_t"]
			if since <= T.OPP_CONTACT_WINDOW:
				out["points"].append([t, b.pos])
			if not have_apex and b.vel.y <= 0.0:
				have_apex = true
				out["apex"] = b.pos
				out["apex_t"] = t
			if have_apex and since > T.OPP_CONTACT_WINDOW:
				break
	if out["ok"] and not have_apex:
		out["apex"] = b.pos
		out["apex_t"] = t
	return out


## Pick where to meet the ball: the top of the bounce if it comes soon enough and
## is in reach, else the last reachable point in the contact window.
## Returns {"ok", "pos", "t", "at_apex"}.
func pick_contact(pred: Dictionary, want_apex: bool = false) -> Dictionary:
	if not pred["ok"]:
		return {"ok": false}
	var apex_soon: bool = pred["apex_t"] - pred["bounce_t"] <= T.OPP_CONTACT_WINDOW
	if (apex_soon or want_apex) and in_reach(pred["apex"]):
		return {"ok": true, "pos": pred["apex"], "t": pred["apex_t"], "at_apex": true}
	var pts: Array = pred["points"]
	for i in range(pts.size() - 1, -1, -1):
		if in_reach(pts[i][1]):
			return {"ok": true, "pos": pts[i][1], "t": pts[i][0], "at_apex": false}
	return {"ok": false}


# ---------------------------------------------------------------- choosing a return

func _finisher() -> String:
	return _weighted({"finish_line": T.OPP_FINISH_LINE_WEIGHT, "finish_cross": T.OPP_FINISH_CROSS_WEIGHT})


## Which return to play, from how the ball will bounce.
func choose_kind(apex: Vector3, contact: Vector3) -> String:
	var net_top: float = T.TABLE_TOP_Y + T.NET_HEIGHT
	var near_net: bool = absf(apex.z) <= T.OPP_NEAR_NET
	if apex.y > T.OPP_HIGH_BALL_Y:
		return "overhead"
	if near_net and apex.y > net_top + T.OPP_POPUP_ABOVE_NET:
		_drop_run = 0
		return "net_putaway"
	if near_net:
		if _drop_run > 0:
			_drop_run -= 1
			return "drop"
		if rng.randf() < T.OPP_DROP_GAME_CHANCE:
			_drop_run = rng.randi_range(T.OPP_DROP_GAME_MIN, T.OPP_DROP_GAME_MAX) - 1
			return "drop"
	elif _drop_run > 0:
		_drop_run = 0
		return _finisher()
	if absf(contact.z) > T.OPP_LOB_FROM:
		return "float_back"
	var attack := int(attr("serve_attack"))
	if _i_served and attack > 0 and _my_returns == attack - 1:
		return _finisher()
	if _pattern:
		if _pattern_left > 0:
			_pattern_left -= 1
			return "back_at_you"
		_pattern_left = rng.randi_range(T.OPP_PATTERN_MIN, T.OPP_PATTERN_MAX)
		return _finisher()
	var pick := _weighted(T.OPP_MIX)
	return pick if pick != "" else "safe"


## Roll the details of a return: {"kind", "side" (-1..1, world x), "depth" (0..1), "power"}.
## contact: where it meets the ball. from: where the player hit the ball from.
func recipe(kind: String, contact: Vector3, from: Vector3) -> Dictionary:
	var rating := attr("rating")
	var touch := attr("touch")
	var side_val := 0.0
	var depth := 0.5
	var power_pair = [0.5, 1.0]
	var fixed_power := -1.0
	var line_side := clampf(contact.x / T.OPP_AIM_MAX_X, -1.0, 1.0)
	var line_depth := clampf((absf(contact.z) - T.OPP_AIM_NEAR) / T.OPP_AIM_DEPTH, 0.0, 1.0)
	var cross_sign := -signf(contact.x) if contact.x != 0.0 else _sign()
	var base := kind
	if kind == "finish_line":
		base = "line"
		fixed_power = T.OPP_FINISH_LINE_POWER
	elif kind == "finish_cross":
		base = "cross"
		fixed_power = T.OPP_FINISH_CROSS_POWER
	var row: Dictionary = T.OPP_RETURNS.get(base, T.OPP_RETURNS["safe"])
	match base:
		"back_at_you":
			side_val = clampf(from.x / (T.TABLE_HALF_WIDTH * T.OPP_AIM_SIDE_SHARE), -1.0, 1.0)
			depth = clampf((absf(from.z) - T.OPP_AIM_NEAR) / T.OPP_AIM_DEPTH, 0.0, 1.0)
		"line":
			side_val = line_side
			depth = line_depth
		"cross":
			side_val = cross_sign * lerpf(row["side_by_rating"][0], row["side_by_rating"][1], rating)
			depth = _between(row["depth"])
		"deep":
			side_val = _between(row["side"]) * _sign()
			depth = lerpf(row["depth_by_rating"][0], row["depth_by_rating"][1], rating)
		"drop":
			side_val = rng.randf_range(lerpf(row["side_weak"][0], row["side_deft"][0], touch),
				lerpf(row["side_weak"][1], row["side_deft"][1], touch)) * _sign()
			depth = rng.randf_range(lerpf(row["depth_weak"][0], row["depth_deft"][0], touch),
				lerpf(row["depth_weak"][1], row["depth_deft"][1], touch))
			power_pair = [lerpf(row["power_weak"][0], row["power_deft"][0], touch),
				lerpf(row["power_weak"][1], row["power_deft"][1], touch)]
		"float_back":
			side_val = _between(row["side"]) * _sign()
			depth = _between(row["depth"])
			fixed_power = lerpf(0.0, T.OPP_LOB_POWER_MAX, clampf(absf(contact.z) / T.OPP_LOB_POWER_DIST, 0.0, 1.0))
		_:
			side_val = _between(row["side"]) * _sign()
			depth = _between(row["depth"])
	if row.has("power"):
		power_pair = row["power"]
	var power := lerpf(power_pair[0], power_pair[1], effective_power())
	if fixed_power >= 0.0:
		power = fixed_power
	return {"kind": kind, "side": side_val, "depth": depth, "power": power}


## Where a (side, depth) pair lands on the player's half.
func aim_point(side_val: float, depth: float, side_spin: float) -> Vector3:
	var ss := absf(side_spin)
	var x := side_val * T.TABLE_HALF_WIDTH * (T.OPP_AIM_SIDE_SHARE - T.OPP_AIM_SIDE_SPIN_CUT * ss)
	var z := T.OPP_AIM_NEAR + depth * (T.OPP_AIM_DEPTH - T.OPP_AIM_DEPTH_SPIN_CUT * ss)
	return Vector3(clampf(x, -T.OPP_AIM_MAX_X, T.OPP_AIM_MAX_X), T.TABLE_TOP_Y + T.BALL_RADIUS,
		-side * minf(z, T.OPP_AIM_MAX_Z))


## Ball speed of a return of this power.
func ball_speed(shot_power: float) -> float:
	return lerpf(T.OPP_BALL_SPEED_LOW, T.OPP_BALL_SPEED_HIGH, shot_power) * attr("pace")


## Turn a recipe into a real shot from the ball's actual position.
## incoming: spin on the ball. prep_time: seconds since the player's hit.
## shot_number: which of its returns this is in the rally (1 = first).
## Returns {"kind", "target", "clean_target", "spin", "speed", "time", "velocity", "error", "misread", "cleared"}.
func finish_shot(rec: Dictionary, contact: Vector3, incoming: Vector2, prep_time: float,
		shot_number: int = 1, allow_errors: bool = true) -> Dictionary:
	var kind: String = rec["kind"]
	# --- its own spin ---
	var own := Vector2.ZERO
	if kind in DRIVES:
		own.y = lerpf(T.OPP_TOPSPIN_LOW, T.OPP_TOPSPIN_HIGH, attr("topspin_use"))
	if attr("sidespin_use") > 0.0 and kind != "drop" and prep_time > T.OPP_SIDESPIN_MIN_TIME \
			and contact.y - T.TABLE_TOP_Y > T.OPP_SIDESPIN_MIN_HEIGHT \
			and absf(contact.z) > T.OPP_SIDESPIN_MIN_DEPTH and rng.randf() < 0.5:
		own.x = lerpf(T.OPP_SIDESPIN_LOW, T.OPP_SIDESPIN_HIGH, attr("sidespin_use")) * _sign()
	var target := aim_point(rec["side"], rec["depth"], own.x)
	var clean := target
	own = ShotMath.attenuate(own, contact)

	# --- focus slips: aim past the side line ---
	var error := ""
	var f := focus()
	if allow_errors and shot_number >= T.OPP_ERRORS_FROM_SHOT and f < 1.0:
		if rng.randf() < lerpf(T.OPP_ERROR_CHANCE_LOW_FOCUS, T.OPP_ERROR_CHANCE_HIGH_FOCUS, f):
			var s := signf(target.x) if target.x != 0.0 else _sign()
			if rng.randf() < lerpf(T.OPP_ERROR_BIG_CHANCE_LOW_FOCUS, T.OPP_ERROR_BIG_CHANCE_HIGH_FOCUS, f):
				error = "big"
				target.x = s * (T.TABLE_HALF_WIDTH + rng.randf_range(T.OPP_ERROR_BIG_LOW, T.OPP_ERROR_BIG_HIGH))
				target.z = -side * T.OPP_AIM_MAX_Z
			else:
				error = "small"
				target.x = s * (T.TABLE_HALF_WIDTH + rng.randf_range(T.OPP_ERROR_SMALL_LOW, T.OPP_ERROR_SMALL_HIGH))

	# --- reading the player's spin ---
	var misread := false
	if absf(incoming.x) > T.SPIN_OFF_BELOW:
		var skill := (lerpf(0.0, T.OPP_READ_FROM_SPIN_READING, attr("spin_reading")) \
			+ lerpf(0.0, T.OPP_READ_FROM_TOUCH, attr("touch"))) * lerpf(T.OPP_READ_FOCUS_FLOOR, 1.0, f)
		var hard := (absf(incoming.x) + minf(last_ball_speed / T.OPP_READ_SPEED_REF, 1.0)) * 0.5
		if skill >= T.OPP_READ_MIN_SKILL:
			if rng.randf() < skill / maxf(hard, 0.001):
				own.x = -incoming.x          # counters it: the shot goes where it was aimed
			else:
				own.x = incoming.x           # spins the wrong way: the shot drifts wide
				misread = true
		else:
			misread = true
	if T.OPP_READS_BACKSPIN and incoming.y < -0.1 and own.y > 0.0 and rng.randf() < attr("rating"):
		own.y = 0.0                          # hits flat so the backspin does not drag the ball down

	var met := ShotMath.meet_incoming(contact, target, own, incoming)
	target = met["target"]
	var speed: float = ball_speed(rec["power"]) * met["speed"]
	var flat := Vector2(target.x - contact.x, target.z - contact.z).length()
	var top_time: float = T.OPP_FLOAT_MAX_TIME if kind == "float_back" else T.OPP_MAX_TIME
	var time := clampf(flat / maxf(speed, 0.01), T.OPP_MIN_TIME, top_time)
	var go := ShotMath.launch(contact, target, time, float(-side), met["spin"])
	return {
		"kind": kind, "target": target, "clean_target": clean, "spin": met["spin"], "speed": speed,
		"time": go["time"], "velocity": go["velocity"], "error": error, "misread": misread,
		"cleared": go["cleared"], "power": rec["power"],
	}


var last_ball_speed := 0.0    # speed of the ball it is about to hit (for reading spin)


## Recipe and shot in one go (used by tests).
func make_return(kind: String, contact: Vector3, from: Vector3, incoming: Vector2 = Vector2.ZERO,
		prep_time: float = 1.0, shot_number: int = 1, allow_errors: bool = true) -> Dictionary:
	return finish_shot(recipe(kind, contact, from), contact, incoming, prep_time, shot_number, allow_errors)


# ---------------------------------------------------------------- serving

## Build a serve of this kind. Returns {"kind", "from", "velocity", "spin", "target", "spin_serve", "legal"}.
func make_serve(kind: String) -> Dictionary:
	var row: Dictionary = T.OPP_SERVES.get(kind, T.OPP_SERVES["long_plain"])
	var s := _sign()
	if float(row["from"][0]) >= 2.0:
		s = 1.0 if rng.randf() < T.OPP_SERVE_SIDE_BIAS else -1.0
	var start_x := s * _between(row["from"])
	var aim_x := s * _between(row["aim"])
	var spin := Vector2.ZERO
	if row.has("side_spin"):
		var a := attr("sidespin_use")
		var size := clampf(rng.randf_range(a + row["side_spin"][0], a + row["side_spin"][1]), 0.0, 1.0)
		spin.x = size * (_sign() if row.get("either_way", false) else s)
	if row.has("back"):
		spin.y = -_between(row["back"])
	if row.has("any_y"):
		spin.y = _between(row["any_y"])
	var from := Vector3(start_x, T.SERVE_BALL_Y, side * T.SERVE_BALL_Z)
	var power := effective_power()
	var dir := float(-side)
	var out := {"kind": kind, "from": from, "spin": spin}
	if spin == Vector2.ZERO:
		var bz := rng.randf_range(T.OPP_SERVE_BOUNCE_LOW, T.OPP_SERVE_BOUNCE_HIGH)
		var leg1: float = T.SERVE_BALL_Z - bz
		var share: float = leg1 / (leg1 + bz + T.OPP_SERVE_LAND_DEPTH)
		var first := Vector3(start_x + (aim_x - start_x) * share, T.TABLE_TOP_Y + T.BALL_RADIUS, side * bz)
		var speed := lerpf(T.OPP_SERVE_SPEED_MIN,
			lerpf(T.OPP_SERVE_SPEED_MAX_LOW, T.OPP_SERVE_SPEED_MAX_HIGH, T.OPP_SERVE_STAT), power)
		var go := ShotMath.solve_serve(from, first, speed, dir)
		out["velocity"] = go["velocity"]
		out["target"] = first
		out["spin_serve"] = false
		out["legal"] = go["legal"]
	else:
		var share2: float = 0.25
		var side_aim: float = (aim_x - start_x) * share2
		var leg := ShotMath.spin_serve(from, side_aim, power, spin, T.OPP_SERVE_STAT, dir)
		out["velocity"] = leg["velocity"]
		out["spin"] = leg["spin"]
		out["target"] = leg["first_bounce"]
		out["spin_serve"] = true
		out["legal"] = true
	return out


# ---------------------------------------------------------------- every frame

func update(dt: float, rally) -> void:
	if rally.point_index != _seen_point:
		_new_point(rally)
	stroke = move_toward(stroke, 0.0, dt * 12.0) if stroke < 0.0 else stroke
	match rally.phase:
		Rally.Phase.SERVE_READY:
			if rally.server == side:
				_serve_wait(dt, rally)
			else:
				_glide(dt)
		Rally.Phase.IN_PLAY:
			if rally.hit_count != _seen_hit:
				_seen_hit = rally.hit_count
				if rally.last_hitter == -side:
					_make_plan(rally)
			if not _plan.is_empty():
				_follow_plan(dt, rally)
			elif _drift:
				var want := clampf(rally.ball.pos.x, -T.OPP_REACH_WIDTH, T.OPP_REACH_WIDTH)
				pos.x = move_toward(pos.x, want, bat_speed() * 0.5 * dt)
			else:
				_glide(dt)
		_:
			_plan = {}
			_glide(dt)


func _new_point(rally) -> void:
	_seen_point = rally.point_index
	_seen_hit = rally.hit_count
	# Rest between points: most of the point's tiredness comes back.
	var recover := lerpf(T.OPP_RECOVER_WEAK, T.OPP_RECOVER_FIT, attr("stamina"))
	tiredness = clampf(tiredness - recover * _point_cost, 0.0, 1.0)
	_point_cost = 0.0
	_my_returns = 0
	_i_served = rally.server == side
	_plan = {}
	_serve = {}
	_drift = false
	_drop_run = 0
	_pattern = rng.randf() < attr("pattern_share")
	_pattern_left = rng.randi_range(T.OPP_PATTERN_MIN, T.OPP_PATTERN_MAX)
	var lost: int = rally.streak_len if rally.streak_side == -side else 0
	var won: int = rally.streak_len if rally.streak_side == side else 0
	steer(rally.rules, lost, won)
	_start_glide(rally)


func _tire() -> void:
	var cost := lerpf(T.OPP_TIRE_COST_WEAK, T.OPP_TIRE_COST_FIT, attr("stamina"))
	cost = minf(cost, 1.0 - tiredness)
	tiredness += cost
	_point_cost += cost


## Where it waits for the next ball: drawn towards where the player usually lands the ball.
func waiting_spot(player_landings: Array) -> Vector3:
	var avg_x := 0.0
	var avg_depth: float = T.TABLE_HALF_LENGTH + T.OPP_WAIT_BEHIND_TABLE
	if player_landings.size() > 0:
		avg_depth = 0.0
		for p in player_landings:
			avg_x += p.x
			avg_depth += absf(p.z)
		avg_x /= player_landings.size()
		avg_depth /= player_landings.size()
	var c := positioning()
	var x := avg_x * c + rng.randf_range(T.OPP_WAIT_JITTER_LOW, T.OPP_WAIT_JITTER_HIGH) * _sign()
	var z := lerpf(T.TABLE_HALF_LENGTH + T.OPP_WAIT_BEHIND_TABLE, avg_depth, c)
	return Vector3(x, T.BAT_REST_Y, side * z)


func _start_glide(rally) -> void:
	_glide_from = pos
	_glide_to = waiting_spot(rally.landings[-side])
	var speed := bat_speed() * rng.randf_range(T.OPP_GLIDE_SHARE_LOW, T.OPP_GLIDE_SHARE_HIGH)
	_glide_time = maxf(pos.distance_to(_glide_to) / speed, T.OPP_GLIDE_MIN_TIME)
	_glide_t = 0.0


func _glide(dt: float) -> void:
	if _glide_t >= _glide_time:
		return
	_glide_t = minf(_glide_t + dt, _glide_time)
	var u := _glide_t / _glide_time
	pos = _glide_from.lerp(_glide_to, 1.0 - (1.0 - u) * (1.0 - u))     # ease out


func _serve_wait(dt: float, rally) -> void:
	if _serve.is_empty():
		var kind := _weighted(level.get("serves", {}))
		if kind == "":
			kind = "long_plain"
		_serve = make_serve(kind)
		if not _serve["legal"]:
			_serve = make_serve("long_plain")
	var from: Vector3 = _serve["from"]
	rally.hold_serve_ball(from.x)
	var stand := Vector3(from.x, from.y, from.z + side * 0.6)
	pos = pos.move_toward(stand, bat_speed() * 0.5 * dt)
	if rally.time - rally.serve_ready_time >= T.OPP_SERVE_DELAY:
		rally.ball.pos = from
		pos = stand
		stroke = -T.OPP_FOLLOW_SOFT * T.OPP_STROKE_LOOK_SCALE
		_tire()
		counts["serves"] += 1
		last_shot = _serve
		rally.launch(side, _serve["velocity"], true, _serve["spin"], _serve["target"], _serve["spin_serve"])
		_seen_hit = rally.hit_count
		_start_glide(rally)


func _make_plan(rally) -> void:
	_plan = {}
	_drift = false
	_check_acc = 0.0
	_grow_count = 0
	_last_gap = pos.distance_to(rally.ball.pos)
	last_ball_speed = rally.last_hit_velocity.length()
	var pred := predict(rally.ball, rally.serve_flight)
	if not pred["ok"]:
		_drift = true                 # it reads the ball as missing: no swing
		return
	var kind := choose_kind(pred["apex"], pred["apex"])
	var contact := pick_contact(pred, kind == "overhead" or kind == "net_putaway")
	if not contact["ok"]:
		counts["no_reach"] += 1
		_drift = true
		return
	if kind == "overhead" or kind == "net_putaway":
		pass
	elif absf(contact["pos"].z) > T.OPP_LOB_FROM:
		kind = "float_back"
	var rec := recipe(kind, contact["pos"], rally.last_hit_pos)
	var swing := swing_time(rec["power"])
	var ready := reaction_delay() + swing
	if T.OPP_TRAVEL_COUNTS:
		ready = reaction_delay() + maxf(swing, pos.distance_to(contact["pos"]) / bat_speed())
	_plan = {
		"recipe": rec,
		"contact": contact["pos"],
		"react_at": rally.time + reaction_delay(),
		"hit_at": rally.time + maxf(contact["t"], ready),
		"late": ready > contact["t"],
		"made_at": rally.time,
	}


func _follow_plan(dt: float, rally) -> void:
	var ball = rally.ball
	# Is this ball lost? Checked a few times a second.
	_check_acc += dt
	while _check_acc >= T.OPP_GIVEUP_CHECK:
		_check_acc -= T.OPP_GIVEUP_CHECK
		var a := attr("agility")
		var rating := attr("rating")
		var gap := pos.distance_to(ball.pos)
		_grow_count = _grow_count + 1 if gap - _last_gap > T.OPP_GIVEUP_GROW else 0
		_last_gap = gap
		var need: int = T.OPP_GIVEUP_CHECKS_GOOD if rating > T.OPP_GIVEUP_GOOD_RATING else T.OPP_GIVEUP_CHECKS
		if absf(ball.pos.x) > lerpf(T.OPP_GIVEUP_WIDE_LOW, T.OPP_GIVEUP_WIDE_HIGH, a) \
				or _grow_count >= need \
				or absf(ball.pos.z) > lerpf(T.OPP_GIVEUP_DEPTH_LOW, T.OPP_GIVEUP_DEPTH_HIGH, rating) \
				or ball.pos.y < lerpf(T.OPP_GIVEUP_LOW_BALL_LOW, T.OPP_GIVEUP_LOW_BALL_HIGH, rating):
			counts["gave_up"] += 1
			_plan = {}
			_start_glide(rally)
			return

	var contact: Vector3 = _plan["contact"]
	var rec: Dictionary = _plan["recipe"]
	if rally.time >= _plan["react_at"]:
		pos = pos.move_toward(contact, bat_speed() * dt)
		var left: float = _plan["hit_at"] - rally.time
		var back := lerpf(T.OPP_DRAWBACK_SOFT, T.OPP_DRAWBACK_HARD, clampf(rec["power"], 0.0, 1.0))
		stroke = back * T.OPP_STROKE_LOOK_SCALE * clampf(1.0 - left / 0.4, 0.0, 1.0)
	if rally.time < _plan["hit_at"]:
		return

	# Swing.
	var ok: bool = rally.can_hit(side) and ball.pos.distance_to(contact) <= T.OPP_HIT_RADIUS
	if not ok:
		counts["late"] += 1
		_plan = {}
		stroke = 0.0
		_start_glide(rally)
		return
	_my_returns += 1
	var shot := finish_shot(rec, ball.pos, ball.spin, rally.time - _plan["made_at"], _my_returns)
	if shot["error"] != "":
		counts["errors"] += 1
	if shot["misread"]:
		counts["misreads"] += 1
	counts["returns"] += 1
	last_shot = shot
	pos = ball.pos
	var through := lerpf(T.OPP_FOLLOW_SOFT, T.OPP_FOLLOW_HARD, clampf(rec["power"], 0.0, 1.0))
	stroke = -through * T.OPP_STROKE_LOOK_SCALE
	_tire()
	_plan = {}
	rally.launch(side, shot["velocity"], false, shot["spin"], shot["target"])
	_seen_hit = rally.hit_count
	_start_glide(rally)
