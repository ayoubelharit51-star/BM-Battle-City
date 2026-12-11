extends Node

const TAC_SAVE_PATH := "user://bm_tactics_hud.cfg"

var m
var walls_left: int = 3
var bombs_left: int = 2
var last_kills: int = 0
var prev_state: String = ""

var wall_btn: Panel
var wall_lbl: Label
var bomb_btn: Panel
var bomb_lbl: Label

var tac_hud_cfg: Dictionary = {}
var tac_selected: String = ""
var tac_drag_touch: int = -1
var tac_drag_offset: Vector2 = Vector2.ZERO

var active_walls: Array = []
var active_bombs: Array = []
var explosions: Array = []

var fx_players: Array[AudioStreamPlayer] = []
var fx_idx: int = 0
var sfx_wall: AudioStreamWAV
var sfx_throw: AudioStreamWAV
var sfx_boom: AudioStreamWAV

var mat_wall_body: StandardMaterial3D
var mat_wall_trim: StandardMaterial3D
var mat_bomb: StandardMaterial3D
var mat_boom: StandardMaterial3D
var sphere_mesh: SphereMesh
var bomb_mesh: BoxMesh


func _ready() -> void:
	m = get_parent()
	_reset_tac_hud_defaults()
	_load_tac_hud()
	_init_audio()
	_init_assets()
	_build_buttons()
	get_viewport().size_changed.connect(_apply_tac_layout)
	_apply_tac_layout.call_deferred()


func _reset_tac_hud_defaults() -> void:
	tac_hud_cfg = {
		"wall": {"x": 0.715, "y": 0.885, "scale": 1.0, "alpha": 0.92},
		"bomb": {"x": 0.715, "y": 0.755, "scale": 1.0, "alpha": 0.92}
	}


func _load_tac_hud() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(TAC_SAVE_PATH) == OK:
		for k in ["wall", "bomb"]:
			if cfg.has_section_key("hud", k + "_x"):
				tac_hud_cfg[k]["x"] = clampf(float(cfg.get_value("hud", k + "_x", tac_hud_cfg[k]["x"])), 0.05, 0.95)
				tac_hud_cfg[k]["y"] = clampf(float(cfg.get_value("hud", k + "_y", tac_hud_cfg[k]["y"])), 0.16, 0.94)
				tac_hud_cfg[k]["scale"] = clampf(float(cfg.get_value("hud", k + "_s", 1.0)), 0.70, 1.40)
				tac_hud_cfg[k]["alpha"] = clampf(float(cfg.get_value("hud", k + "_a", 0.92)), 0.30, 1.0)


func _save_tac_hud() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	for k in ["wall", "bomb"]:
		cfg.set_value("hud", k + "_x", tac_hud_cfg[k]["x"])
		cfg.set_value("hud", k + "_y", tac_hud_cfg[k]["y"])
		cfg.set_value("hud", k + "_s", tac_hud_cfg[k]["scale"])
		cfg.set_value("hud", k + "_a", tac_hud_cfg[k]["alpha"])
	cfg.save(TAC_SAVE_PATH)


func _gen_sfx(duration: float, kind: String) -> AudioStreamWAV:
	var rate: int = 16000
	var count: int = int(duration * rate)
	var data: PackedByteArray = PackedByteArray()
	data.resize(count)
	for i in range(count):
		var t: float = float(i) / float(rate)
		var env: float = pow(maxf(0.0, 1.0 - t / duration), 1.8)
		var s: float = 0.0
		if kind == "wall":
			s = (sin(TAU * (180.0 + 360.0 * (t / duration)) * t) * 0.65 + randf_range(-0.3, 0.3)) * env * 0.75
		elif kind == "throw":
			s = randf_range(-0.7, 0.7) * env * 0.45
		else:
			var sub: float = sin(TAU * (85.0 - 55.0 * (t / duration)) * t)
			s = (randf_range(-1.0, 1.0) * 0.75 + sub * 0.75) * pow(maxf(0.0, 1.0 - t / duration), 1.25) * 0.95
		data[i] = int(clampf(s, -1.0, 1.0) * 127.0) & 0xFF
	var wav: AudioStreamWAV = AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav


func _init_audio() -> void:
	sfx_wall = _gen_sfx(0.18, "wall")
	sfx_throw = _gen_sfx(0.12, "throw")
	sfx_boom = _gen_sfx(0.45, "boom")
	for i in range(4):
		var p: AudioStreamPlayer = AudioStreamPlayer.new()
		add_child(p)
		fx_players.append(p)


