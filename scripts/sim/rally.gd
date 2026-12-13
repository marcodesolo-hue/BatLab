extends RefCounted
## One match: owns the ball and the score, steps the ball at a fixed rate and
## decides who wins each point.
## Plain script, no scene tree needed.

const T = preload("res://scripts/tuning.gd")
const Ball = preload("res://scripts/sim/ball.gd")
const Rules = preload("res://scripts/sim/rules.gd")

const PLAYER := Rules.PLAYER
const OPP := Rules.OPP

enum Phase { SERVE_READY, IN_PLAY, POINT_OVER, MATCH_OVER }
enum Reason { NET, OUT, OWN_HALF, SERVE_FAULT, DOUBLE_BOUNCE, NOT_RETURNED, TIMEOUT, VOLLEY, DOUBLE_HIT, LET }
## What it would mean if a side's bat touched the ball right now.
enum Touch { NOTHING, GOOD, VOLLEY, DOUBLE_HIT }

signal serve_ready(server: int)
signal ball_hit(side: int, is_serve: bool)
signal ball_bounced(where: Vector3)
signal point_ended(winner: int, reason: int)
signal point_replayed(reason: int)
signal match_ended(winner: int)

var ball = Ball.new()
var rules = Rules.new()
var phase: int = Phase.SERVE_READY
var server: int = PLAYER
var last_hitter := 0         # who hit the ball last (0 = nobody yet)
var serve_flight := false    # true from a serve until the receiver returns it
var own_bounces := 0         # bounces on the hitter's half since the hit
var other_bounces := 0       # bounces on the receiver's half since the hit
var touched_net := false
var time := 0.0              # match clock
var hit_count := 0           # goes up by one on every hit
var rally_hits := 0          # hits in the current point (the serve counts)
var point_index := 0         # goes up by one on every new serve
var serve_ready_time := 0.0  # match clock when the current serve was set up
var tossed := false          # the hanging serve ball has been tossed up
var last_hit_pos := Vector3.ZERO   # where the last hit happened
var last_hit_time := 0.0
var last_hit_velocity := Vector3.ZERO
var landings := {PLAYER: [], OPP: []}   # last few spots where each side's shots landed
var streak_side := 0         # who won the last point(s)
var streak_len := 0          # how many in a row

var _acc := 0.0
var _pause := 0.0
var _flight := 0.0


func start_match(first_server: int = PLAYER) -> void:
	rules.reset(first_server)
	time = 0.0
	hit_count = 0
	point_index = 0
	landings = {PLAYER: [], OPP: []}
	streak_side = 0
	streak_len = 0
	_begin_serve()


func _begin_serve() -> void:
	server = rules.server()
	phase = Phase.SERVE_READY
	last_hitter = 0
	serve_flight = false
	own_bounces = 0
	other_bounces = 0
	touched_net = false
	tossed = false
	rally_hits = 0
	point_index += 1
	serve_ready_time = time
	ball.reset(Vector3(0.0, T.SERVE_BALL_Y, server * T.SERVE_BALL_Z))
	serve_ready.emit(server)


## While a serve is waiting: hang the ball level with the server's bat.
func hold_serve_ball(bat_x: float) -> void:
	if phase != Phase.SERVE_READY or tossed:
		return
	ball.pos = Vector3(
		clampf(bat_x, -T.SERVE_BALL_MAX_X, T.SERVE_BALL_MAX_X),
		T.SERVE_BALL_Y,
		server * T.SERVE_BALL_Z)
	ball.vel = Vector3.ZERO


## Toss the hanging serve ball straight up. It can be hit on the way; if it is
## not, it hangs again when it comes back down.
func toss_serve() -> void:
	if phase != Phase.SERVE_READY or tossed:
		return
	tossed = true
	ball.vel = Vector3(0.0, T.SERVE_TOSS_VY, 0.0)


## Has the serve been waiting long enough to be hit?
func serve_armed() -> bool:
	return phase == Phase.SERVE_READY and time - serve_ready_time >= T.SERVE_ARM_DELAY


## A side may only hit a ball the other side hit that has bounced exactly once on its half.
func can_hit(side: int) -> bool:
	return phase == Phase.IN_PLAY and last_hitter == -side and other_bounces == 1


## What a touch by this side's bat would be right now.
func touch_kind(side: int) -> int:
	if phase != Phase.IN_PLAY:
		return Touch.NOTHING
	if last_hitter == -side:
		if other_bounces == 1:
			return Touch.GOOD
		if other_bounces == 0 and T.VOLLEY_LOSES_POINT and ball.pos.z * side > 0.0:
			var over_table: bool = absf(ball.pos.x) <= T.TABLE_HALF_WIDTH and absf(ball.pos.z) <= T.TABLE_HALF_LENGTH
			if over_table or not T.VOLLEY_ONLY_OVER_TABLE:
				return Touch.VOLLEY
		return Touch.NOTHING
	if last_hitter == side and time - last_hit_time > T.DOUBLE_HIT_GRACE and other_bounces == 0 \
			and ball.pos.z * side > 0.0:
		return Touch.DOUBLE_HIT
	return Touch.NOTHING


