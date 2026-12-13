extends RefCounted
## Did the bat hit the ball this frame?
## Plain script, no scene tree needed.

const T = preload("res://scripts/tuning.gd")


## A moving bat is more forgiving than a still one.
static func hit_radius(flat_move: float, speed_mult: float = T.HIT_SPEED_MULT) -> float:
	return minf((flat_move * speed_mult + 1.0) * T.HIT_BASE_RADIUS, T.HIT_MAX_RADIUS)


## Smallest distance between bat and ball over the frame, treating both as
## moving in straight lines from last frame's position to this frame's.
## This covers last frame's positions, this frame's positions and everything between.
static func closest_approach(bat_prev: Vector3, bat_now: Vector3, ball_prev: Vector3, ball_now: Vector3) -> float:
	var start := ball_prev - bat_prev
	var change := (ball_now - bat_now) - start
	var len2 := change.length_squared()
	if len2 < 0.000000000001:
		return start.length()
	var t := clampf(-start.dot(change) / len2, 0.0, 1.0)
	return (start + change * t).length()


## Cheap gate: only bother testing when bat and ball are near each other
## (now, or at the start of the frame so a huge swipe is not skipped).
static func in_range(bat_prev: Vector3, bat_now: Vector3, ball_prev: Vector3, ball_now: Vector3) -> bool:
	return bat_now.distance_to(ball_now) <= T.HIT_TEST_RANGE \
		or bat_prev.distance_to(ball_prev) <= T.HIT_TEST_RANGE


## The bat's flat movement "this frame", as it would be at the reference frame rate.
## At HIT_REFERENCE_FPS frames per second this is exactly the distance moved this frame;
## on faster or slower screens it is scaled so the hit radius feels the same.
## Set HIT_REFERENCE_FPS to 0 to use the raw per-frame distance.
static func frame_move(flat_move: float, dt: float) -> float:
	if T.HIT_REFERENCE_FPS <= 0.0 or dt <= 0.0:
		return flat_move
	return flat_move / (dt * T.HIT_REFERENCE_FPS)


## flat_move: how far the bat moved this frame (flat). Leave at -1 to measure it
## from the two bat positions.
static func is_hit(bat_prev: Vector3, bat_now: Vector3, ball_prev: Vector3, ball_now: Vector3,
		speed_mult: float = T.HIT_SPEED_MULT, flat_move: float = -1.0) -> bool:
	if not in_range(bat_prev, bat_now, ball_prev, ball_now):
		return false
	if flat_move < 0.0:
		flat_move = Vector2(bat_now.x - bat_prev.x, bat_now.z - bat_prev.z).length()
	return closest_approach(bat_prev, bat_now, ball_prev, ball_now) <= hit_radius(flat_move, speed_mult)
