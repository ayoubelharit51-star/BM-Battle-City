extends Node3D

const WALK_SPEED := 5.5
const SPRINT_SPEED := 9.2
const JUMP_VELOCITY := 7.2
const GRAVITY := 20.0
const CAM_SENSITIVITY := 0.0045

var player: CharacterBody3D
var visuals: Node3D
var cam_pivot: Node3D
var cam_pitch_node: Node3D
var left_leg: Node3D
var right_leg: Node3D
var left_arm: Node3D
var right_arm: Node3D

var cam_yaw := 0.0
var cam_pitch := deg_to_rad(-18.0)
var walk_time := 0.0

var ui_root: Control
var joy_base: Panel
var joy_knob: Panel
var jump_btn: Panel
var sprint_btn: Panel
var hud_label: Label

var joy_center := Vector2.ZERO
var joy_radius := 76.0
var joy_vec := Vector2.ZERO
var joy_touch_index := -1
var cam_touch_index := -1
var jump_touch_index := -1
var jump_requested := false
var is_sprinting := false
var fps_timer := 0.0


func _ready() -> void:
	var root_win := get_tree().root
	root_win.content_scale_size = Vector2i(1280, 720)
	root_win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root_win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND

	_build_environment()
	_build_city()
	_build_player()
	_build_ui()

	get_viewport().size_changed.connect(_layout_ui)
	_layout_ui.call_deferred()


func _make_mat(color: Color, roughness := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	return m


func _add_box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material, with_collision := true) -> Node3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat

	if with_collision:
		var body := StaticBody3D.new()
		body.position = pos
		body.collision_layer = 1
		body.collision_mask = 0
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		body.add_child(col)
		body.add_child(mi)
		parent.add_child(body)
		return body

	mi.position = pos
	parent.add_child(mi)
	return mi


func _build_environment() -> void:
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.18, 0.48, 0.86)
	sky_mat.sky_horizon_color = Color(0.76, 0.86, 0.95)
	sky_mat.ground_bottom_color = Color(0.45, 0.38, 0.30)
	sky_mat.ground_horizon_color = Color(0.72, 0.65, 0.56)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.fog_enabled = true
	env.fog_light_color = Color(0.78, 0.84, 0.90)
	env.fog_density = 0.0035
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
	sun.light_energy = 1.25
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 55.0
	add_child(sun)


