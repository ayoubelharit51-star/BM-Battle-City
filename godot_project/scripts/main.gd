extends Node3D

const WALK_SPEED := 5.5
const SPRINT_SPEED := 9.2
const AIM_SPEED := 3.4
const JUMP_VELOCITY := 7.2
const GRAVITY := 20.0
const CAM_SENSITIVITY := 0.0042

const MAX_HP := 100
const MAG_SIZE := 30
const FIRE_RATE := 0.13
const RELOAD_TIME := 1.4
const MAX_ENEMIES := 5

# Player & Camera
var player: CharacterBody3D
var visuals: Node3D
var cam_pivot: Node3D
var cam_pitch_node: Node3D
var spring_arm: SpringArm3D
var cam: Camera3D
var left_leg: Node3D
var right_leg: Node3D
var left_arm: Node3D
var right_arm: Node3D
var muzzle_point: Node3D
var muzzle_flash: MeshInstance3D

var cam_yaw := 0.0
var cam_pitch := deg_to_rad(-14.0)
var walk_time := 0.0

# Combat State
var player_hp := MAX_HP
var player_dead := false
var kills := 0
var ammo_in_mag := MAG_SIZE
var ammo_reserve := 120
var is_reloading := false
var reload_timer := 0.0
var fire_cooldown := 0.0
var muzzle_timer := 0.0
var combat_stance_timer := 0.0
var damage_flash_alpha := 0.0
var hit_marker_timer := 0.0
var hit_is_headshot := false

# Enemies & FX
var enemies: Array[Dictionary] = []
var tracers: Array[Dictionary] = []
var spawn_points: Array[Vector3] = [
	Vector3(-28.0, 1.0, 0.0),
	Vector3(28.0, 1.0, 0.0),
	Vector3(0.0, 1.0, -30.0),
	Vector3(0.0, 1.0, 32.0),
	Vector3(-42.0, 1.0, -42.0),
	Vector3(42.0, 1.0, 42.0),
	Vector3(-42.0, 1.0, 42.0),
	Vector3(42.0, 1.0, -42.0)
]
var respawn_enemy_timers: Array[float] = []
var mat_enemy_body: StandardMaterial3D
var mat_enemy_head: StandardMaterial3D
var mat_enemy_dark: StandardMaterial3D
var mat_enemy_flash: StandardMaterial3D
var mat_hp_bg: StandardMaterial3D
var mat_hp_fill: StandardMaterial3D

# Touch & HUD
var ui_root: Control
var joy_base: Panel
var joy_knob: Panel
var jump_btn: Panel
var sprint_btn: Panel
var fire_btn: Panel
var aim_btn: Panel
var reload_btn: Panel
var hud_label: Label
var stats_label: Label
var ammo_label: Label
var feedback_label: Label
var hp_bar_bg: Panel
var hp_bar_fill: Panel
var crosshair_root: Control
var crosshair_parts: Array[ColorRect] = []
var damage_overlay: ColorRect
var respawn_panel: Panel
var respawn_btn: Panel

var joy_center := Vector2.ZERO
var joy_radius := 76.0
var joy_vec := Vector2.ZERO
var joy_touch_index := -1
var cam_touch_index := -1
var jump_touch_index := -1
var fire_touch_index := -1

var jump_requested := false
var is_sprinting := false
var is_aiming := false
var is_firing := false
var fps_timer := 0.0


func _ready() -> void:
	randomize()
	var root_win := get_tree().root
	root_win.content_scale_size = Vector2i(1280, 720)
	root_win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root_win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND

	_init_shared_materials()
	_build_environment()
	_build_city()
	_build_player()
	_build_ui()
	_spawn_initial_enemies()

	get_viewport().size_changed.connect(_layout_ui)
	_layout_ui.call_deferred()


func _init_shared_materials() -> void:
	mat_enemy_body = _make_mat(Color(0.72, 0.14, 0.14), 0.72)
	mat_enemy_head = _make_mat(Color(0.80, 0.62, 0.48), 0.78)
	mat_enemy_dark = _make_mat(Color(0.14, 0.14, 0.17), 0.85)
	mat_enemy_flash = _make_mat(Color(1.0, 0.95, 0.85), 0.3)
	mat_enemy_flash.emission_enabled = true
	mat_enemy_flash.emission = Color(1.0, 0.85, 0.6)
	mat_hp_bg = _make_mat(Color(0.08, 0.08, 0.10), 1.0)
	mat_hp_bg.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_hp_fill = _make_mat(Color(0.92, 0.18, 0.18), 1.0)
	mat_hp_fill.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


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
	sky_mat.sky_top_color = Color(0.16, 0.42, 0.78)
	sky_mat.sky_horizon_color = Color(0.66, 0.77, 0.88)
	sky_mat.ground_bottom_color = Color(0.36, 0.30, 0.24)
	sky_mat.ground_horizon_color = Color(0.60, 0.54, 0.46)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.36
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.92
	env.fog_enabled = true
	env.fog_light_color = Color(0.70, 0.76, 0.83)
	env.fog_density = 0.003
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
	sun.light_energy = 0.85
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 58.0
	add_child(sun)