func _play_fx(stream: AudioStreamWAV, vol_db: float) -> void:
	if stream == null or fx_players.is_empty():
		return
	var p: AudioStreamPlayer = fx_players[fx_idx]
	fx_idx = (fx_idx + 1) % fx_players.size()
	p.stream = stream
	p.volume_db = vol_db
	p.play()


func _init_assets() -> void:
	mat_wall_body = StandardMaterial3D.new()
	mat_wall_body.albedo_color = Color(0.16, 0.62, 0.88, 0.86)
	mat_wall_body.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_wall_body.roughness = 0.25

	mat_wall_trim = StandardMaterial3D.new()
	mat_wall_trim.albedo_color = Color(0.65, 0.95, 1.0)
	mat_wall_trim.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	mat_bomb = StandardMaterial3D.new()
	mat_bomb.albedo_color = Color(1.0, 0.34, 0.12)
	mat_bomb.emission_enabled = true
	mat_bomb.emission = Color(0.95, 0.28, 0.08)

	mat_boom = StandardMaterial3D.new()
	mat_boom.albedo_color = Color(1.0, 0.62, 0.14, 0.78)
	mat_boom.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_boom.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	bomb_mesh = BoxMesh.new()
	bomb_mesh.size = Vector3(0.28, 0.28, 0.28)

	sphere_mesh = SphereMesh.new()
	sphere_mesh.radius = 1.0
	sphere_mesh.height = 2.0


func _make_tac_btn(bg: Color, border: Color, txt: String) -> Panel:
	var p: Panel = Panel.new()
	p.size = Vector2(74, 74)
	p.pivot_offset = p.size * 0.5
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.layout_direction = Control.LAYOUT_DIRECTION_LTR
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(37)
	p.add_theme_stylebox_override("panel", sb)

	var lbl: Label = Label.new()
	lbl.name = "Lbl"
	lbl.text = txt
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.size = p.size
	lbl.layout_direction = Control.LAYOUT_DIRECTION_LTR
	lbl.add_theme_font_size_override("font_size", 14)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(lbl)
	return p


func _build_buttons() -> void:
	if m == null or m.hud_layer_root == null:
		return
	wall_btn = _make_tac_btn(Color(0.08, 0.42, 0.68, 0.78), Color(0.55, 0.92, 1.0, 0.92), "WALL\n3")
	wall_lbl = wall_btn.get_node("Lbl") as Label
	m.hud_layer_root.add_child(wall_btn)

	bomb_btn = _make_tac_btn(Color(0.76, 0.32, 0.08, 0.78), Color(1.0, 0.80, 0.40, 0.92), "BOMB\n2")
	bomb_lbl = bomb_btn.get_node("Lbl") as Label
	m.hud_layer_root.add_child(bomb_btn)


func _ctrl_hit(ctrl: Control, pos: Vector2) -> bool:
	if ctrl == null or not ctrl.visible:
		return false
	var sc: Vector2 = ctrl.scale
	var center: Vector2 = ctrl.position + ctrl.size * 0.5
	var scaled_sz: Vector2 = Vector2(ctrl.size.x * sc.x, ctrl.size.y * sc.y)
	return Rect2(center - scaled_sz * 0.5, scaled_sz).has_point(pos)


func _apply_tac_layout() -> void:
	if wall_btn == null or bomb_btn == null or m == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var st: String = String(m.game_state)
	var nodes: Dictionary = {"wall": wall_btn, "bomb": bomb_btn}
	for k in ["wall", "bomb"]:
		var ctrl: Control = nodes[k]
		var cfg: Dictionary = tac_hud_cfg[k]
		var c_pos: Vector2 = Vector2(float(cfg["x"]) * vp.x, float(cfg["y"]) * vp.y)
		ctrl.position = c_pos - ctrl.size * 0.5
		var sc: float = float(cfg["scale"])
		ctrl.scale = Vector2(sc, sc)
		var base_a: float = float(cfg["alpha"])
		if st == "HUD_EDIT":
			ctrl.modulate.a = base_a
		else:
			var has_ammo: bool = (walls_left > 0) if k == "wall" else (bombs_left > 0)
			ctrl.modulate.a = base_a if has_ammo else minf(base_a, 0.45)


