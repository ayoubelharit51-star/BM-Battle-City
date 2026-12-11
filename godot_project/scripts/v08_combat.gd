extends Node

var m
var aim_assist_on: bool = true
var aim_toggle_btn: Panel
var aim_toggle_lbl: Label

var prev_state: String = ""
var grace_timer: float = 0.0

var was_crouching: bool = false
var slide_timer: float = 0.0
var slide_dir: Vector3 = Vector3.ZERO

var last_step_phase: int = 0
var spark_armed: bool = true
var beam_timer: float = 0.0

var step_player: AudioStreamPlayer
var sfx_step: AudioStreamWAV
var sfx_slide: AudioStreamWAV

var mat_beam_crate: StandardMaterial3D
var mat_beam_wpn: StandardMaterial3D
var beam_mesh: BoxMesh
var spark_pool: Array = []
var spark_idx: int = 0


func _ready() -> void:
	m = get_parent()
	_init_fx_audio()
	_init_fx_assets()
	_build_toggle_ui()


func _gen_sound(duration: float, kind: String) -> AudioStreamWAV:
	var rate: int = 16000
	var count: int = int(duration * rate)
	var data: PackedByteArray = PackedByteArray()
	data.resize(count)
	for i in range(count):
		var t: float = float(i) / float(rate)
		var env: float = pow(maxf(0.0, 1.0 - t / duration), 2.4)
		var s: float = 0.0
		if kind == "step":
			s = (randf_range(-0.4, 0.4) + sin(TAU * 95.0 * t) * 0.65) * env * 0.48
		else:
			s = randf_range(-0.8, 0.8) * pow(maxf(0.0, 1.0 - t / duration), 1.3) * 0.45
		data[i] = int(clampf(s, -1.0, 1.0) * 127.0) & 0xFF
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav


func _init_fx_audio() -> void:
	sfx_step = _gen_sound(0.06, "step")
	sfx_slide = _gen_sound(0.28, "slide")
	step_player = AudioStreamPlayer.new()
	add_child(step_player)


func _play_fx(stream: AudioStreamWAV, vol_db: float) -> void:
	if step_player == null or stream == null:
		return
	step_player.stream = stream
	step_player.volume_db = vol_db
	step_player.play()


func _init_fx_assets() -> void:
	beam_mesh = BoxMesh.new()
	beam_mesh.size = Vector3(0.14, 4.0, 0.14)

	mat_beam_crate = StandardMaterial3D.new()
	mat_beam_crate.albedo_color = Color(1.0, 0.68, 0.16, 0.34)
	mat_beam_crate.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_beam_crate.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	mat_beam_wpn = StandardMaterial3D.new()
	mat_beam_wpn.albedo_color = Color(0.88, 0.42, 1.0, 0.40)
	mat_beam_wpn.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_beam_wpn.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var s_mesh: BoxMesh = BoxMesh.new()
	s_mesh.size = Vector3(0.18, 0.18, 0.18)
	var s_mat: StandardMaterial3D = StandardMaterial3D.new()
	s_mat.albedo_color = Color(1.0, 0.90, 0.30)
	s_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	for i in range(6):
		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = s_mesh
		mi.material_override = s_mat
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.add_child(mi)
		spark_pool.append({"node": mi, "ttl": 0.0})


func _build_toggle_ui() -> void:
	if m == null or m.hud_layer_root == null:
		return
	aim_toggle_btn = Panel.new()
	aim_toggle_btn.size = Vector2(124, 32)
	aim_toggle_btn.position = Vector2(18, 206)
	aim_toggle_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim_toggle_btn.layout_direction = Control.LAYOUT_DIRECTION_LTR
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.42, 0.28, 0.80)
	sb.border_color = Color(0.45, 1.0, 0.68, 0.85)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	aim_toggle_btn.add_theme_stylebox_override("panel", sb)

	aim_toggle_lbl = Label.new()
	aim_toggle_lbl.text = "AIM+: ON"
	aim_toggle_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	aim_toggle_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	aim_toggle_lbl.size = aim_toggle_btn.size
	aim_toggle_lbl.layout_direction = Control.LAYOUT_DIRECTION_LTR
	aim_toggle_lbl.add_theme_font_size_override("font_size", 14)
	aim_toggle_lbl.add_theme_color_override("font_color", Color.WHITE)
	aim_toggle_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim_toggle_btn.add_child(aim_toggle_lbl)

	m.hud_layer_root.add_child(aim_toggle_btn)


