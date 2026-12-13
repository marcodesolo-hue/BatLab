extends Node3D
## BatLab main scene. Builds the placeholder world out of boxes, reads the mouse,
## and drives the plain simulation classes in scripts/sim/.
##
## Frame order: camera (move, then aim) -> opponent -> ball -> bat (from the mouse ray)
## -> spin gestures -> hit test.
## The bat is re-placed from the mouse ray after the camera has moved and turned,
## so it always stays under the mouse.

const T = preload("res://scripts/tuning.gd")
const Ball = preload("res://scripts/sim/ball.gd")
const Bat = preload("res://scripts/sim/bat.gd")
const HitTest = preload("res://scripts/sim/hit_test.gd")
const ShotMath = preload("res://scripts/sim/shot_math.gd")
const Rally = preload("res://scripts/sim/rally.gd")
const Opponent = preload("res://scripts/sim/opponent.gd")
const CamMath = preload("res://scripts/sim/camera_math.gd")
const CamRig = preload("res://scripts/sim/camera_rig.gd")
const Gestures = preload("res://scripts/sim/gestures.gd")

# --- simulation ---
var rally = Rally.new()
var bat = Bat.new()
var gestures = Gestures.new()
var opponent = null
var level: int = T.OPP_START_LEVEL
var clock := 0.0

# --- camera state ---
var cam: Camera3D
var rig = CamRig.new()

# --- things on screen ---
var ball_node: MeshInstance3D
var shadow_node: MeshInstance3D
var shadow_mat: StandardMaterial3D
var marker_node: MeshInstance3D
var bat_node: Node3D
var opp_node: Node3D
var score_label: Label
var serve_label: Label
var hint_label: Label
var popup_label: Label
var hard_label: Label
var spin_label: Label
var popup_left := 0.0
var hard_left := 0.0
var spin_left := 0.0
var spin_text := ""
var pointer := Vector2.ZERO           # where the mouse (or the pretend mouse) is, in window units
var mouse_free := false

# --- scripted run (for checking the game without a person at the mouse) ---
var demo := false
var demo_spot := Vector2(0.0, -5.5)   # x, z the pretend mouse is steering the bat to
var demo_side := 0.0                  # pretend A / D keys
var demo_chop := false                # pretend right mouse button
var demo_cam_gap := 0.0               # biggest difference seen between our screen maths and the engine camera
var shot_path := ""
var shot_taken := false
var frame_no := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--demo":
			demo = true
		elif arg.begins_with("--screenshot="):
			shot_path = arg.trim_prefix("--screenshot=")
		elif arg.begins_with("--level="):
			level = clampi(int(arg.trim_prefix("--level=")) - 1, 0, 2)
	_build_world()
	_build_hud()
	rally.serve_ready.connect(_on_serve_ready)
	rally.ball_hit.connect(_on_ball_hit)
	rally.point_ended.connect(_on_point_ended)
	rally.point_replayed.connect(_on_point_replayed)
	rally.match_ended.connect(_on_match_ended)
	if shot_path == "":
		_fit_window_to_screen()
	if not demo:
		_grab_mouse()
	_new_match()


## Open at a comfortable size on any screen (a fixed pixel size looks tiny on
## high-density displays). The picture and the text scale with the window.
func _fit_window_to_screen() -> void:
	if DisplayServer.get_name() == "headless" or OS.has_feature("web"):
		return   # in a browser the page decides the size
	var win := get_window()
	var area := DisplayServer.screen_get_usable_rect(win.current_screen)
	if area.size.x < 200 or area.size.y < 200:
		return
	var h := int(area.size.y * T.WINDOW_SCREEN_SHARE)
	var w := int(h * 16.0 / 9.0)
	if w > int(area.size.x * 0.95):
		w = int(area.size.x * 0.95)
		h = int(w * 9.0 / 16.0)
	win.size = Vector2i(w, h)
	win.position = area.position + (area.size - win.size) / 2