func _update_border_highlights() -> void:
	if wall_btn != null:
		var sb_w: StyleBoxFlat = wall_btn.get_theme_stylebox("panel") as StyleBoxFlat
		if sb_w:
			sb_w.border_color = Color(1.0, 0.92, 0.25, 1.0) if tac_selected == "wall" else Color(0.55, 0.92, 1.0, 0.92)
			sb_w.set_border_width_all(3 if tac_selected == "wall" else 2)
	if bomb_btn != null:
		var sb_b: StyleBoxFlat = bomb_btn.get_theme_stylebox("panel") as StyleBoxFlat
		if sb_b:
			sb_b.border_color = Color(1.0, 0.92, 0.25, 1.0) if tac_selected == "bomb" else Color(1.0, 0.80, 0.40, 0.92)
			sb_b.set_border_width_all(3 if tac_selected == "bomb" else 2)


func _update_edit_label() -> void:
	if m == null or m.hud_edit_sel_lbl == null or tac_selected == "":
		return
	var cfg: Dictionary = tac_hud_cfg[tac_selected]
	m.hud_edit_sel_lbl.text = "SELECTED: %s   •   SIZE %d%%   •   ALPHA %d%%   (DRAG TO MOVE)" % [
		tac_selected.to_upper(),
		int(round(float(cfg["scale"]) * 100.0)),
		int(round(float(cfg["alpha"]) * 100.0))
	]


func _update_labels() -> void:
	if wall_lbl != null:
		wall_lbl.text = "WALL\n%d" % walls_left
	if bomb_lbl != null:
		bomb_lbl.text = "BOMB\n%d" % bombs_left
	_apply_tac_layout()


func _clear_all_tactics() -> void:
	for w in active_walls:
		var nd: Node = w["node"]
		if is_instance_valid(nd):
			nd.queue_free()
	active_walls.clear()
	for b in active_bombs:
		var nd: Node = b["node"]
		if is_instance_valid(nd):
			nd.queue_free()
	active_bombs.clear()
	for ex in explosions:
		var nd: Node = ex["node"]
		if is_instance_valid(nd):
			nd.queue_free()
	explosions.clear()


func _deploy_wall() -> void:
	if walls_left <= 0:
		m._show_banner("NO WALLS LEFT - GET KILLS TO REFILL")
		return
	walls_left -= 1
	_update_labels()

	if active_walls.size() >= 4:
		var oldest: Node = active_walls[0]["node"]
		if is_instance_valid(oldest):
			oldest.queue_free()
		active_walls.remove_at(0)

	var p: CharacterBody3D = m.player
	var fwd: Vector3 = -m.cam_pivot.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.01:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()

	var wall_pos: Vector3 = p.global_position + fwd * 2.9
	wall_pos.y = maxf(0.0, p.global_position.y) + 1.15

	var body: StaticBody3D = StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = wall_pos
	body.rotation.y = float(m.cam_yaw)

	var col: CollisionShape3D = CollisionShape3D.new()
	var shape: BoxShape3D = BoxShape3D.new()
	shape.size = Vector3(3.8, 2.3, 0.36)
	col.shape = shape
	body.add_child(col)

	var mi: MeshInstance3D = MeshInstance3D.new()
	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(3.8, 2.3, 0.36)
	mi.mesh = bm
	mi.material_override = mat_wall_body
	body.add_child(mi)

	var trim: MeshInstance3D = MeshInstance3D.new()
	var tm: BoxMesh = BoxMesh.new()
	tm.size = Vector3(3.86, 0.14, 0.42)
	trim.mesh = tm
	trim.material_override = mat_wall_trim
	trim.position = Vector3(0.0, 1.15, 0.0)
	body.add_child(trim)

	m.add_child(body)
	active_walls.append({"node": body, "ttl": 16.0})
	_play_fx(sfx_wall, -3.0)
	m._show_banner("GLOO WALL DEPLOYED!")


func _throw_bomb() -> void:
	if bombs_left <= 0:
		m._show_banner("NO BOMBS LEFT - GET KILLS TO REFILL")
		return
	bombs_left -= 1
	_update_labels()

	var p: CharacterBody3D = m.player
	var cam: Camera3D = m.cam
	var fwd: Vector3 = -cam.global_transform.basis.z
	var start_pos: Vector3 = p.global_position + Vector3(0.0, 1.5, 0.0) + fwd * 0.8
	var vel: Vector3 = fwd * 14.5 + Vector3(0.0, 4.8, 0.0)

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = bomb_mesh
	mi.material_override = mat_bomb
	mi.position = start_pos
	m.add_child(mi)

	active_bombs.append({"node": mi, "pos": start_pos, "vel": vel, "fuse": 1.65})
	_play_fx(sfx_throw, -4.0)


