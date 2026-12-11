extends Node3D

const WALK_SPEED := 5.5
const SPRINT_SPEED := 9.2
const AIM_SPEED := 3.3
const CROUCH_SPEED := 3.1
const JUMP_VELOCITY := 7.2
const GRAVITY := 20.0

const MAX_HP := 100
const MAX_ARMOR := 100
const HEAL_TIME := 1.8
const SAVE_PATH := "user://bm_battle_city_v04.cfg"


class MinimapControl extends Control:
	var player_pos := Vector2.ZERO
	var cam_fwd := Vector2(0.0, -1.0)
	var cam_rgt := Vector2(1.0, 0.0)
	var enemy_positions: Array[Vector2] = []
	var loot_positions: Array[Vector2] = []
	var building_centers: Array[Vector2] = []
	var shop_pos := Vector2(0.0, 6.2)
	var radar_range := 46.0

	func _to_radar(world_pt: Vector2, scale_f: float) -> Vector2:
		var rel := world_pt - player_pos
		var ahead := rel.x * cam_fwd.x + rel.y * cam_fwd.y
		var side := rel.x * cam_rgt.x + rel.y * cam_rgt.y
		return Vector2(side, -ahead) * scale_f

	func _draw() -> void:
		var center := size * 0.5
		var radius := minf(size.x, size.y) * 0.5 - 3.0
		var scale_f := (radius - 8.0) / radar_range

		draw_circle(center, radius, Color(0.05, 0.08, 0.12, 0.80))
		draw_arc(center, radius * 0.5, 0.0, TAU, 32, Color(0.55, 0.75, 0.90, 0.16), 1.5)
		draw_line(center + Vector2(-radius, 0), center + Vector2(radius, 0), Color(0.55, 0.75, 0.90, 0.14), 1.0)
		draw_line(center + Vector2(0, -radius), center + Vector2(0, radius), Color(0.55, 0.75, 0.90, 0.14), 1.0)

		for b in building_centers:
			var pt := _to_radar(b, scale_f)
			if pt.length() <= radius - 9.0:
				draw_rect(Rect2(center + pt - Vector2(5.5, 5.5), Vector2(11, 11)), Color(0.45, 0.52, 0.60, 0.50))

		# Supply shop marker (cyan diamond/circle)
		var s_pt := _to_radar(shop_pos, scale_f)
		if s_pt.length() <= radius - 7.0:
			draw_circle(center + s_pt, 4.5, Color(0.20, 0.92, 0.72, 0.95))

		# Loot markers
		for lp in loot_positions:
			var l_pt := _to_radar(lp, scale_f)
			if l_pt.length() <= radius - 7.0:
				draw_circle(center + l_pt, 3.0, Color(1.0, 0.86, 0.25, 0.9))

		# Enemy markers
		for ep in enemy_positions:
			var e_pt := _to_radar(ep, scale_f)
			var clamped := e_pt.length() > radius - 7.0
			if clamped:
				e_pt = e_pt.normalized() * (radius - 7.0)
			draw_circle(center + e_pt, 3.8 if clamped else 5.0, Color(1.0, 0.24, 0.20, 0.85 if clamped else 1.0))

		var tri := PackedVector2Array([
			center + Vector2(0, -8),
			center + Vector2(-5.5, 6),
			center + Vector2(0, 3),
			center + Vector2(5.5, 6)
		])
		draw_colored_polygon(tri, Color(0.25, 0.92, 1.0, 1.0))
		draw_arc(center, radius, 0.0, TAU, 48, Color(0.75, 0.90, 1.0, 0.75), 2.5)


class CompassControl extends Control:
	var heading_deg := 0.0

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var cx := w * 0.5
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.11, 0.62))
		draw_line(Vector2(0, h - 1), Vector2(w, h - 1), Color(1, 1, 1, 0.22), 1.5)

		var font := get_theme_default_font()
		var marks := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}
		var px_per_deg := w / 120.0

		for step in range(0, 360, 15):
			var diff := fposmod(float(step) - heading_deg + 540.0, 360.0) - 180.0
			if absf(diff) <= 58.0:
				var x := cx + diff * px_per_deg
				var is_cardinal: bool = marks.has(step)
				var tick_h := 8.0 if is_cardinal else 5.0
				draw_line(Vector2(x, h - tick_h), Vector2(x, h - 1.0), Color(1, 1, 1, 0.75 if is_cardinal else 0.35), 1.5)
				if is_cardinal and font:
					var txt: String = marks[step]
					var col := Color(1.0, 0.86, 0.28, 1.0) if step == 0 else Color(0.95, 0.97, 1.0, 0.92)
					draw_string(font, Vector2(x - 12.0, 17.0), txt, HORIZONTAL_ALIGNMENT_CENTER, 24.0, 14, col)

		# Center pointer triangle
		var ptr := PackedVector2Array([
			Vector2(cx, h - 1.0),
			Vector2(cx - 5.0, h + 6.0),
			Vector2(cx + 5.0, h + 6.0)
		])
		draw_colored_polygon(ptr, Color(1.0, 0.85, 0.25, 0.95))


class VitalBarsControl extends Control:
	var hp_ratio := 1.0
	var armor_ratio := 0.5
	var hp_val := 100
	var armor_val := 50

	func _draw() -> void:
		var w := size.x
		var font := get_theme_default_font()

		# Armor bar (top, thin blue)
		var arm_rect := Rect2(0, 0, w, 12)
		draw_rect(arm_rect, Color(0.06, 0.08, 0.12, 0.82))
		if armor_ratio > 0.0:
			draw_rect(Rect2(2, 2, (w - 4.0) * clampf(armor_ratio, 0.0, 1.0), 8), Color(0.22, 0.66, 0.98, 0.95))
		draw_rect(arm_rect, Color(0.75, 0.90, 1.0, 0.35), false, 1.5)

		# HP bar (bottom, thick green/yellow/red)
		var hp_rect := Rect2(0, 16, w, 20)
		draw_rect(hp_rect, Color(0.06, 0.08, 0.12, 0.86))
		var hp_col := Color(0.18, 0.84, 0.38, 0.96)
		if hp_ratio <= 0.25:
			hp_col = Color(0.94, 0.20, 0.20, 0.96)
		elif hp_ratio <= 0.50:
			hp_col = Color(0.96, 0.74, 0.14, 0.96)
		if hp_ratio > 0.0:
			draw_rect(Rect2(2, 18, (w - 4.0) * clampf(hp_ratio, 0.0, 1.0), 16), hp_col)
		draw_rect(hp_rect, Color(1, 1, 1, 0.40), false, 1.5)

		if font:
			draw_string(font, Vector2(0, 31), "HP %d   |   ARMOR %d" % [hp_val, armor_val], HORIZONTAL_ALIGNMENT_CENTER, w, 13, Color.WHITE)


class ScopeControl extends Control:
	func _draw() -> void:
		var center := size * 0.5
		var rad := minf(size.x, size.y) * 0.42
		var outer := size.length()
		var segs := 40
		var mask_col := Color(0.02, 0.02, 0.03, 0.94)

		for i in range(segs):
			var a0 := TAU * float(i) / float(segs)
			var a1 := TAU * float(i + 1) / float(segs)
			var p0 := center + Vector2(cos(a0), sin(a0)) * rad
			var p1 := center + Vector2(cos(a1), sin(a1)) * rad
			var p2 := center + Vector2(cos(a1), sin(a1)) * outer
			var p3 := center + Vector2(cos(a0), sin(a0)) * outer
			draw_colored_polygon(PackedVector2Array([p0, p1, p2, p3]), mask_col)

		draw_arc(center, rad, 0.0, TAU, 64, Color(0.12, 0.15, 0.18, 1.0), 5.0)
		draw_line(Vector2(center.x - rad, center.y), Vector2(center.x + rad, center.y), Color(0, 0, 0, 0.85), 2.0)
		draw_line(Vector2(center.x, center.y - rad), Vector2(center.x, center.y + rad), Color(0, 0, 0, 0.85), 2.0)

		for k in range(1, 5):
			var off := float(k) * (rad * 0.18)
			draw_line(Vector2(center.x - 7, center.y + off), Vector2(center.x + 7, center.y + off), Color(0, 0, 0, 0.85), 2.0)
			draw_line(Vector2(center.x - 5, center.y - off), Vector2(center.x + 5, center.y - off), Color(0, 0, 0, 0.85), 1.5)
			draw_line(Vector2(center.x + off, center.y - 5), Vector2(center.x + off, center.y + 5), Color(0, 0, 0, 0.85), 1.5)
			draw_line(Vector2(center.x - off, center.y - 5), Vector2(center.x - off, center.y + 5), Color(0, 0, 0, 0.85), 1.5)

		draw_circle(center, 3.0, Color(1.0, 0.18, 0.18, 0.95))


class DamageArcControl extends Control:
	var alpha := 0.0
	var angle := 0.0

	func _draw() -> void:
		if alpha <= 0.02:
			return
		var c := size * 0.5
		var rad := 78.0
		var col := Color(1.0, 0.16, 0.14, clampf(alpha, 0.0, 0.92))
		draw_arc(c, rad, angle - 0.42, angle + 0.42, 16, col, 7.0)
		var tip := c + Vector2(cos(angle), sin(angle)) * (rad + 14.0)
		var left := c + Vector2(cos(angle - 0.16), sin(angle - 0.16)) * (rad + 2.0)
		var right := c + Vector2(cos(angle + 0.16), sin(angle + 0.16)) * (rad + 2.0)
		draw_colored_polygon(PackedVector2Array([tip, left, right]), col)


# Game State & Save Data
var game_state := "TITLE" # TITLE, PLAYING, PAUSED, DEAD
var cam_sensitivity := 0.0042
var best_kills := 0
var best_cash := 0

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
var gun_root: Node3D
var gun_barrel: MeshInstance3D
var gun_accent: MeshInstance3D
var muzzle_point: Node3D
var muzzle_flash: MeshInstance3D

var cam_yaw := 0.0
var cam_pitch := deg_to_rad(-11.0)
var walk_time := 0.0

# Weapons System
var weapons: Array[Dictionary] = []
var current_weapon := 0