func _update_toggle_visual() -> void:
	if aim_toggle_btn == null:
		return
	var sb: StyleBoxFlat = aim_toggle_btn.get_theme_stylebox("panel") as StyleBoxFlat
	if aim_assist_on:
		aim_toggle_lbl.text = "AIM+: ON"
		if sb:
			sb.bg_color = Color(0.10, 0.42, 0.28, 0.80)
			sb.border_color = Color(0.45, 1.0, 0.68, 0.85)
	else:
		aim_toggle_lbl.text = "AIM+: OFF"
		if sb:
			sb.bg_color = Color(0.16, 0.18, 0.22, 0.72)
			sb.border_color = Color(1.0, 1.0, 1.0, 0.35)


func _input(event: InputEvent) -> void:
	if m == null or String(m.game_state) != "PLAYING" or aim_toggle_btn == null:
		return
	if event is InputEventScreenTouch:
		var tev: InputEventScreenTouch = event as InputEventScreenTouch
		if tev.pressed and aim_toggle_btn.get_global_rect().has_point(tev.position):
			aim_assist_on = not aim_assist_on
			_update_toggle_visual()
			m._show_banner("AIM ASSIST ON" if aim_assist_on else "AIM ASSIST OFF")


func _update_loot_beams() -> void:
	var crates: Array = m.search_crates
	for cr in crates:
		var nd: Node3D = cr["node"]
		if not is_instance_valid(nd):
			continue
		var beam: MeshInstance3D = nd.get_node_or_null("LootBeam") as MeshInstance3D
		if beam == null:
			beam = MeshInstance3D.new()
			beam.name = "LootBeam"
			beam.mesh = beam_mesh
			beam.material_override = mat_beam_crate
			beam.position = Vector3(0.0, 2.4, 0.0)
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			nd.add_child(beam)
		beam.visible = not bool(cr["opened"])

	var gws: Array = m.ground_weapons
	for gw in gws:
		var nd: Node3D = gw["node"]
		if not is_instance_valid(nd):
			continue
		if nd.get_node_or_null("LootBeam") == null:
			var beam: MeshInstance3D = MeshInstance3D.new()
			beam.name = "LootBeam"
			beam.mesh = beam_mesh
			beam.material_override = mat_beam_wpn
			beam.position = Vector3(0.0, 1.9, 0.0)
			beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			nd.add_child(beam)


func _apply_enemy_spacing(delta: float) -> void:
	var enemies: Array = m.enemies
	var count: int = enemies.size()
	for i in range(count):
		var ba: CharacterBody3D = enemies[i]["body"]
		if not is_instance_valid(ba):
			continue
		for j in range(i + 1, count):
			var bb: CharacterBody3D = enemies[j]["body"]
			if not is_instance_valid(bb):
				continue
			var diff: Vector3 = ba.global_position - bb.global_position
			diff.y = 0.0
			var dist: float = diff.length()
			if dist > 0.01 and dist < 4.2:
				var push: Vector3 = (diff / dist) * (4.2 - dist) * 2.4
				ba.velocity.x += push.x * delta * 6.0
				ba.velocity.z += push.z * delta * 6.0
				bb.velocity.x -= push.x * delta * 6.0
				bb.velocity.z -= push.z * delta * 6.0


func _apply_aim_assist(delta: float) -> void:
	if not aim_assist_on:
		return
	if not (bool(m.is_aiming) or bool(m.is_firing)):
		return
	var cam: Camera3D = m.cam
	var cam_pos: Vector3 = cam.global_position
	var cam_fwd: Vector3 = -cam.global_transform.basis.z
	var min_dot: float = 0.962
	var best_dot: float = min_dot
	var best_dir: Vector3 = Vector3.ZERO
	var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state

	var enemies: Array = m.enemies
	for e in enemies:
		if bool(e["dead"]):
			continue
		var eb: CharacterBody3D = e["body"]
		if not is_instance_valid(eb):
			continue
		var target_pos: Vector3 = eb.global_position + Vector3(0.0, 1.24, 0.0)
		var to_t: Vector3 = target_pos - cam_pos
		var dist: float = to_t.length()
		if dist < 1.5 or dist > 52.0:
			continue
		var dir: Vector3 = to_t / dist
		var d: float = cam_fwd.dot(dir)
		if d > best_dot:
			var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(cam_pos, target_pos, 1)
			var hit: Dictionary = space.intersect_ray(q)
			if hit.is_empty():
				best_dot = d
				best_dir = dir

	if best_dir != Vector3.ZERO:
		var target_yaw: float = atan2(-best_dir.x, -best_dir.z)
		var target_pitch: float = clampf(asin(clampf(best_dir.y, -0.92, 0.92)), deg_to_rad(-55.0), deg_to_rad(25.0))
		var strength: float = 7.0 if bool(m.is_aiming) else 5.0
		m.cam_yaw = lerp_angle(float(m.cam_yaw), target_yaw, strength * delta)
		m.cam_pitch = lerpf(float(m.cam_pitch), target_pitch, strength * delta)