func _explode_bomb(pos: Vector3) -> void:
	_play_fx(sfx_boom, 0.0)

	var fx: MeshInstance3D = MeshInstance3D.new()
	fx.mesh = sphere_mesh
	fx.material_override = mat_boom
	fx.position = pos
	fx.scale = Vector3(0.6, 0.6, 0.6)
	fx.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.add_child(fx)
	explosions.append({"node": fx, "ttl": 0.36, "max_ttl": 0.36})

	var enemy_list: Array = m.enemies.duplicate()
	var hit_count: int = 0
	for e in enemy_list:
		if bool(e["dead"]):
			continue
		var eb: CharacterBody3D = e["body"]
		if not is_instance_valid(eb):
			continue
		var dist: float = eb.global_position.distance_to(pos)
		if dist <= 7.8:
			var falloff: float = clampf(1.0 - (dist / 8.5), 0.35, 1.0)
			var dmg: float = 155.0 * falloff
			m._damage_enemy(e, dmg, false, eb.global_position + Vector3(0.0, 1.1, 0.0))
			hit_count += 1

	if hit_count > 0:
		m._show_banner("BOOM! HIT %d ENEMIES!" % hit_count)


func _input(event: InputEvent) -> void:
	if m == null:
		return
	var st: String = String(m.game_state)

	if st == "HUD_EDIT":
		var vp: Vector2 = get_viewport().get_visible_rect().size
		if event is InputEventScreenTouch:
			var tev: InputEventScreenTouch = event as InputEventScreenTouch
			var pos: Vector2 = tev.position
			if not tev.pressed:
				if tev.index == tac_drag_touch:
					tac_drag_touch = -1
					get_viewport().set_input_as_handled()
				return

			if m.hud_save_btn.get_global_rect().has_point(pos):
				_save_tac_hud()
				tac_selected = ""
				tac_drag_touch = -1
				_update_border_highlights()
				return

			if m.hud_reset_btn.get_global_rect().has_point(pos):
				_reset_tac_hud_defaults()
				tac_selected = ""
				tac_drag_touch = -1
				_apply_tac_layout()
				_update_border_highlights()
				return

			if tac_selected != "":
				if m.hud_size_minus.get_global_rect().has_point(pos):
					tac_hud_cfg[tac_selected]["scale"] = clampf(float(tac_hud_cfg[tac_selected]["scale"]) - 0.10, 0.70, 1.40)
					_apply_tac_layout()
					_update_edit_label()
					get_viewport().set_input_as_handled()
					return
				if m.hud_size_plus.get_global_rect().has_point(pos):
					tac_hud_cfg[tac_selected]["scale"] = clampf(float(tac_hud_cfg[tac_selected]["scale"]) + 0.10, 0.70, 1.40)
					_apply_tac_layout()
					_update_edit_label()
					get_viewport().set_input_as_handled()
					return
				if m.hud_alpha_minus.get_global_rect().has_point(pos):
					tac_hud_cfg[tac_selected]["alpha"] = clampf(float(tac_hud_cfg[tac_selected]["alpha"]) - 0.10, 0.30, 1.0)
					_apply_tac_layout()
					_update_edit_label()
					get_viewport().set_input_as_handled()
					return
				if m.hud_alpha_plus.get_global_rect().has_point(pos):
					tac_hud_cfg[tac_selected]["alpha"] = clampf(float(tac_hud_cfg[tac_selected]["alpha"]) + 0.10, 0.30, 1.0)
					_apply_tac_layout()
					_update_edit_label()
					get_viewport().set_input_as_handled()
					return

			if _ctrl_hit(wall_btn, pos):
				tac_selected = "wall"
				tac_drag_touch = tev.index
				var center: Vector2 = wall_btn.position + wall_btn.size * 0.5
				tac_drag_offset = center - pos
				_update_border_highlights()
				_update_edit_label()
				get_viewport().set_input_as_handled()
				return

			if _ctrl_hit(bomb_btn, pos):
				tac_selected = "bomb"
				tac_drag_touch = tev.index
				var center: Vector2 = bomb_btn.position + bomb_btn.size * 0.5
				tac_drag_offset = center - pos
				_update_border_highlights()
				_update_edit_label()
				get_viewport().set_input_as_handled()
				return

			tac_selected = ""
			_update_border_highlights()
			return

		elif event is InputEventScreenDrag:
			var dev: InputEventScreenDrag = event as InputEventScreenDrag
			if dev.index == tac_drag_touch and tac_selected != "":
				var new_center: Vector2 = dev.position + tac_drag_offset
				tac_hud_cfg[tac_selected]["x"] = clampf(new_center.x / vp.x, 0.05, 0.95)
				tac_hud_cfg[tac_selected]["y"] = clampf(new_center.y / vp.y, 0.18, 0.94)
				_apply_tac_layout()
				get_viewport().set_input_as_handled()
				return
		return

	if st != "PLAYING":
		return
	if event is InputEventScreenTouch:
		var tev: InputEventScreenTouch = event as InputEventScreenTouch
		if not tev.pressed:
			return
		if _ctrl_hit(wall_btn, tev.position):
			_deploy_wall()
			get_viewport().set_input_as_handled()
		elif _ctrl_hit(bomb_btn, tev.position):
			_throw_bomb()
			get_viewport().set_input_as_handled()


