extends RefCounted
## Shot maths: turns a swipe into a landing spot, a speed, a spin and a launch velocity.
## "dir" is the way the ball travels: +1 for the player (towards +z), -1 for the opponent.
## Plain script, no scene tree needed.

const T = preload("res://scripts/tuning.gd")
const Ball = preload("res://scripts/sim/ball.gd")

enum { SERVE_GOOD, SERVE_LONG, SERVE_SHORT, SERVE_MISS }

const _MAX_SIM_STEPS := 2400   # 10 seconds at 240 Hz


# ---------------------------------------------------------------- swipe

## k: the same swipe counts for more from deep. 6 at the net, 1 at six units back.
static func swipe_scale(bat_z: float) -> float:
	var depth := minf(absf(bat_z), T.SWIPE_DEPTH_RANGE)
	return (1.0 - depth / T.SWIPE_DEPTH_RANGE) * T.SWIPE_NET_EXTRA + 1.0


## The raw swipe, flattened and divided by k.
static func scaled_swipe(raw_swipe: Vector3, bat_z: float) -> Vector3:
	return Vector3(raw_swipe.x, 0.0, raw_swipe.z) / swipe_scale(bat_z)


## m: swipe strength, 0..1.
static func swipe_strength(d: Vector3) -> float:
	return minf(d.length(), 1.0)


# ---------------------------------------------------------------- target

## Depth along the shot's line, past the net.
static func shot_depth(m: float, control: float, near: float) -> float:
	var p := lerpf(T.SHOT_EXP_LOW_CONTROL, T.SHOT_EXP_HIGH_CONTROL, control)
	return lerpf(near, T.SHOT_FAR_Z, pow(m, p))


## Where a shot lands. hit: where the ball was struck. d: the scaled swipe.
## m: swipe strength. backspin: backspin shots cannot be dropped as short.
static func aim_target(hit: Vector3, d: Vector3, m: float, control: float = T.CONTROL,
		backspin: bool = false) -> Vector3:
	var far: float = T.SHOT_FAR_Z
	var near := lerpf(T.SHOT_NEAR_Z_SOFT, T.SHOT_NEAR_Z_HARD, m)
	if backspin:
		near = lerpf(T.SHOT_BACKSPIN_NEAR_SOFT, T.SHOT_BACKSPIN_NEAR_HARD, m)

	# The swipe's line, never flatter than SHOT_MIN_SLOPE (about 35.5 degrees off straight).
	var side := signf(d.x)
	var slope := 1000000.0
	if absf(d.x) > 0.000001:
		var raw := d.z / d.x
		slope = maxf(absf(raw), T.SHOT_MIN_SLOPE) * (-1.0 if raw < 0.0 else 1.0)
	var fwd := sin(minf(T.SHOT_ANGLE_GAIN * m, 1.0) * atan(slope))
	var to_net := sqrt(hit.z * hit.z + (hit.z / slope) * (hit.z / slope))
	var depth := shot_depth(m, control, near)

	var x := hit.x + side * fwd * (to_net + depth) / slope
	var z := hit.z + absf(fwd * (to_net + depth))

	# A little wide on a deep shot: pulled back to the edge.
	var edge: float = T.SHOT_EDGE_X
	var deep_enough: bool = z >= far - lerpf(T.SHOT_EDGE_DEPTH_LOW, T.SHOT_EDGE_DEPTH_HIGH, control)
	var margin := lerpf(T.SHOT_EDGE_MARGIN_LOW, T.SHOT_EDGE_MARGIN_HIGH, control)
	if deep_enough and absf(x) > edge and absf(x) <= edge + margin:
		x = edge * signf(x)

	# Still wide: shorten the shot so it reaches the side line instead (low control overshoots).
	if absf(x) > edge:
		var s := side if side != 0.0 else signf(x)
		var dx := edge * s - hit.x
		var along := sqrt(dx * dx + (slope * dx) * (slope * dx))
		var corner := Vector2(edge * s - hit.x, far - hit.z).length()
		var reach := minf(along, corner) * lerpf(T.SHOT_OVERREACH_LOW, T.SHOT_OVERREACH_HIGH, control)
		depth = lerpf(near, maxf(reach - to_net, near), m)
		x = hit.x + side * fwd * (to_net + depth) / slope
		z = hit.z + absf(fwd * (to_net + depth))

	z = maxf(z, near)
	return Vector3(x, T.TABLE_TOP_Y + T.BALL_RADIUS, z)