# Player Stats & Combat
var player_hp := MAX_HP
var player_armor := 50
var medkits := 2
var cash := 0
var kills := 0
var wanted_stars := 1
var is_reloading := false
var reload_timer := 0.0
var is_healing := false
var heal_timer := 0.0
var is_crouching := false
var auto_sprinting := false
var fire_cooldown := 0.0
var muzzle_timer := 0.0
var combat_stance_timer := 0.0
var damage_flash_alpha := 0.0
var hit_marker_timer := 0.0
var hit_is_headshot := false
var banner_timer := 0.0
var near_shop := false
var shop_world_pos := Vector3(0.0, 0.5, 6.2)

# World Entities & FX
var enemies: Array[Dictionary] = []
var dead_enemies: Array[Dictionary] = []
var pickups: Array[Dictionary] = []
var tracers: Array[Dictionary] = []
var floating_texts: Array[Dictionary] = []
var building_centers: Array[Vector2] = []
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

# Shared Materials
var mat_tier_bodies: Array[StandardMaterial3D] = []
var mat_enemy_head: StandardMaterial3D
var mat_enemy_dark: StandardMaterial3D
var mat_enemy_flash: StandardMaterial3D
var mat_hp_bg: StandardMaterial3D
var mat_hp_fill: StandardMaterial3D
var mat_loot_med: StandardMaterial3D
var mat_loot_arm: StandardMaterial3D
var mat_loot_ammo: StandardMaterial3D
var mat_loot_cash: StandardMaterial3D

# Audio
var sfx_players: Array[AudioStreamPlayer] = []
var sfx_idx := 0
var sfx_rifle: AudioStreamWAV
var sfx_shotgun: AudioStreamWAV
var sfx_sniper: AudioStreamWAV
var sfx_hit: AudioStreamWAV
var sfx_headshot: AudioStreamWAV
var sfx_reload: AudioStreamWAV
var sfx_pickup: AudioStreamWAV

# HUD & Controls
var ui_root: Control
var hud_layer_root: Control
var minimap: MinimapControl
var compass: CompassControl
var vital_bars: VitalBarsControl
var scope_ctrl: ScopeControl
var dmg_arc: DamageArcControl
var damage_overlay: ColorRect
var crosshair_root: Control
var crosshair_parts: Array[ColorRect] = []

var fps_label: Label
var stars_label: Label
var cash_kills_label: Label
var feedback_label: Label
var banner_label: Label
var action_bar_bg: Panel
var action_bar_fill: ColorRect
var action_bar_lbl: Label
var sprint_tag: Label

var pause_btn: Panel
var joy_base: Panel
var joy_knob: Panel
var left_fire_btn: Panel
var medkit_btn: Panel
var medkit_lbl: Label
var fire_btn: Panel
var aim_btn: Panel
var crouch_btn: Panel
var jump_btn: Panel
var reload_btn: Panel
var interact_btn: Panel
var interact_lbl: Label
var wpn_slots: Array[Panel] = []
var wpn_slot_labels: Array[Label] = []

# Menus
var title_overlay: Panel
var title_best_lbl: Label
var title_play_btn: Panel

var pause_overlay: Panel
var sens_val_lbl: Label
var sens_minus_btn: Panel
var sens_plus_btn: Panel
var resume_btn: Panel
var restart_btn: Panel

var dead_overlay: Panel
var dead_stats_lbl: Label
var respawn_btn: Panel

# Touch Tracking
var joy_center := Vector2.ZERO
var joy_radius := 76.0
var joy_vec := Vector2.ZERO
var joy_touch_index := -1
var cam_touch_index := -1
var jump_touch_index := -1
var fire_touch_index := -1
var fire_from_right := false
var jump_requested := false
var is_aiming := false
var is_firing := false
var fps_timer := 0.0
var radar_timer := 0.0


func _ready() -> void:
	randomize()
	TranslationServer.set_locale("en")
	_load_save()

	var root_win := get_tree().root
	root_win.content_scale_size = Vector2i(1280, 720)
	root_win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	root_win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND

	_init_weapons()
	_init_audio()
	_init_shared_materials()
	_build_environment()
	_build_city()
	_build_player()
	_build_ui()
	_apply_weapon_visuals()
	_update_hud()
	_spawn_target_enemies()

	get_viewport().size_changed.connect(_layout_ui)
	_layout_ui.call_deferred()


func _load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best_kills = int(cfg.get_value("stats", "best_kills", 0))
		best_cash = int(cfg.get_value("stats", "best_cash", 0))
		cam_sensitivity = clampf(float(cfg.get_value("settings", "sensitivity", 0.0042)), 0.0018, 0.0090)


func _write_save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "best_kills", best_kills)
	cfg.set_value("stats", "best_cash", best_cash)
	cfg.set_value("settings", "sensitivity", cam_sensitivity)
	cfg.save(SAVE_PATH)


func _init_weapons() -> void:
	weapons = [
		{
			"name": "AK-M",
			"dmg": 26.0,
			"head_dmg": 62.0,
			"rate": 0.125,
			"mag_size": 30,
			"mag": 30,
			"reserve": 120,
			"max_reserve": 210,
			"reload": 1.3,
			"pellets": 1,
			"spread": 0.012,
			"aim_fov": 46.0,
			"recoil": 0.68,
			"barrel_len": 0.68,
			"accent": Color(0.55, 0.34, 0.16),
			"auto": true
		},
		{
			"name": "SHOTGUN",
			"dmg": 18.0,
			"head_dmg": 32.0,
			"rate": 0.65,
			"mag_size": 6,
			"mag": 6,
			"reserve": 36,
			"max_reserve": 66,
			"reload": 1.55,
			"pellets": 6,
			"spread": 0.070,
			"aim_fov": 54.0,
			"recoil": 2.1,
			"barrel_len": 0.60,
			"accent": Color(0.32, 0.34, 0.38),
			"auto": false
		},
		{
			"name": "SNIPER",
			"dmg": 90.0,
			"head_dmg": 175.0,
			"rate": 1.0,
			"mag_size": 5,
			"mag": 5,
			"reserve": 25,
			"max_reserve": 45,
			"reload": 1.85,
			"pellets": 1,
			"spread": 0.001,
			"aim_fov": 21.0,
			"recoil": 2.4,
			"barrel_len": 0.96,
			"accent": Color(0.18, 0.44, 0.24),
			"auto": false
		}
	]


func _gen_sfx(duration: float, mode: String) -> AudioStreamWAV:
	var rate := 16000
	var count := int(duration * rate)
	var data := PackedByteArray()
	data.resize(count)

	for i in range(count):
		var t := float(i) / float(rate)
		var env := pow(maxf(0.0, 1.0 - t / duration), 2.1)
		var sample := 0.0

		if mode == "rifle":
			sample = (randf_range(-1.0, 1.0) * 0.62 + sin(TAU * (165.0 - 110.0 * (t / duration)) * t) * 0.55) * env * 0.72
		elif mode == "shotgun":
			sample = (randf_range(-1.0, 1.0) * 0.75 + sin(TAU * (108.0 - 68.0 * (t / duration)) * t) * 0.72) * pow(maxf(0.0, 1.0 - t / duration), 1.45) * 0.85
		elif mode == "sniper":
			sample = (randf_range(-1.0, 1.0) * 0.55 + sin(TAU * (245.0 - 190.0 * (t / duration)) * t) * 0.75) * pow(maxf(0.0, 1.0 - t / duration), 1.65) * 0.88
		elif mode == "hit":
			sample = sin(TAU * 760.0 * t) * env * 0.48
		elif mode == "headshot":
			sample = (sin(TAU * 1420.0 * t) * 0.6 + sin(TAU * 2120.0 * t) * 0.4) * env * 0.68
		elif mode == "reload":
			var c1 := 1.0 if t < 0.035 else 0.0
			var c2 := 1.0 if (t > 0.12 and t < 0.165) else 0.0
			sample = randf_range(-0.6, 0.6) * (c1 + c2) * 0.55
		elif mode == "pickup":
			var freq := 680.0 if t < duration * 0.45 else 1020.0
			sample = sin(TAU * freq * t) * env * 0.55

		var b := int(clampf(sample, -1.0, 1.0) * 127.0)
		data[i] = b & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav


func _init_audio() -> void:
	sfx_rifle = _gen_sfx(0.11, "rifle")
	sfx_shotgun = _gen_sfx(0.22, "shotgun")
	sfx_sniper = _gen_sfx(0.27, "sniper")
	sfx_hit = _gen_sfx(0.05, "hit")
	sfx_headshot = _gen_sfx(0.14, "headshot")
	sfx_reload = _gen_sfx(0.20, "reload")
	sfx_pickup = _gen_sfx(0.16, "pickup")

	for i in range(6):
		var p := AudioStreamPlayer.new()
		p.volume_db = -4.0
		add_child(p)
		sfx_players.append(p)


func _play_sfx(stream: AudioStream, vol_db := -4.0) -> void:
	if stream == null or sfx_players.is_empty():
		return
	var p := sfx_players[sfx_idx]
	sfx_idx = (sfx_idx + 1) % sfx_players.size()
	p.stream = stream
	p.volume_db = vol_db
	p.play()


func _init_shared_materials() -> void:
	mat_tier_bodies = [
		_make_mat(Color(0.68, 0.14, 0.14), 0.78), # Tier 0: Red Street
		_make_mat(Color(0.76, 0.36, 0.10), 0.72), # Tier 1: Orange Enforcer
		_make_mat(Color(0.10, 0.22, 0.48), 0.65)  # Tier 2: SWAT Blue
	]
	mat_enemy_head = _make_mat(Color(0.76, 0.58, 0.44), 0.80)
	mat_enemy_dark = _make_mat(Color(0.13, 0.14, 0.17), 0.88)
	mat_enemy_flash = _make_mat(Color(1.0, 0.95, 0.85), 0.3)
	mat_enemy_flash.emission_enabled = true
	mat_enemy_flash.emission = Color(1.0, 0.85, 0.6)
	mat_hp_bg = _make_mat(Color(0.08, 0.08, 0.10), 1.0)
	mat_hp_bg.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_hp_fill = _make_mat(Color(0.92, 0.18, 0.18), 1.0)
	mat_hp_fill.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	mat_loot_med = _make_mat(Color(0.16, 0.84, 0.36), 0.35)
	mat_loot_med.emission_enabled = true
	mat_loot_med.emission = Color(0.10, 0.55, 0.22)

	mat_loot_arm = _make_mat(Color(0.20, 0.64, 0.96), 0.35)
	mat_loot_arm.emission_enabled = true
	mat_loot_arm.emission = Color(0.12, 0.40, 0.68)

	mat_loot_ammo = _make_mat(Color(0.94, 0.76, 0.18), 0.35)
	mat_loot_ammo.emission_enabled = true
	mat_loot_ammo.emission = Color(0.60, 0.46, 0.08)

	mat_loot_cash = _make_mat(Color(0.32, 0.92, 0.52), 0.30)
	mat_loot_cash.emission_enabled = true
	mat_loot_cash.emission = Color(0.16, 0.58, 0.28)


