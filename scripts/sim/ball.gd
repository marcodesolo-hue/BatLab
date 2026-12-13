extends RefCounted
## The ball. Flight is gravity only; "spin" is a set of scripted changes to the
## velocity (speed-up and dip for topspin, float and die for backspin, a swerve
## out and back for sidespin, kicks after the bounce).
## Plain script, no scene tree needed.

const T = preload("res://scripts/tuning.gd")

enum { EV_NONE, EV_BOUNCE, EV_NET, EV_FLOOR, EV_OUT, EV_SIDE }

## What a pretend flight does first (used when planning a launch).
enum { FLIGHT_NOTHING, FLIGHT_OVER, FLIGHT_NET, FLIGHT_OUT, FLIGHT_SIDE, FLIGHT_OWN_HALF }

## Sidespin swerve states.
enum { CURVE_OFF, CURVE_ON, CURVE_DONE, CURVE_CANCELLED }

## Every field that copy() must carry over.
const _FIELDS := ["pos", "vel", "e", "mu", "net_margin", "at_rest", "last_bounce", "spin", "target",
	"has_target", "dir", "launch_vy", "fresh", "dip_pending", "bounces", "passed_net", "spin_fading",
	"curve_pending", "curve_state", "curve_base", "curve_s", "curve_t", "curve_half", "curve_x",
	"push_left", "push_sign", "kick", "serve_stage", "serve_from"]

var pos := Vector3.ZERO
var vel := Vector3.ZERO
var e: float = T.RALLY_E           # bounce "energy loss" used for table bounces
var mu: float = T.RALLY_MU         # bounce friction used for table bounces
var net_margin := 0.0              # extra net height, used only when planning shots
var at_rest := false               # true once the ball is on the floor or far away
var last_bounce := Vector3.ZERO    # where the last table bounce happened

# --- the current shot ---
var spin := Vector2.ZERO           # x: sidespin (+ swerves towards +x first), y: + topspin, - backspin
var target := Vector3.ZERO         # where this shot is meant to land
var has_target := false
var dir := 1.0                     # +1 = travelling towards +z, -1 = towards -z
var launch_vy := 0.0               # upward speed the shot was launched with
var fresh := false                 # true until the first tick after the hit
var dip_pending := false           # topspin dip not done yet
var bounces := 0                   # table bounces since the hit
var passed_net := false
var spin_fading := false           # spin fades every tick once the ball has bounced
var curve_pending := false         # start the sidespin swerve on the next tick
var curve_state: int = CURVE_OFF
var curve_base := 0.0              # sideways speed the swerve is added to
var curve_s := 0.0                 # swerve speed (ft/s)
var curve_t := 0.0                 # time since the swerve started
var curve_half := 0.0              # half of the swerve's length in seconds
var curve_x := 0.0                 # the sidespin amount the swerve was started with
var push_left := 0.0               # seconds of sideways push left after a sidespin bounce
var push_sign := 0.0
var kick := 0.0                    # fading sideways kick after a backspin + sidespin bounce
var serve_stage := 0               # 0 = normal shot, 1 = spin serve before its first bounce, 2 = after it
var serve_from := Vector3.ZERO     # where the serve was struck


func copy():
	var b = get_script().new()
	for f in _FIELDS:
		b.set(f, get(f))
	return b


## Put the ball somewhere, still, with no shot on it.
func reset(p: Vector3) -> void:
	pos = p
	vel = Vector3.ZERO
	at_rest = false
	use_serve_bounce(false)
	_clear_shot()


func _clear_shot() -> void:
	spin = Vector2.ZERO
	has_target = false
	fresh = false
	dip_pending = false
	bounces = 0
	passed_net = false
	spin_fading = false
	curve_pending = false
	curve_state = CURVE_OFF
	push_left = 0.0
	kick = 0.0
	serve_stage = 0


## Serve bounces are livelier and slide more than rally bounces.
func use_serve_bounce(is_serve: bool) -> void:
	e = T.SERVE_E if is_serve else T.RALLY_E
	mu = T.SERVE_MU if is_serve else T.RALLY_MU