func _build_city() -> void:
	var city := Node3D.new()
	city.name = "City"
	add_child(city)

	var mat_asphalt := _make_mat(Color(0.20, 0.21, 0.23), 0.92)
	var mat_sidewalk := _make_mat(Color(0.72, 0.69, 0.63), 0.88)
	var mat_stripe := _make_mat(Color(0.92, 0.92, 0.88), 0.8)
	var mat_ochre := _make_mat(Color(0.84, 0.58, 0.36), 0.85)
	var mat_cream := _make_mat(Color(0.90, 0.84, 0.72), 0.85)
	var mat_terra := _make_mat(Color(0.76, 0.36, 0.25), 0.85)
	var mat_white := _make_mat(Color(0.92, 0.91, 0.88), 0.82)
	var mat_roof := _make_mat(Color(0.45, 0.42, 0.38), 0.9)
	var mat_crate := _make_mat(Color(0.54, 0.37, 0.20), 0.88)
	var mat_trunk := _make_mat(Color(0.40, 0.27, 0.16), 0.95)
	var mat_leaf := _make_mat(Color(0.20, 0.48, 0.22), 0.85)
	var mat_water := _make_mat(Color(0.18, 0.62, 0.82), 0.25)

	_add_box(city, Vector3(0, -0.5, 0), Vector3(120, 1, 120), mat_asphalt, true)

	for i in range(-50, 55, 10):
		if abs(i) > 10:
			_add_box(city, Vector3(0, 0.02, i), Vector3(0.45, 0.04, 4.5), mat_stripe, false)
			_add_box(city, Vector3(i, 0.02, 0), Vector3(4.5, 0.04, 0.45), mat_stripe, false)

	_add_box(city, Vector3(0, 0.2, 0), Vector3(11, 0.4, 11), mat_sidewalk, true)
	_add_box(city, Vector3(0, 0.55, 0), Vector3(7.5, 0.45, 7.5), mat_cream, true)
	_add_box(city, Vector3(0, 0.78, 0), Vector3(6.2, 0.08, 6.2), mat_water, false)
	_add_box(city, Vector3(0, 1.8, 0), Vector3(1.6, 2.4, 1.6), mat_ochre, true)

	var block_mats := [mat_ochre, mat_cream, mat_terra, mat_white]
	var quadrants := [
		Vector2(-1, -1),
		Vector2(1, -1),
		Vector2(-1, 1),
		Vector2(1, 1)
	]

	for q_idx in range(quadrants.size()):
		var q: Vector2 = quadrants[q_idx]
		_add_box(city, Vector3(q.x * 30.0, 0.1, q.y * 30.0), Vector3(42, 0.2, 42), mat_sidewalk, true)

		var b_specs := [
			[Vector3(q.x * 19.0, 0, q.y * 19.0), Vector3(11, 9.0 + q_idx * 1.5, 11), block_mats[q_idx]],
			[Vector3(q.x * 36.0, 0, q.y * 18.0), Vector3(13, 6.5, 10), block_mats[(q_idx + 1) % 4]],
			[Vector3(q.x * 20.0, 0, q.y * 36.0), Vector3(10, 12.0, 13), block_mats[(q_idx + 2) % 4]]
		]
		for spec in b_specs:
			var b_pos: Vector3 = spec[0]
			var b_size: Vector3 = spec[1]
			var b_mat: Material = spec[2]
			_add_box(city, Vector3(b_pos.x, b_size.y * 0.5 + 0.2, b_pos.z), b_size, b_mat, true)
			_add_box(city, Vector3(b_pos.x, b_size.y + 0.45, b_pos.z), Vector3(b_size.x + 0.4, 0.5, b_size.z + 0.4), mat_roof, false)

		_add_box(city, Vector3(q.x * 10.5, 0.7, q.y * 13.0), Vector3(1.8, 1.2, 1.8), mat_crate, true)
		_add_box(city, Vector3(q.x * 12.6, 0.5, q.y * 13.0), Vector3(1.4, 0.8, 1.4), mat_crate, true)

		var tx: float = q.x * 12.0
		var tz: float = q.y * 26.0
		_add_box(city, Vector3(tx, 2.2, tz), Vector3(0.65, 4.4, 0.65), mat_trunk, true)
		_add_box(city, Vector3(tx, 4.7, tz), Vector3(3.4, 1.4, 3.4), mat_leaf, false)
		_add_box(city, Vector3(tx, 5.6, tz), Vector3(2.2, 1.0, 2.2), mat_leaf, false)

	_add_box(city, Vector3(0, 2.0, -59), Vector3(120, 4, 2), mat_cream, true)
	_add_box(city, Vector3(0, 2.0, 59), Vector3(120, 4, 2), mat_cream, true)
	_add_box(city, Vector3(-59, 2.0, 0), Vector3(2, 4, 120), mat_cream, true)
	_add_box(city, Vector3(59, 2.0, 0), Vector3(2, 4, 120), mat_cream, true)