func _new_match() -> void:
	# A new opponent each match; a scripted run always gets the same one.
	var opp_seed: int = 12345 if demo else int(Time.get_ticks_usec() % 1000000007)
	opponent = Opponent.new(Rally.OPP, level, opp_seed)
	marker_node.visible = false
	popup_left = 0.0
	rig.to_rest()
	rally.start_match(Rally.PLAYER)


# ============================================================ every frame

func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	clock += dt
	frame_no += 1
	_update_camera(dt)
	opponent.update(dt, rally)
	var ball_before: Vector3 = rally.ball.pos
	rally.step(dt)
	_update_bat(dt)
	if rally.phase == Rally.Phase.SERVE_READY and rally.server == Rally.PLAYER:
		rally.hold_serve_ball(bat.pos.x)
	_check_player_hit(ball_before, dt)
	_update_visuals()
	_update_hud(dt)
	_maybe_screenshot()


func _view_size() -> Vector2:
	return get_viewport().get_visible_rect().size


func _update_camera(dt: float) -> void:
	var b = rally.ball
	var live: bool = rally.phase == Rally.Phase.IN_PLAY
	rig.set_pointer(pointer.x / maxf(_view_size().x, 1.0), live and not mouse_free)
	rig.update(dt, live and rally.last_hitter == Rally.OPP and b.vel.z < 0.0)
	cam.position = rig.position()
	cam.look_at(T.CAM_LOOK_TARGET, Vector3.UP)     # always aim at the same point; no roll


## Where a world point is on the screen (same maths as the camera, kept in a plain script so it is tested).
func _to_screen(point: Vector3) -> Vector2:
	return CamMath.to_screen(cam.position, T.CAM_LOOK_TARGET, T.CAM_FOV, _view_size(), point)


func _mouse_pos(dt: float) -> Vector2:
	if demo:
		return _demo_mouse(dt)
	return get_viewport().get_mouse_position()


func _player_serving() -> bool:
	return rally.phase == Rally.Phase.SERVE_READY and rally.server == Rally.PLAYER


## Is the "backspin" button (right mouse button) held?
func _chop_held() -> bool:
	if demo:
		return demo_chop
	return Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)


## +1 while A is held (side L), -1 while D is held (side R).
func _side_keys() -> float:
	if demo:
		return demo_side
	var v := 0.0
	if Input.is_physical_key_pressed(KEY_A):
		v += 1.0
	if Input.is_physical_key_pressed(KEY_D):
		v -= 1.0
	return v


func _update_bat(dt: float) -> void:
	bat.begin_frame()
	pointer = _mouse_pos(dt)
	var m := pointer
	# With REQUIRE_HOLD the bat only plays while the left button is held (a serve is always allowed).
	var hold: bool = demo or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	bat.set_active(not T.REQUIRE_HOLD or hold or _player_serving())
	if bat.active:
		# The mouse may not go above the screen position of the cap point.
		m.y = maxf(m.y, _to_screen(T.MOUSE_CAP_POINT).y)
		var ray := CamMath.screen_ray(cam.position, T.CAM_LOOK_TARGET, T.CAM_FOV, _view_size(), m)
		var spot = Bat.ray_to_plane(cam.position, ray, T.BAT_PLANE_Y)
		if spot != null:
			bat.place(spot.x, spot.z)
		var b = rally.ball
		var incoming: bool = rally.phase == Rally.Phase.IN_PLAY and rally.last_hitter == Rally.OPP and b.vel.z < 0.0
		var tossed: bool = _player_serving() and rally.tossed
		bat.update_height(dt, b.pos, incoming or tossed)
	else:
		bat.glide_home(dt)
	bat.record(clock)
	# Spin gestures read the same pointer.
	gestures.screen_height = get_viewport().get_visible_rect().size.y
	gestures.update(dt, pointer, _side_keys())