static func shot_speed(m: float, bat_speed: float = T.BAT_SPEED) -> float:
	var top := lerpf(T.SHOT_MAX_SPEED_LOW, T.SHOT_MAX_SPEED_HIGH, bat_speed)
	return lerpf(T.SHOT_MIN_SPEED, top, m)


static func flight_time(flat_distance: float, speed: float) -> float:
	return clampf(flat_distance / maxf(speed, 0.001), T.SHOT_MIN_TIME, T.SHOT_MAX_TIME)


# ---------------------------------------------------------------- spin

## Topspin comes by itself from a strong swipe.
static func auto_topspin(m: float) -> float:
	return clampf((m - T.TOPSPIN_FROM_M) / T.TOPSPIN_M_RANGE, 0.0, 1.0)


## How much of a spin a stat lets through (a stat of 0 gives none).
static func stat_share(stat: float) -> float:
	if stat <= 0.0:
		return 0.0
	return lerpf(T.STAT_FLOOR, 1.0, stat)


## Scale the spin the player asked for by the bat's stats.
static func apply_stats(raw: Vector2, is_serve: bool) -> Vector2:
	var side_stat: float = T.SERVE_SPIN_STAT if is_serve else T.SPIN_STAT
	var y_stat: float = T.TOPSPIN_STAT if raw.y >= 0.0 else T.CHOP_STAT
	return Vector2(raw.x * stat_share(side_stat), raw.y * stat_share(y_stat))


## Spin lost to where the ball is hit: close to the net, too high or too low.
static func attenuate(spin: Vector2, hit: Vector3) -> Vector2:
	var from_net := absf(hit.z) + T.ATTEN_PAD
	var x := spin.x * minf(from_net / T.ATTEN_LENGTH, 1.0)
	var y := spin.y * minf(from_net / (T.ATTEN_LENGTH * 0.5), 1.0)
	if x != 0.0:
		if y < 0.0:
			y *= T.ATTEN_BACK_WITH_SIDE
		elif y > 0.0:
			y *= lerpf(1.0, 0.0, minf(absf(x), T.ATTEN_TOP_SIDE_CUTOFF) / T.ATTEN_TOP_SIDE_CUTOFF)
	var comfy: float = T.TABLE_TOP_Y + T.ATTEN_BODY_HEIGHT
	var h := hit.y
	if y < 0.0:
		if h > comfy:
			y *= clampf(1.0 - T.ATTEN_BACK_HEIGHT_RATE * (h - comfy), 0.0, 1.0)
	elif y > 0.0:
		if h <= comfy:
			y *= clampf(1.0 - (comfy - h) / T.TABLE_TOP_Y, 0.0, 1.0)
		else:
			y *= clampf(1.0 - (h - comfy) / (T.ATTEN_TOP_CEILING - comfy), T.ATTEN_TOP_FLOOR, 1.0)
	return Vector2(x, y)


## Incoming sidespin: it eats your own sidespin and turns your shot.
## Returns {"own_x", "angle"}; the target is then turned by minus that angle (see turn_target).
static func meet_sidespin(own_x: float, incoming_x: float) -> Dictionary:
	var driver := 0.0
	if own_x != 0.0 and incoming_x != 0.0 and signf(own_x) == signf(incoming_x):
		driver = absf(incoming_x + own_x) * 0.5
	else:
		driver = maxf(absf(incoming_x) - absf(own_x), 0.0)
	return {
		"own_x": signf(own_x) * maxf(absf(own_x) - absf(incoming_x), 0.0),
		"angle": lerpf(0.0, deg_to_rad(T.SIDE_TURN_MAX_DEG) * signf(incoming_x), minf(driver, 1.0)),
	}


## Turn a target around the hit point by minus "angle" (radians, about the up axis).
## A positive angle swings a +z shot towards -x and a -z shot towards +x.
static func turn_target(target: Vector3, hit: Vector3, angle: float) -> Vector3:
	var v := target - hit
	var a := -angle
	return Vector3(hit.x + v.x * cos(a) + v.z * sin(a), target.y, hit.z - v.x * sin(a) + v.z * cos(a))