func _build_city() -> void:
	var city := Node3D.new()
	city.name = "City"
	add_child(city)

	var mat_asphalt := _make_mat(Color(0.19, 0.20, 0.22), 0.94)
	var mat_sidewalk := _make_mat(Color(0.56, 0.53, 0.48), 0.90)
	var mat_stripe := _make_mat(Color(0.84, 0.84, 0.78), 0.85)
	var mat_ochre := _make_mat(Color(0.74, 0.48, 0.28), 0.88)
	var mat_cream := _make_mat(Color(0.76, 0.70, 0.58), 0.88)
	var mat_terra := _make_mat(Color(0.66, 0.30, 0.22), 0.88)
	var mat_stone := _make_mat(Color(0.72, 0.71, 0.68), 0.88)
	var mat_roof := _make_mat(Color(0.36, 0.34, 0.32), 0.92)
	var mat_crate := _make_mat(Color(0.48, 0.32, 0.17), 0.90)
	var mat_trunk := _make_mat(Color(0.36, 0.24, 0.14), 0.95)
	var mat_leaf := _make_mat(Color(0.18, 0.44, 0.20), 0.88)
	var mat_water := _make_mat(Color(0.14, 0.52, 0.72), 0.25)

	_add_box(city, Vector3(0, -0.5, 0), Vector3(120, 1, 120), mat_asphalt, true)

	for i in range(-50, 55, 10):
		if abs(i) > 10:
			_add_box(city, Vector3(0, 0.02, i), Vector3(0.45, 0.04, 4.5), mat_stripe, false)
			_add_box(city, Vector3(i, 0.02, 0), Vector3(4.5, 0.04, 0.45), mat_stripe, false)

	_add_box(city, Vector3(0, 0.2, 0), Vector3(11, 0.4, 11), mat_sidewalk, true)
	_add_box(city, Vector3(0, 0.55, 0), Vector3(7.5, 0.45, 7.5), mat_cream, true)
	_add_box(city, Vector3(0, 0.78, 0), Vector3(6.2, 0.08, 6.2), mat_water, false)
	_add_box(city, Vector3(0, 1.8, 0), Vector3(1.6, 2.4, 1.6), mat_ochre, true)

	var block_mats := [mat_ochre, mat_cream, mat_terra, mat_stone]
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
	player.collision_mask = 5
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

	var mat_jacket := _make_mat(Color(0.12, 0.34, 0.42), 0.72)
	var mat_pants := _make_mat(Color(0.14, 0.16, 0.21), 0.85)
	var mat_skin := _make_mat(Color(0.80, 0.62, 0.49), 0.78)
	var mat_visor := _make_mat(Color(0.08, 0.10, 0.13), 0.25)
	var mat_pack := _make_mat(Color(0.72, 0.28, 0.16), 0.8)
	var mat_gun := _make_mat(Color(0.12, 0.13, 0.15), 0.45)
	var mat_flash := _make_mat(Color(1.0, 0.88, 0.25), 0.1)
	mat_flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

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

	# Rifle mounted to right arm
	var gun_root := Node3D.new()
	gun_root.position = Vector3(0.0, -0.46, -0.22)
	right_arm.add_child(gun_root)
	_add_box(gun_root, Vector3(0, 0, -0.15), Vector3(0.10, 0.12, 0.72), mat_gun, false)
	_add_box(gun_root, Vector3(0, -0.10, 0.05), Vector3(0.07, 0.16, 0.10), mat_gun, false)

	muzzle_point = Node3D.new()
	muzzle_point.position = Vector3(0, 0.02, -0.56)
	gun_root.add_child(muzzle_point)

	muzzle_flash = _add_box(muzzle_point, Vector3.ZERO, Vector3(0.18, 0.18, 0.24), mat_flash, false) as MeshInstance3D
	muzzle_flash.visible = false

	# Over-the-shoulder Camera Rig
	cam_pivot = Node3D.new()
	cam_pivot.position = Vector3(0.0, 1.56, 0.0)
	player.add_child(cam_pivot)

	cam_pitch_node = Node3D.new()
	cam_pitch_node.rotation.x = cam_pitch
	cam_pivot.add_child(cam_pitch_node)

	spring_arm = SpringArm3D.new()
	spring_arm.position = Vector3(0.55, 0.16, 0.0)
	spring_arm.spring_length = 4.4
	spring_arm.margin = 0.25
	spring_arm.collision_mask = 1
	spring_arm.add_excluded_object(player.get_rid())
	cam_pitch_node.add_child(spring_arm)

	cam = Camera3D.new()
	cam.fov = 66.0
	cam.current = true
	spring_arm.add_child(cam)