func _make_mat(color: Color, roughness := 0.88) -> StandardMaterial3D:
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
	sky_mat.sky_top_color = Color(0.14, 0.38, 0.72)
	sky_mat.sky_horizon_color = Color(0.58, 0.69, 0.80)
	sky_mat.ground_bottom_color = Color(0.30, 0.25, 0.20)
	sky_mat.ground_horizon_color = Color(0.52, 0.46, 0.39)
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.26
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.82
	env.fog_enabled = true
	env.fog_light_color = Color(0.64, 0.71, 0.78)
	env.fog_density = 0.0028
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
	sun.light_energy = 0.65
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 58.0
	add_child(sun)


func _build_city() -> void:
	var city := Node3D.new()
	city.name = "City"
	add_child(city)

	var mat_asphalt := _make_mat(Color(0.16, 0.17, 0.19), 0.96)
	var mat_sidewalk := _make_mat(Color(0.42, 0.40, 0.36), 0.96)
	var mat_stripe := _make_mat(Color(0.74, 0.73, 0.66), 0.90)
	var mat_ochre := _make_mat(Color(0.64, 0.41, 0.24), 0.92)
	var mat_cream := _make_mat(Color(0.64, 0.58, 0.48), 0.92)
	var mat_terra := _make_mat(Color(0.58, 0.25, 0.18), 0.92)
	var mat_stone := _make_mat(Color(0.58, 0.57, 0.54), 0.92)
	var mat_roof := _make_mat(Color(0.30, 0.29, 0.27), 0.95)
	var mat_crate := _make_mat(Color(0.44, 0.29, 0.15), 0.92)
	var mat_trunk := _make_mat(Color(0.32, 0.21, 0.12), 0.96)
	var mat_leaf := _make_mat(Color(0.16, 0.40, 0.18), 0.90)
	var mat_water := _make_mat(Color(0.12, 0.46, 0.64), 0.30)
	var mat_shop := _make_mat(Color(0.14, 0.78, 0.64), 0.30)
	mat_shop.emission_enabled = true
	mat_shop.emission = Color(0.08, 0.46, 0.38)

	_add_box(city, Vector3(0, -0.5, 0), Vector3(120, 1, 120), mat_asphalt, true)

	for i in range(-50, 55, 10):
		if abs(i) > 10:
			_add_box(city, Vector3(0, 0.02, i), Vector3(0.45, 0.04, 4.5), mat_stripe, false)
			_add_box(city, Vector3(i, 0.02, 0), Vector3(4.5, 0.04, 0.45), mat_stripe, false)

	_add_box(city, Vector3(0, 0.2, 0), Vector3(11, 0.4, 11), mat_sidewalk, true)
	_add_box(city, Vector3(0, 0.55, 0), Vector3(7.5, 0.45, 7.5), mat_cream, true)
	_add_box(city, Vector3(0, 0.78, 0), Vector3(6.2, 0.08, 6.2), mat_water, false)
	_add_box(city, Vector3(0, 1.8, 0), Vector3(1.6, 2.4, 1.6), mat_ochre, true)

	# GTA Supply Shop Station at Plaza South Edge
	_add_box(city, Vector3(shop_world_pos.x, 0.75, shop_world_pos.z), Vector3(1.6, 1.1, 1.1), mat_roof, true)
	_add_box(city, Vector3(shop_world_pos.x, 1.45, shop_world_pos.z), Vector3(1.2, 0.25, 0.8), mat_shop, false)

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
			building_centers.append(Vector2(b_pos.x, b_pos.z))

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

	var mat_jacket := _make_mat(Color(0.11, 0.32, 0.40), 0.78)
	var mat_pants := _make_mat(Color(0.14, 0.16, 0.21), 0.88)
	var mat_skin := _make_mat(Color(0.76, 0.58, 0.45), 0.82)
	var mat_visor := _make_mat(Color(0.08, 0.10, 0.13), 0.25)
	var mat_pack := _make_mat(Color(0.66, 0.26, 0.15), 0.84)
	var mat_gun := _make_mat(Color(0.11, 0.12, 0.14), 0.45)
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

	gun_root = Node3D.new()
	gun_root.position = Vector3(0.0, -0.50, 0.02)
	gun_root.rotation.x = deg_to_rad(-90.0)
	right_arm.add_child(gun_root)

	gun_barrel = _add_box(gun_root, Vector3(0, 0.04, -0.26), Vector3(0.09, 0.11, 0.68), mat_gun, false) as MeshInstance3D
	gun_accent = _add_box(gun_root, Vector3(0, 0.03, -0.02), Vector3(0.10, 0.11, 0.24), _make_mat(Color(0.55, 0.34, 0.16), 0.75), false) as MeshInstance3D
	_add_box(gun_root, Vector3(0, -0.06, -0.08), Vector3(0.06, 0.16, 0.09), mat_gun, false)

	muzzle_point = Node3D.new()
	muzzle_point.position = Vector3(0, 0.04, -0.64)
	gun_root.add_child(muzzle_point)

	muzzle_flash = _add_box(muzzle_point, Vector3.ZERO, Vector3(0.16, 0.16, 0.22), mat_flash, false) as MeshInstance3D
	muzzle_flash.visible = false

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


func _apply_weapon_visuals() -> void:
	var w := weapons[current_weapon]
	var blen := float(w["barrel_len"])
	var bmesh := gun_barrel.mesh as BoxMesh
	if bmesh:
		bmesh.size = Vector3(0.09, 0.11, blen)
	gun_barrel.position = Vector3(0.0, 0.04, -blen * 0.42)
	muzzle_point.position = Vector3(0.0, 0.04, -blen * 0.92 - 0.05)
	var acc_mat := gun_accent.material_override as StandardMaterial3D
	if acc_mat:
		acc_mat.albedo_color = w["accent"]


func _select_weapon(idx: int) -> void:
	if idx == current_weapon or idx < 0 or idx >= weapons.size():
		return
	is_reloading = false
	reload_timer = 0.0
	current_weapon = idx
	_apply_weapon_visuals()
	_play_sfx(sfx_reload, -8.0)
	_update_hud()


func _target_enemy_count() -> int:
	if wanted_stars <= 2:
		return 4
	if wanted_stars <= 4:
		return 5
	return 6


func _spawn_target_enemies() -> void:
	while enemies.size() < _target_enemy_count():
		_spawn_enemy()


func _pick_enemy_tier() -> int:
	if wanted_stars <= 1:
		return 0
	if wanted_stars == 2:
		return 1 if randf() < 0.30 else 0
	if wanted_stars == 3:
		return 1 if randf() < 0.65 else 0
	if wanted_stars == 4:
		return 2 if randf() < 0.40 else 1
	return 2 if randf() < 0.72 else 1


func _spawn_enemy() -> void:
	var best_pos := spawn_points[0]
	var candidates: Array[Vector3] = []
	for sp in spawn_points:
		if sp.distance_to(player.global_position) > 22.0:
			candidates.append(sp)
	if not candidates.is_empty():
		best_pos = candidates[randi_range(0, candidates.size() - 1)]
	best_pos += Vector3(randf_range(-2.5, 2.5), 0.0, randf_range(-2.5, 2.5))

	var tier := _pick_enemy_tier()
	var max_hp := 100.0 if tier == 0 else (130.0 if tier == 1 else 165.0)
	var dmg_val := 7 if tier == 0 else (9 if tier == 1 else 11)
	var spd_val := 4.2 if tier == 0 else (4.6 if tier == 1 else 5.0)
	var reward_cash := 50 if tier == 0 else (90 if tier == 1 else 140)
	var body_mat := mat_tier_bodies[tier]

	var body := CharacterBody3D.new()
	body.position = best_pos
	body.collision_layer = 4
	body.collision_mask = 7
	add_child(body)

	# Generous hitbox for crisp Sniper & Headshot detection
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.52
	cap.height = 1.84
	col.shape = cap
	col.position = Vector3(0, 0.92, 0)
	body.add_child(col)

	var vis := Node3D.new()
	body.add_child(vis)

	var torso := _add_box(vis, Vector3(0, 1.08, 0), Vector3(0.56, 0.64, 0.34), body_mat, false) as MeshInstance3D
	var head := _add_box(vis, Vector3(0, 1.59, 0), Vector3(0.38, 0.38, 0.38), mat_enemy_head, false) as MeshInstance3D
	_add_box(vis, Vector3(0, 1.63, -0.19), Vector3(0.30, 0.10, 0.06), mat_enemy_dark, false)
	if tier == 2:
		_add_box(vis, Vector3(0, 1.80, 0), Vector3(0.42, 0.14, 0.42), mat_enemy_dark, false)

	var leg_l := Node3D.new()
	leg_l.position = Vector3(-0.15, 0.78, 0)
	vis.add_child(leg_l)
	_add_box(leg_l, Vector3(0, -0.38, 0), Vector3(0.20, 0.76, 0.22), mat_enemy_dark, false)

	var leg_r := Node3D.new()
	leg_r.position = Vector3(0.15, 0.78, 0)
	vis.add_child(leg_r)
	_add_box(leg_r, Vector3(0, -0.38, 0), Vector3(0.20, 0.76, 0.22), mat_enemy_dark, false)

	_add_box(vis, Vector3(-0.36, 1.05, 0), Vector3(0.16, 0.54, 0.18), body_mat, false)
	_add_box(vis, Vector3(0.36, 1.24, -0.22), Vector3(0.16, 0.16, 0.52), body_mat, false)
	_add_box(vis, Vector3(0.36, 1.24, -0.58), Vector3(0.09, 0.10, 0.56), mat_enemy_dark, false)

	var hp_pivot := Node3D.new()
	hp_pivot.position = Vector3(0, 2.15, 0)
	body.add_child(hp_pivot)
	_add_box(hp_pivot, Vector3.ZERO, Vector3(0.98, 0.12, 0.03), mat_hp_bg, false)
	var hp_fill := _add_box(hp_pivot, Vector3(0, 0, 0.015), Vector3(0.92, 0.08, 0.03), mat_hp_fill, false) as MeshInstance3D

	var e_data := {
		"body": body,
		"visuals": vis,
		"torso": torso,
		"head": head,
		"body_mat": body_mat,
		"leg_l": leg_l,
		"leg_r": leg_r,
		"hp_pivot": hp_pivot,
		"hp_fill": hp_fill,
		"hp": max_hp,
		"max_hp": max_hp,
		"dmg": dmg_val,
		"spd": spd_val,
		"cash": reward_cash,
		"fire_cd": randf_range(0.9, 1.6),
		"patrol_target": _pick_patrol_point(),
		"strafe_dir": 1.0 if randf() > 0.5 else -1.0,
		"strafe_timer": randf_range(1.2, 2.5),
		"walk_t": 0.0,
		"hit_flash": 0.0,
		"dead": false
	}
	body.set_meta("enemy_ref", e_data)
	enemies.append(e_data)