## Start a shot from where the ball is now.
## spin_: (side, top/back). target_: where it should land (null if unknown).
## dir_: +1 towards +z, -1 towards -z. spin_serve: use the serve's own spin rules.
func launch(velocity: Vector3, spin_: Vector2 = Vector2.ZERO, target_ = null, dir_: float = 1.0,
		spin_serve: bool = false) -> void:
	_clear_shot()
	vel = velocity
	at_rest = false
	spin = spin_
	has_target = target_ != null
	if has_target:
		target = target_
	dir = dir_
	launch_vy = velocity.y
	fresh = true
	dip_pending = spin.y > 0.0 and has_target and not spin_serve
	curve_pending = spin.x != 0.0 and has_target
	serve_stage = 1 if spin_serve else 0
	serve_from = pos


# ---------------------------------------------------------------- pure helpers

## Velocity that takes a ball from "from" to "to" in "time" seconds under gravity.
static func solve_velocity(from: Vector3, to: Vector3, time: float) -> Vector3:
	var delta := to - from
	return Vector3(
		delta.x / time,
		delta.y / time - 0.5 * T.GRAVITY * time,
		delta.z / time)


## What a table bounce does to a velocity, before any spin.
static func bounce_velocity(v: Vector3, e_: float, mu_: float) -> Vector3:
	var keep := sqrt(1.0 - e_)
	var flat := Vector2(v.x, v.z)
	var flat_speed := flat.length()
	var grip := T.FRICTION_FACTOR * mu_ * (1.0 + keep) * absf(v.y)
	var new_speed := flat_speed * T.FRICTION_SLOW_KEEP
	if flat_speed > grip:
		new_speed = flat_speed - T.FRICTION_FAST_SHARE * grip
	if flat_speed > 0.000001:
		flat = flat * (new_speed / flat_speed)
	else:
		flat = Vector2.ZERO
	var vy := -keep * v.y
	if absf(vy) < 0.05:
		vy = 0.0
	return Vector3(flat.x, vy, flat.y)


# ---------------------------------------------------------------- stepping

