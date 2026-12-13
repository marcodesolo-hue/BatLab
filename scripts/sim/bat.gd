extends RefCounted
## The player's bat: where it is, how its height follows the ball,
## and a short memory of where it has been (for reading swipes).
## Plain script, no scene tree needed.

const T = preload("res://scripts/tuning.gd")

var pos := Vector3(0.0, T.BAT_REST_Y, -5.0)
var prev_pos := Vector3(0.0, T.BAT_REST_Y, -5.0)   # position at the end of last frame
var _history: Array = []                           # [time, position] pairs, oldest first
var active := true                                 # an inactive bat cannot hit and glides home
var _home_from := Vector3.ZERO
var _home_t := 0.0


## Where a ray meets the horizontal plane at plane_y. Returns null if it never does.
static func ray_to_plane(origin: Vector3, dir: Vector3, plane_y: float):
	if absf(dir.y) < 0.000001:
		return null
	var t := (plane_y - origin.y) / dir.y
	if t <= 0.0:
		return null
	return origin + dir * t


static func clamp_z(z: float) -> float:
	return clampf(z, T.BAT_Z_MIN, T.BAT_Z_MAX)


## Keep the bat inside the window sideways.
## screen_at_0 / screen_at_1 are the screen x of world x = 0 and x = 1 at the bat's depth.
static func clamp_x_to_screen(x: float, screen_at_0: float, screen_at_1: float, width: float) -> float:
	var per_unit := screen_at_1 - screen_at_0
	if absf(per_unit) < 0.000001:
		return x
	var sx := clampf(screen_at_0 + per_unit * x, 0.0, width)
	return (sx - screen_at_0) / per_unit


## Lowest height the bat may take at this depth.
static func min_height(bat_z: float) -> float:
	if absf(bat_z) <= T.BAT_TABLE_ZONE_Z:
		return T.TABLE_TOP_Y + T.BAT_MIN_ABOVE_TABLE
	return T.BAT_MIN_Y_BEHIND


## Should the bat be tracking the ball's height right now?
static func should_follow(bat_pos: Vector3, ball_pos: Vector3, ball_incoming: bool) -> bool:
	if not ball_incoming:
		return false
	if ball_pos.z > 0.0:
		return false               # ball still on the opponent's side
	if ball_pos.z < bat_pos.z:
		return false               # ball already behind the bat
	var flat := Vector2(ball_pos.x - bat_pos.x, ball_pos.z - bat_pos.z).length()
	return flat <= T.BAT_FOLLOW_RANGE


## Looks only: the bat rolls over as it moves away from the centre line.
static func tilt_deg(x: float) -> float:
	var amount := minf(absf(x) / T.BAT_TILT_FULL_X * T.BAT_TILT_MAX_DEG, T.BAT_TILT_MAX_DEG)
	return amount * signf(x)


## Switch the bat on or off (only used when REQUIRE_HOLD is on).
func set_active(on: bool) -> void:
	if on == active:
		return
	active = on
	_history.clear()
	if not on:
		_home_from = pos
		_home_t = 0.0


## An inactive bat glides to its home spot in BAT_HOME_TIME seconds.
func glide_home(dt: float) -> void:
	_home_t = minf(_home_t + dt, T.BAT_HOME_TIME)
	var u: float = _home_t / T.BAT_HOME_TIME
	pos = _home_from.lerp(T.BAT_HOME, 1.0 - (1.0 - u) * (1.0 - u))


## Call first each frame: remembers last frame's position.
func begin_frame() -> void:
	prev_pos = pos


## Put the bat at this x / z (z is clamped). Height is not touched.
func place(x: float, z: float) -> void:
	pos.x = x
	pos.z = clamp_z(z)


## Automatic height. ball_incoming = ball in play and heading to the player.
func update_height(dt: float, ball_pos: Vector3, ball_incoming: bool) -> void:
	var target: float = T.BAT_REST_Y
	var rate: float = T.BAT_REST_RATE
	if should_follow(pos, ball_pos, ball_incoming):
		target = ball_pos.y
		rate = T.BAT_FOLLOW_RATE
	var gap := absf(target - pos.y)
	var move := minf(dt * rate * gap, gap)
	pos.y += move * signf(target - pos.y)
	pos.y = clampf(pos.y, min_height(pos.z), T.BAT_MAX_Y)


## Call once per frame after the bat has been placed.
func record(time: float) -> void:
	_history.append([time, pos])
	while _history.size() > 2 and _history[1][0] <= time - T.SWIPE_WINDOW:
		_history.pop_front()


## Bat position now minus bat position about SWIPE_WINDOW seconds ago, flat (y = 0).
func swipe(time: float) -> Vector3:
	if _history.is_empty():
		return Vector3.ZERO
	var want: float = time - T.SWIPE_WINDOW
	var past: Vector3 = _history[0][1]
	if _history.size() >= 2 and _history[0][0] < want:
		var a = _history[0]
		var b = _history[1]
		var span: float = b[0] - a[0]
		if span > 0.000001:
			var f := clampf((want - a[0]) / span, 0.0, 1.0)
			past = (a[1] as Vector3).lerp(b[1], f)
	var d := pos - past
	d.y = 0.0
	return d


## Flat distance the bat moved this frame.
func frame_move_flat() -> float:
	return Vector2(pos.x - prev_pos.x, pos.z - prev_pos.z).length()


func clear_history() -> void:
	_history.clear()
