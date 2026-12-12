extends Node

class ZoneRadarOverlay extends Control:
	var minimap_ref
	var zone_active: bool = false
	var zone_center_2d: Vector2 = Vector2.ZERO
	var zone_radius: float = 56.0

	func _draw() -> void:
		if not zone_active or minimap_ref == null:
			return
		var center: Vector2 = size * 0.5
		var half: float = minf(size.x, size.y) * 0.5
		var scale_f: float = (half - 6.0) / float(minimap_ref.radar_range)
		var rel: Vector2 = zone_center_2d - Vector2(minimap_ref.player_pos)
		var fwd: Vector2 = Vector2(minimap_ref.cam_fwd)
		var rgt: Vector2 = Vector2(minimap_ref.cam_rgt)
		var ahead: float = rel.x * fwd.x + rel.y * fwd.y
		var side: float = rel.x * rgt.x + rel.y * rgt.y
		var pt: Vector2 = center + Vector2(side, -ahead) * scale_f
		var rad_px: float = zone_radius * scale_f
		draw_arc(pt, rad_px, 0.0, TAU, 44, Color(0.24, 0.72, 1.0, 0.96), 2.5)


var m
var player_col: CollisionShape3D
var prev_state: String = ""

# --- Vehicles ---
var cars: Array = []
var is_driving: bool = false
var driving_car: Dictionary = {}
var near_car: Dictionary = {}

var drive_btn: Panel
var exit_car_btn: Panel
var steer_l_btn: Panel
var steer_r_btn: Panel
var gas_btn: Panel
var brake_btn: Panel
var speed_pill: Panel
var speed_lbl: Label

var steer_l_touch: int = -1
var steer_r_touch: int = -1
var gas_touch: int = -1
var brake_touch: int = -1

var sfx_player: AudioStreamPlayer
var sfx_horn: AudioStreamWAV
var sfx_crash: AudioStreamWAV

# --- BR Zone ---
var br_mode_enabled: bool = false
var zone_center: Vector3 = Vector3.ZERO
var zone_radius: float = 56.0
var zone_target_radius: float = 10.0
var zone_dmg_timer: float = 0.0
var zone_wall_mesh: MeshInstance3D
var zone_radar: ZoneRadarOverlay
var lobby_mode_btn: Panel
var lobby_mode_lbl: Label
var zone_pill: Panel
var zone_lbl: Label

# --- Low HP Alert ---
var low_hp_warned: bool = false
var low_hp_pulse_t: float = 0.0


func _ready() -> void:
	process_physics_priority = 2
	m = get_parent()
	if m != null and m.player != null:
		for ch in m.player.get_children():
			if ch is CollisionShape3D:
				player_col = ch as CollisionShape3D
				break
	_init_audio()
	_build_cars()
	_build_zone_3d()
	_build_ui()
	get_viewport().size_changed.connect(_layout_ui)
	_layout_ui.call_deferred()


func _gen_sfx(duration: float, kind: String) -> AudioStreamWAV:
	var rate: int = 16000
	var count: int = int(duration * rate)
	var data: PackedByteArray = PackedByteArray()
	data.resize(count)
	for i in range(count):
		var t: float = float(i) / float(rate)
		var env: float = pow(maxf(0.0, 1.0 - t / duration), 1.6)
		var s: float = 0.0
		if kind == "horn":
			s = (sin(TAU * 220.0 * t) * 0.5 + sin(TAU * 277.0 * t) * 0.5) * env * 0.55
		else:
			s = (randf_range(-1.0, 1.0) * 0.7 + sin(TAU * 90.0 * t) * 0.6) * env * 0.85
		data[i] = int(clampf(s, -1.0, 1.0) * 127.0) & 0xFF
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav


func _init_audio() -> void:
	sfx_horn = _gen_sfx(0.22, "horn")
	sfx_crash = _gen_sfx(0.26, "crash")
	sfx_player = AudioStreamPlayer.new()
	add_child(sfx_player)


func _play_fx(stream: AudioStreamWAV, vol_db: float) -> void:
	if sfx_player == null or stream == null:
		return
	sfx_player.stream = stream
	sfx_player.volume_db = vol_db
	sfx_player.play()


