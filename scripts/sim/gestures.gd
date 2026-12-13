extends RefCounted
## Reads spin from how the pointer moves (screen pixels, y grows downwards):
##  - slowing the pointer right down at contact = backspin
##  - drawing a circle = sidespin (fades after you stop circling)
## and from the easy alternatives: right mouse button = backspin, A / D keys = sidespin.
## Plain script, no scene tree needed.

const T = preload("res://scripts/tuning.gd")

var screen_height: float = T.GESTURE_REF_HEIGHT   # set this to the window height in pixels

# --- pointer memory ---
var _samples: Array = []        # last few pointer positions, oldest first
var _sample_acc := 0.0
var _have_pointer := false
var _pointer := Vector2.ZERO

# --- circle (sidespin) ---
var _circle_last := Vector2.ZERO  # pointer position at the last counted move
var _last_quadrant := -1          # 0..3, which quarter the last move pointed into
var _turn_dir := 0                # +1 or -1 while the quarters keep going round one way
var _quarters := 0                # quarter turns in a row
var _idle := 0.0                  # seconds since the last counted move
var circling := false
var _circle_sign := 0.0
var _circle_fade := 0.0           # seconds of fading sidespin left

# --- keys (sidespin) ---
var _key_charge := 0.0            # 0..1
var _key_sign := 0.0
var _key_fade := 0.0


func _scale() -> float:
	return screen_height / T.GESTURE_REF_HEIGHT


## Call every frame with the pointer position in pixels.
## key_side: +1 while the "side L" key is held, -1 for "side R", 0 for neither.
func update(dt: float, pointer: Vector2, key_side: float = 0.0) -> void:
	if not _have_pointer:
		_have_pointer = true
		_pointer = pointer
		_circle_last = pointer
		_samples = [pointer]
	_pointer = pointer

	# Fixed-rate memory of pointer positions for the backspin gesture.
	_sample_acc += dt
	var gap: float = 1.0 / T.GESTURE_SAMPLE_HZ
	while _sample_acc >= gap:
		_sample_acc -= gap
		_samples.append(pointer)
		if _samples.size() > T.CHOP_SAMPLES:
			_samples.pop_front()

	_update_circle(dt, pointer)
	_update_keys(dt, key_side)


func _update_circle(dt: float, pointer: Vector2) -> void:
	var move := pointer - _circle_last
	if move.length() >= T.CIRCLE_MIN_MOVE_PX * _scale():
		_circle_last = pointer
		_idle = 0.0
		# Which quarter the move points into, counting round with the screen's y flipped
		# so that "counter-clockwise as you see it" counts upwards.
		var q := 0
		if move.x >= 0.0 and -move.y >= 0.0:
			q = 0
		elif move.x < 0.0 and -move.y >= 0.0:
			q = 1
		elif move.x < 0.0:
			q = 2
		else:
			q = 3
		if _last_quadrant < 0:
			_quarters = 1
		elif q != _last_quadrant:
			var step := (q - _last_quadrant + 4) % 4
			var dir := 1 if step == 1 else (-1 if step == 3 else 0)
			if dir != 0 and (dir == _turn_dir or _turn_dir == 0 or _quarters <= 1):
				if dir != _turn_dir:
					_quarters = 1
				_turn_dir = dir
				_quarters += 1
			else:
				_stop_circling()
				_turn_dir = 0
				_quarters = 1
		_last_quadrant = q
		if _quarters >= T.CIRCLE_QUARTERS and _turn_dir != 0:
			circling = true
			_circle_sign = float(_turn_dir)
	else:
		_idle += dt
		if _idle >= T.CIRCLE_IDLE_TIME:
			_stop_circling()
			_last_quadrant = -1
			_turn_dir = 0
			_quarters = 0
	if not circling and _circle_fade > 0.0:
		_circle_fade = maxf(_circle_fade - dt, 0.0)


func _stop_circling() -> void:
	if circling:
		circling = false
		_circle_fade = T.CIRCLE_FADE_TIME


func _update_keys(dt: float, key_side: float) -> void:
	if key_side != 0.0:
		if key_side != _key_sign:
			_key_charge = 0.0
		_key_sign = key_side
		_key_charge = minf(_key_charge + dt / T.KEY_SIDE_CHARGE_TIME, 1.0)
		_key_fade = T.KEY_SIDE_FADE_TIME
	elif _key_fade > 0.0:
		_key_fade = maxf(_key_fade - dt, 0.0)
		if _key_fade == 0.0:
			_key_charge = 0.0


## Sidespin from the circle gesture: + for counter-clockwise (as seen on screen), - for clockwise.
func circle_spin() -> float:
	if circling:
		return _circle_sign
	return _circle_sign * _circle_fade / T.CIRCLE_FADE_TIME


## Sidespin from the keys.
func key_spin() -> float:
	return _key_sign * _key_charge * (_key_fade / T.KEY_SIDE_FADE_TIME)


## Sidespin asked for right now, -1..1 (whichever source is stronger).
func side_spin() -> float:
	var c := circle_spin()
	var k := key_spin()
	return c if absf(c) > absf(k) else k


## True if the pointer was moving up or down the screen and has just slowed right down.
func slowing_down() -> bool:
	var s := _scale()
	var moves: Array = []      # signed lengths, oldest first
	for i in range(1, _samples.size()):
		var d: Vector2 = _samples[i] - _samples[i - 1]
		var length := d.length()
		if length < T.CHOP_MIN_MOVE_PX * s:
			continue
		moves.append(length if d.y <= 0.0 else -length)
	if moves.size() < T.CHOP_MIN_MOVES:
		return false
	var newest: float = absf(moves[-1])
	var previous: float = absf(moves[-2])
	var third: float = absf(moves[-3])
	if signf(moves[-1]) != signf(moves[-2]) or signf(moves[-2]) != signf(moves[-3]):
		return false
	return newest < T.CHOP_LAST_MOVE_PX * s and newest < previous and previous < third \
		and newest / third < T.CHOP_SLOWDOWN


## The spin the player is asking for at this moment.
## m: swipe strength. chop_button: the "backspin" button is held.
func spin_request(m: float, chop_button: bool, auto_topspin: bool = true) -> Vector2:
	var y := 0.0
	if chop_button or slowing_down():
		y = -1.0
	elif auto_topspin:
		y = clampf((m - T.TOPSPIN_FROM_M) / T.TOPSPIN_M_RANGE, 0.0, 1.0)
	return Vector2(side_spin(), y)


## Forget the gestures (called after a hit so one circle is not used twice).
func clear_after_hit() -> void:
	circling = false
	_circle_fade = 0.0
	_circle_sign = 0.0
	_last_quadrant = -1
	_turn_dir = 0
	_quarters = 0
	_samples = [_pointer]