func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.position = Vector3(0.0, 1.0, 14.0)
	player.collision_layer = 2
	player.collision_mask = 1
	add_child(player)

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.75
	col.shape = cap
	col.position = Vector3(0.0, 0.88, 0.0)
	player.add_child(col)

	visuals = Node3D.new()
	visuals.name = "Visuals"
	player.add_child(visuals)

	var mat_jacket := _make_mat(Color(0.12, 0.34, 0.38), 0.7)
	var mat_pants := _make_mat(Color(0.15, 0.17, 0.22), 0.85)
	var mat_skin := _make_mat(Color(0.84, 0.67, 0.54), 0.75)
	var mat_visor := _make_mat(Color(0.10, 0.12, 0.15), 0.25)
	var mat_pack := _make_mat(Color(0.75, 0.30, 0.18), 0.8)

	_add_box(visuals, Vector3(0, 1.08, 0), Vector3(0.52, 0.62, 0.30), mat_jacket, false)
	_add_box(visuals, Vector3(0, 1.12, 0.22), Vector3(0.36, 0.42, 0.18), mat_pack, false)

	_add_box(visuals, Vector3(0, 1.58, 0), Vector3(0.34, 0.34, 0.34), mat_skin, false)
	_add_box(visuals, Vector3(0, 1.60, -0.17), Vector3(0.26, 0.10, 0.06), mat_visor, false)

	left_leg = Node3D.new()
	left_leg.position = Vector3(-0.15, 0.78, 0)
	visuals.add_child(left_leg)
	_add_box(left_leg, Vector3(0, -0.38, 0), Vector3(0.20, 0.76, 0.22), mat_pants, false)

	right_leg = Node3D.new()
	right_leg.position = Vector3(0.15, 0.78, 0)
	visuals.add_child(right_leg)
	_add_box(right_leg, Vector3(0, -0.38, 0), Vector3(0.20, 0.76, 0.22), mat_pants, false)

	left_arm = Node3D.new()
	left_arm.position = Vector3(-0.35, 1.32, 0)
	visuals.add_child(left_arm)
	_add_box(left_arm, Vector3(0, -0.28, 0), Vector3(0.16, 0.56, 0.18), mat_jacket, false)

	right_arm = Node3D.new()
	right_arm.position = Vector3(0.35, 1.32, 0)
	visuals.add_child(right_arm)
	_add_box(right_arm, Vector3(0, -0.28, 0), Vector3(0.16, 0.56, 0.18), mat_jacket, false)

	cam_pivot = Node3D.new()
	cam_pivot.position = Vector3(0.0, 1.55, 0.0)
	player.add_child(cam_pivot)

	cam_pitch_node = Node3D.new()
	cam_pitch_node.rotation.x = cam_pitch
	cam_pivot.add_child(cam_pitch_node)

	var spring_arm := SpringArm3D.new()
	spring_arm.position = Vector3(0.42, 0.18, 0.0)
	spring_arm.spring_length = 4.6
	spring_arm.margin = 0.25
	spring_arm.collision_mask = 1
	spring_arm.add_excluded_object(player.get_rid())
	cam_pitch_node.add_child(spring_arm)

	var cam := Camera3D.new()
	cam.fov = 68.0
	cam.current = true
	spring_arm.add_child(cam)


func _make_circle_panel(sz: Vector2, bg: Color, border_col: Color, text_str := "") -> Panel:
	var p := Panel.new()
	p.size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border_col
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(int(sz.x * 0.5))
	p.add_theme_stylebox_override("panel", sb)

	if text_str != "":
		var lbl := Label.new()
		lbl.text = text_str
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lbl.size = sz
		lbl.add_theme_font_size_override("font_size", 20)
		lbl.add_theme_color_override("font_color", Color.WHITE)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(lbl)
	return p


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	ui_root = Control.new()
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui_root)

	hud_label = Label.new()
	hud_label.position = Vector2(24, 18)
	hud_label.text = "BM: BATTLE CITY - v0.1 | FPS: --"
	hud_label.add_theme_font_size_override("font_size", 22)
	hud_label.add_theme_color_override("font_color", Color.WHITE)
	hud_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	hud_label.add_theme_constant_override("outline_size", 5)
	hud_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(hud_label)

	joy_base = _make_circle_panel(Vector2(168, 168), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.45))
	ui_root.add_child(joy_base)

	joy_knob = _make_circle_panel(Vector2(68, 68), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.9))
	ui_root.add_child(joy_knob)

	jump_btn = _make_circle_panel(Vector2(114, 114), Color(0.12, 0.55, 0.85, 0.48), Color(0.7, 0.9, 1.0, 0.85), "JUMP")
	ui_root.add_child(jump_btn)

	sprint_btn = _make_circle_panel(Vector2(92, 92), Color(0.15, 0.15, 0.18, 0.45), Color(1, 1, 1, 0.6), "RUN")
	ui_root.add_child(sprint_btn)


func _layout_ui() -> void:
	var vp := get_viewport().get_visible_rect().size
	joy_base.position = Vector2(64.0, vp.y - 224.0)
	joy_center = joy_base.position + joy_base.size * 0.5
	if joy_touch_index == -1:
		joy_knob.position = joy_center - joy_knob.size * 0.5
	jump_btn.position = Vector2(vp.x - 168.0, vp.y - 168.0)
	sprint_btn.position = Vector2(vp.x - 280.0, vp.y - 134.0)


func _set_panel_bg(p: Panel, col: Color) -> void:
	var sb := p.get_theme_stylebox("panel") as StyleBoxFlat
	if sb:
		sb.bg_color = col


func _update_joystick(touch_pos: Vector2) -> void:
	var delta := (touch_pos - joy_center).limit_length(joy_radius)
	joy_vec = delta / joy_radius
	joy_knob.position = joy_center + delta - joy_knob.size * 0.5