func _make_mat(col: Color, rough: float = 0.65, unshaded: bool = false) -> StandardMaterial3D:
	var mt: StandardMaterial3D = StandardMaterial3D.new()
	mt.albedo_color = col
	mt.roughness = rough
	if unshaded:
		mt.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return mt


func _add_part(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material) -> MeshInstance3D:
	var bm: BoxMesh = BoxMesh.new()
	bm.size = sz
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _spawn_car(pos: Vector3, yaw: float, body_col: Color, car_name: String, is_taxi: bool = false) -> void:
	var body: CharacterBody3D = CharacterBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 1
	body.position = pos
	body.rotation.y = yaw

	var col: CollisionShape3D = CollisionShape3D.new()
	var sh: BoxShape3D = BoxShape3D.new()
	sh.size = Vector3(2.15, 1.35, 4.35)
	col.shape = sh
	col.position = Vector3(0.0, 0.72, 0.0)
	body.add_child(col)

	var mat_body: StandardMaterial3D = _make_mat(body_col, 0.32)
	var mat_glass: StandardMaterial3D = _make_mat(Color(0.10, 0.14, 0.20), 0.15)
	var mat_wheel: StandardMaterial3D = _make_mat(Color(0.09, 0.09, 0.10), 0.90)
	var mat_head: StandardMaterial3D = _make_mat(Color(1.0, 0.96, 0.62), 0.1, true)
	var mat_tail: StandardMaterial3D = _make_mat(Color(1.0, 0.16, 0.14), 0.1, true)

	_add_part(body, Vector3(0.0, 0.56, 0.0), Vector3(2.10, 0.58, 4.30), mat_body)
	_add_part(body, Vector3(0.0, 1.12, 0.18), Vector3(1.82, 0.58, 2.15), mat_body)
	_add_part(body, Vector3(0.0, 1.12, 0.18), Vector3(1.86, 0.44, 1.90), mat_glass)
	_add_part(body, Vector3(0.0, 1.12, 0.18), Vector3(1.66, 0.44, 2.22), mat_glass)

	if is_taxi:
		var mat_stripe: StandardMaterial3D = _make_mat(Color(0.10, 0.10, 0.12), 0.50)
		var mat_sign: StandardMaterial3D = _make_mat(Color(1.0, 0.92, 0.28), 0.1, true)
		_add_part(body, Vector3(0.0, 0.62, 0.0), Vector3(2.14, 0.10, 3.60), mat_stripe)
		var sign_mi: MeshInstance3D = _add_part(body, Vector3(0.0, 1.52, -0.05), Vector3(0.68, 0.22, 0.28), mat_sign)
		sign_mi.name = "TaxiSign"

	_add_part(body, Vector3(-0.72, 0.60, -2.16), Vector3(0.42, 0.18, 0.08), mat_head)
	_add_part(body, Vector3(0.72, 0.60, -2.16), Vector3(0.42, 0.18, 0.08), mat_head)
	_add_part(body, Vector3(-0.72, 0.62, 2.16), Vector3(0.46, 0.18, 0.08), mat_tail)
	_add_part(body, Vector3(0.72, 0.62, 2.16), Vector3(0.46, 0.18, 0.08), mat_tail)

	var w_offsets: Array = [
		Vector3(-1.05, 0.34, -1.35), Vector3(1.05, 0.34, -1.35),
		Vector3(-1.05, 0.34, 1.35), Vector3(1.05, 0.34, 1.35)
	]
	for wo in w_offsets:
		_add_part(body, Vector3(wo), Vector3(0.28, 0.64, 0.64), mat_wheel)

	m.add_child(body)
	cars.append({
		"body": body,
		"name": car_name,
		"spawn_pos": pos,
		"spawn_yaw": yaw,
		"speed": 0.0
	})