func _check_player_hit(ball_before: Vector3, dt: float) -> void:
	if not bat.active:
		return
	var ball_now: Vector3 = rally.ball.pos
	var bat_move := HitTest.frame_move(bat.frame_move_flat(), dt)
	var swipe: Vector3 = bat.swipe(clock)
	var strength := ShotMath.swipe_strength(ShotMath.scaled_swipe(swipe, bat.pos.z))

	if _player_serving():
		if not rally.serve_armed():
			return
		if not HitTest.is_hit(bat.prev_pos, bat.pos, ball_before, ball_now, T.HIT_SPEED_MULT, bat_move):
			return
		if swipe.z <= 0.0:
			return     # a serve needs a forward swipe
		# On a serve only the easy spin controls count (keys and right button), plus automatic topspin.
		var top := ShotMath.auto_topspin(strength) if T.SERVE_AUTO_TOPSPIN else 0.0
		var asked := Vector2(gestures.key_spin(), -1.0 if _chop_held() else top)
		var serve := ShotMath.player_serve(ball_now, bat.pos.z, swipe, asked)
		rally.launch(Rally.PLAYER, serve["velocity"], true, serve["spin"], serve["target"], serve["spin_serve"])
		gestures.clear_after_hit()
		_show_spin("Your serve", serve["spin"])
		if serve["hard"]:
			_show_hard()
		if demo:
			print("DEMO serve: strength %.2f, %s" % [serve["m"], ShotMath.spin_text(serve["spin"])])
		return

	match rally.touch_kind(Rally.PLAYER):
		Rally.Touch.GOOD:
			if not HitTest.is_hit(bat.prev_pos, bat.pos, ball_before, ball_now, T.HIT_SPEED_MULT, bat_move):
				return
			var asked := gestures.spin_request(strength, _chop_held()) as Vector2
			var shot := ShotMath.player_shot(ball_now, bat.pos.z, swipe, asked, rally.ball.spin)
			rally.launch(Rally.PLAYER, shot["velocity"], false, shot["spin"], shot["target"])
			gestures.clear_after_hit()
			_show_spin("Your shot", shot["spin"])
			if shot["hard"]:
				_show_hard()
			if demo:
				print("DEMO hit: strength %.2f, aimed at x %.2f z %.2f, bat z %.2f, %s" % [
					shot["m"], shot["target"].x, shot["target"].z, bat.pos.z, ShotMath.spin_text(shot["spin"])])
		Rally.Touch.VOLLEY:
			if _foul_touch(ball_before, ball_now, bat_move):
				rally.foul(Rally.PLAYER, Rally.Reason.VOLLEY)
		Rally.Touch.DOUBLE_HIT:
			if _foul_touch(ball_before, ball_now, bat_move):
				rally.foul(Rally.PLAYER, Rally.Reason.DOUBLE_HIT)


## Did the bat touch a ball it must not touch? By default only the still-bat
## radius counts here, so a wide swipe does not give the point away by accident.
func _foul_touch(ball_before: Vector3, ball_now: Vector3, bat_move: float) -> bool:
	var move := 0.0 if T.VOLLEY_STILL_RADIUS_ONLY else bat_move
	return HitTest.is_hit(bat.prev_pos, bat.pos, ball_before, ball_now, T.HIT_SPEED_MULT, move)


# ============================================================ match events

func _on_serve_ready(_server: int) -> void:
	marker_node.visible = false
	rig.to_rest()
	if demo:
		# The scripted run tries the easy spin controls in turn.
		var turn: int = rally.point_index % 4
		demo_side = [0.0, 1.0, -1.0, 0.0][turn]
		demo_chop = turn == 3


func _on_ball_hit(side: int, _is_serve: bool) -> void:
	var b = rally.ball
	if side == Rally.OPP:
		rig.on_opponent_hit(b.pos, b.vel, b.spin.x)
		_show_spin("Opponent", b.spin)
	else:
		rig.to_rest()
	# Small disc where the shot will land.
	var land = ShotMath.predict_landing(b, -side)
	marker_node.visible = land != null
	if land != null:
		marker_node.position = Vector3(land.x, T.TABLE_TOP_Y + 0.012, land.z)