func _input(event: InputEvent) -> void:
	var vp := get_viewport().get_visible_rect().size

	if event is InputEventScreenTouch:
		var pos: Vector2 = event.position
		if event.pressed:
			if jump_btn.get_global_rect().has_point(pos):
				jump_touch_index = event.index
				jump_requested = true
				_set_panel_bg(jump_btn, Color(0.20, 0.72, 1.0, 0.8))
				return
			if sprint_btn.get_global_rect().has_point(pos):
				is_sprinting = not is_sprinting
				_set_panel_bg(sprint_btn, Color(0.92, 0.48, 0.12, 0.75) if is_sprinting else Color(0.15, 0.15, 0.18, 0.45))
				return
			if pos.x < vp.x * 0.45 and joy_touch_index == -1:
				joy_touch_index = event.index
				_update_joystick(pos)
				return
			if cam_touch_index == -1:
				cam_touch_index = event.index
		else:
			if event.index == joy_touch_index:
				joy_touch_index = -1
				joy_vec = Vector2.ZERO
				joy_knob.position = joy_center - joy_knob.size * 0.5
			elif event.index == cam_touch_index:
				cam_touch_index = -1
			elif event.index == jump_touch_index:
				jump_touch_index = -1
				_set_panel_bg(jump_btn, Color(0.12, 0.55, 0.85, 0.48))

	elif event is InputEventScreenDrag:
		if event.index == joy_touch_index:
			_update_joystick(event.position)
		elif event.index == cam_touch_index:
			cam_yaw -= event.relative.x * CAM_SENSITIVITY
			cam_pitch = clampf(cam_pitch - event.relative.y * CAM_SENSITIVITY, deg_to_rad(-60.0), deg_to_rad(22.0))


func _physics_process(delta: float) -> void:
	cam_pivot.rotation.y = cam_yaw
	cam_pitch_node.rotation.x = cam_pitch

	if not player.is_on_floor():
		player.velocity.y -= GRAVITY * delta
	elif jump_requested or Input.is_action_just_pressed("ui_accept"):
		player.velocity.y = JUMP_VELOCITY
	jump_requested = false

	var input_vec := joy_vec
	if input_vec.length_squared() < 0.01:
		var kb := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
		if kb.length_squared() > 0.01:
			input_vec = kb

	var forward := -cam_pivot.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var right := cam_pivot.global_transform.basis.x
	right.y = 0.0
	right = right.normalized()

	var move_dir := right * input_vec.x - forward * input_vec.y
	var mag := minf(input_vec.length(), 1.0)
	var max_spd := SPRINT_SPEED if is_sprinting else WALK_SPEED

	if mag > 0.08:
		var dir_norm := move_dir.normalized()
		player.velocity.x = lerpf(player.velocity.x, dir_norm.x * max_spd * mag, 12.0 * delta)
		player.velocity.z = lerpf(player.velocity.z, dir_norm.z * max_spd * mag, 12.0 * delta)

		var target_yaw := atan2(-dir_norm.x, -dir_norm.z)
		visuals.rotation.y = lerp_angle(visuals.rotation.y, target_yaw, 12.0 * delta)

		walk_time += delta * (13.0 if is_sprinting else 9.0) * mag
		var swing := sin(walk_time) * (0.75 if is_sprinting else 0.50)
		left_leg.rotation.x = swing
		right_leg.rotation.x = -swing
		left_arm.rotation.x = -swing * 0.8
		right_arm.rotation.x = swing * 0.8
	else:
		player.velocity.x = lerpf(player.velocity.x, 0.0, 14.0 * delta)
		player.velocity.z = lerpf(player.velocity.z, 0.0, 14.0 * delta)
		left_leg.rotation.x = lerpf(left_leg.rotation.x, 0.0, 12.0 * delta)
		right_leg.rotation.x = lerpf(right_leg.rotation.x, 0.0, 12.0 * delta)
		left_arm.rotation.x = lerpf(left_arm.rotation.x, 0.0, 12.0 * delta)
		right_arm.rotation.x = lerpf(right_arm.rotation.x, 0.0, 12.0 * delta)

	player.move_and_slide()

	fps_timer += delta
	if fps_timer >= 0.25:
		fps_timer = 0.0
		hud_label.text = "BM: BATTLE CITY - v0.1 | FPS: %d" % Engine.get_frames_per_second()