func _pick_patrol_point() -> Vector3:
	return spawn_points[randi_range(0, spawn_points.size() - 1)]


func _spawn_loot(pos: Vector3) -> void:
	var roll := randf()
	var kind := "ammo"
	var mat := mat_loot_ammo
	if roll < 0.30:
		kind = "medkit"
		mat = mat_loot_med
	elif roll < 0.58:
		kind = "armor"
		mat = mat_loot_arm
	elif roll < 0.80:
		kind = "ammo"
		mat = mat_loot_ammo
	else:
		kind = "cash"
		mat = mat_loot_cash

	var root := Node3D.new()
	root.position = Vector3(pos.x, 0.55, pos.z)
	add_child(root)
	_add_box(root, Vector3.ZERO, Vector3(0.46, 0.34, 0.46), mat, false)
	pickups.append({"node": root, "kind": kind, "base_y": 0.55, "t": randf() * TAU, "ttl": 28.0})


func _spawn_floating_text(world_pos: Vector3, text_str: String, col: Color, font_sz := 20) -> void:
	var lbl := _make_hud_label(text_str, font_sz, col)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.size = Vector2(140, 32)
	hud_layer_root.add_child(lbl)
	floating_texts.append({"label": lbl, "world_pos": world_pos, "ttl": 0.72, "max_ttl": 0.72})


func _show_banner(msg: String) -> void:
	banner_label.text = msg
	banner_timer = 2.0


func _make_circle_panel(sz: Vector2, bg: Color, border_col: Color, text_str := "", font_sz := 18) -> Panel:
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
		lbl.name = "Lbl"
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


func _make_rect_panel(sz: Vector2, bg: Color, radius := 8, border_col := Color(0, 0, 0, 0)) -> Panel:
	var p := Panel.new()
	p.size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.layout_direction = Control.LAYOUT_DIRECTION_LTR
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if border_col.a > 0.0:
		sb.border_color = border_col
		sb.set_border_width_all(2)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _make_hud_label(text_str: String, font_sz: int, color := Color.WHITE) -> Label:
	var lbl := Label.new()
	lbl.text = text_str
	lbl.layout_direction = Control.LAYOUT_DIRECTION_LTR
	lbl.add_theme_font_size_override("font_size", font_sz)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.88))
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

	hud_layer_root = Control.new()
	hud_layer_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_layer_root.layout_direction = Control.LAYOUT_DIRECTION_LTR
	hud_layer_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(hud_layer_root)

	# Sniper Circular Scope
	scope_ctrl = ScopeControl.new()
	scope_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	scope_ctrl.visible = false
	scope_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer_root.add_child(scope_ctrl)

	# Red screen damage flash
	damage_overlay = ColorRect.new()
	damage_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_overlay.color = Color(0.85, 0.08, 0.08, 0.0)
	damage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer_root.add_child(damage_overlay)

	# Damage direction arc around crosshair
	dmg_arc = DamageArcControl.new()
	dmg_arc.size = Vector2(220, 220)
	dmg_arc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer_root.add_child(dmg_arc)

	# Top-Left: Minimap + Pause button
	minimap = MinimapControl.new()
	minimap.size = Vector2(138, 138)
	minimap.building_centers = building_centers
	minimap.shop_pos = Vector2(shop_world_pos.x, shop_world_pos.z)
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer_root.add_child(minimap)

	pause_btn = _make_rect_panel(Vector2(48, 48), Color(0.08, 0.10, 0.14, 0.72), 10, Color(1, 1, 1, 0.45))
	hud_layer_root.add_child(pause_btn)
	var p_lbl := _make_hud_label("||", 20)
	p_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p_lbl.size = Vector2(48, 48)
	pause_btn.add_child(p_lbl)

	# Top-Center: PUBG Compass + GTA Stars + Cash & Kills
	compass = CompassControl.new()
	compass.size = Vector2(300, 26)
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer_root.add_child(compass)

	stars_label = _make_hud_label("* * * * *", 22, Color(1.0, 0.84, 0.18))
	stars_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stars_label.size = Vector2(300, 28)
	hud_layer_root.add_child(stars_label)

	cash_kills_label = _make_hud_label("$ 0   |   KILLS: 0", 18, Color(0.70, 0.98, 0.78))
	cash_kills_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cash_kills_label.size = Vector2(300, 26)
	hud_layer_root.add_child(cash_kills_label)

	# Top-Right: Clean FPS
	fps_label = _make_hud_label("v0.4 | FPS: --", 18, Color(0.92, 0.95, 1.0))
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps_label.size = Vector2(180, 28)
	hud_layer_root.add_child(fps_label)

	# Center Crosshair & Feedback
	crosshair_root = Control.new()
	crosshair_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer_root.add_child(crosshair_root)
	var parts_specs := [
		[Vector2(-2, -15), Vector2(4, 9)],
		[Vector2(-2, 6), Vector2(4, 9)],
		[Vector2(-15, -2), Vector2(9, 4)],
		[Vector2(6, -2), Vector2(9, 4)],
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

	feedback_label = _make_hud_label("", 22, Color(1.0, 0.85, 0.18))
	feedback_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	feedback_label.size = Vector2(280, 34)
	hud_layer_root.add_child(feedback_label)

	banner_label = _make_hud_label("", 22, Color(0.32, 0.95, 0.80))
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.size = Vector2(440, 34)
	hud_layer_root.add_child(banner_label)

	# Reload / Medkit Channel Bar
	action_bar_bg = _make_rect_panel(Vector2(210, 22), Color(0.05, 0.07, 0.10, 0.84), 6, Color(1, 1, 1, 0.35))
	action_bar_bg.visible = false
	hud_layer_root.add_child(action_bar_bg)
	action_bar_fill = ColorRect.new()
	action_bar_fill.position = Vector2(3, 3)
	action_bar_fill.size = Vector2(204, 16)
	action_bar_fill.color = Color(0.95, 0.72, 0.15, 0.95)
	action_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	action_bar_bg.add_child(action_bar_fill)
	action_bar_lbl = _make_hud_label("RELOADING", 13)
	action_bar_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action_bar_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	action_bar_lbl.size = Vector2(210, 22)
	action_bar_bg.add_child(action_bar_lbl)

	# Bottom-Center: Vital Bars (Armor + HP) & 3 Direct Weapon Slots
	vital_bars = VitalBarsControl.new()
	vital_bars.size = Vector2(360, 38)
	vital_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer_root.add_child(vital_bars)

	for i in range(3):
		var slot := _make_rect_panel(Vector2(114, 52), Color(0.07, 0.10, 0.15, 0.76), 9, Color(1, 1, 1, 0.32))
		hud_layer_root.add_child(slot)
		var sl := _make_hud_label("", 14)
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		sl.size = Vector2(114, 52)
		slot.add_child(sl)
		wpn_slots.append(slot)
		wpn_slot_labels.append(sl)

	# GTA Smart Interact Button (hidden unless near shop)
	interact_btn = _make_rect_panel(Vector2(250, 50), Color(0.08, 0.56, 0.44, 0.88), 12, Color(0.65, 1.0, 0.88, 0.95))
	interact_btn.visible = false
	hud_layer_root.add_child(interact_btn)
	interact_lbl = _make_hud_label("SUPPLY PACK  ($100)", 18, Color.WHITE)
	interact_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	interact_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	interact_lbl.size = Vector2(250, 50)
	interact_btn.add_child(interact_lbl)

	# Left Thumb Controls: Joystick + Auto-Sprint Tag + Medkit + Left Fire
	joy_base = _make_circle_panel(Vector2(162, 162), Color(1, 1, 1, 0.13), Color(1, 1, 1, 0.44))
	hud_layer_root.add_child(joy_base)

	joy_knob = _make_circle_panel(Vector2(66, 66), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0.90))
	hud_layer_root.add_child(joy_knob)

	sprint_tag = _make_hud_label("AUTO SPRINT", 14, Color(1.0, 0.82, 0.28))
	sprint_tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sprint_tag.size = Vector2(162, 22)
	sprint_tag.visible = false
	hud_layer_root.add_child(sprint_tag)

	medkit_btn = _make_circle_panel(Vector2(76, 76), Color(0.14, 0.62, 0.30, 0.62), Color(0.70, 1.0, 0.78, 0.88), "+HP\n2", 16)
	hud_layer_root.add_child(medkit_btn)
	medkit_lbl = medkit_btn.get_node("Lbl") as Label

	left_fire_btn = _make_circle_panel(Vector2(82, 82), Color(0.84, 0.16, 0.16, 0.52), Color(1.0, 0.72, 0.72, 0.82), "FIRE", 17)
	hud_layer_root.add_child(left_fire_btn)

	# Right Thumb Ergonomic Combat Arc
	fire_btn = _make_circle_panel(Vector2(124, 124), Color(0.86, 0.16, 0.16, 0.65), Color(1.0, 0.74, 0.74, 0.92), "FIRE", 24)
	hud_layer_root.add_child(fire_btn)

	aim_btn = _make_circle_panel(Vector2(86, 86), Color(0.14, 0.18, 0.24, 0.58), Color(1, 1, 1, 0.78), "AIM", 19)
	hud_layer_root.add_child(aim_btn)

	jump_btn = _make_circle_panel(Vector2(86, 86), Color(0.12, 0.55, 0.85, 0.55), Color(0.7, 0.9, 1.0, 0.86), "JUMP", 17)
	hud_layer_root.add_child(jump_btn)

	crouch_btn = _make_circle_panel(Vector2(78, 78), Color(0.16, 0.20, 0.26, 0.55), Color(0.82, 0.88, 0.96, 0.78), "DUCK", 16)
	hud_layer_root.add_child(crouch_btn)

	reload_btn = _make_circle_panel(Vector2(76, 76), Color(0.82, 0.56, 0.12, 0.58), Color(1.0, 0.88, 0.55, 0.86), "R", 24)
	hud_layer_root.add_child(reload_btn)

	# --- TITLE MENU OVERLAY ---
	title_overlay = _make_rect_panel(Vector2(500, 320), Color(0.05, 0.07, 0.11, 0.88), 18, Color(0.28, 0.78, 0.96, 0.60))
	ui_root.add_child(title_overlay)

	var t_name := _make_hud_label("BM: BATTLE CITY", 40, Color(1.0, 0.88, 0.30))
	t_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_name.position = Vector2(0, 26)
	t_name.size = Vector2(500, 52)
	title_overlay.add_child(t_name)

	var t_sub := _make_hud_label("v0.4  |  TACTICAL URBAN COMBAT", 17, Color(0.78, 0.88, 0.98))
	t_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_sub.position = Vector2(0, 82)
	t_sub.size = Vector2(500, 28)
	title_overlay.add_child(t_sub)

	title_best_lbl = _make_hud_label("BEST: 0 KILLS   |   $ 0", 19, Color(0.55, 0.96, 0.68))
	title_best_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_best_lbl.position = Vector2(0, 126)
	title_best_lbl.size = Vector2(500, 32)
	title_overlay.add_child(title_best_lbl)

	title_play_btn = _make_rect_panel(Vector2(250, 68), Color(0.16, 0.72, 0.36, 0.96), 14, Color(0.75, 1.0, 0.82, 0.90))
	ui_root.add_child(title_play_btn)
	var tp_lbl := _make_hud_label("PLAY", 28)
	tp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tp_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tp_lbl.size = Vector2(250, 68)
	title_play_btn.add_child(tp_lbl)

	# --- PAUSE / SETTINGS OVERLAY ---
	pause_overlay = _make_rect_panel(Vector2(440, 310), Color(0.05, 0.07, 0.11, 0.92), 16, Color(1, 1, 1, 0.25))
	pause_overlay.visible = false
	ui_root.add_child(pause_overlay)

	var pa_title := _make_hud_label("PAUSED", 30, Color(1.0, 0.88, 0.30))
	pa_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pa_title.position = Vector2(0, 20)
	pa_title.size = Vector2(440, 40)
	pause_overlay.add_child(pa_title)

	sens_val_lbl = _make_hud_label("SENSITIVITY: 42%", 19)
	sens_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sens_val_lbl.position = Vector2(0, 82)
	sens_val_lbl.size = Vector2(440, 30)
	pause_overlay.add_child(sens_val_lbl)

	sens_minus_btn = _make_rect_panel(Vector2(66, 48), Color(0.20, 0.24, 0.32, 0.95), 10, Color(1, 1, 1, 0.5))
	sens_minus_btn.visible = false
	ui_root.add_child(sens_minus_btn)
	var sm_l := _make_hud_label("-", 28)
	sm_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sm_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sm_l.size = Vector2(66, 48)
	sens_minus_btn.add_child(sm_l)

	sens_plus_btn = _make_rect_panel(Vector2(66, 48), Color(0.20, 0.24, 0.32, 0.95), 10, Color(1, 1, 1, 0.5))
	sens_plus_btn.visible = false
	ui_root.add_child(sens_plus_btn)
	var sp_l := _make_hud_label("+", 28)
	sp_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sp_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sp_l.size = Vector2(66, 48)
	sens_plus_btn.add_child(sp_l)

	resume_btn = _make_rect_panel(Vector2(230, 54), Color(0.16, 0.72, 0.36, 0.96), 12)
	resume_btn.visible = false
	ui_root.add_child(resume_btn)
	var res_l := _make_hud_label("RESUME", 22)
	res_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	res_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	res_l.size = Vector2(230, 54)
	resume_btn.add_child(res_l)

	restart_btn = _make_rect_panel(Vector2(230, 50), Color(0.78, 0.24, 0.20, 0.92), 12)
	restart_btn.visible = false
	ui_root.add_child(restart_btn)
	var rst_l := _make_hud_label("RESTART", 20)
	rst_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rst_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rst_l.size = Vector2(230, 50)
	restart_btn.add_child(rst_l)

	# --- ELIMINATED OVERLAY ---
	dead_overlay = _make_rect_panel(Vector2(450, 260), Color(0.06, 0.07, 0.10, 0.92), 16, Color(1.0, 0.30, 0.30, 0.55))
	dead_overlay.visible = false
	ui_root.add_child(dead_overlay)

	var dead_title := _make_hud_label("YOU WERE ELIMINATED", 28, Color(1.0, 0.35, 0.35))
	dead_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dead_title.position = Vector2(0, 26)
	dead_title.size = Vector2(450, 40)
	dead_overlay.add_child(dead_title)

	dead_stats_lbl = _make_hud_label("KILLS: 0  |  $ 0", 20, Color(0.95, 0.97, 1.0))
	dead_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dead_stats_lbl.position = Vector2(0, 82)
	dead_stats_lbl.size = Vector2(450, 34)
	dead_overlay.add_child(dead_stats_lbl)

	respawn_btn = _make_rect_panel(Vector2(230, 62), Color(0.16, 0.72, 0.36, 0.96), 12)
	respawn_btn.visible = false
	ui_root.add_child(respawn_btn)
	var r_lbl := _make_hud_label("PLAY AGAIN", 22)
	r_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	r_lbl.size = Vector2(230, 62)
	respawn_btn.add_child(r_lbl)

	_set_game_state("TITLE")