func _on_point_replayed(reason: int) -> void:
	rig.to_rest()
	marker_node.visible = false
	var text := "Let: the serve touched the net. Serve again." if reason == Rally.Reason.LET else "Point replayed."
	_show_popup(text, T.POPUP_TIME)
	if demo:
		print("DEMO replay (", text, ")")


func _on_point_ended(winner: int, reason: int) -> void:
	rig.to_rest()
	marker_node.visible = false
	var who := "Your point" if winner == Rally.PLAYER else "Opponent's point"
	var loser := "You" if winner == Rally.OPP else "Opponent"
	var why := ""
	match reason:
		Rally.Reason.NET:
			why = loser + " hit the net"
		Rally.Reason.OUT:
			why = loser + " hit it off the table"
		Rally.Reason.OWN_HALF:
			why = loser + " did not reach the net"
		Rally.Reason.SERVE_FAULT:
			why = loser + " served a fault"
		Rally.Reason.DOUBLE_BOUNCE:
			why = loser + " let it bounce twice"
		Rally.Reason.NOT_RETURNED:
			why = loser + " did not return it"
		Rally.Reason.VOLLEY:
			why = loser + " touched the ball before it bounced"
		Rally.Reason.DOUBLE_HIT:
			why = loser + " hit the ball twice"
		_:
			why = "ball lost"
	_show_popup("%s: %s" % [who, why], T.POPUP_TIME)
	if demo:
		print("DEMO point %d-%d (%s: %s)" % [rally.rules.points[Rally.PLAYER], rally.rules.points[Rally.OPP], who, why])


func _on_match_ended(winner: int) -> void:
	var text := "You win the match!" if winner == Rally.PLAYER else "Opponent wins the match."
	_show_popup(text + "  Press R to play again.", 100000.0)
	if demo:
		print("DEMO match over: ", text)


func _show_popup(text: String, seconds: float) -> void:
	popup_label.text = text
	popup_left = seconds


func _show_hard() -> void:
	hard_left = T.HARD_LABEL_TIME


## Small label saying what spin a shot carries, e.g. "Your shot: topspin 0.6".
func _show_spin(who: String, spin: Vector2) -> void:
	spin_text = "%s: %s" % [who, ShotMath.spin_text(spin)]
	spin_left = T.SPIN_LABEL_TIME


# ============================================================ input

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE:
				_free_mouse()
			KEY_R:
				_new_match()
			KEY_C:
				rig.toggle_mode()
				_show_popup("Camera: " + _camera_mode_name(), 1.0)
			KEY_1:
				_set_level(0)
			KEY_2:
				_set_level(1)
			KEY_3:
				_set_level(2)
	elif event is InputEventMouseButton and event.pressed:
		if mouse_free:
			_grab_mouse()
		elif event.button_index == MOUSE_BUTTON_LEFT and _player_serving():
			rally.toss_serve()


func _camera_mode_name() -> String:
	return "follows your mouse side" if rig.mode == "zones" else "follows the opponent's shot"


func _set_level(new_level: int) -> void:
	level = new_level
	opponent.set_level(level)
	_show_popup("Opponent: " + opponent.level_name(), 1.0)


func _grab_mouse() -> void:
	# Hide the OS cursor and keep the mouse inside the window.
	# A browser cannot keep the mouse inside the page, so there it is only hidden.
	if OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CONFINED_HIDDEN
	mouse_free = false


func _free_mouse() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	mouse_free = true


# ============================================================ drawing