func _spawn_initial_enemies() -> void:
	for i in range(MAX_ENEMIES):
		_spawn_enemy()


func _spawn_enemy() -> void:
	var best_pos := spawn_points[0]
	var candidates: Array[Vector3] = []
	for sp in spawn_points:
		if sp.distance_to(player.global_position) > 20.0:
			candidates.append(sp)
	if not candidates.is_empty():
		best_pos = candidates[randi_range(0, candidates.size() - 1)]
	best_pos += Vector3(randf_range(-2.5, 2.5), 0.0, randf_range(-2.5, 2.5))

	var body := CharacterBody3D.new()
	body.position = best_pos
	body.collision_layer = 4
	body.collision_mask = 7
	add_child(body)

	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.38
	cap.height = 1.75
	col.shape = cap
	col.position = Vector3(0, 0.88, 0)
	body.add_child(col)

	var vis := Node3D.new()
	body.add_child(vis)

	var torso := _add_box(vis, Vector3(0, 1.08, 0), Vector3(0.54, 0.62, 0.32), mat_enemy_body, false) as MeshInstance3D
	var head := _add_box(vis, Vector3(0, 1.58, 0), Vector3(0.36, 0.36, 0.36), mat_enemy_head, false) as MeshInstance3D
	_add_box(vis, Vector3(0, 1.62, -0.18), Vector3(0.28, 0.09, 0.06), mat_enemy_dark, false)

	var leg_l := Node3D.new()
	leg_l.position = Vector3(-0.15, 0.78, 0)
	vis.add_child(leg_l)
	_add_box(leg_l, Vector3(0, -0.38, 0), Vector3(0.20, 0.76, 0.22), mat_enemy_dark, false)

	var leg_r := Node3D.new()
	leg_r.position = Vector3(0.15, 0.78, 0)
	vis.add_child(leg_r)
	_add_box(leg_r, Vector3(0, -0.38, 0), Vector3(0.20, 0.76, 0.22), mat_enemy_dark, false)

	# Enemy weapon arm
	_add_box(vis, Vector3(-0.35, 1.05, 0), Vector3(0.16, 0.54, 0.18), mat_enemy_body, false)
	_add_box(vis, Vector3(0.35, 1.24, -0.22), Vector3(0.16, 0.16, 0.52), mat_enemy_body, false)
	_add_box(vis, Vector3(0.35, 1.24, -0.58), Vector3(0.09, 0.10, 0.56), mat_enemy_dark, false)

	# Floating 3D HP bar
	var hp_pivot := Node3D.new()
	hp_pivot.position = Vector3(0, 2.08, 0)
	body.add_child(hp_pivot)
	_add_box(hp_pivot, Vector3.ZERO, Vector3(0.96, 0.12, 0.03), mat_hp_bg, false)
	var hp_fill := _add_box(hp_pivot, Vector3(0, 0, 0.015), Vector3(0.90, 0.08, 0.03), mat_hp_fill, false) as MeshInstance3D

	var e_data := {
		"body": body,
		"visuals": vis,
		"torso": torso,
		"head": head,
		"leg_l": leg_l,
		"leg_r": leg_r,
		"hp_pivot": hp_pivot,
		"hp_fill": hp_fill,
		"hp": 100.0,
		"max_hp": 100.0,
		"fire_cd": randf_range(0.8, 1.6),
		"patrol_target": _pick_patrol_point(),
		"strafe_dir": 1.0 if randf() > 0.5 else -1.0,
		"strafe_timer": randf_range(1.2, 2.5),
		"walk_t": 0.0,
		"hit_flash": 0.0
	}
	body.set_meta("enemy_ref", e_data)
	enemies.append(e_data)


func _pick_patrol_point() -> Vector3:
	return spawn_points[randi_range(0, spawn_points.size() - 1)]


func _make_circle_panel(sz: Vector2, bg: Color, border_col: Color, text_str := "", font_sz := 19) -> Panel:
	var p := Panel.new()
	p.size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.layout_direction = Control.LAYOUT_DIRECTION_LTR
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
		lbl.layout_direction = Control.LAYOUT_DIRECTION_LTR
		lbl.add_theme_font_size_override("font_size", font_sz)
		lbl.add_theme_color_override("font_color", Color.WHITE)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(lbl)
	return p