## Advance the ball by dt seconds. Returns one of the EV_ values.
func step(dt: float) -> int:
	if at_rest:
		return EV_NONE
	_spin_rules(dt)

	var r: float = T.BALL_RADIUS
	var grav := Vector3(0.0, T.GRAVITY, 0.0)
	var p0 := pos
	var v0 := vel
	var p1 := p0 + v0 * dt + 0.5 * grav * dt * dt
	var v1 := v0 + grav * dt

	# --- Net: a thin box standing on the table at z = 0 ---
	var half_thick: float = T.NET_THICKNESS * 0.5
	var net_top: float = T.TABLE_TOP_Y + T.NET_HEIGHT + net_margin
	if absf(p1.x) <= T.NET_WIDTH * 0.5 + r:
		var net_side := 0.0
		var near_y := clampf(p1.y, T.TABLE_TOP_Y, net_top)
		var near_z := clampf(p1.z, -half_thick, half_thick)
		var gap_y := p1.y - near_y
		var gap_z := p1.z - near_z
		if gap_y * gap_y + gap_z * gap_z < r * r:
			# Touching the net: the ball is pushed away on the side its centre is on.
			net_side = signf(p1.z) if p1.z != 0.0 else signf(p0.z)
		elif (p0.z > 0.0) != (p1.z > 0.0):
			# Went through in one step: check the height where it crossed.
			var f := p0.z / (p0.z - p1.z)
			var cross_y := lerpf(p0.y, p1.y, f)
			if cross_y - r < net_top and cross_y + r > T.TABLE_TOP_Y:
				net_side = 1.0 if p0.z > 0.0 else -1.0
		if net_side != 0.0:
			var depth_share := maxf(r - absf(p1.z), 0.0) / r
			vel = Vector3(v1.x, -T.NET_BOUNCE * v1.y * depth_share, T.NET_BOUNCE * absf(v1.z) * net_side)
			pos = Vector3(p1.x, p1.y, net_side * (r + half_thick + 0.002))
			dip_pending = false
			curve_pending = false
			if curve_state == CURVE_ON:
				curve_state = CURVE_CANCELLED
			return EV_NET

	# --- Table top ---
	var rest_h: float = T.TABLE_TOP_Y + r
	if v1.y < 0.0 and p0.y >= rest_h - 0.02 and p1.y < rest_h:
		var g: float = -T.GRAVITY
		var disc := v0.y * v0.y + 2.0 * g * (p0.y - rest_h)
		var tc := clampf((v0.y + sqrt(maxf(disc, 0.0))) / g, 0.0, dt)
		var hit := p0 + v0 * tc + 0.5 * grav * tc * tc
		if absf(hit.x) <= T.TABLE_HALF_WIDTH and absf(hit.z) <= T.TABLE_HALF_LENGTH:
			hit.y = rest_h
			pos = hit
			vel = bounce_velocity(v0 + grav * tc, e, mu)
			last_bounce = hit
			_spin_on_bounce()
			var rem := dt - tc
			pos = pos + vel * rem + 0.5 * grav * rem * rem
			vel = vel + grav * rem
			if pos.y < rest_h:
				pos.y = rest_h
			return EV_BOUNCE

	# --- Table sides and underside ---
	var low: float = T.TABLE_TOP_Y - T.TABLE_THICKNESS
	var box_point := Vector3(
		clampf(p1.x, -T.TABLE_HALF_WIDTH, T.TABLE_HALF_WIDTH),
		clampf(p1.y, low, T.TABLE_TOP_Y),
		clampf(p1.z, -T.TABLE_HALF_LENGTH, T.TABLE_HALF_LENGTH))
	var away := p1 - box_point
	if away.length_squared() < r * r:
		var inside_flat: bool = absf(p1.x) <= T.TABLE_HALF_WIDTH and absf(p1.z) <= T.TABLE_HALF_LENGTH
		var normal := Vector3.ZERO
		if away.length() > 0.00001:
			if not (inside_flat and p1.y > T.TABLE_TOP_Y):
				normal = away.normalized()
		elif absf(p0.x) > T.TABLE_HALF_WIDTH:
			normal = Vector3(signf(p0.x), 0.0, 0.0)
			box_point.x = signf(p0.x) * T.TABLE_HALF_WIDTH
		elif absf(p0.z) > T.TABLE_HALF_LENGTH:
			normal = Vector3(0.0, 0.0, signf(p0.z))
			box_point.z = signf(p0.z) * T.TABLE_HALF_LENGTH
		elif p0.y < low:
			normal = Vector3(0.0, -1.0, 0.0)
			box_point.y = low
		if normal != Vector3.ZERO:
			var into := v1.dot(normal)
			if into < 0.0:
				v1 = v1 - 2.0 * into * normal      # mirror about the side's normal
			pos = box_point + normal * (r + 0.001)
			vel = v1
			# A table side kills all spin.
			spin = Vector2.ZERO
			dip_pending = false
			curve_pending = false
			curve_state = CURVE_OFF
			push_left = 0.0
			kick = 0.0
			return EV_SIDE

	pos = p1
	vel = v1
	if pos.z * dir > r + half_thick:
		passed_net = true

	# --- Floor and far away ---
	if pos.y - r <= T.FLOOR_Y:
		pos.y = T.FLOOR_Y + r
		vel = Vector3.ZERO
		at_rest = true
		return EV_FLOOR
	if absf(pos.x) > T.OUT_X or absf(pos.z) > T.OUT_Z:
		at_rest = true
		return EV_OUT
	return EV_NONE


# ---------------------------------------------------------------- spin in flight