func _update_visuals() -> void:
	var b: Vector3 = rally.ball.pos
	ball_node.position = b

	# Dark disc under the ball so its height can be read.
	var over_table: bool = absf(b.x) <= T.TABLE_HALF_WIDTH and absf(b.z) <= T.TABLE_HALF_LENGTH \
		and b.y >= T.TABLE_TOP_Y
	var ground: float = T.TABLE_TOP_Y if over_table else T.FLOOR_Y
	var height := maxf(b.y - T.BALL_RADIUS - ground, 0.0)
	shadow_node.position = Vector3(b.x, ground + 0.008, b.z)
	var grow := 1.0 + height * 0.35
	shadow_node.scale = Vector3(grow, 1.0, grow)
	shadow_mat.albedo_color = Color(0.0, 0.0, 0.0, clampf(0.75 - height * 0.12, 0.25, 0.75))

	bat_node.position = bat.pos
	bat_node.rotation = Vector3(0.0, 0.0, -deg_to_rad(Bat.tilt_deg(bat.pos.x)))
	opp_node.position = opponent.pos + Vector3(0.0, 0.0, opponent.side * opponent.stroke)


func _update_hud(dt: float) -> void:
	var pts = rally.rules.points
	score_label.text = "YOU  %d : %d  OPPONENT" % [pts[Rally.PLAYER], pts[Rally.OPP]]
	match rally.phase:
		Rally.Phase.MATCH_OVER:
			serve_label.text = "Match over"
		Rally.Phase.SERVE_READY:
			if rally.server == Rally.PLAYER:
				serve_label.text = "Your serve: swipe forward through the hanging ball (click first to toss it up)"
			else:
				serve_label.text = "Opponent to serve"
		_:
			serve_label.text = "Server: you" if rally.server == Rally.PLAYER else "Server: opponent"
	hint_label.text = "Swipe the mouse through the ball. Hard swipe = topspin.  Backspin: hold RIGHT button (or stop the swipe dead).\n" \
		+ "Sidespin: hold A = side L (swerves left, then back) / D = side R, or draw a circle (counter-clockwise = L).\n" \
		+ "1/2/3 opponent: %s   C camera: %s   R restart   Esc %s" % [
		opponent.level_name(), _camera_mode_name(), "(mouse is free: click to grab it)" if mouse_free else "frees the mouse"]
	# Spin label: the last shot's spin, and any sidespin waiting to be used.
	spin_left = maxf(spin_left - dt, 0.0)
	var ready := gestures.side_spin() as float
	var lines: Array = []
	if spin_left > 0.0:
		lines.append(spin_text)
	if absf(ready) > 0.05:
		lines.append("sidespin ready: %s %.1f" % ["L" if ready > 0.0 else "R", absf(ready)])
	spin_label.text = "\n".join(lines)
	spin_label.visible = not lines.is_empty()
	popup_left = maxf(popup_left - dt, 0.0)
	popup_label.visible = popup_left > 0.0
	popup_label.modulate.a = clampf(popup_left / 0.3, 0.0, 1.0)
	hard_left = maxf(hard_left - dt, 0.0)
	hard_label.visible = hard_left > 0.0


# ============================================================ building the scene