func _make_rect_panel(sz: Vector2, bg: Color, radius := 6) -> Panel:
	var p := Panel.new()
	p.size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.layout_direction = Control.LAYOUT_DIRECTION_LTR
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _make_hud_label(text_str: String, font_sz: int, color := Color.WHITE) -> Label:
	var lbl := Label.new()
	lbl.text = text_str
	lbl.layout_direction = Control.LAYOUT_DIRECTION_LTR
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	lbl.add_theme_constant_override("outline_size", 5)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	ui_root = Control.new()
	ui_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	ui_root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui_root)

	# Red screen damage flash
	damage_overlay = ColorRect.new()
	damage_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_overlay.color = Color(0.85, 0.08, 0.08, 0.0)
	damage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(damage_overlay)

	# Top-left HUD
	hud_label = _make_hud_label("BM: BATTLE CITY - v0.2 | FPS: --", 20)
	ui_root.add_child(hud_label)

	hp_bar_bg = _make_rect_panel(Vector2(240, 22), Color(0.08, 0.08, 0.10, 0.72), 6)
	ui_root.add_child(hp_bar_bg)

	hp_bar_fill = _make_rect_panel(Vector2(234, 16), Color(0.18, 0.80, 0.34, 0.95), 4)
	hp_bar_fill.position = Vector2(3, 3)
	hp_bar_bg.add_child(hp_bar_fill)

	stats_label = _make_hud_label("HP: 100  |  KILLS: 0", 19, Color(0.95, 0.98, 1.0))
	ui_root.add_child(stats_label)

	# Top-right Ammo
	ammo_label = _make_hud_label("AMMO: 30 / 120", 24, Color(1.0, 0.92, 0.55))
	ammo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ui_root.add_child(ammo_label)

	# Center Crosshair
	crosshair_root = Control.new()
	crosshair_root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	crosshair_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(crosshair_root)

	var parts_specs := [
		[Vector2(-2, -16), Vector2(4, 10)],
		[Vector2(-2, 6), Vector2(4, 10)],
		[Vector2(-16, -2), Vector2(10, 4)],
		[Vector2(6, -2), Vector2(10, 4)],
		[Vector2(-2, -2), Vector2(4, 4)]
	]
	for ps in parts_specs:
		var r := ColorRect.new()
		r.position = ps[0]
		r.size = ps[1]
		r.color = Color(1, 1, 1, 0.88)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		crosshair_root.add_child(r)
		crosshair_parts.append(r)

	feedback_label = _make_hud_label("", 22, Color(1.0, 0.85, 0.2))
	feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	feedback_label.size = Vector2(260, 36)
	ui_root.add_child(feedback_label)

	# Touch controls
	joy_base = _make_circle_panel(Vector2(168, 168), Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.45))
	ui_root.add_child(joy_base)

	joy_knob = _make_circle_panel(Vector2(68, 68), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.9))
	ui_root.add_child(joy_knob)

	sprint_btn = _make_circle_panel(Vector2(84, 84), Color(0.15, 0.15, 0.18, 0.45), Color(1, 1, 1, 0.65), "RUN", 18)
	ui_root.add_child(sprint_btn)

	fire_btn = _make_circle_panel(Vector2(126, 126), Color(0.86, 0.16, 0.16, 0.62), Color(1.0, 0.72, 0.72, 0.9), "FIRE", 24)
	ui_root.add_child(fire_btn)

	aim_btn = _make_circle_panel(Vector2(92, 92), Color(0.14, 0.18, 0.24, 0.55), Color(1, 1, 1, 0.75), "AIM", 20)
	ui_root.add_child(aim_btn)

	jump_btn = _make_circle_panel(Vector2(96, 96), Color(0.12, 0.55, 0.85, 0.50), Color(0.7, 0.9, 1.0, 0.85), "JUMP", 18)
	ui_root.add_child(jump_btn)

	reload_btn = _make_circle_panel(Vector2(82, 82), Color(0.82, 0.56, 0.12, 0.55), Color(1.0, 0.88, 0.55, 0.85), "R", 26)
	ui_root.add_child(reload_btn)

	# Respawn Panel (hidden by default)
	respawn_panel = _make_rect_panel(Vector2(420, 210), Color(0.06, 0.07, 0.10, 0.88), 16)
	respawn_panel.visible = false
	ui_root.add_child(respawn_panel)

	var dead_lbl := _make_hud_label("YOU WERE ELIMINATED", 28, Color(1.0, 0.35, 0.35))
	dead_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dead_lbl.position = Vector2(0, 28)
	dead_lbl.size = Vector2(420, 42)
	respawn_panel.add_child(dead_lbl)

	respawn_btn = _make_rect_panel(Vector2(230, 64), Color(0.16, 0.70, 0.34, 0.95), 12)
	respawn_btn.position = Vector2(95, 112)
	respawn_panel.add_child(respawn_btn)

	var r_lbl := _make_hud_label("PLAY AGAIN", 22, Color.WHITE)
	r_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r_lbl.size = Vector2(230, 64)
	respawn_btn.add_child(r_lbl)