## Incoming backspin against your topspin: the ball drops short unless your
## topspin is stronger. Flat hits and backspin replies are not affected.
## Returns {"own", "travel" (share of the way the target keeps), "speed" (speed share)}.
static func meet_backspin(own: Vector2, incoming_y: float) -> Dictionary:
	if not (incoming_y < 0.0 and own.y >= 0.0):
		return {"own": own, "travel": 1.0, "speed": 1.0}
	var i := clampf(incoming_y, -1.0, 0.0)
	var o := clampf(T.BACKSPIN_OWN_GAIN * own.y, 0.0, 1.0)
	var net := maxf(i + o, 0.0)
	var p := o * (1.0 - net)
	return {
		"own": Vector2(own.x * lerpf(1.0, T.BACKSPIN_DROP_SIDE, p), net - T.BACKSPIN_LEFTOVER),
		"travel": lerpf(1.0, T.BACKSPIN_DROP_TARGET, p),
		"speed": lerpf(1.0, T.BACKSPIN_DROP_SPEED, p),
	}


## Apply both "meeting the other player's spin" rules to a planned shot.
## Returns {"target", "spin", "speed"}.
static func meet_incoming(hit: Vector3, target: Vector3, own: Vector2, incoming: Vector2) -> Dictionary:
	var side := meet_sidespin(own.x, incoming.x)
	var spin := Vector2(side["own_x"], own.y)
	var aim := turn_target(target, hit, side["angle"])
	var back := meet_backspin(spin, incoming.y)
	var travel: float = back["travel"]
	aim = Vector3(hit.x + (aim.x - hit.x) * travel, aim.y, hit.z + (aim.z - hit.z) * travel)
	return {"target": aim, "spin": back["own"], "speed": back["speed"]}


## Short words for the spin label, e.g. "topspin 0.6" or "backspin 0.8 + side L 0.5".
static func spin_text(spin: Vector2) -> String:
	var parts: Array = []
	if spin.y > 0.05:
		parts.append("topspin %.1f" % spin.y)
	elif spin.y < -0.05:
		parts.append("backspin %.1f" % -spin.y)
	if absf(spin.x) > 0.05:
		parts.append("side %s %.1f" % ["L" if spin.x > 0.0 else "R", absf(spin.x)])
	if parts.is_empty():
		return "flat"
	return " + ".join(parts)


# ---------------------------------------------------------------- launch

## Launch from "from" to land on "to" after about "time" seconds, with this spin.
## Adds flight time if the ball would hit the net or a table side.
## Returns {"velocity", "time", "tries", "cleared"}.
static func launch(from: Vector3, to: Vector3, time: float, dir: float,
		spin: Vector2 = Vector2.ZERO, serve_bounce: bool = false) -> Dictionary:
	var b = Ball.new()
	b.pos = from
	b.use_serve_bounce(serve_bounce)
	b.launch(Vector3.ZERO, spin, to, dir, false)
	return b.clearing_launch(to, time)


## The whole player shot. raw_spin: what the player asked for, (side -1..1, top/back -1..1).
## incoming: the spin left on the ball being hit.
static func player_shot(contact: Vector3, bat_z: float, raw_swipe: Vector3,
		raw_spin: Vector2 = Vector2.ZERO, incoming: Vector2 = Vector2.ZERO,
		control: float = T.CONTROL, bat_speed: float = T.BAT_SPEED) -> Dictionary:
	var d := scaled_swipe(raw_swipe, bat_z)
	var m := swipe_strength(d)
	var own := attenuate(apply_stats(raw_spin, false), contact)
	var aim := aim_target(contact, d, m, control, own.y < 0.0)
	var met := meet_incoming(contact, aim, own, incoming)
	var target: Vector3 = met["target"]
	var speed: float = shot_speed(m, bat_speed) * met["speed"]
	var flat := Vector2(target.x - contact.x, target.z - contact.z).length()
	var time := flight_time(flat, speed)
	var go := launch(contact, target, time, 1.0, met["spin"])
	return {
		"k": swipe_scale(bat_z),
		"d": d,
		"m": m,
		"aim": aim,
		"target": target,
		"spin": met["spin"],
		"speed": speed,
		"time": time,
		"final_time": go["time"],
		"tries": go["tries"],
		"cleared": go["cleared"],
		"velocity": go["velocity"],
		"hard": m > T.SHOT_HARD_M,
		"on_table": absf(target.x) <= T.TABLE_HALF_WIDTH and target.z > 0.0 and target.z <= T.TABLE_HALF_LENGTH,
	}


# ---------------------------------------------------------------- serve