func _update_slide(delta: float) -> void:
	var p: CharacterBody3D = m.player
	var vis: Node3D = m.visuals
	var crouching_now: bool = bool(m.is_crouching)
	var flat_vel: Vector3 = Vector3(p.velocity.x, 0.0, p.velocity.z)

	if crouching_now and not was_crouching and p.is_on_floor() and flat_vel.length() > 6.2 and slide_timer <= 0.0:
		slide_timer = 0.52
		slide_dir = flat_vel.normalized()
		_play_fx(sfx_slide, -6.0)
	was_crouching = crouching_now

	if slide_timer > 0.0:
		slide_timer -= delta
		var t: float = clampf(slide_timer / 0.52, 0.0, 1.0)
		var spd: float = lerpf(4.8, 13.2, t)
		p.velocity.x = slide_dir.x * spd
		p.velocity.z = slide_dir.z * spd
		vis.rotation.x = lerpf(vis.rotation.x, deg_to_rad(22.0), 14.0 * delta)
		if slide_timer <= 0.0 or not p.is_on_floor():
			slide_timer = 0.0
	else:
		vis.rotation.x = lerpf(vis.rotation.x, 0.0, 12.0 * delta)


func _update_sparks(delta: float) -> void:
	for s in spark_pool:
		var ttl: float = float(s["ttl"])
		if ttl > 0.0:
			ttl -= delta
			s["ttl"] = ttl
			if ttl <= 0.0:
				(s["node"] as MeshInstance3D).visible = false

	var mt: float = float(m.muzzle_timer)
	if mt > 0.032 and spark_armed:
		spark_armed = false
		var cam: Camera3D = m.cam
		var fwd: Vector3 = -cam.global_transform.basis.z
		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(cam.global_position, cam.global_position + fwd * 95.0, 1)
		var res: Dictionary = m.get_world_3d().direct_space_state.intersect_ray(q)
		if not res.is_empty():
			var slot: Dictionary = spark_pool[spark_idx]
			spark_idx = (spark_idx + 1) % spark_pool.size()
			var mi: MeshInstance3D = slot["node"]
			mi.global_position = res["position"]
			mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
			mi.visible = true
			slot["ttl"] = 0.09
	elif mt <= 0.015:
		spark_armed = true


func _physics_process(delta: float) -> void:
	if m == null or m.player == null:
		return

	var st: String = String(m.game_state)
	if aim_toggle_btn:
		aim_toggle_btn.visible = (st == "PLAYING")

	# 8-second opening grace period when starting a fresh match
	if st == "PLAYING" and (prev_state == "TITLE" or prev_state == "DEAD"):
		grace_timer = 8.0
		m._show_banner("8s PREP TIME - FIND A WEAPON!")
	prev_state = st

	if st != "PLAYING":
		slide_timer = 0.0
		return

	if grace_timer > 0.0:
		if bool(m.is_firing):
			grace_timer = 0.0
		else:
			grace_timer -= delta
			var p_pos: Vector3 = m.player.global_position
			var enemies: Array = m.enemies
			for e in enemies:
				e["fire_cd"] = maxf(float(e["fire_cd"]), 1.2)
				var eb: CharacterBody3D = e["body"]
				if is_instance_valid(eb):
					var d: float = eb.global_position.distance_to(p_pos)
					if d < 16.0 and d > 0.1:
						var away: Vector3 = (eb.global_position - p_pos)
						away.y = 0.0
						if away.length() > 0.1:
							away = away.normalized()
							eb.velocity.x = away.x * 3.5
							eb.velocity.z = away.z * 3.5

	_apply_enemy_spacing(delta)
	_apply_aim_assist(delta)
	_update_slide(delta)
	_update_sparks(delta)

	# Footstep audio synced to player walk cycle
	var p: CharacterBody3D = m.player
	var flat_spd: float = Vector2(p.velocity.x, p.velocity.z).length()
	if p.is_on_floor() and flat_spd > 1.8 and slide_timer <= 0.0:
		var phase: int = int(floor(float(m.walk_time) / PI))
		if phase != last_step_phase:
			last_step_phase = phase
			_play_fx(sfx_step, -13.0)

	# Refresh loot & crate vertical light beams every 0.25s
	beam_timer += delta
	if beam_timer >= 0.25:
		beam_timer = 0.0
		_update_loot_beams()
