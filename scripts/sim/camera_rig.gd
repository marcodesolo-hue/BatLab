extends RefCounted
## Where the camera stands. It always aims at one fixed point (CAM_LOOK_TARGET),
## so moving it sideways swings the view around the far end of the table.
## Two modes:
##   "zones"      the pointer's side of the window decides: left zone, middle or right zone
##   "ball_slide" the camera slides along the line of the opponent's shot
## Plain script, no scene tree needed.

const T = preload("res://scripts/tuning.gd")
const CamMath = preload("res://scripts/sim/camera_math.gd")

## The camera faces +z, so screen-left is world +x.
const SCREEN_LEFT := 1.0

var mode: String = T.CAM_MODE
var x := 0.0
var x_vel := 0.0
var z: float = T.CAM_REST_POS.z
var z_vel := 0.0
var zone := 0                 # "zones" mode: -1 left, 0 middle, 1 right
var slide_x := 0.0            # "ball_slide" mode: where the current opponent shot wants the camera
var slide_wait := 0.0         # seconds left before the slide starts
var slide_armed := false      # an opponent shot is on its way
var tracking := false         # the slide is being followed right now
var pull := 0.0               # feet of pull back asked for by the current opponent shot


func toggle_mode() -> void:
	mode = "ball_slide" if mode == "zones" else "zones"
	zone = 0
	slide_armed = false
	tracking = false


## "zones" mode: tell the camera where the pointer is across the window
## (0 = left edge, 1 = right edge). live: a point is being played and the mouse is held by the game.
func set_pointer(fraction: float, live: bool) -> void:
	if not live:
		zone = 0
		return
	zone = CamMath.next_zone(zone, fraction)


## The opponent just hit the ball. contact may be null if unknown.
func on_opponent_hit(contact, velocity: Vector3, sidespin: float = 0.0) -> void:
	slide_x = CamMath.slide_target(contact, velocity, sidespin)
	slide_wait = CamMath.slide_delay()
	slide_armed = true
	tracking = false
	pull = CamMath.pull_back_amount(velocity.length()) if T.CAM_PULL_ENABLED else 0.0


## The player hit the ball, a point ended or a serve is being set up: stop following the shot.
func to_rest() -> void:
	slide_armed = false
	tracking = false
	pull = 0.0


## Where the camera is heading: Vector2(x, z).
func goal() -> Vector2:
	var gx := 0.0
	var gz: float = T.CAM_REST_POS.z
	if mode == "zones":
		gx = -zone * SCREEN_LEFT * T.CAM_ZONE_SIDE
		if zone != 0:
			gz -= T.CAM_ZONE_BACK
	elif tracking:
		gx = slide_x
	return Vector2(gx, maxf(gz - pull, T.CAM_Z_LIMIT))


## ball_towards_player: the opponent's ball is in the air and flying at the player.
func update(dt: float, ball_towards_player: bool = false) -> void:
	tracking = false
	if mode != "zones" and slide_armed and ball_towards_player:
		slide_wait -= dt
		tracking = slide_wait <= 0.0
	var g := goal()
	var x_time: float = T.CAM_SLIDE_RETURN_TIME
	var z_time: float = T.CAM_RETURN_TIME
	if mode == "zones":
		x_time = T.CAM_ZONE_TIME
		z_time = T.CAM_ZONE_TIME
	elif tracking:
		x_time = CamMath.slide_time()
	if pull > 0.0:
		z_time = CamMath.pull_back_time(pull)
	var rx := CamMath.smooth_damp(x, g.x, x_vel, x_time, dt)
	x = rx.x
	x_vel = rx.y
	var rz := CamMath.smooth_damp(z, g.y, z_vel, z_time, dt)
	z = rz.x
	z_vel = rz.y


func position() -> Vector3:
	return Vector3(x, T.CAM_REST_POS.y, z)