func _physics_process(delta: float) -> void:
	if m == null or m.player == null:
		return

	var st: String = String(m.game_state)
	var show_btns: bool = (st == "PLAYING" or st == "HUD_EDIT")
	if wall_btn != null:
		wall_btn.visible = show_btns
	if bomb_btn != null:
		bomb_btn.visible = show_btns

	if st == "HUD_EDIT" and prev_state != "HUD_EDIT":
		_apply_tac_layout()
		_update_border_highlights()
	elif prev_state == "HUD_EDIT" and st != "HUD_EDIT":
		tac_selected = ""
		tac_drag_touch = -1
		_update_border_highlights()
		_apply_tac_layout()

	if st == "PLAYING" and (prev_state == "TITLE" or prev_state == "DEAD" or int(m.kills) < last_kills):
		_clear_all_tactics()
		walls_left = 3
		bombs_left = 2
		last_kills = int(m.kills)
		_update_labels()
	prev_state = st

	if st != "PLAYING":
		return

	# Refill +1 wall & +1 bomb every 2 kills
	var cur_kills: int = int(m.kills)
	if cur_kills > last_kills:
		var prev_pair: int = last_kills / 2
		var new_pair: int = cur_kills / 2
		if new_pair > prev_pair:
			walls_left = mini(5, walls_left + 1)
			bombs_left = mini(4, bombs_left + 1)
			_update_labels()
		last_kills = cur_kills

	# Update Walls lifetime
	for i in range(active_walls.size() - 1, -1, -1):
		var w: Dictionary = active_walls[i]
		w["ttl"] = float(w["ttl"]) - delta
		if float(w["ttl"]) <= 0.0:
			var nd: Node = w["node"]
			if is_instance_valid(nd):
				nd.queue_free()
			active_walls.remove_at(i)

	# Update Grenade arcs & fuse
	var space: PhysicsDirectSpaceState3D = m.get_world_3d().direct_space_state
	for i in range(active_bombs.size() - 1, -1, -1):
		var b: Dictionary = active_bombs[i]
		var pos: Vector3 = b["pos"]
		var vel: Vector3 = b["vel"]
		vel.y -= 20.0 * delta
		var next_pos: Vector3 = pos + vel * delta

		var q: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(pos, next_pos, 1)
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			var nrm: Vector3 = hit["normal"]
			pos = Vector3(hit["position"]) + nrm * 0.16
			vel = vel.bounce(nrm) * 0.45
		else:
			pos = next_pos

		if pos.y < 0.18:
			pos.y = 0.18
			vel.y = absf(vel.y) * 0.38
			vel.x *= 0.65
			vel.z *= 0.65

		b["pos"] = pos
		b["vel"] = vel
		var mi: MeshInstance3D = b["node"]
		if is_instance_valid(mi):
			mi.position = pos
			mi.rotation.x += delta * 8.0
			mi.rotation.z += delta * 6.0

		b["fuse"] = float(b["fuse"]) - delta
		if float(b["fuse"]) <= 0.0:
			if is_instance_valid(mi):
				mi.queue_free()
			active_bombs.remove_at(i)
			_explode_bomb(pos)

	# Update Explosion fireballs
	for i in range(explosions.size() - 1, -1, -1):
		var ex: Dictionary = explosions[i]
		ex["ttl"] = float(ex["ttl"]) - delta
		var fx: MeshInstance3D = ex["node"]
		if float(ex["ttl"]) <= 0.0:
			if is_instance_valid(fx):
				fx.queue_free()
			explosions.remove_at(i)
		elif is_instance_valid(fx):
			var prog: float = 1.0 - (float(ex["ttl"]) / float(ex["max_ttl"]))
			var sc: float = lerpf(0.8, 5.2, prog)
			fx.scale = Vector3(sc, sc, sc)