func _spin_rules(dt: float) -> void:
	var ticks: float = dt / T.SPIN_TICK     # the per-tick numbers assume SPIN_TICK seconds

	# First tick after the hit (normal shots only; serves have their own rules).
	if fresh:
		fresh = false
		if serve_stage == 0:
			if spin.y > 0.0 and vel.y > 0.0:
				# Topspin: faster and flatter.
				var fast := lerpf(1.0, T.TOPSPIN_SPEED_UP, spin.y)
				vel.x *= fast
				vel.z *= fast
				vel.y *= lerpf(1.0, T.TOPSPIN_LIFT_KEEP, spin.y)
			elif spin.y < 0.0:
				# Backspin: slower and floatier.
				var slow := lerpf(1.0, T.BACKSPIN_SPEED_KEEP, -spin.y)
				vel.x *= slow
				vel.z *= slow
				vel.y *= lerpf(1.0, T.BACKSPIN_LIFT_UP, -spin.y)

	# Topspin dip, once per shot: pull the ball down onto its target.
	if dip_pending and pos.y > T.TABLE_TOP_Y and (vel.y <= 0.0 or passed_net):
		dip_pending = false
		if (target.z - pos.z) * dir > 0.0:
			var flat := Vector2(target.x - pos.x, target.z - pos.z).length()
			var speed := Vector2(vel.x, vel.z).length()
			if flat > 0.01 and speed > 0.01:
				var k := lerpf(T.TOPSPIN_DIP_QUICKEN, 1.0,
					clampf((launch_vy - T.TOPSPIN_DIP_VY_LOW) / T.TOPSPIN_DIP_VY_RANGE, 0.0, 1.0))
				vel = solve_velocity(pos, target, flat / speed * lerpf(1.0, k, spin.y))
				if spin.x != 0.0:
					curve_pending = true       # the swerve starts again from the new velocity

	# Sidespin swerve: out for the first half of the flight, back for the second.
	if curve_pending:
		curve_pending = false
		_start_curve()
	if curve_state == CURVE_ON:
		if pos.y < T.TABLE_TOP_Y:
			curve_state = CURVE_CANCELLED
		else:
			var mid := curve_t + dt * 0.5
			vel.x = curve_base + curve_s * (1.0 - mid / curve_half)
			curve_t += dt
			if curve_t >= 2.0 * curve_half:
				curve_state = CURVE_DONE
				vel.x = curve_base - curve_s

	# Sideways push and kick after a sidespin bounce.
	if push_left > 0.0:
		vel.x -= T.SIDE_PUSH_PER_TICK * push_sign * ticks
		push_left -= dt
	if absf(kick) > 0.0005:
		kick *= pow(T.SIDE_KICK_FADE, ticks)
		vel.x -= kick * ticks

	# Spin fades once the ball has bounced.
	if spin_fading and spin != Vector2.ZERO:
		spin *= pow(T.SPIN_TICK_KEEP, ticks)
		if absf(spin.x) < T.SPIN_OFF_BELOW:
			spin.x = 0.0
		if absf(spin.y) < T.SPIN_OFF_BELOW:
			spin.y = 0.0


func _start_curve() -> void:
	if not has_target or spin.x == 0.0:
		return
	var flat := Vector2(target.x - pos.x, target.z - pos.z).length()
	var speed := Vector2(vel.x, vel.z).length()
	if flat < 0.01 or speed < 0.01:
		return
	curve_half = flat / speed * 0.5
	curve_x = spin.x
	curve_s = T.SIDE_CURVE_SPEED * spin.x
	curve_base = vel.x
	curve_t = 0.0
	curve_state = CURVE_ON


# ---------------------------------------------------------------- spin at the bounce

func _spin_on_bounce() -> void:
	bounces += 1
	var own_half: bool = pos.z * dir < 0.0

	# A spin serve is aimed again at its first bounce on the server's half.
	if serve_stage == 1:
		if own_half and bounces == 1:
			_serve_reaim()
			return
		serve_stage = 0

	var first: bool = bounces == 1 or (serve_stage == 2 and bounces == 2)
	if first:
		var second_half: bool = curve_state == CURVE_DONE or (curve_state == CURVE_ON and curve_t >= curve_half)
		if spin.y > 0.0:
			vel.x *= T.TOPSPIN_BOUNCE_KEEP
			vel.z *= T.TOPSPIN_BOUNCE_KEEP
			vel.y *= lerpf(1.0, T.TOPSPIN_BOUNCE_LIFT_KEEP, spin.y)
		elif spin.y < 0.0:
			var b := -spin.y
			vel.y *= lerpf(1.0, T.BACKSPIN_BOUNCE_LIFT_KEEP, b)
			var keep: float = T.BACKSPIN_KEEP_TOWARDS_FAR if vel.z > 0.0 else T.BACKSPIN_KEEP_TOWARDS_NEAR
			var f := lerpf(1.0, keep, b)
			vel.x *= f
			vel.z *= f
		if second_half and curve_x != 0.0:
			var amount := absf(spin.x)
			if spin.y >= 0.0:
				vel *= T.SIDE_BOUNCE_KEEP
				push_left = lerpf(0.0, T.SIDE_PUSH_MAX_TIME, amount)
				push_sign = signf(curve_x)
			else:
				kick = lerpf(0.0, T.SIDE_KICK_MAX, amount) * signf(curve_x)
	curve_state = CURVE_OFF
	curve_pending = false
	spin *= T.SPIN_BOUNCE_KEEP
	spin_fading = true