func _layout_ui() -> void:
	var vp := get_viewport().get_visible_rect().size
	hud_label.position = Vector2(24.0, 14.0)
	hp_bar_bg.position = Vector2(24.0, 46.0)
	stats_label.position = Vector2(24.0, 74.0)

	ammo_label.size = Vector2(260.0, 36.0)
	ammo_label.position = Vector2(vp.x - 284.0, 18.0)

	crosshair_root.position = vp * 0.5
	feedback_label.position = Vector2(vp.x * 0.5 - 130.0, vp.y * 0.5 - 64.0)

	joy_base.position = Vector2(64.0, vp.y - 224.0)
	joy_center = joy_base.position + joy_base.size * 0.5
	if joy_touch_index == -1:
		joy_knob.position = joy_center - joy_knob.size * 0.5
	sprint_btn.position = Vector2(106.0, vp.y - 328.0)

	fire_btn.position = Vector2(vp.x - 190.0, vp.y - 210.0)
	aim_btn.position = Vector2(vp.x - 174.0, vp.y - 324.0)
	jump_btn.position = Vector2(vp.x - 312.0, vp.y - 184.0)
	reload_btn.position = Vector2(vp.x - 298.0, vp.y - 292.0)

	respawn_panel.position = Vector2((vp.x - 420.0) * 0.5, (vp.y - 210.0) * 0.5)


func _set_panel_bg(p: Panel, col: Color) -> void:
	var sb := p.get_theme_stylebox("panel") as StyleBoxFlat
	if sb:
		sb.bg_color = col


func _update_hud_bars() -> void:
	var ratio := clampf(float(player_hp) / float(MAX_HP), 0.0, 1.0)
	hp_bar_fill.size.x = maxf(0.0, 234.0 * ratio)
	if ratio > 0.5:
		_set_panel_bg(hp_bar_fill, Color(0.18, 0.80, 0.34, 0.95))
	elif ratio > 0.25:
		_set_panel_bg(hp_bar_fill, Color(0.95, 0.72, 0.14, 0.95))
	else:
		_set_panel_bg(hp_bar_fill, Color(0.92, 0.18, 0.18, 0.95))

	stats_label.text = "HP: %d  |  KILLS: %d" % [player_hp, kills]
	if is_reloading:
		ammo_label.text = "RELOADING..."
	else:
		ammo_label.text = "AMMO: %d / %d" % [ammo_in_mag, ammo_reserve]


func _update_joystick(touch_pos: Vector2) -> void:
	var delta := (touch_pos - joy_center).limit_length(joy_radius)
	joy_vec = delta / joy_radius
	joy_knob.position = joy_center + delta - joy_knob.size * 0.5


func _start_reload() -> void:
	if is_reloading or ammo_in_mag >= MAG_SIZE or ammo_reserve <= 0:
		return
	is_reloading = true
	reload_timer = RELOAD_TIME
	_update_hud_bars()


func _finish_reload() -> void:
	var needed := MAG_SIZE - ammo_in_mag
	var take := mini(needed, ammo_reserve)
	ammo_in_mag += take
	ammo_reserve -= take
	is_reloading = false
	_update_hud_bars()


func _spawn_tracer(from_pos: Vector3, to_pos: Vector3, col: Color) -> void:
	var diff := to_pos - from_pos
	var dist := diff.length()
	if dist < 0.05:
		return
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.045, 0.045, dist)
	mi.mesh = box
	var mat := _make_mat(col, 0.1)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	add_child(mi)

	var dir := diff / dist
	var up_vec := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	mi.global_position = (from_pos + to_pos) * 0.5
	mi.basis = Basis.looking_at(dir, up_vec)
	tracers.append({"node": mi, "ttl": 0.07})


func _fire_player_weapon() -> void:
	if is_reloading or player_dead:
		return
	if ammo_in_mag <= 0:
		_start_reload()
		return

	ammo_in_mag -= 1
	fire_cooldown = FIRE_RATE
	combat_stance_timer = 0.75
	muzzle_timer = 0.05
	muzzle_flash.visible = true
	_update_hud_bars()

	var cam_fwd := -cam.global_transform.basis.z
	var start_offset := maxf(0.3, spring_arm.get_hit_length() - 0.1)
	var ray_from := cam.global_position + cam_fwd * start_offset
	var ray_to := cam.global_position + cam_fwd * 95.0

	var space := get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(ray_from, ray_to, 5)
	query.exclude = [player.get_rid()]
	var res := space.intersect_ray(query)

	var hit_pos := ray_to
	if not res.is_empty():
		hit_pos = res["position"]
		var collider = res["collider"]
		if collider and collider.has_meta("enemy_ref"):
			var e_data: Dictionary = collider.get_meta("enemy_ref")
			var e_body: CharacterBody3D = e_data["body"]
			var headshot := hit_pos.y >= e_body.global_position.y + 1.38
			var dmg := 60.0 if headshot else 25.0
			_damage_enemy(e_data, dmg, headshot)

	_spawn_tracer(muzzle_point.global_position, hit_pos, Color(1.0, 0.90, 0.35))

	# Subtle camera recoil
	cam_pitch = clampf(cam_pitch + deg_to_rad(0.55 if is_aiming else 0.9), deg_to_rad(-55.0), deg_to_rad(25.0))

	if ammo_in_mag == 0 and ammo_reserve > 0:
		_start_reload()