func _set_game_state(new_state: String) -> void:
	game_state = new_state
	var is_playing := (game_state == "PLAYING")
	hud_layer_root.visible = (game_state != "TITLE")

	title_overlay.visible = (game_state == "TITLE")
	title_play_btn.visible = (game_state == "TITLE")
	title_best_lbl.text = "BEST: %d KILLS   |   $ %d" % [best_kills, best_cash]

	var is_paused := (game_state == "PAUSED")
	pause_overlay.visible = is_paused
	sens_minus_btn.visible = is_paused
	sens_plus_btn.visible = is_paused
	resume_btn.visible = is_paused
	restart_btn.visible = is_paused
	sens_val_lbl.text = "SENSITIVITY: %d%%" % int(round((cam_sensitivity / 0.0090) * 100.0))

	var is_dead := (game_state == "DEAD")
	dead_overlay.visible = is_dead
	respawn_btn.visible = is_dead

	if not is_playing:
		is_firing = false
		joy_vec = Vector2.ZERO
		joy_touch_index = -1
		cam_touch_index = -1
		fire_touch_index = -1
		jump_touch_index = -1
		auto_sprinting = false
		if is_dead:
			is_aiming = false
			visuals.visible = true
			scope_ctrl.visible = false


func _layout_ui() -> void:
	var vp := get_viewport().get_visible_rect().size
	var cx := vp.x * 0.5
	var cy := vp.y * 0.5

	minimap.position = Vector2(18.0, 16.0)
	pause_btn.position = Vector2(166.0, 18.0)

	compass.position = Vector2(cx - 150.0, 12.0)
	stars_label.position = Vector2(cx - 150.0, 42.0)
	cash_kills_label.position = Vector2(cx - 150.0, 68.0)

	fps_label.position = Vector2(vp.x - 196.0, 14.0)

	crosshair_root.position = Vector2(cx, cy)
	dmg_arc.position = Vector2(cx - 110.0, cy - 110.0)
	feedback_label.position = Vector2(cx - 140.0, cy - 64.0)
	banner_label.position = Vector2(cx - 220.0, 108.0)
	action_bar_bg.position = Vector2(cx - 105.0, cy + 54.0)

	# Bottom-center Vital Bars & 3 Weapon Slots
	vital_bars.position = Vector2(cx - 180.0, vp.y - 110.0)
	var slot_start_x := cx - 180.0
	for i in range(3):
		wpn_slots[i].position = Vector2(slot_start_x + float(i) * 123.0, vp.y - 64.0)

	interact_btn.position = Vector2(cx - 125.0, vp.y - 176.0)

	# Left thumb cluster
	joy_base.position = Vector2(54.0, vp.y - 208.0)
	joy_center = joy_base.position + joy_base.size * 0.5
	if joy_touch_index == -1:
		joy_knob.position = joy_center - joy_knob.size * 0.5
	sprint_tag.position = Vector2(54.0, vp.y - 234.0)
	medkit_btn.position = Vector2(236.0, vp.y - 166.0)
	left_fire_btn.position = Vector2(54.0, vp.y - 314.0)

	# Right thumb combat arc
	fire_btn.position = Vector2(vp.x - 182.0, vp.y - 196.0)
	aim_btn.position = Vector2(vp.x - 122.0, vp.y - 310.0)
	reload_btn.position = Vector2(vp.x - 226.0, vp.y - 300.0)
	jump_btn.position = Vector2(vp.x - 294.0, vp.y - 216.0)
	crouch_btn.position = Vector2(vp.x - 282.0, vp.y - 116.0)

	# Centered overlays
	var t_pos := Vector2(cx - 250.0, cy - 160.0)
	title_overlay.position = t_pos
	title_play_btn.position = Vector2(cx - 125.0, t_pos.y + 206.0)

	var p_pos := Vector2(cx - 220.0, cy - 155.0)
	pause_overlay.position = p_pos
	sens_minus_btn.position = Vector2(cx - 140.0, p_pos.y + 116.0)
	sens_plus_btn.position = Vector2(cx + 74.0, p_pos.y + 116.0)
	resume_btn.position = Vector2(cx - 115.0, p_pos.y + 184.0)
	restart_btn.position = Vector2(cx - 115.0, p_pos.y + 246.0)

	var d_pos := Vector2(cx - 225.0, cy - 130.0)
	dead_overlay.position = d_pos
	respawn_btn.position = Vector2(cx - 115.0, d_pos.y + 158.0)


func _set_panel_bg(p: Panel, col: Color, border_col := Color(-1, 0, 0, 0)) -> void:
	var sb := p.get_theme_stylebox("panel") as StyleBoxFlat
	if sb:
		sb.bg_color = col
		if border_col.r >= 0.0:
			sb.border_color = border_col