func _serve_reaim() -> void:
	serve_stage = 2
	var side_spin := spin.x
	var depth := 0.0
	var time := 0.0
	if spin.y >= 0.0:
		depth = lerpf(T.SERVE2_TOP_DEPTH_LOW, T.SERVE2_TOP_DEPTH_HIGH, spin.y)
		time = lerpf(T.SERVE2_TOP_TIME_LOW, T.SERVE2_TOP_TIME_HIGH, spin.y)
	else:
		depth = lerpf(T.SERVE2_BACK_DEPTH_LOW, T.SERVE2_BACK_DEPTH_HIGH, -spin.y)
		time = T.SERVE2_BACK_TIME
	var tz := dir * depth
	var tx := pos.x
	var run := pos.z - serve_from.z
	if absf(run) > 0.001:
		tx = pos.x + (pos.x - serve_from.x) / run * (tz - pos.z)     # carry on in a straight line
	tx += T.SERVE2_SIDE_SHIFT * side_spin
	if T.SERVE_KEEP_ON_TABLE:
		tx = clampf(tx, -T.SHOT_EDGE_X, T.SHOT_EDGE_X)
	target = Vector3(tx, T.TABLE_TOP_Y + T.BALL_RADIUS, tz)
	has_target = true
	# The swerve starts again the other way.
	spin.x = -side_spin if spin.y >= 0.0 else -T.SERVE2_BACK_SIDE_KEEP * side_spin
	curve_state = CURVE_OFF
	curve_pending = spin.x != 0.0
	dip_pending = false
	fresh = false
	passed_net = false
	var plan := clearing_launch(target, time)
	vel = plan["velocity"]
	launch_vy = vel.y


# ---------------------------------------------------------------- planning a launch

## Fly a copy of this ball with the given velocity and say what happens first.
func flight_result(velocity: Vector3) -> int:
	var b = copy()
	b.vel = velocity
	b.launch_vy = velocity.y
	b.at_rest = false
	b.net_margin = T.NET_CLEAR_MARGIN
	var clear_z: float = T.BALL_RADIUS + T.NET_THICKNESS * 0.5 + 0.01
	for i in range(int(T.NET_CHECK_SECONDS / T.FIXED_DT)):
		var ev: int = b.step(T.FIXED_DT)
		match ev:
			EV_NET:
				return FLIGHT_NET
			EV_SIDE:
				return FLIGHT_SIDE
			EV_FLOOR, EV_OUT:
				return FLIGHT_OUT
			EV_BOUNCE:
				if b.last_bounce.z * dir < 0.0:
					return FLIGHT_OWN_HALF
		if b.pos.z * dir > clear_z:
			return FLIGHT_OVER
	return FLIGHT_NOTHING


## Find a launch from here to "to". If the plain launch would hit the net or a
## table side, add flight time; once it clears, come back by half steps.
## The ball's spin, target and direction must already be set.
func clearing_launch(to: Vector3, time: float) -> Dictionary:
	var cur := time
	var tries := 0
	var res := flight_result(solve_velocity(pos, to, cur))
	var blocked: bool = res == FLIGHT_NET or res == FLIGHT_SIDE or res == FLIGHT_OWN_HALF
	if blocked and to.z * dir > 0.0:
		var step: float = T.NET_RETRY_STEP
		var reversed := false
		var good := -1.0
		cur += step
		for i in range(T.NET_RETRY_MAX):
			tries += 1
			res = flight_result(solve_velocity(pos, to, cur))
			if res == FLIGHT_OVER or res == FLIGHT_OUT:
				good = cur
				if step < T.NET_RETRY_FINE:
					break
				step *= 0.5
				cur -= step
				reversed = true
			elif res == FLIGHT_NOTHING:
				good = cur
				break
			else:
				if reversed:
					step *= 0.5
				cur += step
				reversed = false
		if good > 0.0:
			cur = good
			res = FLIGHT_OVER
	return {
		"velocity": solve_velocity(pos, to, cur),
		"time": cur,
		"tries": tries,
		"cleared": res == FLIGHT_OVER or res == FLIGHT_OUT or res == FLIGHT_NOTHING,
	}
