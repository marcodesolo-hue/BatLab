extends RefCounted
## Camera maths: where the camera wants to be, a smooth way to get there, and
## the link between points in the world and points on the screen.
## Plain script, no scene tree needed.

const T = preload("res://scripts/tuning.gd")


## Ease "current" towards "target" like a critically damped spring.
## Returns Vector2(new value, new velocity). smooth_time is roughly how long it takes.
static func smooth_damp(current: float, target: float, velocity: float, smooth_time: float, dt: float) -> Vector2:
	var omega := 2.0 / maxf(smooth_time, 0.0001)
	var offset := current - target
	var decay := exp(-omega * dt)
	var temp := (velocity + omega * offset) * dt
	return Vector2(target + (offset + temp) * decay, (velocity - omega * temp) * decay)


## Camera x target for an opponent shot ("ball_slide" mode): follow the line of the
## shot to z = CAM_SLIDE_LINE_Z, shift it for sidespin, limit it, then shape it.
## contact: where the opponent struck the ball (null if unknown).
## sidespin: the shot's sidespin (-1..1); the camera leans to the side the ball breaks to after its bounce.
static func slide_target(contact, velocity: Vector3, sidespin: float = 0.0) -> float:
	if velocity.z > -0.001:
		return 0.0
	var start: Vector3 = T.CAM_SLIDE_DEFAULT_START if contact == null else contact
	var x := start.x + velocity.x / velocity.z * (T.CAM_SLIDE_LINE_Z - start.z)
	x += sidespin * (-T.CAM_SLIDE_SPIN_SHIFT * T.CAM_AGILITY)
	x = clampf(x, -T.CAM_SLIDE_MAX_X, T.CAM_SLIDE_MAX_X)
	return x * pow(absf(x) / T.CAM_SLIDE_FULL_X, T.CAM_SLIDE_EXP)


static func slide_time() -> float:
	return lerpf(T.CAM_SLIDE_TIME_SLOW, T.CAM_SLIDE_TIME_FAST, T.CAM_AGILITY)


static func slide_delay() -> float:
	return lerpf(T.CAM_SLIDE_DELAY_LOOSE, T.CAM_SLIDE_DELAY_TIGHT, T.CAM_GRIP)


## Which zone the pointer puts the camera in. fraction: pointer x across the window,
## 0 = left edge, 1 = right edge. zone: -1 left, 0 middle, 1 right. Zones are sticky.
static func next_zone(zone: int, fraction: float) -> int:
	if zone == -1 and fraction >= T.CAM_ZONE_LEAVE_LEFT:
		zone = 0
	if zone == 1 and fraction < T.CAM_ZONE_LEAVE_RIGHT:
		zone = 0
	if zone == 0:
		if fraction < T.CAM_ZONE_ENTER_LEFT:
			zone = -1
		elif fraction >= T.CAM_ZONE_ENTER_RIGHT:
			zone = 1
	return zone


## How far to pull back for an opponent shot of this speed.
static func pull_back_amount(ball_speed: float) -> float:
	return clampf((ball_speed - T.CAM_PULL_SPEED_START) * T.CAM_PULL_PER_SPEED, 0.0, T.CAM_PULL_MAX)


## Camera z for a given pull back, never beyond the limit.
static func pull_back_z(amount: float) -> float:
	return maxf(T.CAM_REST_POS.z - amount, T.CAM_Z_LIMIT)


## Bigger pull backs ease in faster.
static func pull_back_time(amount: float) -> float:
	return lerpf(T.CAM_PULL_TIME_SLOW, T.CAM_PULL_TIME_FAST, clampf(amount / T.CAM_PULL_MAX, 0.0, 1.0))


# ---------------------------------------------------------------- world <-> screen

## The camera's own directions when it stands at "from" and aims at "at" with no roll.
## Returns [right, up, forward]. ("right" is screen-right.)
static func look_axes(from: Vector3, at: Vector3) -> Array:
	var forward := (at - from).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	return [right, right.cross(forward), forward]


## How many degrees the camera looks down.
static func pitch_deg(from: Vector3, at: Vector3) -> float:
	var f: Vector3 = look_axes(from, at)[2]
	return rad_to_deg(asin(-f.y))


## Where a world point appears on a screen of this size (pixels, y down).
static func to_screen(from: Vector3, at: Vector3, fov_deg: float, size: Vector2, point: Vector3) -> Vector2:
	var axes := look_axes(from, at)
	var rel := point - from
	var depth: float = maxf(rel.dot(axes[2]), 0.0001)
	var half := tan(deg_to_rad(fov_deg) * 0.5)
	var nx: float = rel.dot(axes[0]) / (depth * half * size.x / size.y)
	var ny: float = rel.dot(axes[1]) / (depth * half)
	return Vector2((nx + 1.0) * 0.5 * size.x, (1.0 - ny) * 0.5 * size.y)


## The direction of the ray from the camera through a screen point.
static func screen_ray(from: Vector3, at: Vector3, fov_deg: float, size: Vector2, pointer: Vector2) -> Vector3:
	var axes := look_axes(from, at)
	var half := tan(deg_to_rad(fov_deg) * 0.5)
	var nx := pointer.x / size.x * 2.0 - 1.0
	var ny := 1.0 - pointer.y / size.y * 2.0
	var dir: Vector3 = axes[2] + axes[0] * (nx * half * size.x / size.y) + axes[1] * (ny * half)
	return dir.normalized()