## A side touched the ball when it must not: it loses the point.
func foul(side: int, reason: int) -> void:
	_end_point(-side, reason)


## Send the ball off. Used for serves and for every return.
## spin: (side, top/back). target: where it should land (null if unknown).
## spin_serve: the serve aims itself again at its bounce on the server's half.
func launch(side: int, velocity: Vector3, is_serve: bool, spin: Vector2 = Vector2.ZERO,
		target = null, spin_serve: bool = false) -> void:
	last_hitter = side
	serve_flight = is_serve
	own_bounces = 0
	other_bounces = 0
	touched_net = false
	tossed = false
	last_hit_pos = ball.pos
	last_hit_time = time
	last_hit_velocity = velocity
	ball.use_serve_bounce(is_serve)
	ball.launch(velocity, spin, target, float(-side), spin_serve)
	phase = Phase.IN_PLAY
	hit_count += 1
	rally_hits += 1
	_acc = 0.0
	_flight = 0.0
	ball_hit.emit(side, is_serve)


## Advance the match by one frame.
func step(dt: float) -> void:
	time += dt
	match phase:
		Phase.SERVE_READY:
			if tossed:
				ball.pos.y += ball.vel.y * dt + 0.5 * T.GRAVITY * dt * dt
				ball.vel.y += T.GRAVITY * dt
				if ball.pos.y <= T.SERVE_BALL_Y and ball.vel.y < 0.0:
					tossed = false
					ball.pos.y = T.SERVE_BALL_Y
					ball.vel = Vector3.ZERO
		Phase.IN_PLAY:
			_flight += dt
			_advance_ball(dt, true)
			if phase == Phase.IN_PLAY and _flight > T.RALLY_TIMEOUT:
				_replay(Reason.TIMEOUT)
		Phase.POINT_OVER:
			_advance_ball(dt, false)
			_pause -= dt
			if _pause <= 0.0:
				_begin_serve()
		Phase.MATCH_OVER:
			_advance_ball(dt, false)


func _advance_ball(dt: float, judge: bool) -> void:
	_acc += dt
	while _acc >= T.FIXED_DT:
		_acc -= T.FIXED_DT
		var ev: int = ball.step(T.FIXED_DT)
		if judge and ev != Ball.EV_NONE:
			_judge(ev)
			if phase != Phase.IN_PLAY:
				judge = false


func _judge(ev: int) -> void:
	match ev:
		Ball.EV_NET:
			touched_net = true
		Ball.EV_BOUNCE:
			var side := PLAYER if ball.last_bounce.z < 0.0 else OPP
			ball_bounced.emit(ball.last_bounce)
			if side == last_hitter:
				if serve_flight and own_bounces == 0 and other_bounces == 0 and not touched_net:
					own_bounces = 1          # a serve's first bounce, on the server's half
				elif serve_flight:
					_end_point(-last_hitter, Reason.SERVE_FAULT)
				elif touched_net:
					_end_point(-last_hitter, Reason.NET)
				else:
					_end_point(-last_hitter, Reason.OWN_HALF)
			else:
				if serve_flight and own_bounces == 0:
					_end_point(-last_hitter, Reason.SERVE_FAULT)
				elif serve_flight and touched_net and other_bounces == 0:
					_replay(Reason.LET)      # net cord on a serve that lands in: play it again
				else:
					other_bounces += 1
					if other_bounces == 1:
						var spots: Array = landings[last_hitter]
						spots.append(ball.last_bounce)
						if spots.size() > 4:
							spots.pop_front()
					if other_bounces >= 2:
						_end_point(last_hitter, Reason.DOUBLE_BOUNCE)
		Ball.EV_FLOOR, Ball.EV_OUT:
			if other_bounces == 1:
				_end_point(last_hitter, Reason.NOT_RETURNED)
			elif serve_flight:
				_end_point(-last_hitter, Reason.SERVE_FAULT)
			elif touched_net:
				_end_point(-last_hitter, Reason.NET)
			else:
				_end_point(-last_hitter, Reason.OUT)


func _end_point(winner: int, reason: int) -> void:
	if phase != Phase.IN_PLAY:
		return
	rules.add_point(winner)
	if winner == streak_side:
		streak_len += 1
	else:
		streak_side = winner
		streak_len = 1
	if rules.is_over():
		phase = Phase.MATCH_OVER
		point_ended.emit(winner, reason)
		match_ended.emit(rules.winner())
	else:
		phase = Phase.POINT_OVER
		_pause = T.POINT_PAUSE
		point_ended.emit(winner, reason)


## Nobody scores; the same player serves again.
func _replay(reason: int) -> void:
	if phase != Phase.IN_PLAY:
		return
	phase = Phase.POINT_OVER
	_pause = T.POINT_PAUSE
	point_replayed.emit(reason)