func _damage_enemy(e_data: Dictionary, dmg: float, headshot: bool) -> void:
	e_data["hp"] = float(e_data["hp"]) - dmg
	e_data["hit_flash"] = 0.10
	(e_data["torso"] as MeshInstance3D).material_override = mat_enemy_flash
	(e_data["head"] as MeshInstance3D).material_override = mat_enemy_flash

	hit_marker_timer = 0.16
	hit_is_headshot = headshot
	feedback_label.text = "HEADSHOT!" if headshot else ""

	var ratio := clampf(float(e_data["hp"]) / float(e_data["max_hp"]), 0.0, 1.0)
	(e_data["hp_fill"] as MeshInstance3D).scale.x = maxf(0.01, ratio)

	if float(e_data["hp"]) <= 0.0:
		var b: CharacterBody3D = e_data["body"]
		b.queue_free()
		enemies.erase(e_data)
		kills += 1
		player_hp = mini(MAX_HP, player_hp + 15)
		ammo_reserve = mini(180, ammo_reserve + 20)
		respawn_enemy_timers.append(3.0)
		_update_hud_bars()


func _damage_player(dmg: int) -> void:
	if player_dead:
		return
	player_hp = maxi(0, player_hp - dmg)
	damage_flash_alpha = 0.38
	_update_hud_bars()
	if player_hp <= 0:
		player_dead = true
		is_firing = false
		is_aiming = false
		joy_vec = Vector2.ZERO
		joy_touch_index = -1
		fire_touch_index = -1
		cam_touch_index = -1
		respawn_panel.visible = true


func _respawn_player() -> void:
	for e in enemies:
		(e["body"] as CharacterBody3D).queue_free()
	enemies.clear()
	respawn_enemy_timers.clear()

	player_hp = MAX_HP
	player_dead = false
	kills = 0
	ammo_in_mag = MAG_SIZE
	ammo_reserve = 120
	is_reloading = false
	is_aiming = false
	is_sprinting = false
	player.position = Vector3(0.0, 1.0, 14.0)
	player.velocity = Vector3.ZERO
	respawn_panel.visible = false
	_set_panel_bg(aim_btn, Color(0.14, 0.18, 0.24, 0.55))
	_set_panel_bg(sprint_btn, Color(0.15, 0.15, 0.18, 0.45))
	_spawn_initial_enemies()
	_update_hud_bars()


func _input(event: InputEvent) -> void:
	var vp := get_viewport().get_visible_rect().size

	if event is InputEventScreenTouch:
		var pos: Vector2 = event.position
		if player_dead:
			if event.pressed and respawn_btn.get_global_rect().has_point(pos):
				_respawn_player()
			return

		if event.pressed:
			if fire_btn.get_global_rect().has_point(pos):
				fire_touch_index = event.index
				is_firing = true
				_set_panel_bg(fire_btn, Color(1.0, 0.26, 0.22, 0.88))
				return
			if aim_btn.get_global_rect().has_point(pos):
				is_aiming = not is_aiming
				if is_aiming:
					is_sprinting = false
					_set_panel_bg(sprint_btn, Color(0.15, 0.15, 0.18, 0.45))
				_set_panel_bg(aim_btn, Color(0.15, 0.65, 0.42, 0.82) if is_aiming else Color(0.14, 0.18, 0.24, 0.55))
				return
			if reload_btn.get_global_rect().has_point(pos):
				_start_reload()
				return
			if jump_btn.get_global_rect().has_point(pos):
				jump_touch_index = event.index
				jump_requested = true
				_set_panel_bg(jump_btn, Color(0.20, 0.72, 1.0, 0.85))
				return
			if sprint_btn.get_global_rect().has_point(pos):
				is_sprinting = not is_sprinting
				if is_sprinting:
					is_aiming = false
					_set_panel_bg(aim_btn, Color(0.14, 0.18, 0.24, 0.55))
				_set_panel_bg(sprint_btn, Color(0.92, 0.48, 0.12, 0.80) if is_sprinting else Color(0.15, 0.15, 0.18, 0.45))
				return
			if pos.x < vp.x * 0.42 and joy_touch_index == -1:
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
			elif event.index == fire_touch_index:
				fire_touch_index = -1
				is_firing = false
				_set_panel_bg(fire_btn, Color(0.86, 0.16, 0.16, 0.62))
			elif event.index == jump_touch_index:
				jump_touch_index = -1
				_set_panel_bg(jump_btn, Color(0.12, 0.55, 0.85, 0.50))

	elif event is InputEventScreenDrag and not player_dead:
		if event.index == joy_touch_index:
			_update_joystick(event.position)
		elif event.index == cam_touch_index or event.index == fire_touch_index:
			var sens := CAM_SENSITIVITY * (0.62 if is_aiming else 1.0)
			cam_yaw -= event.relative.x * sens
			cam_pitch = clampf(cam_pitch - event.relative.y * sens, deg_to_rad(-55.0), deg_to_rad(25.0))