static func serve_speed(m: float, serve_power: float = T.SERVE_POWER) -> float:
	var top := lerpf(T.SERVE_MAX_SPEED_LOW, T.SERVE_MAX_SPEED_HIGH, serve_power)
	return lerpf(T.SERVE_MIN_SPEED, top, m)


## Sideways aim of a serve from the swipe.
static func serve_side_aim(d: Vector3) -> float:
	return clampf(d.x * T.SERVE_SIDE_GAIN, -T.SERVE_SIDE_MAX, T.SERVE_SIDE_MAX)


static func _serve_x(x: float) -> float:
	if T.SERVE_KEEP_ON_TABLE:
		return clampf(x, -T.SHOT_EDGE_X, T.SHOT_EDGE_X)
	return x


## A plain serve flies on in a straight line after its first bounce, so a small
## sideways aim grows into a big one by the time it lands. With SERVE_KEEP_ON_TABLE
## the aim is held back just enough that even the deepest serve lands inside the side lines.
## from_x: where the ball is struck. first_x: where the first bounce is wanted.
## leg: feet along the table from the ball to the first bounce. bounce_from_net: first bounce to the net.
static func serve_line_limit(from_x: float, first_x: float, leg: float, bounce_from_net: float) -> float:
	if not T.SERVE_KEEP_ON_TABLE:
		return first_x
	var grow: float = (leg + bounce_from_net + T.SERVE_MAX_DEPTH) / maxf(leg, 0.01)
	var lo: float = from_x + (-T.SHOT_EDGE_X - from_x) / grow
	var hi: float = from_x + (T.SHOT_EDGE_X - from_x) / grow
	return clampf(clampf(first_x, lo, hi), -T.SHOT_EDGE_X, T.SHOT_EDGE_X)


## Fly a pretend plain serve and say how it ends.
static func serve_check(from: Vector3, vel: Vector3, dir: float) -> int:
	var b = Ball.new()
	b.pos = from
	b.use_serve_bounce(true)
	b.launch(vel, Vector2.ZERO, null, dir, false)
	b.net_margin = T.NET_CLEAR_MARGIN
	var bounces := 0
	for i in range(_MAX_SIM_STEPS):
		var ev: int = b.step(T.FIXED_DT)
		if ev == Ball.EV_SIDE and bounces > 0 and b.pos.z * dir > 0.0:
			return SERVE_LONG          # clipped the far edge of the table: too long
		if ev == Ball.EV_NET or ev == Ball.EV_SIDE:
			return SERVE_SHORT if bounces > 0 else SERVE_MISS
		if ev == Ball.EV_BOUNCE:
			bounces += 1
			var own: bool = b.last_bounce.z * dir < 0.0
			if bounces == 1:
				if not own:
					return SERVE_MISS
			elif own:
				return SERVE_SHORT
			elif absf(b.last_bounce.z) <= T.SERVE_MAX_DEPTH:
				return SERVE_GOOD
			else:
				return SERVE_LONG
		if ev == Ball.EV_FLOOR or ev == Ball.EV_OUT:
			return SERVE_MISS if bounces == 0 else SERVE_LONG
	return SERVE_LONG


## Plain serve: launch so it bounces at first_bounce (server's half), clears the
## net and lands on the other half. Too long: slow it down. Net or short: speed it up.
static func solve_serve(from: Vector3, first_bounce: Vector3, speed: float, dir: float) -> Dictionary:
	var flat := Vector2(first_bounce.x - from.x, first_bounce.z - from.z).length()
	var cur := maxf(flat / speed, T.SERVE_MIN_TIME)
	var step: float = T.SERVE_RETRY_STEP
	var last_move := 0.0
	var legal := false
	var tries := 0
	for i in range(T.SERVE_RETRY_MAX + 1):
		tries = i
		var res := serve_check(from, Ball.solve_velocity(from, first_bounce, cur), dir)
		if res == SERVE_GOOD:
			legal = true
			break
		if res == SERVE_MISS:
			break
		var move := 1.0 if res == SERVE_LONG else -1.0
		if last_move != 0.0 and move != last_move:
			step *= 0.5
		last_move = move
		cur = maxf(cur + move * step, T.SERVE_MIN_TIME)
	return {
		"velocity": Ball.solve_velocity(from, first_bounce, cur),
		"time": cur,
		"legal": legal,
		"tries": tries,
	}