func _mat(color: Color, unshaded: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	if unshaded:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _box(parent: Node, size: Vector3, at: Vector3, color: Color, unshaded: bool = false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _mat(color, unshaded)
	node.position = at
	parent.add_child(node)
	return node


func _disc(parent: Node, radius: float, thickness: float, color: Color, unshaded: bool = true) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = thickness
	mesh.radial_segments = 24
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _mat(color, unshaded)
	parent.add_child(node)
	return node


func _paddle(color: Color) -> Node3D:
	var root := Node3D.new()
	add_child(root)
	var blade := _disc(root, T.HIT_BASE_RADIUS, 0.05, color, false)   # same size as a still bat's hit radius
	blade.rotation = Vector3(PI * 0.5, 0.0, 0.0)      # stand the disc up, facing along the table
	_box(root, Vector3(0.1, 0.42, 0.07), Vector3(0.0, -0.6, 0.0), Color(0.75, 0.6, 0.4))
	return root


func _build_world() -> void:
	# Sky colour and soft overall light.
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.16, 0.18, 0.22)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 1.0, 1.0)
	env.ambient_light_energy = 0.6
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-60.0), deg_to_rad(150.0), 0.0)
	sun.light_energy = 0.9
	add_child(sun)

	cam = Camera3D.new()
	cam.fov = T.CAM_FOV
	add_child(cam)
	cam.position = T.CAM_REST_POS
	cam.look_at(T.CAM_LOOK_TARGET, Vector3.UP)
	cam.make_current()

	# Floor.
	_box(self, Vector3(60.0, 0.1, 60.0), Vector3(0.0, T.FLOOR_Y - 0.05, 0.0), Color(0.33, 0.3, 0.28))

	# Table: slab, white lines, legs.
	var w: float = T.TABLE_HALF_WIDTH * 2.0
	var l: float = T.TABLE_HALF_LENGTH * 2.0
	var top: float = T.TABLE_TOP_Y
	_box(self, Vector3(w, T.TABLE_THICKNESS, l), Vector3(0.0, top - T.TABLE_THICKNESS * 0.5, 0.0), Color(0.1, 0.32, 0.5))
	var line := Color(0.95, 0.95, 0.95)
	_box(self, Vector3(0.04, 0.004, l), Vector3(0.0, top + 0.002, 0.0), line, true)
	for sx in [-1.0, 1.0]:
		_box(self, Vector3(0.06, 0.004, l), Vector3(sx * (T.TABLE_HALF_WIDTH - 0.03), top + 0.002, 0.0), line, true)
		_box(self, Vector3(w, 0.004, 0.06), Vector3(0.0, top + 0.002, sx * (T.TABLE_HALF_LENGTH - 0.03)), line, true)
		for sz in [-1.0, 1.0]:
			var leg_h: float = top - T.TABLE_THICKNESS
			_box(self, Vector3(0.15, leg_h, 0.15), Vector3(sx * 2.1, leg_h * 0.5, sz * 3.8), Color(0.15, 0.15, 0.17))

	# Net.
	_box(self, Vector3(T.NET_WIDTH, T.NET_HEIGHT, T.NET_THICKNESS),
		Vector3(0.0, top + T.NET_HEIGHT * 0.5, 0.0), Color(0.92, 0.92, 0.92, 0.6))

	# Ball, its shadow disc, and the landing marker.
	var sphere := SphereMesh.new()
	sphere.radius = T.BALL_RADIUS
	sphere.height = T.BALL_RADIUS * 2.0
	ball_node = MeshInstance3D.new()
	ball_node.mesh = sphere
	ball_node.material_override = _mat(Color(1.0, 0.72, 0.15), true)
	add_child(ball_node)

	shadow_node = _disc(self, T.BALL_RADIUS * 1.5, 0.004, Color(0.0, 0.0, 0.0, 0.7))
	shadow_mat = shadow_node.material_override
	marker_node = _disc(self, 0.16, 0.004, Color(1.0, 0.95, 0.3, 0.55))
	marker_node.visible = false

	# Bats.
	bat_node = _paddle(Color(0.85, 0.15, 0.15, 0.85))
	opp_node = _paddle(Color(0.2, 0.35, 0.9))
	# A plain block for the opponent's body, hanging below its bat.
	_box(opp_node, Vector3(0.9, 2.4, 0.4), Vector3(0.0, -2.2, 0.7), Color(0.25, 0.28, 0.4))