func _update_enemies(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var p_pos := player.global_position

	for e in enemies:
		var body: CharacterBody3D = e["body"]
		var vis: Node3D = e["visuals"]
		var hp_piv: Node3D = e["hp_pivot"]

		hp_piv.rotation.y = cam_yaw

		# Flash reset
		if float(e["hit_flash"]) > 0.0:
			e["hit_flash"] = float(e["hit_flash"]) - delta
			if float(e["hit_flash"]) <= 0.0:
				(e["torso"] as MeshInstance3D).material_override = mat_enemy_body
				(e["head"] as MeshInstance3D).material_override = mat_enemy_head

		if not body.is_on_floor():
			body.velocity.y -= GRAVITY * delta

		var to_player := p_pos - body.global_position
		var flat_to_player := Vector3(to_player.x, 0.0, to_player.z)
		var dist := flat_to_player.length()

		var move_dir := Vector3.ZERO
		var move_spd := 3.6
		var face_dir := Vector3.ZERO

		if not player_dead and dist < 34.0:
			var dir_p := flat_to_player.normalized() if dist > 0.01 else Vector3.FORWARD
			face_dir = dir_p

			if dist > 16.0:
				move_dir = dir_p
				move_spd = 4.4
			elif dist < 9.0:
				move_dir = -dir_p
				move_spd = 3.0
			else:
				e["strafe_timer"] = float(e["strafe_timer"]) - delta
				if float(e["strafe_timer"]) <= 0.0:
					e["strafe_timer"] = randf_range(1.2, 2.6)
					e["strafe_dir"] = -float(e["strafe_dir"])
				var side := Vector3(-dir_p.z, 0.0, dir_p.x) * float(e["strafe_dir"])
				move_dir = side
				move_spd = 2.6

			# Enemy shooting with Line of Sight check
			e["fire_cd"] = float(e["fire_cd"]) - delta
			if float(e["fire_cd"]) <= 0.0 and dist < 30.0:
				e["fire_cd"] = randf_range(1.15, 1.95)
				var eye_from := body.global_position + Vector3(0, 1.35, 0)
				var aim_err := Vector3(randf_range(-0.65, 0.65), randf_range(-0.35, 0.35), randf_range(-0.65, 0.65))
				var eye_to := p_pos + Vector3(0, 1.15, 0) + aim_err
				var q := PhysicsRayQueryParameters3D.create(eye_from, eye_to, 3)
				q.exclude = [body.get_rid()]
				var r := space.intersect_ray(q)
				var end_pt := eye_to
				if not r.is_empty():
					end_pt = r["position"]
					if r["collider"] == player:
						_damage_player(8)
				_spawn_tracer(eye_from, end_pt, Color(1.0, 0.25, 0.20))
		else:
			# Patrol streets
			var target: Vector3 = e["patrol_target"]
			var to_t := Vector3(target.x - body.global_position.x, 0.0, target.z - body.global_position.z)
			if to_t.length() < 3.0:
				e["patrol_target"] = _pick_patrol_point()
			else:
				move_dir = to_t.normalized()
				face_dir = move_dir

		if move_dir.length_squared() > 0.01:
			body.velocity.x = lerpf(body.velocity.x, move_dir.x * move_spd, 8.0 * delta)
			body.velocity.z = lerpf(body.velocity.z, move_dir.z * move_spd, 8.0 * delta)
			e["walk_t"] = float(e["walk_t"]) + delta * 8.0
			var sw := sin(float(e["walk_t"])) * 0.48
			(e["leg_l"] as Node3D).rotation.x = sw
			(e["leg_r"] as Node3D).rotation.x = -sw
		else:
			body.velocity.x = lerpf(body.velocity.x, 0.0, 10.0 * delta)
			body.velocity.z = lerpf(body.velocity.z, 0.0, 10.0 * delta)
			(e["leg_l"] as Node3D).rotation.x = 0.0
			(e["leg_r"] as Node3D).rotation.x = 0.0

		if face_dir.length_squared() > 0.01:
			var t_yaw := atan2(-face_dir.x, -face_dir.z)
			vis.rotation.y = lerp_angle(vis.rotation.y, t_yaw, 10.0 * delta)

		body.move_and_slide()


func _physics_process(delta: float) -> void:
	# Smooth AIM zoom
	var target_fov := 46.0 if is_aiming else 66.0
	var target_len := 2.6 if is_aiming else 4.4
	cam.fov = lerpf(cam.fov, target_fov, 12.0 * delta)
	spring_arm.spring_length = lerpf(spring_arm.spring_length, target_len, 12.0 * delta)

	cam_pivot.rotation.y = cam_yaw
	cam_pitch_node.rotation.x = cam_pitch

	# Timers & FX
	if fire_cooldown > 0.0:
		fire_cooldown -= delta
	if combat_stance_timer > 0.0:
		combat_stance_timer -= delta
	if muzzle_timer > 0.0:
		muzzle_timer -= delta
		if muzzle_timer <= 0.0:
			muzzle_flash.visible = false
	if is_reloading:
		reload_timer -= delta
		if reload_timer <= 0.0:
			_finish_reload()

	if damage_flash_alpha > 0.0:
		damage_flash_alpha = maxf(0.0, damage_flash_alpha - delta * 1.4)
		damage_overlay.color.a = damage_flash_alpha

	if hit_marker_timer > 0.0:
		hit_marker_timer -= delta
		var hc := Color(1.0, 0.85, 0.15, 1.0) if hit_is_headshot else Color(1.0, 0.25, 0.25, 1.0)
		for part in crosshair_parts:
			part.color = hc
		if hit_marker_timer <= 0.0:
			for part in crosshair_parts:
				part.color = Color(1, 1, 1, 0.88)
			feedback_label.text = ""

	# Clean up bullet tracers
	for i in range(tracers.size() - 1, -1, -1):
		tracers[i]["ttl"] = float(tracers[i]["ttl"]) - delta
		if float(tracers[i]["ttl"]) <= 0.0:
			(tracers[i]["node"] as Node).queue_free()
			tracers.remove_at(i)

	# Respawn eliminated enemies
	for i in range(respawn_enemy_timers.size() - 1, -1, -1):
		respawn_enemy_timers[i] -= delta
		if respawn_enemy_timers[i] <= 0.0:
			respawn_enemy_timers.remove_at(i)
			if enemies.size() < MAX_ENEMIES:
				_spawn_enemy()

	if not player_dead:
		if is_firing and fire_cooldown <= 0.0:
			_fire_player_weapon()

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
		var max_spd := AIM_SPEED if is_aiming else (SPRINT_SPEED if is_sprinting else WALK_SPEED)

		var in_combat := is_aiming or is_firing or combat_stance_timer > 0.0

		if mag > 0.08:
			var dir_norm := move_dir.normalized()
			player.velocity.x = lerpf(player.velocity.x, dir_norm.x * max_spd * mag, 12.0 * delta)
			player.velocity.z = lerpf(player.velocity.z, dir_norm.z * max_spd * mag, 12.0 * delta)

			if in_combat:
				visuals.rotation.y = lerp_angle(visuals.rotation.y, cam_yaw, 16.0 * delta)
			else:
				var target_yaw := atan2(-dir_norm.x, -dir_norm.z)
				visuals.rotation.y = lerp_angle(visuals.rotation.y, target_yaw, 12.0 * delta)

			walk_time += delta * (13.0 if is_sprinting else 9.0) * mag
			var swing := sin(walk_time) * (0.72 if is_sprinting else 0.48)
			left_leg.rotation.x = swing
			right_leg.rotation.x = -swing
			left_arm.rotation.x = -swing * 0.7
			right_arm.rotation.x = deg_to_rad(86.0) + cam_pitch * 0.6 if in_combat else swing * 0.5
		else:
			player.velocity.x = lerpf(player.velocity.x, 0.0, 14.0 * delta)
			player.velocity.z = lerpf(player.velocity.z, 0.0, 14.0 * delta)
			if in_combat:
				visuals.rotation.y = lerp_angle(visuals.rotation.y, cam_yaw, 16.0 * delta)
			left_leg.rotation.x = lerpf(left_leg.rotation.x, 0.0, 12.0 * delta)
			right_leg.rotation.x = lerpf(right_leg.rotation.x, 0.0, 12.0 * delta)
			left_arm.rotation.x = lerpf(left_arm.rotation.x, 0.0, 12.0 * delta)
			var arm_target := deg_to_rad(86.0) + cam_pitch * 0.6 if in_combat else deg_to_rad(18.0)
			right_arm.rotation.x = lerpf(right_arm.rotation.x, arm_target, 14.0 * delta)

		player.move_and_slide()

	_update_enemies(delta)

	fps_timer += delta
	if fps_timer >= 0.25:
		fps_timer = 0.0
		hud_label.text = "BM: BATTLE CITY - v0.2 | FPS: %d" % Engine.get_frames_per_second()