func _build_cars() -> void:
	var bm_yellow: Color = Color(0.97, 0.78, 0.06)
	_spawn_car(Vector3(5.5, 0.08, 17.0), 0.0, bm_yellow, "PETIT TAXI BM", true)
	_spawn_car(Vector3(-22.0, 0.08, -4.5), -PI * 0.5, Color(0.14, 0.52, 0.78), "CRUISER", false)
	_spawn_car(Vector3(22.0, 0.08, 4.5), PI * 0.5, bm_yellow, "PETIT TAXI BM", true)


func _reset_cars() -> void:
	if is_driving:
		_exit_car(true)
	for c in cars:
		var cb: CharacterBody3D = c["body"]
		if is_instance_valid(cb):
			cb.position = Vector3(c["spawn_pos"])
			cb.rotation = Vector3(0.0, float(c["spawn_yaw"]), 0.0)
			cb.velocity = Vector3.ZERO
		c["speed"] = 0.0


func _build_zone_3d() -> void:
	var cm: CylinderMesh = CylinderMesh.new()
	cm.top_radius = 1.0
	cm.bottom_radius = 1.0
	cm.height = 30.0
	cm.radial_segments = 40
	cm.cap_top = false
	cm.cap_bottom = false

	var zm: StandardMaterial3D = StandardMaterial3D.new()
	zm.albedo_color = Color(0.14, 0.56, 1.0, 0.30)
	zm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	zm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	zm.cull_mode = BaseMaterial3D.CULL_DISABLED

	zone_wall_mesh = MeshInstance3D.new()
	zone_wall_mesh.mesh = cm
	zone_wall_mesh.material_override = zm
	zone_wall_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	zone_wall_mesh.visible = false
	m.add_child(zone_wall_mesh)


func _reset_zone() -> void:
	zone_center = Vector3(randf_range(-16.0, 16.0), 0.0, randf_range(-16.0, 16.0))
	zone_radius = 58.0
	zone_dmg_timer = 0.0
	if zone_wall_mesh != null:
		zone_wall_mesh.position = Vector3(zone_center.x, 15.0, zone_center.z)
		zone_wall_mesh.scale = Vector3(zone_radius, 1.0, zone_radius)
		zone_wall_mesh.visible = br_mode_enabled


func _make_btn(sz: Vector2, bg: Color, border: Color, txt: String, font_sz: int = 17, rad: int = 12) -> Panel:
	var p: Panel = Panel.new()
	p.size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.layout_direction = Control.LAYOUT_DIRECTION_LTR
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(rad)
	p.add_theme_stylebox_override("panel", sb)

	var lbl: Label = Label.new()
	lbl.name = "Lbl"
	lbl.text = txt
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.size = sz
	lbl.layout_direction = Control.LAYOUT_DIRECTION_LTR
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(lbl)
	return p