func _update_hud() -> void:
	vital_bars.hp_val = player_hp
	vital_bars.armor_val = player_armor
	vital_bars.hp_ratio = float(player_hp) / float(MAX_HP)
	vital_bars.armor_ratio = float(player_armor) / float(MAX_ARMOR)
	vital_bars.queue_redraw()

	var star_str := ""
	for s in range(5):
		star_str += "★ " if s < wanted_stars else "☆ "
	stars_label.text = star_str.strip_edges()
	cash_kills_label.text = "$ %d   |   KILLS: %d" % [cash, kills]

	medkit_lbl.text = "+HP\n%d" % medkits
	_set_panel_bg(medkit_btn, Color(0.14, 0.62, 0.30, 0.66) if medkits > 0 else Color(0.16, 0.18, 0.20, 0.45))

	for i in range(3):
		var w := weapons[i]
		var active := (i == current_weapon)
		wpn_slot_labels[i].text = "%s\n%d / %d" % [String(w["name"]), int(w["mag"]), int(w["reserve"])]
		if active:
			_set_panel_bg(wpn_slots[i], Color(0.14, 0.38, 0.56, 0.90), Color(1.0, 0.86, 0.28, 0.98))
		else:
			_set_panel_bg(wpn_slots[i], Color(0.07, 0.10, 0.15, 0.72), Color(1, 1, 1, 0.28))


func _update_joystick(touch_pos: Vector2) -> void:
	var delta := (touch_pos - joy_center).limit_length(joy_radius)
	joy_vec = delta / joy_radius
	joy_knob.position = joy_center + delta - joy_knob.size * 0.5


func _start_reload() -> void:
	var w := weapons[current_weapon]
	if is_reloading or int(w["mag"]) >= int(w["mag_size"]) or int(w["reserve"]) <= 0:
		return
	is_healing = false
	is_reloading = true
	reload_timer = float(w["reload"])
	_play_sfx(sfx_reload, -6.0)


func _finish_reload() -> void:
	var w := weapons[current_weapon]
	var needed := int(w["mag_size"]) - int(w["mag"])
	var take := mini(needed, int(w["reserve"]))
	w["mag"] = int(w["mag"]) + take
	w["reserve"] = int(w["reserve"]) - take
	is_reloading = false
	_update_hud()


func _start_heal() -> void:
	if is_healing or medkits <= 0 or player_hp >= MAX_HP:
		return
	is_reloading = false
	is_healing = true
	heal_timer = HEAL_TIME
	_play_sfx(sfx_reload, -8.0)


func _finish_heal() -> void:
	is_healing = false
	if medkits > 0:
		medkits -= 1
		player_hp = mini(MAX_HP, player_hp + 50)
		_play_sfx(sfx_pickup, -3.0)
		_show_banner("+50 HP RESTORED")
		_update_hud()


func _buy_supply_pack() -> void:
	if cash < 100:
		_show_banner("NEED $100 FOR SUPPLY PACK")
		return
	cash -= 100
	player_armor = mini(MAX_ARMOR, player_armor + 50)
	medkits = mini(5, medkits + 1)
	for w in weapons:
		w["reserve"] = mini(int(w["max_reserve"]), int(w["reserve"]) + int(w["mag_size"]) * 2)
	_play_sfx(sfx_pickup, -2.0)
	_show_banner("SUPPLY PACK ACQUIRED!")
	_update_hud()


func _spawn_tracer(from_pos: Vector3, to_pos: Vector3, col: Color) -> void:
	var diff := to_pos - from_pos
	var dist := diff.length()
	if dist < 0.05:
		return
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.04, 0.04, dist)
	mi.mesh = box
	var mat := _make_mat(col, 0.1)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mi.material_override = mat
	add_child(mi)

	var dir := diff / dist
	var up_vec := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	mi.global_position = (from_pos + to_pos) * 0.5
	mi.basis = Basis.looking_at(dir, up_vec)
	tracers.append({"node": mi, "ttl": 0.06})


func _fire_player_weapon() -> void:
	if is_reloading or game_state != "PLAYING":
		return
	var w := weapons[current_weapon]
	if int(w["mag"]) <= 0:
		_start_reload()
		return

	is_healing = false
	w["mag"] = int(w["mag"]) - 1
	fire_cooldown = float(w["rate"])
	combat_stance_timer = 0.80
	muzzle_timer = 0.05
	muzzle_flash.visible = not (is_aiming and current_weapon == 2)
	_update_hud()

	if current_weapon == 0:
		_play_sfx(sfx_rifle, -5.0)
	elif current_weapon == 1:
		_play_sfx(sfx_shotgun, -2.0)
	else:
		_play_sfx(sfx_sniper, -2.0)

	var cam_fwd := -cam.global_transform.basis.z
	var cam_right := cam.global_transform.basis.x
	var cam_up := cam.global_transform.basis.y
	var start_offset := 0.25 if (is_aiming and current_weapon == 2) else maxf(0.3, spring_arm.get_hit_length() - 0.1)
	var ray_from := cam.global_position + cam_fwd * start_offset
	var space := get_world_3d().direct_space_state

	var pellets := int(w["pellets"])
	var spread := float(w["spread"]) * (0.52 if is_aiming else 1.0) * (0.65 if is_crouching else 1.0)
	var any_hit := false
	var any_hs := false

	for p_i in range(pellets):
		var dir := cam_fwd
		if spread > 0.0:
			dir = (cam_fwd + cam_right * randf_range(-spread, spread) + cam_up * randf_range(-spread, spread)).normalized()
		var ray_to := cam.global_position + dir * 110.0
		var query := PhysicsRayQueryParameters3D.create(ray_from, ray_to, 5)
		query.exclude = [player.get_rid()]
		var res := space.intersect_ray(query)

		var hit_pos := ray_to
		if not res.is_empty():
			hit_pos = res["position"]
			var collider = res["collider"]
			if collider and collider.has_meta("enemy_ref"):
				var e_data: Dictionary = collider.get_meta("enemy_ref")
				if not bool(e_data["dead"]):
					var e_body: CharacterBody3D = e_data["body"]
					var headshot := hit_pos.y >= e_body.global_position.y + 1.32
					var dmg := float(w["head_dmg"]) if headshot else float(w["dmg"])
					_damage_enemy(e_data, dmg, headshot, hit_pos)
					any_hit = true
					if headshot:
						any_hs = true

		var tracer_start := (cam.global_position + cam_fwd * 0.6 - cam_up * 0.12) if (is_aiming and current_weapon == 2) else muzzle_point.global_position
		_spawn_tracer(tracer_start, hit_pos, Color(1.0, 0.90, 0.35))

	if any_hs:
		_play_sfx(sfx_headshot, -3.0)
	elif any_hit:
		_play_sfx(sfx_hit, -5.0)

	var rec := float(w["recoil"]) * (0.65 if is_aiming else 1.0) * (0.68 if is_crouching else 1.0)
	cam_pitch = clampf(cam_pitch + deg_to_rad(rec), deg_to_rad(-55.0), deg_to_rad(25.0))

	if not bool(w["auto"]):
		is_firing = false

	if int(w["mag"]) == 0 and int(w["reserve"]) > 0:
		_start_reload()


func _check_wanted_level() -> void:
	var new_stars := 1
	if kills >= 22:
		new_stars = 5
	elif kills >= 14:
		new_stars = 4
	elif kills >= 8:
		new_stars = 3
	elif kills >= 4:
		new_stars = 2

	if new_stars > wanted_stars:
		wanted_stars = new_stars
		_show_banner("WANTED LEVEL %d STARS!" % wanted_stars)
		_spawn_target_enemies()


func _damage_enemy(e_data: Dictionary, dmg: float, headshot: bool, hit_pos: Vector3) -> void:
	if bool(e_data["dead"]):
		return
	e_data["hp"] = float(e_data["hp"]) - dmg
	e_data["hit_flash"] = 0.10
	(e_data["torso"] as MeshInstance3D).material_override = mat_enemy_flash
	(e_data["head"] as MeshInstance3D).material_override = mat_enemy_flash

	hit_marker_timer = 0.16
	hit_is_headshot = headshot
	feedback_label.text = "HEADSHOT!" if headshot else ""

	# Free Fire style floating damage numbers
	var num_col := Color(1.0, 0.84, 0.16) if headshot else Color(1.0, 1.0, 1.0)
	_spawn_floating_text(hit_pos + Vector3(0, 0.25, 0), "%d%s" % [int(dmg), "!" if headshot else ""], num_col, 24 if headshot else 18)

	var ratio := clampf(float(e_data["hp"]) / float(e_data["max_hp"]), 0.0, 1.0)
	(e_data["hp_fill"] as MeshInstance3D).scale.x = maxf(0.01, ratio)

	if float(e_data["hp"]) <= 0.0:
		e_data["dead"] = true
		var b: CharacterBody3D = e_data["body"]
		b.collision_layer = 0
		b.collision_mask = 1
		(e_data["hp_pivot"] as Node3D).visible = false
		enemies.erase(e_data)
		dead_enemies.append({"body": b, "visuals": e_data["visuals"], "ttl": 1.1})

		kills += 1
		var reward := int(e_data["cash"])
		cash += reward
		if kills > best_kills or cash > best_cash:
			best_kills = maxi(best_kills, kills)
			best_cash = maxi(best_cash, cash)
			_write_save()

		_spawn_loot(b.global_position)
		_check_wanted_level()
		respawn_enemy_timers.append(2.8)
		_update_hud()


func _damage_player(dmg: int, from_world: Vector3) -> void:
	if game_state != "PLAYING":
		return
	var remain := dmg
	if player_armor > 0:
		var absorbed := mini(player_armor, int(ceil(float(dmg) * 0.65)))
		player_armor -= absorbed
		remain = dmg - absorbed
	player_hp = maxi(0, player_hp - remain)
	damage_flash_alpha = 0.34

	# Compute PUBG directional hit arc angle
	var to_src := from_world - player.global_position
	var fwd3 := -cam_pivot.global_transform.basis.z
	var rgt3 := cam_pivot.global_transform.basis.x
	var ahead := to_src.x * fwd3.x + to_src.z * fwd3.z
	var side := to_src.x * rgt3.x + to_src.z * rgt3.z
	dmg_arc.angle = atan2(-ahead, side)
	dmg_arc.alpha = 0.95
	dmg_arc.queue_redraw()

	_update_hud()
	if player_hp <= 0:
		dead_stats_lbl.text = "KILLS: %d   |   CASH: $ %d   |   ★ %d" % [kills, cash, wanted_stars]
		_set_game_state("DEAD")