## Spin serve, first leg: where it bounces on the server's half and how fast it gets there.
## side_aim: sideways aim in feet. The second leg is worked out by the ball at that bounce.
## Returns {"velocity", "first_bounce", "spin", "time"}.
static func spin_serve(from: Vector3, side_aim: float, m: float, spin: Vector2,
		serve_power: float, dir: float) -> Dictionary:
	var s := spin
	if s.y != 0.0:
		s.y = signf(s.y) * minf(absf(s.y) + T.SPIN_SERVE_Y_BONUS, 1.0)
	var from_net := 0.0
	var speed := 0.0
	var quicken := 1.0
	if s.y >= 0.0:
		from_net = lerpf(T.SPIN_SERVE_TOP_Z_LOW, T.SPIN_SERVE_TOP_Z_HIGH, s.y)
		speed = lerpf(T.SPIN_SERVE_TOP_SPEED_MIN,
			lerpf(T.SPIN_SERVE_TOP_SPEED_MAX_LOW, T.SPIN_SERVE_TOP_SPEED_MAX_HIGH, serve_power), m)
		quicken = lerpf(1.0, T.SPIN_SERVE_TOP_QUICKEN, s.y)
	else:
		from_net = lerpf(T.SPIN_SERVE_BACK_Z_LOW, T.SPIN_SERVE_BACK_Z_HIGH, -s.y)
		speed = lerpf(T.SPIN_SERVE_BACK_SPEED_MIN,
			lerpf(T.SPIN_SERVE_BACK_SPEED_MAX_LOW, T.SPIN_SERVE_BACK_SPEED_MAX_HIGH, serve_power), m)
	var first := Vector3(_serve_x(from.x + side_aim + T.SPIN_SERVE_SIDE_NUDGE * s.x),
		T.TABLE_TOP_Y + T.BALL_RADIUS, -dir * from_net)
	var flat := Vector2(first.x - from.x, first.z - from.z).length()
	var time := maxf(flat / speed / quicken, T.SERVE_MIN_TIME)
	return {
		"velocity": Ball.solve_velocity(from, first, time),
		"first_bounce": first,
		"spin": s,
		"time": time,
	}


## The whole player serve. With no spin it is the plain serve; with any spin it is the spin serve.
## Returns {"velocity", "spin", "target" (first bounce), "spin_serve", "legal", "m", "hard"}.
static func player_serve(ball_pos: Vector3, bat_z: float, raw_swipe: Vector3,
		raw_spin: Vector2 = Vector2.ZERO, serve_power: float = T.SERVE_POWER) -> Dictionary:
	var d := scaled_swipe(raw_swipe, bat_z)
	var m := swipe_strength(d)
	var spin := apply_stats(raw_spin, true)
	var out := {"d": d, "m": m, "hard": m > T.SHOT_HARD_M}
	if spin == Vector2.ZERO:
		var first := Vector3(serve_line_limit(ball_pos.x, ball_pos.x + serve_side_aim(d),
				absf(ball_pos.z) - T.SERVE_BOUNCE_Z, T.SERVE_BOUNCE_Z),
			T.TABLE_TOP_Y + T.BALL_RADIUS, -T.SERVE_BOUNCE_Z)
		var go := solve_serve(ball_pos, first, serve_speed(m, serve_power), 1.0)
		out["velocity"] = go["velocity"]
		out["spin"] = Vector2.ZERO
		out["target"] = first
		out["spin_serve"] = false
		out["legal"] = go["legal"]
		out["speed"] = serve_speed(m, serve_power)
	else:
		var leg := spin_serve(ball_pos, serve_side_aim(d), m, spin, serve_power, 1.0)
		out["velocity"] = leg["velocity"]
		out["spin"] = leg["spin"]
		out["target"] = leg["first_bounce"]
		out["spin_serve"] = true
		out["legal"] = absf(leg["first_bounce"].x) <= T.TABLE_HALF_WIDTH
	return out


# ---------------------------------------------------------------- prediction

## Where the ball will next bounce on the given side's half (-1 player, +1 opponent).
## Returns null if it will not.
static func predict_landing(ball, side: float):
	var b = ball.copy()
	for i in range(_MAX_SIM_STEPS):
		var ev: int = b.step(T.FIXED_DT)
		if ev == Ball.EV_BOUNCE and b.last_bounce.z * side > 0.0:
			return b.last_bounce
		if ev == Ball.EV_FLOOR or ev == Ball.EV_OUT:
			return null
	return null