func _build_ui() -> void:
	if m == null or m.hud_layer_root == null:
		return

	if m.lobby_root != null:
		lobby_mode_btn = _make_btn(Vector2(210, 52), Color(0.10, 0.34, 0.30, 0.88), Color(0.45, 0.96, 0.80, 0.88), "MODE: GTA CITY", 16, 12)
		lobby_mode_lbl = lobby_mode_btn.get_node("Lbl") as Label
		m.lobby_root.add_child(lobby_mode_btn)

	if m.minimap != null:
		zone_radar = ZoneRadarOverlay.new()
		zone_radar.size = m.minimap.size
		zone_radar.minimap_ref = m.minimap
		zone_radar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		m.minimap.add_child(zone_radar)

	zone_pill = _make_btn(Vector2(246, 30), Color(0.06, 0.14, 0.26, 0.84), Color(0.28, 0.76, 1.0, 0.86), "BR ZONE: 58m  •  SAFE", 13, 8)
	zone_lbl = zone_pill.get_node("Lbl") as Label
	zone_pill.visible = false
	m.hud_layer_root.add_child(zone_pill)

	drive_btn = _make_btn(Vector2(226, 48), Color(0.86, 0.64, 0.04, 0.95), Color(1.0, 0.96, 0.65, 0.98), "DRIVE TAXI", 17, 11)
	drive_btn.visible = false
	m.hud_layer_root.add_child(drive_btn)

	exit_car_btn = _make_btn(Vector2(170, 46), Color(0.84, 0.50, 0.10, 0.94), Color(1.0, 0.90, 0.55, 0.98), "EXIT CAR", 16, 10)
	exit_car_btn.visible = false
	m.hud_layer_root.add_child(exit_car_btn)

	steer_l_btn = _make_btn(Vector2(94, 82), Color(0.08, 0.12, 0.18, 0.78), Color(1, 1, 1, 0.65), "<", 32, 16)
	steer_r_btn = _make_btn(Vector2(94, 82), Color(0.08, 0.12, 0.18, 0.78), Color(1, 1, 1, 0.65), ">", 32, 16)
	gas_btn = _make_btn(Vector2(104, 112), Color(0.12, 0.66, 0.34, 0.82), Color(0.65, 1.0, 0.78, 0.92), "GAS", 20, 16)
	brake_btn = _make_btn(Vector2(96, 86), Color(0.80, 0.20, 0.18, 0.80), Color(1.0, 0.74, 0.70, 0.90), "BRAKE", 16, 16)
	speed_pill = _make_btn(Vector2(150, 36), Color(0.05, 0.08, 0.12, 0.84), Color(0.98, 0.82, 0.16, 0.85), "0 KM/H", 16, 9)
	speed_lbl = speed_pill.get_node("Lbl") as Label

	for ctrl in [steer_l_btn, steer_r_btn, gas_btn, brake_btn, speed_pill]:
		ctrl.visible = false
		m.hud_layer_root.add_child(ctrl)


func _layout_ui() -> void:
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var cx: float = vp.x * 0.5

	if lobby_mode_btn != null:
		lobby_mode_btn.position = Vector2(20.0, 240.0)
	if zone_pill != null:
		zone_pill.position = Vector2(cx - 123.0, 44.0)
	if drive_btn != null:
		drive_btn.position = Vector2(cx - 113.0, vp.y - 170.0)
	if exit_car_btn != null:
		exit_car_btn.position = Vector2(cx - 85.0, vp.y - 114.0)
	if speed_pill != null:
		speed_pill.position = Vector2(cx - 75.0, vp.y - 158.0)

	if steer_l_btn != null:
		steer_l_btn.position = Vector2(36.0, vp.y - 134.0)
		steer_r_btn.position = Vector2(148.0, vp.y - 134.0)
		gas_btn.position = Vector2(vp.x - 136.0, vp.y - 158.0)
		brake_btn.position = Vector2(vp.x - 248.0, vp.y - 132.0)


func _set_foot_controls_visible(vis: bool) -> void:
	if m == null:
		return
	m.joy_base.visible = vis
	m.joy_knob.visible = vis
	m.fire_btn.visible = vis
	m.aim_btn.visible = vis
	m.crouch_btn.visible = vis
	m.jump_btn.visible = vis
	m.reload_btn.visible = vis
	m.sprint_btn.visible = vis and bool(m.opt_show_run_btn)
	m.crosshair_root.visible = vis


func _set_car_controls_visible(vis: bool) -> void:
	for ctrl in [steer_l_btn, steer_r_btn, gas_btn, brake_btn, exit_car_btn, speed_pill]:
		if ctrl != null:
			ctrl.visible = vis


func _enter_car(car: Dictionary) -> void:
	is_driving = true
	driving_car = car
	steer_l_touch = -1
	steer_r_touch = -1
	gas_touch = -1
	brake_touch = -1

	if player_col != null:
		player_col.disabled = true
	m.visuals.visible = false
	m.is_firing = false
	m.is_aiming = false
	m.is_crouching = false
	m.joy_vec = Vector2.ZERO
	m._set_auto_run(false)
	m.interact_btn.visible = false
	drive_btn.visible = false

	_set_foot_controls_visible(false)
	_set_car_controls_visible(true)
	_play_fx(sfx_horn, -5.0)
	m._show_banner("DRIVING %s" % String(car["name"]))