func _label(parent: Control, font_size: int, anchor_y: float, offset_y: float, color: Color) -> Label:
	var lab := Label.new()
	lab.anchor_left = 0.0
	lab.anchor_right = 1.0
	lab.anchor_top = anchor_y
	lab.anchor_bottom = anchor_y
	lab.offset_top = offset_y
	lab.offset_bottom = offset_y + font_size * 1.6
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.add_theme_font_size_override("font_size", font_size)
	lab.add_theme_color_override("font_color", color)
	lab.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
	lab.add_theme_constant_override("outline_size", 6)
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lab)
	return lab


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)
	score_label = _label(root, 40, 0.0, 10.0, Color(1.0, 1.0, 1.0))
	serve_label = _label(root, 20, 0.0, 70.0, Color(0.85, 0.9, 1.0))
	popup_label = _label(root, 34, 0.3, 0.0, Color(1.0, 0.9, 0.4))
	hard_label = _label(root, 26, 0.72, 0.0, Color(1.0, 0.45, 0.3))
	hard_label.text = "HARD!"
	hard_label.visible = false
	hint_label = _label(root, 15, 1.0, -74.0, Color(0.9, 0.9, 0.9))
	hint_label.offset_bottom = -4.0
	spin_label = _label(root, 20, 0.8, 0.0, Color(0.6, 1.0, 0.8))
	spin_label.offset_bottom = 70.0
	spin_label.visible = false


# ============================================================ scripted run

## A pretend mouse that plays the player's side, so the whole chain
## (mouse -> ray -> bat -> hit test -> shot) can be checked without a person.
func _demo_mouse(dt: float) -> Vector2:
	var b = rally.ball
	var goal := Vector2(0.0, -5.5)
	var speed := 14.0
	if rally.phase == Rally.Phase.SERVE_READY and rally.server == Rally.PLAYER:
		if rally.time - rally.serve_ready_time < 0.9:
			goal = Vector2(0.3, -6.3)
		else:
			goal = Vector2(0.3, -4.2)
			speed = 9.0
	elif rally.phase == Rally.Phase.IN_PLAY and rally.last_hitter == Rally.OPP:
		if rally.can_hit(Rally.PLAYER):
			# Line up behind the ball first, then swipe straight forward through it
			# (a sideways swipe would send the ball off the side of the table).
			var lined_up: bool = absf(b.pos.x - demo_spot.x) < 0.25
			if b.vel.y < 1.5 and lined_up:
				demo_spot.x = move_toward(demo_spot.x, b.pos.x, 2.0 * dt)
				demo_spot.y = move_toward(demo_spot.y, b.pos.z + 1.0, 16.0 * dt)
				return _to_screen(Vector3(demo_spot.x, T.BAT_PLANE_Y, demo_spot.y))
			goal = Vector2(b.pos.x + b.vel.x * 0.1, minf(b.pos.z - 1.0, demo_spot.y))      # wait just behind it
			speed = 20.0
		elif marker_node.visible:
			goal = Vector2(marker_node.position.x, marker_node.position.z - 1.2)
	demo_spot = demo_spot.move_toward(goal, speed * dt)
	_demo_camera_check()
	return _to_screen(Vector3(demo_spot.x, T.BAT_PLANE_Y, demo_spot.y))


## Scripted runs compare the plain-script screen maths with the engine's own camera.
func _demo_camera_check() -> void:
	var probe := Vector3(demo_spot.x, T.BAT_PLANE_Y, demo_spot.y)
	var gap := _to_screen(probe).distance_to(cam.unproject_position(probe))
	if gap > demo_cam_gap:
		demo_cam_gap = gap
	if frame_no == 600:
		print("DEMO camera check: screen maths and engine camera agree to %.3f px (camera at %s)" % [demo_cam_gap, str(cam.position)])


func _maybe_screenshot() -> void:
	if shot_path == "" or shot_taken:
		return
	var b = rally.ball
	var nice_moment: bool = rally.phase == Rally.Phase.IN_PLAY and rally.last_hitter == Rally.OPP \
		and b.pos.z < 0.5 and b.pos.z > -3.0 and b.vel.z < 0.0 and frame_no > 30
	# The picture is taken with the camera sitting at its rest spot, so the table is centred.
	var at_rest: bool = cam.position.distance_to(T.CAM_REST_POS) < 0.01
	if clock < 30.0 and not (at_rest and (nice_moment or clock >= 12.0)):
		return
	shot_taken = true
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(shot_path)
	print("Screenshot saved to ", shot_path, " (error code ", err, ")")
	get_tree().quit()