func _restart_match() -> void:
	for e in enemies:
		(e["body"] as CharacterBody3D).queue_free()
	enemies.clear()
	for d in dead_enemies:
		(d["body"] as Node).queue_free()
	dead_enemies.clear()
	for pk in pickups:
		(pk["node"] as Node).queue_free()
	pickups.clear()
	respawn_enemy_timers.clear()

	_init_weapons()
	current_weapon = 0
	_apply_weapon_visuals()

	player_hp = MAX_HP
	player_armor = 50
	medkits = 2
	cash = 0
	kills = 0
	wanted_stars = 1
	is_reloading = false
	is_healing = false
	is_aiming = false
	is_crouching = false
	auto_sprinting = false
	visuals.visible = true
	scope_ctrl.visible = false
	player.position = Vector3(0.0, 1.0, 14.0)
	player.velocity = Vector3.ZERO
	_set_panel_bg(aim_btn, Color(0.14, 0.18, 0.24, 0.58))
	_set_panel_bg(crouch_btn, Color(0.16, 0.20, 0.26, 0.55))
	_spawn_target_enemies()
	_update_hud()
	_set_game_state("PLAYING")


func _input(event: InputEvent) -> void:
	var vp := get_viewport().get_visible_rect().size

	if event is InputEventScreenTouch:
		var pos: Vector2 = event.position

		if game_state == "TITLE":
			if event.pressed and title_play_btn.get_global_rect().has_point(pos):
				_set_game_state("PLAYING")
			return

		if game_state == "PAUSED":
			if event.pressed:
				if resume_btn.get_global_rect().has_point(pos):
					_set_game_state("PLAYING")
				elif restart_btn.get_global_rect().has_point(pos):
					_restart_match()
				elif sens_minus_btn.get_global_rect().has_point(pos):
					cam_sensitivity = clampf(cam_sensitivity - 0.0006, 0.0018, 0.0090)
					_write_save()
					sens_val_lbl.text = "SENSITIVITY: %d%%" % int(round((cam_sensitivity / 0.0090) * 100.0))
				elif sens_plus_btn.get_global_rect().has_point(pos):
					cam_sensitivity = clampf(cam_sensitivity + 0.0006, 0.0018, 0.0090)
					_write_save()
					sens_val_lbl.text = "SENSITIVITY: %d%%" % int(round((cam_sensitivity / 0.0090) * 100.0))
			return

		if game_state == "DEAD":
			if event.pressed and respawn_btn.get_global_rect().has_point(pos):
				_restart_match()
			return

		# PLAYING STATE TOUCHES
		if event.pressed:
			if pause_btn.get_global_rect().has_point(pos):
				_set_game_state("PAUSED")
				return
			if interact_btn.visible and interact_btn.get_global_rect().has_point(pos):
				_buy_supply_pack()
				return
			for i in range(3):
				if wpn_slots[i].get_global_rect().has_point(pos):
					_select_weapon(i)
					return
			if fire_btn.get_global_rect().has_point(pos):
				fire_touch_index = event.index
				fire_from_right = true
				is_firing = true
				_set_panel_bg(fire_btn, Color(1.0, 0.26, 0.22, 0.90))
				return
			if left_fire_btn.get_global_rect().has_point(pos):
				fire_touch_index = event.index
				fire_from_right = false
				is_firing = true
				_set_panel_bg(left_fire_btn, Color(1.0, 0.26, 0.22, 0.88))
				return
			if aim_btn.get_global_rect().has_point(pos):
				is_aiming = not is_aiming
				_set_panel_bg(aim_btn, Color(0.15, 0.65, 0.42, 0.85) if is_aiming else Color(0.14, 0.18, 0.24, 0.58))
				return
			if crouch_btn.get_global_rect().has_point(pos):
				is_crouching = not is_crouching
				_set_panel_bg(crouch_btn, Color(0.92, 0.56, 0.14, 0.82) if is_crouching else Color(0.16, 0.20, 0.26, 0.55))
				return
			if reload_btn.get_global_rect().has_point(pos):
				_start_reload()
				return
			if medkit_btn.get_global_rect().has_point(pos):
				_start_heal()
				return
			if jump_btn.get_global_rect().has_point(pos):
				jump_touch_index = event.index
				jump_requested = true
				is_crouching = false
				_set_panel_bg(crouch_btn, Color(0.16, 0.20, 0.26, 0.55))
				_set_panel_bg(jump_btn, Color(0.20, 0.72, 1.0, 0.86))
				return
			if pos.x < vp.x * 0.40 and pos.y > vp.y * 0.35 and joy_touch_index == -1:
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
				_set_panel_bg(fire_btn, Color(0.86, 0.16, 0.16, 0.65))
				_set_panel_bg(left_fire_btn, Color(0.84, 0.16, 0.16, 0.52))
			elif event.index == jump_touch_index:
				jump_touch_index = -1
				_set_panel_bg(jump_btn, Color(0.12, 0.55, 0.85, 0.55))

	elif event is InputEventScreenDrag and game_state == "PLAYING":
		if event.index == joy_touch_index:
			_update_joystick(event.position)
		elif event.index == cam_touch_index or (event.index == fire_touch_index and fire_from_right):
			var sens_mult := 1.0
			if is_aiming:
				sens_mult = 0.28 if current_weapon == 2 else 0.58
			var sens := cam_sensitivity * sens_mult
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

		if float(e["hit_flash"]) > 0.0:
			e["hit_flash"] = float(e["hit_flash"]) - delta
			if float(e["hit_flash"]) <= 0.0:
				(e["torso"] as MeshInstance3D).material_override = e["body_mat"]
				(e["head"] as MeshInstance3D).material_override = mat_enemy_head

		if not body.is_on_floor():
			body.velocity.y -= GRAVITY * delta

		var to_player := p_pos - body.global_position
		var flat_to_player := Vector3(to_player.x, 0.0, to_player.z)
		var dist := flat_to_player.length()

		var move_dir := Vector3.ZERO
		var move_spd := float(e["spd"])
		var face_dir := Vector3.ZERO

		if game_state == "PLAYING" and dist < 36.0:
			var dir_p := flat_to_player.normalized() if dist > 0.01 else Vector3.FORWARD
			face_dir = dir_p

			if dist > 16.0:
				move_dir = dir_p
			elif dist < 9.0:
				move_dir = -dir_p
				move_spd *= 0.72
			else:
				e["strafe_timer"] = float(e["strafe_timer"]) - delta
				if float(e["strafe_timer"]) <= 0.0:
					e["strafe_timer"] = randf_range(1.2, 2.6)
					e["strafe_dir"] = -float(e["strafe_dir"])
				move_dir = Vector3(-dir_p.z, 0.0, dir_p.x) * float(e["strafe_dir"])
				move_spd *= 0.65

			e["fire_cd"] = float(e["fire_cd"]) - delta
			if float(e["fire_cd"]) <= 0.0 and dist < 32.0:
				e["fire_cd"] = randf_range(1.10, 1.85)
				var eye_from := body.global_position + Vector3(0, 1.35, 0)
				var aim_err := Vector3(randf_range(-0.65, 0.65), randf_range(-0.35, 0.35), randf_range(-0.65, 0.65))
				var eye_to := p_pos + Vector3(0, 0.85 if is_crouching else 1.15, 0) + aim_err
				var q := PhysicsRayQueryParameters3D.create(eye_from, eye_to, 3)
				q.exclude = [body.get_rid()]
				var r := space.intersect_ray(q)
				var end_pt := eye_to
				if not r.is_empty():
					end_pt = r["position"]
					if r["collider"] == player:
						_damage_player(int(e["dmg"]), body.global_position)
				_spawn_tracer(eye_from, end_pt, Color(1.0, 0.25, 0.20))
		else:
			var target: Vector3 = e["patrol_target"]
			var to_t := Vector3(target.x - body.global_position.x, 0.0, target.z - body.global_position.z)
			if to_t.length() < 3.0:
				e["patrol_target"] = _pick_patrol_point()
			else:
				move_dir = to_t.normalized()
				face_dir = move_dir
				move_spd *= 0.8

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

	# Animate falling dead enemies
	for i in range(dead_enemies.size() - 1, -1, -1):
		var d := dead_enemies[i]
		d["ttl"] = float(d["ttl"]) - delta
		var v: Node3D = d["visuals"]
		v.rotation.x = lerpf(v.rotation.x, deg_to_rad(-88.0), 9.0 * delta)
		v.position.y = lerpf(v.position.y, 0.25, 9.0 * delta)
		if float(d["ttl"]) <= 0.0:
			(d["body"] as Node).queue_free()
			dead_enemies.remove_at(i)


func _update_pickups(delta: float) -> void:
	var p_pos := player.global_position
	for i in range(pickups.size() - 1, -1, -1):
		var pk := pickups[i]
		var nd: Node3D = pk["node"]
		pk["ttl"] = float(pk["ttl"]) - delta
		pk["t"] = float(pk["t"]) + delta * 2.8
		nd.rotation.y += delta * 2.2
		nd.position.y = float(pk["base_y"]) + sin(float(pk["t"])) * 0.14

		if Vector2(nd.position.x - p_pos.x, nd.position.z - p_pos.z).length() < 1.85:
			var kind: String = pk["kind"]
			if kind == "medkit":
				medkits = mini(5, medkits + 1)
				_spawn_floating_text(nd.global_position + Vector3(0, 0.5, 0), "+1 MEDKIT", Color(0.25, 0.96, 0.45), 18)
			elif kind == "armor":
				player_armor = mini(MAX_ARMOR, player_armor + 35)
				_spawn_floating_text(nd.global_position + Vector3(0, 0.5, 0), "+35 ARMOR", Color(0.32, 0.78, 1.0), 18)
			elif kind == "ammo":
				var w := weapons[current_weapon]
				w["reserve"] = mini(int(w["max_reserve"]), int(w["reserve"]) + int(w["mag_size"]))
				_spawn_floating_text(nd.global_position + Vector3(0, 0.5, 0), "+AMMO", Color(1.0, 0.88, 0.28), 18)
			else:
				cash += 60
				_spawn_floating_text(nd.global_position + Vector3(0, 0.5, 0), "+$60", Color(0.40, 0.98, 0.55), 18)
			_play_sfx(sfx_pickup, -4.0)
			_update_hud()
			nd.queue_free()
			pickups.remove_at(i)
		elif float(pk["ttl"]) <= 0.0:
			nd.queue_free()
			pickups.remove_at(i)