func _exit_car(silent: bool = false) -> void:
	if not is_driving:
		return
	var cb: CharacterBody3D = driving_car["body"]
	if is_instance_valid(cb) and not silent:
		var side_vec: Vector3 = cb.global_transform.basis.x
		side_vec.y = 0.0
		if side_vec.length_squared() < 0.01:
			side_vec = Vector3.RIGHT
		var exit_pos: Vector3 = cb.global_position + side_vec.normalized() * 2.5
		exit_pos.x = clampf(exit_pos.x, -55.0, 55.0)
		exit_pos.z = clampf(exit_pos.z, -55.0, 55.0)
		exit_pos.y = 0.4
		m.player.global_position = exit_pos
		m.player.velocity = Vector3.ZERO

	if player_col != null:
		player_col.disabled = false
	m.visuals.visible = true
	is_driving = false
	driving_car = {}
	steer_l_touch = -1
	steer_r_touch = -1
	gas_touch = -1
	brake_touch = -1

	_set_car_controls_visible(false)
	_set_foot_controls_visible(true)


func _set_lobby_enemies_visible(vis: bool) -> void:
	var enemies: Array = m.enemies
	for e in enemies:
		var b: Node3D = e["body"]
		if is_instance_valid(b):
			b.visible = vis


func _toggle_br_mode() -> void:
	br_mode_enabled = not br_mode_enabled
	var sb: StyleBoxFlat = lobby_mode_btn.get_theme_stylebox("panel") as StyleBoxFlat
	if br_mode_enabled:
		lobby_mode_lbl.text = "MODE: BR ZONE"
		if sb:
			sb.bg_color = Color(0.10, 0.30, 0.62, 0.92)
			sb.border_color = Color(0.42, 0.84, 1.0, 0.96)
	else:
		lobby_mode_lbl.text = "MODE: GTA CITY"
		if sb:
			sb.bg_color = Color(0.10, 0.34, 0.30, 0.88)
			sb.border_color = Color(0.45, 0.96, 0.80, 0.88)


func _input(event: InputEvent) -> void:
	if m == null:
		return
	var st: String = String(m.game_state)

	if st == "TITLE" and event is InputEventScreenTouch:
		var tev: InputEventScreenTouch = event as InputEventScreenTouch
		if tev.pressed and lobby_mode_btn != null and lobby_mode_btn.get_global_rect().has_point(tev.position):
			_toggle_br_mode()
			_play_fx(sfx_horn, -9.0)
			get_viewport().set_input_as_handled()
			return

	if st != "PLAYING":
		return

	if event is InputEventScreenTouch:
		var tev: InputEventScreenTouch = event as InputEventScreenTouch
		var pos: Vector2 = tev.position

		if is_driving:
			if tev.pressed:
				if exit_car_btn.get_global_rect().has_point(pos):
					_exit_car(false)
					get_viewport().set_input_as_handled()
					return
				if steer_l_btn.get_global_rect().has_point(pos):
					steer_l_touch = tev.index
					get_viewport().set_input_as_handled()
					return
				if steer_r_btn.get_global_rect().has_point(pos):
					steer_r_touch = tev.index
					get_viewport().set_input_as_handled()
					return
				if gas_btn.get_global_rect().has_point(pos):
					gas_touch = tev.index
					get_viewport().set_input_as_handled()
					return
				if brake_btn.get_global_rect().has_point(pos):
					brake_touch = tev.index
					get_viewport().set_input_as_handled()
					return
			else:
				if tev.index == steer_l_touch:
					steer_l_touch = -1
					get_viewport().set_input_as_handled()
				if tev.index == steer_r_touch:
					steer_r_touch = -1
					get_viewport().set_input_as_handled()
				if tev.index == gas_touch:
					gas_touch = -1
					get_viewport().set_input_as_handled()
				if tev.index == brake_touch:
					brake_touch = -1
					get_viewport().set_input_as_handled()
			return

		if tev.pressed and drive_btn != null and drive_btn.visible and drive_btn.get_global_rect().has_point(pos):
			if not near_car.is_empty():
				_enter_car(near_car)
				get_viewport().set_input_as_handled()
				return