func _physics_process(delta: float) -> void:
	if game_state == "TITLE":
		cam_yaw += delta * 0.22
		cam_pivot.rotation.y = cam_yaw
		cam_pitch_node.rotation.x = deg_to_rad(-16.0)
		return

	if game_state == "PAUSED":
		return

	var w := weapons[current_weapon]
	var sniper_scoped := is_aiming and current_weapon == 2 and game_state == "PLAYING"
	var target_fov := float(w["aim_fov"]) if is_aiming else 66.0
	var target_len := 0.0 if sniper_scoped else (2.5 if is_aiming else 4.35)
	var target_arm_pos := Vector3(0.0, 0.14, 0.0) if sniper_scoped else Vector3(0.55, 0.16, 0.0)
	var target_cam_y := 1.08 if is_crouching else 1.56

	cam.fov = lerpf(cam.fov, target_fov, 14.0 * delta)
	spring_arm.spring_length = lerpf(spring_arm.spring_length, target_len, 14.0 * delta)
	spring_arm.position = spring_arm.position.lerp(target_arm_pos, 14.0 * delta)
	cam_pivot.position.y = lerpf(cam_pivot.position.y, target_cam_y, 12.0 * delta)
	visuals.scale.y = lerpf(visuals.scale.y, 0.74 if is_crouching else 1.0, 12.0 * delta)
	visuals.visible = not sniper_scoped
	scope_ctrl.visible = sniper_scoped
	crosshair_root.visible = not sniper_scoped

	cam_pivot.rotation.y = cam_yaw
	cam_pitch_node.rotation.x = cam_pitch

	if fire_cooldown > 0.0:
		fire_cooldown -= delta
	if combat_stance_timer > 0.0:
		combat_stance_timer -= delta
	if muzzle_timer > 0.0:
		muzzle_timer -= delta
		if muzzle_timer <= 0.0:
			muzzle_flash.visible = false

	# Reload & Heal Channel Bar
	if is_reloading:
		reload_timer -= delta
		action_bar_bg.visible = true
		action_bar_lbl.text = "RELOADING..."
		action_bar_fill.color = Color(0.95, 0.74, 0.15, 0.95)
		action_bar_fill.size.x = 204.0 * clampf(1.0 - reload_timer / float(w["reload"]), 0.0, 1.0)
		if reload_timer <= 0.0:
			_finish_reload()
	elif is_healing:
		heal_timer -= delta
		action_bar_bg.visible = true
		action_bar_lbl.text = "HEALING +50 HP..."
		action_bar_fill.color = Color(0.18, 0.85, 0.38, 0.95)
		action_bar_fill.size.x = 204.0 * clampf(1.0 - heal_timer / HEAL_TIME, 0.0, 1.0)
		if heal_timer <= 0.0:
			_finish_heal()
	else:
		action_bar_bg.visible = false

	if banner_timer > 0.0:
		banner_timer -= delta
		if banner_timer <= 0.0:
			banner_label.text = ""

	if damage_flash_alpha > 0.0:
		damage_flash_alpha = maxf(0.0, damage_flash_alpha - delta * 1.4)
		damage_overlay.color.a = damage_flash_alpha

	if dmg_arc.alpha > 0.0:
		dmg_arc.alpha = maxf(0.0, dmg_arc.alpha - delta * 1.2)
		dmg_arc.queue_redraw()

	if hit_marker_timer > 0.0:
		hit_marker_timer -= delta
		var hc := Color(1.0, 0.85, 0.15, 1.0) if hit_is_headshot else Color(1.0, 0.25, 0.25, 1.0)
		for part in crosshair_parts:
			part.color = hc
		if hit_marker_timer <= 0.0:
			for part in crosshair_parts:
				part.color = Color(1, 1, 1, 0.88)
			feedback_label.text = ""

	for i in range(tracers.size() - 1, -1, -1):
		tracers[i]["ttl"] = float(tracers[i]["ttl"]) - delta
		if float(tracers[i]["ttl"]) <= 0.0:
			(tracers[i]["node"] as Node).queue_free()
			tracers.remove_at(i)

	# Update floating damage/loot numbers
	for i in range(floating_texts.size() - 1, -1, -1):
		var ft := floating_texts[i]
		ft["ttl"] = float(ft["ttl"]) - delta
		var lbl: Label = ft["label"]
		if float(ft["ttl"]) <= 0.0:
			lbl.queue_free()
			floating_texts.remove_at(i)
		else:
			var wp: Vector3 = ft["world_pos"]
			wp.y += delta * 1.35
			ft["world_pos"] = wp
			if cam.is_position_behind(wp):
				lbl.visible = false
			else:
				lbl.visible = true
				var scr := cam.unproject_position(wp)
				lbl.position = scr - Vector2(70.0, 16.0)
				lbl.modulate.a = clampf(float(ft["ttl"]) / float(ft["max_ttl"]), 0.0, 1.0)

	for i in range(respawn_enemy_timers.size() - 1, -1, -1):
		respawn_enemy_timers[i] -= delta
		if respawn_enemy_timers[i] <= 0.0:
			respawn_enemy_timers.remove_at(i)
			if enemies.size() < _target_enemy_count():
				_spawn_enemy()

	if game_state == "PLAYING":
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

		# Free Fire style Auto-Sprint when pushing joystick high up
		auto_sprinting = (input_vec.y < -0.82) and not is_aiming and not is_crouching and not is_firing
		sprint_tag.visible = auto_sprinting

		var forward := -cam_pivot.global_transform.basis.z
		forward.y = 0.0
		forward = forward.normalized()
		var right := cam_pivot.global_transform.basis.x
		right.y = 0.0
		right = right.normalized()

		var move_dir := right * input_vec.x - forward * input_vec.y
		var mag := minf(input_vec.length(), 1.0)
		var max_spd := WALK_SPEED
		if is_aiming:
			max_spd = AIM_SPEED
		elif is_crouching:
			max_spd = CROUCH_SPEED
		elif auto_sprinting:
			max_spd = SPRINT_SPEED

		var in_combat := is_aiming or is_firing or combat_stance_timer > 0.0
		var aim_arm_angle := deg_to_rad(90.0) + cam_pitch
		var ready_arm_angle := deg_to_rad(52.0)

		if mag > 0.08:
			var dir_norm := move_dir.normalized()
			player.velocity.x = lerpf(player.velocity.x, dir_norm.x * max_spd * mag, 12.0 * delta)
			player.velocity.z = lerpf(player.velocity.z, dir_norm.z * max_spd * mag, 12.0 * delta)

			if in_combat:
				visuals.rotation.y = lerp_angle(visuals.rotation.y, cam_yaw, 16.0 * delta)
			else:
				var target_yaw := atan2(-dir_norm.x, -dir_norm.z)
				visuals.rotation.y = lerp_angle(visuals.rotation.y, target_yaw, 12.0 * delta)

			walk_time += delta * (13.0 if auto_sprinting else 9.0) * mag
			var swing := sin(walk_time) * (0.72 if auto_sprinting else 0.48)
			left_leg.rotation.x = swing
			right_leg.rotation.x = -swing
			left_arm.rotation.x = -swing * 0.7
			var target_r_arm := aim_arm_angle if in_combat else (ready_arm_angle + swing * 0.25)
			right_arm.rotation.x = lerpf(right_arm.rotation.x, target_r_arm, 16.0 * delta)
		else:
			player.velocity.x = lerpf(player.velocity.x, 0.0, 14.0 * delta)
			player.velocity.z = lerpf(player.velocity.z, 0.0, 14.0 * delta)
			if in_combat:
				visuals.rotation.y = lerp_angle(visuals.rotation.y, cam_yaw, 16.0 * delta)
			left_leg.rotation.x = lerpf(left_leg.rotation.x, 0.0, 12.0 * delta)
			right_leg.rotation.x = lerpf(right_leg.rotation.x, 0.0, 12.0 * delta)
			left_arm.rotation.x = lerpf(left_arm.rotation.x, 0.0, 12.0 * delta)
			var target_r_arm := aim_arm_angle if in_combat else ready_arm_angle
			right_arm.rotation.x = lerpf(right_arm.rotation.x, target_r_arm, 16.0 * delta)

		player.move_and_slide()

		# Smart Context Button proximity check (Central Plaza Supply Station)
		var shop_dist := Vector2(player.global_position.x - shop_world_pos.x, player.global_position.z - shop_world_pos.z).length()
		near_shop = shop_dist < 4.2
		interact_btn.visible = near_shop
		if near_shop:
			_set_panel_bg(interact_btn, Color(0.08, 0.56, 0.44, 0.90) if cash >= 100 else Color(0.28, 0.28, 0.32, 0.78))

	_update_enemies(delta)
	_update_pickups(delta)

	# Compass + Minimap (~20 Hz)
	radar_timer += delta
	if radar_timer >= 0.05:
		radar_timer = 0.0
		var fwd3 := -cam_pivot.global_transform.basis.z
		var rgt3 := cam_pivot.global_transform.basis.x
		compass.heading_deg = fposmod(rad_to_deg(atan2(fwd3.x, -fwd3.z)), 360.0)
		compass.queue_redraw()

		minimap.player_pos = Vector2(player.global_position.x, player.global_position.z)
		minimap.cam_fwd = Vector2(fwd3.x, fwd3.z).normalized()
		minimap.cam_rgt = Vector2(rgt3.x, rgt3.z).normalized()
		var e_pts: Array[Vector2] = []
		for e in enemies:
			var b: CharacterBody3D = e["body"]
			e_pts.append(Vector2(b.global_position.x, b.global_position.z))
		minimap.enemy_positions = e_pts
		var l_pts: Array[Vector2] = []
		for pk in pickups:
			var nd: Node3D = pk["node"]
			l_pts.append(Vector2(nd.position.x, nd.position.z))
		minimap.loot_positions = l_pts
		minimap.queue_redraw()

	fps_timer += delta
	if fps_timer >= 0.25:
		fps_timer = 0.0
		fps_label.text = "v0.4 | FPS: %d" % Engine.get_frames_per_second()