func _update_driving(delta: float) -> void:
	var cb: CharacterBody3D = driving_car["body"]
	if not is_instance_valid(cb):
		_exit_car(true)
		return

	var spd: float = float(driving_car["speed"])
	var gas_on: bool = (gas_touch != -1) or Input.is_action_pressed("ui_up")
	var brk_on: bool = (brake_touch != -1) or Input.is_action_pressed("ui_down")
	var left_on: bool = (steer_l_touch != -1) or Input.is_action_pressed("ui_left")
	var right_on: bool = (steer_r_touch != -1) or Input.is_action_pressed("ui_right")

	if gas_on:
		spd = move_toward(spd, 23.0, 14.5 * delta)
	elif brk_on:
		if spd > 1.0:
			spd = move_toward(spd, 0.0, 30.0 * delta)
		else:
			spd = move_toward(spd, -10.5, 12.0 * delta)
	else:
		spd = move_toward(spd, 0.0, 8.5 * delta)

	if absf(spd) > 0.35:
		var steer: float = (1.0 if left_on else 0.0) - (1.0 if right_on else 0.0)
		var rev_sign: float = 1.0 if spd >= 0.0 else -1.0
		var turn_factor: float = minf(absf(spd) / 6.0, 1.0)
		cb.rotation.y += steer * rev_sign * 2.25 * turn_factor * delta

	var fwd: Vector3 = -cb.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()

	cb.velocity.x = fwd.x * spd
	cb.velocity.z = fwd.z * spd
	cb.velocity.y = -14.0 if not cb.is_on_floor() else 0.0
	cb.move_and_slide()

	if cb.is_on_wall() and absf(spd) > 4.0:
		spd *= 0.40
		_play_fx(sfx_crash, -8.0)

	cb.position.x = clampf(cb.position.x, -55.5, 55.5)
	cb.position.z = clampf(cb.position.z, -55.5, 55.5)
	driving_car["speed"] = spd

	m.joy_vec = Vector2.ZERO
	m.is_firing = false
	m.is_aiming = false
	m.jump_requested = false
	m.player.velocity = Vector3.ZERO
	m.player.global_position = cb.global_position + Vector3(0.0, 0.25, 0.0)
	m.visuals.visible = false
	m.interact_btn.visible = false

	m.cam_yaw = lerp_angle(float(m.cam_yaw), cb.rotation.y, 4.5 * delta)
	m.cam_pitch = lerpf(float(m.cam_pitch), deg_to_rad(-16.0), 4.0 * delta)
	m.cam_pivot.rotation.y = float(m.cam_yaw)
	m.cam_pitch_node.rotation.x = float(m.cam_pitch)
	m.spring_arm.spring_length = lerpf(float(m.spring_arm.spring_length), 6.6, 10.0 * delta)

	speed_lbl.text = "%d KM/H" % int(absf(spd) * 4.5)

	if absf(spd) > 7.5:
		var elist: Array = m.enemies.duplicate()
		for e in elist:
			if bool(e["dead"]):
				continue
			var eb: CharacterBody3D = e["body"]
			if is_instance_valid(eb) and eb.global_position.distance_to(cb.global_position) < 2.45:
				m._damage_enemy(e, 180.0, false, eb.global_position + Vector3(0.0, 1.0, 0.0))
				_play_fx(sfx_crash, -2.0)
				m._show_banner("ROADKILL!")


func _update_br_zone(delta: float) -> void:
	if not br_mode_enabled:
		if zone_wall_mesh != null:
			zone_wall_mesh.visible = false
		if zone_pill != null:
			zone_pill.visible = false
		if zone_radar != null:
			zone_radar.zone_active = false
		return

	if zone_radius > zone_target_radius:
		zone_radius = maxf(zone_target_radius, zone_radius - 0.42 * delta)

	if zone_wall_mesh != null:
		zone_wall_mesh.visible = true
		zone_wall_mesh.position = Vector3(zone_center.x, 15.0, zone_center.z)
		zone_wall_mesh.scale = Vector3(zone_radius, 1.0, zone_radius)

	if zone_radar != null:
		zone_radar.zone_active = true
		zone_radar.zone_center_2d = Vector2(zone_center.x, zone_center.z)
		zone_radar.zone_radius = zone_radius
		zone_radar.queue_redraw()

	var p_pos: Vector3 = m.player.global_position
	var dist_2d: float = Vector2(p_pos.x - zone_center.x, p_pos.z - zone_center.z).length()
	var outside: bool = dist_2d > zone_radius

	zone_pill.visible = true
	var sb: StyleBoxFlat = zone_pill.get_theme_stylebox("panel") as StyleBoxFlat
	if outside:
		zone_lbl.text = "OUTSIDE ZONE!  -%d HP/s" % 6
		if sb:
			sb.bg_color = Color(0.64, 0.10, 0.14, 0.90)
			sb.border_color = Color(1.0, 0.45, 0.45, 0.96)
		zone_dmg_timer += delta
		if zone_dmg_timer >= 1.0:
			zone_dmg_timer = 0.0
			m._damage_player(6, zone_center)
	else:
		zone_lbl.text = "BR ZONE: %dm  •  SAFE" % int(zone_radius)
		if sb:
			sb.bg_color = Color(0.06, 0.16, 0.30, 0.84)
			sb.border_color = Color(0.28, 0.76, 1.0, 0.88)
		zone_dmg_timer = 0.0


func _update_low_hp_alert(delta: float) -> void:
	if m.medkit_btn == null:
		return
	var hp: int = int(m.player_hp)
	if hp <= 35 and hp > 0:
		if not low_hp_warned:
			low_hp_warned = true
			if int(m.medkits) > 0:
				m._show_banner("LOW HP! TAP +HP TO HEAL")
			else:
				m._show_banner("CRITICAL HP! TAKE COVER!")
		low_hp_pulse_t += delta * 9.0
		var sb: StyleBoxFlat = m.medkit_btn.get_theme_stylebox("panel") as StyleBoxFlat
		if sb:
			var flash_on: bool = sin(low_hp_pulse_t) > 0.0
			sb.border_color = Color(1.0, 0.18, 0.18, 1.0) if flash_on else Color(1.0, 1.0, 1.0, 0.95)
	else:
		if low_hp_warned:
			low_hp_warned = false
			var sb: StyleBoxFlat = m.medkit_btn.get_theme_stylebox("panel") as StyleBoxFlat
			if sb:
				sb.border_color = Color(0.65, 1.0, 0.75, 0.82)


func _physics_process(delta: float) -> void:
	if m == null or m.player == null:
		return

	var st: String = String(m.game_state)

	if st == "TITLE" or st == "ARMORY":
		_set_lobby_enemies_visible(false)
	else:
		_set_lobby_enemies_visible(true)

	if st == "PLAYING" and (prev_state == "TITLE" or prev_state == "DEAD"):
		_reset_cars()
		_reset_zone()
		low_hp_warned = false
		if br_mode_enabled:
			m._show_banner("BR ZONE ACTIVE - STAY INSIDE BLUE RING!")
	elif (st == "TITLE" or st == "DEAD") and is_driving:
		_exit_car(true)
	prev_state = st

	if st != "PLAYING":
		if drive_btn != null:
			drive_btn.visible = false
		_set_car_controls_visible(false)
		if zone_pill != null:
			zone_pill.visible = false
		return

	_update_br_zone(delta)
	_update_low_hp_alert(delta)

	if is_driving:
		_set_car_controls_visible(true)
		_set_foot_controls_visible(false)
		_update_driving(delta)
		return

	var p_pos: Vector3 = m.player.global_position
	near_car = {}
	var best_d: float = 4.2
	for c in cars:
		var cb: CharacterBody3D = c["body"]
		if is_instance_valid(cb):
			var d: float = cb.global_position.distance_to(p_pos)
			if d < best_d:
				best_d = d
				near_car = c

	if not near_car.is_empty():
		var dl: Label = drive_btn.get_node("Lbl") as Label
		dl.text = "DRIVE %s" % String(near_car["name"])
		drive_btn.visible = true
	else:
		drive_btn.visible = false
