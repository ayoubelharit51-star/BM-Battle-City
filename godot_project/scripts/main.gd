extends Node3D

const WALK_SPEED := 5.5
const SPRINT_SPEED := 9.4
const AIM_SPEED := 3.3
const CROUCH_SPEED := 3.1
const JUMP_VELOCITY := 7.2
const GRAVITY := 20.0

const MAX_HP := 100
const MAX_ARMOR := 100
const MAX_BAG_ITEMS := 10
const HEAL_TIME := 1.7
const TRACER_POOL_SIZE := 28
const SAVE_PATH := "user://bm_battle_city_v05.cfg"

const PRIMARY_IDS: Array[String] = ["smg", "akm", "shotgun", "sniper"]

const WEAPON_DB: Dictionary = {
	"pistol": {
		"name": "PISTOL", "price": 0, "power": 0.35,
		"dmg": 22.0, "head_dmg": 52.0, "rate": 0.24,
		"mag_size": 12, "start_reserve": 60, "max_reserve": 120,
		"reload": 1.15, "pellets": 1, "spread": 0.015,
		"aim_fov": 52.0, "recoil": 0.55, "barrel_len": 0.36,
		"accent": Color(0.45, 0.48, 0.52), "auto": false
	},
	"smg": {
		"name": "SMG-9", "price": 250, "power": 0.58,
		"dmg": 19.0, "head_dmg": 44.0, "rate": 0.085,
		"mag_size": 28, "start_reserve": 112, "max_reserve": 224,
		"reload": 1.25, "pellets": 1, "spread": 0.022,
		"aim_fov": 49.0, "recoil": 0.52, "barrel_len": 0.50,
		"accent": Color(0.24, 0.50, 0.68), "auto": true
	},
	"akm": {
		"name": "AK-M", "price": 450, "power": 0.78,
		"dmg": 27.0, "head_dmg": 64.0, "rate": 0.125,
		"mag_size": 30, "start_reserve": 120, "max_reserve": 210,
		"reload": 1.35, "pellets": 1, "spread": 0.012,
		"aim_fov": 46.0, "recoil": 0.68, "barrel_len": 0.68,
		"accent": Color(0.62, 0.36, 0.18), "auto": true
	},
	"shotgun": {
		"name": "SHOTGUN", "price": 400, "power": 0.85,
		"dmg": 18.0, "head_dmg": 32.0, "rate": 0.65,
		"mag_size": 6, "start_reserve": 30, "max_reserve": 60,
		"reload": 1.55, "pellets": 6, "spread": 0.070,
		"aim_fov": 54.0, "recoil": 2.0, "barrel_len": 0.60,
		"accent": Color(0.76, 0.24, 0.20), "auto": false
	},
	"sniper": {
		"name": "SNIPER", "price": 650, "power": 1.0,
		"dmg": 95.0, "head_dmg": 180.0, "rate": 1.0,
		"mag_size": 5, "start_reserve": 20, "max_reserve": 45,
		"reload": 1.85, "pellets": 1, "spread": 0.001,
		"aim_fov": 21.0, "recoil": 2.3, "barrel_len": 0.96,
		"accent": Color(0.20, 0.54, 0.28), "auto": false
	}
}


class MinimapControl extends Control:
	var player_pos := Vector2.ZERO
	var cam_fwd := Vector2(0.0, -1.0)
	var cam_rgt := Vector2(1.0, 0.0)
	var enemy_positions: Array[Vector2] = []
	var loot_positions: Array[Vector2] = []
	var weapon_positions: Array[Vector2] = []
	var crate_positions: Array[Vector2] = []
	var building_rects: Array[Rect2] = []
	var interior_rects: Array[Rect2] = []
	var shop_pos := Vector2(0.0, 6.2)
	var stash_pos := Vector2(0.0, -6.2)
	var radar_range := 44.0

	func _to_radar(world_pt: Vector2, center: Vector2, scale_f: float) -> Vector2:
		var rel := world_pt - player_pos
		var ahead := rel.x * cam_fwd.x + rel.y * cam_fwd.y
		var side := rel.x * cam_rgt.x + rel.y * cam_rgt.y
		return center + Vector2(side, -ahead) * scale_f

	func _draw_world_rect(r: Rect2, center: Vector2, scale_f: float, col: Color) -> void:
		var p0 := _to_radar(Vector2(r.position.x, r.position.y), center, scale_f)
		var p1 := _to_radar(Vector2(r.position.x + r.size.x, r.position.y), center, scale_f)
		var p2 := _to_radar(Vector2(r.position.x + r.size.x, r.position.y + r.size.y), center, scale_f)
		var p3 := _to_radar(Vector2(r.position.x, r.position.y + r.size.y), center, scale_f)
		draw_colored_polygon(PackedVector2Array([p0, p1, p2, p3]), col)

	func _draw() -> void:
		var center := size * 0.5
		var half := minf(size.x, size.y) * 0.5
		var scale_f := (half - 6.0) / radar_range

		# Sleek GTA-style dark glass square base
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.10, 0.84))

		# Main crossroad strips
		_draw_world_rect(Rect2(-9.0, -58.0, 18.0, 116.0), center, scale_f, Color(0.14, 0.17, 0.22, 0.85))
		_draw_world_rect(Rect2(-58.0, -9.0, 116.0, 18.0), center, scale_f, Color(0.14, 0.17, 0.22, 0.85))

		# Solid buildings & walk-in garages (lighter tone so alleys pop out)
		for b in building_rects:
			_draw_world_rect(b, center, scale_f, Color(0.32, 0.38, 0.46, 0.85))
		for ir in interior_rects:
			_draw_world_rect(ir, center, scale_f, Color(0.22, 0.34, 0.42, 0.72))

		# Unopened crates (orange squares)
		for cp in crate_positions:
			var pt := _to_radar(cp, center, scale_f)
			if Rect2(Vector2(4, 4), size - Vector2(8, 8)).has_point(pt):
				draw_rect(Rect2(pt - Vector2(3, 3), Vector2(6, 6)), Color(0.96, 0.60, 0.18, 0.94))

		# Ground weapons (purple dots)
		for wp in weapon_positions:
			var pt := _to_radar(wp, center, scale_f)
			if Rect2(Vector2(4, 4), size - Vector2(8, 8)).has_point(pt):
				draw_circle(pt, 3.8, Color(0.88, 0.44, 1.0, 1.0))

		# Pickups (green dots)
		for lp in loot_positions:
			var pt := _to_radar(lp, center, scale_f)
			if Rect2(Vector2(4, 4), size - Vector2(8, 8)).has_point(pt):
				draw_circle(pt, 2.4, Color(0.32, 0.94, 0.54, 0.9))

		# Supply shop (cyan) & Safe Stash (gold, clamped to edge)
		var sh_pt := _to_radar(shop_pos, center, scale_f)
		if Rect2(Vector2(5, 5), size - Vector2(10, 10)).has_point(sh_pt):
			draw_circle(sh_pt, 4.2, Color(0.18, 0.92, 0.84, 0.96))

		var st_pt := _to_radar(stash_pos, center, scale_f)
		st_pt.x = clampf(st_pt.x, 8.0, size.x - 8.0)
		st_pt.y = clampf(st_pt.y, 8.0, size.y - 8.0)
		draw_rect(Rect2(st_pt - Vector2(4.2, 4.2), Vector2(8.4, 8.4)), Color(1.0, 0.84, 0.18, 1.0))

		# Enemies (red, clamped to square border)
		for ep in enemy_positions:
			var e_pt := _to_radar(ep, center, scale_f)
			var clamped := e_pt.x < 7.0 or e_pt.x > size.x - 7.0 or e_pt.y < 7.0 or e_pt.y > size.y - 7.0
			e_pt.x = clampf(e_pt.x, 7.0, size.x - 7.0)
			e_pt.y = clampf(e_pt.y, 7.0, size.y - 7.0)
			draw_circle(e_pt, 3.4 if clamped else 4.6, Color(1.0, 0.24, 0.22, 0.85 if clamped else 1.0))

		# Player arrow
		var tri := PackedVector2Array([
			center + Vector2(0, -7.5),
			center + Vector2(-5.2, 5.5),
			center + Vector2(0, 2.8),
			center + Vector2(5.2, 5.5)
		])
		draw_colored_polygon(tri, Color(0.28, 0.94, 1.0, 1.0))

		# Crisp GTA glass frame
		draw_rect(Rect2(Vector2(1, 1), size - Vector2(2, 2)), Color(0.84, 0.92, 1.0, 0.58), false, 2.0)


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

		var ptr := PackedVector2Array([
			Vector2(cx, h - 1.0),
			Vector2(cx - 5.0, h + 6.0),
			Vector2(cx + 5.0, h + 6.0)
		])
		draw_colored_polygon(ptr, Color(1.0, 0.85, 0.25, 0.95))


class VitalBarsControl extends Control:
	var hp_ratio := 1.0
	var armor_ratio := 0.0
	var hp_val := 100
	var armor_val := 0

	func _draw() -> void:
		var w := size.x
		var font := get_theme_default_font()

		# Slim armor bar (blue)
		var arm_rect := Rect2(0, 0, w, 9)
		draw_rect(arm_rect, Color(0.05, 0.07, 0.10, 0.78))
		if armor_ratio > 0.0:
			draw_rect(Rect2(1.5, 1.5, (w - 3.0) * clampf(armor_ratio, 0.0, 1.0), 6), Color(0.24, 0.68, 1.0, 0.96))
		draw_rect(arm_rect, Color(0.75, 0.90, 1.0, 0.32), false, 1.0)

		# Sleek HP bar (classic Free Fire style)
		var hp_rect := Rect2(0, 13, w, 19)
		draw_rect(hp_rect, Color(0.05, 0.07, 0.10, 0.84))
		var hp_col := Color(0.18, 0.84, 0.40, 0.96)
		if hp_ratio <= 0.25:
			hp_col = Color(0.94, 0.22, 0.22, 0.96)
		elif hp_ratio <= 0.50:
			hp_col = Color(0.96, 0.74, 0.14, 0.96)
		if hp_ratio > 0.0:
			draw_rect(Rect2(1.5, 14.5, (w - 3.0) * clampf(hp_ratio, 0.0, 1.0), 16), hp_col)
		draw_rect(hp_rect, Color(1, 1, 1, 0.36), false, 1.2)

		if font:
			draw_string(font, Vector2(0, 27), "HP %d / 100    •    ARMOR %d" % [hp_val, armor_val], HORIZONTAL_ALIGNMENT_CENTER, w, 12, Color.WHITE)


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


# Persistent Storage & Game State
var game_state := "TITLE" # TITLE, ARMORY, PLAYING, BAG, PAUSED, DEAD
var cam_sensitivity := 0.0042
var best_kills := 0
var bank_cash := 0
var unlocked_weapons: Array[String] = ["pistol"]
var armory_loadout: Array[String] = ["", "", "pistol"]
var armory_start_medkits := 1
var armory_start_armor := 0
var armory_selected_slot := 0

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

# Match Loadout & Inventory
var loadout_slots: Array = [null, null, null]
var current_slot := 2
var player_hp := MAX_HP
var player_armor := 0
var medkits := 1
var armor_plates := 0
var pocket_cash := 0
var kills := 0
var wanted_stars := 1

var is_reloading := false
var reload_timer := 0.0
var is_healing := false
var heal_timer := 0.0
var is_crouching := false
var auto_run_locked := false
var fire_cooldown := 0.0
var muzzle_timer := 0.0
var combat_stance_timer := 0.0
var damage_flash_alpha := 0.0
var hit_marker_timer := 0.0
var hit_is_headshot := false
var banner_timer := 0.0

# Smart Context Interaction
var interact_mode := ""
var interact_target: Dictionary = {}
var shop_world_pos := Vector3(0.0, 0.5, 6.2)
var stash_world_pos := Vector3(0.0, 0.5, -6.2)

# World Entities & Pools
var enemies: Array[Dictionary] = []
var dead_enemies: Array[Dictionary] = []
var pickups: Array[Dictionary] = []
var ground_weapons: Array[Dictionary] = []
var search_crates: Array[Dictionary] = []
var tracer_pool: Array[Dictionary] = []
var tracer_cursor := 0
var floating_texts: Array[Dictionary] = []
var building_rects: Array[Rect2] = []
var interior_rects: Array[Rect2] = []
var spawn_points: Array[Vector3] = [
	Vector3(-28.0, 1.0, 0.0),
	Vector3(28.0, 1.0, 0.0),
	Vector3(0.0, 1.0, -30.0),
	Vector3(0.0, 1.0, 32.0),
	Vector3(-27.5, 1.0, -27.5),
	Vector3(27.5, 1.0, 27.5),
	Vector3(-27.5, 1.0, 27.5),
	Vector3(27.5, 1.0, -27.5),
	Vector3(-50.0, 1.0, -18.0),
	Vector3(50.0, 1.0, 18.0)
]
var respawn_enemy_timers: Array[float] = []

# Shared Materials
var mat_tier_bodies: Array[StandardMaterial3D] = []
var mat_enemy_head: StandardMaterial3D
var mat_enemy_dark: StandardMaterial3D
var mat_enemy_flash: StandardMaterial3D
var mat_hp_bg: StandardMaterial3D
var mat_hp_fill: StandardMaterial3D
var mat_tracer_player: StandardMaterial3D
var mat_tracer_enemy: StandardMaterial3D
var mat_loot_med: StandardMaterial3D
var mat_loot_arm: StandardMaterial3D
var mat_loot_ammo: StandardMaterial3D
var mat_loot_cash: StandardMaterial3D
var mat_crate_closed: StandardMaterial3D
var mat_crate_opened: StandardMaterial3D
var mat_crate_trim: StandardMaterial3D
var mat_wpn_glow: StandardMaterial3D
var mat_gun_metal: StandardMaterial3D

# Audio
var sfx_players: Array[AudioStreamPlayer] = []
var sfx_idx := 0
var sfx_pistol: AudioStreamWAV
var sfx_smg: AudioStreamWAV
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

var stats_pill: Panel
var stars_label: Label
var cash_kills_label: Label
var fps_label: Label
var feedback_label: Label
var banner_label: Label
var action_bar_bg: Panel
var action_bar_fill: ColorRect
var action_bar_lbl: Label

var pause_btn: Panel
var joy_base: Panel
var joy_knob: Panel
var sprint_btn: Panel
var sprint_lbl: Label
var bag_btn: Panel
var bag_btn_lbl: Label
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
var wpn_slot_names: Array[Label] = []
var wpn_slot_ammos: Array[Label] = []
var wpn_slot_bars: Array[ColorRect] = []

# Title Overlay
var title_overlay: Panel
var title_stats_lbl: Label
var title_loadout_lbl: Label
var title_play_btn: Panel
var title_armory_btn: Panel

# Armory Overlay
var armory_overlay: Panel
var armory_bank_lbl: Label
var armory_hint_lbl: Label
var armory_back_btn: Panel
var armory_slot_btns: Array[Panel] = []
var armory_slot_lbls: Array[Label] = []
var armory_clear_btn: Panel
var armory_wpn_btns: Array[Panel] = []
var armory_wpn_titles: Array[Label] = []
var armory_wpn_tags: Array[Label] = []
var armory_med_btn: Panel
var armory_med_lbl: Label
var armory_arm_btn: Panel
var armory_arm_lbl: Label

# Bag Overlay
var bag_overlay: Panel
var bag_title_lbl: Label
var bag_cash_lbl: Label
var bag_close_btn: Panel
var bag_slot_lbls: Array[Label] = []
var bag_drop_btns: Array[Panel] = []
var bag_swap_btn: Panel
var bag_med_lbl: Label
var bag_use_med_btn: Panel
var bag_plate_lbl: Label
var bag_use_plate_btn: Panel

# Pause Overlay
var pause_overlay: Panel
var sens_val_lbl: Label
var sens_minus_btn: Panel
var sens_plus_btn: Panel
var resume_btn: Panel
var pause_armory_btn: Panel
var restart_btn: Panel

# Dead Overlay
var dead_overlay: Panel
var dead_stats_lbl: Label
var respawn_btn: Panel
var dead_armory_btn: Panel

# Touch Tracking
var joy_center := Vector2.ZERO
var joy_radius := 74.0
var joy_vec := Vector2.ZERO
var joy_touch_index := -1
var cam_touch_index := -1
var jump_touch_index := -1
var fire_touch_index := -1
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

	_init_audio()
	_init_shared_materials()
	_init_tracer_pool()
	_build_environment()
	_build_city()
	_build_player()
	_build_ui()
	_prepare_match_world()
	_set_game_state("TITLE")

	get_viewport().size_changed.connect(_layout_ui)
	_layout_ui.call_deferred()


func _load_save() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		best_kills = int(cfg.get_value("stats", "best_kills", 0))
		bank_cash = int(cfg.get_value("storage", "bank_cash", 0))
		armory_start_medkits = clampi(int(cfg.get_value("storage", "start_medkits", 1)), 1, 5)
		armory_start_armor = clampi(int(cfg.get_value("storage", "start_armor", 0)), 0, 100)
		cam_sensitivity = clampf(float(cfg.get_value("settings", "sensitivity", 0.0042)), 0.0018, 0.0090)

		var raw_unlocked = cfg.get_value("storage", "unlocked", ["pistol"])
		unlocked_weapons.clear()
		if raw_unlocked is Array:
			for item in raw_unlocked:
				var s := String(item)
				if WEAPON_DB.has(s) and not unlocked_weapons.has(s):
					unlocked_weapons.append(s)
		if not unlocked_weapons.has("pistol"):
			unlocked_weapons.append("pistol")

		var s0 := String(cfg.get_value("storage", "slot0", ""))
		var s1 := String(cfg.get_value("storage", "slot1", ""))
		armory_loadout[0] = s0 if unlocked_weapons.has(s0) else ""
		armory_loadout[1] = s1 if unlocked_weapons.has(s1) and s1 != armory_loadout[0] else ""
		armory_loadout[2] = "pistol"


func _write_save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("stats", "best_kills", best_kills)
	cfg.set_value("storage", "bank_cash", bank_cash)
	cfg.set_value("storage", "start_medkits", armory_start_medkits)
	cfg.set_value("storage", "start_armor", armory_start_armor)
	cfg.set_value("storage", "unlocked", unlocked_weapons)
	cfg.set_value("storage", "slot0", armory_loadout[0])
	cfg.set_value("storage", "slot1", armory_loadout[1])
	cfg.set_value("settings", "sensitivity", cam_sensitivity)
	cfg.save(SAVE_PATH)


func _create_weapon_instance(w_id: String) -> Dictionary:
	var spec: Dictionary = WEAPON_DB[w_id]
	return {
		"id": w_id,
		"mag": int(spec["mag_size"]),
		"reserve": int(spec["start_reserve"])
	}


func _get_active_weapon() -> Dictionary:
	if loadout_slots[current_slot] != null:
		return loadout_slots[current_slot]
	current_slot = 2
	return loadout_slots[2]


func _gen_sfx(duration: float, mode: String) -> AudioStreamWAV:
	var rate := 16000
	var count := int(duration * rate)
	var data := PackedByteArray()
	data.resize(count)

	for i in range(count):
		var t := float(i) / float(rate)
		var env := pow(maxf(0.0, 1.0 - t / duration), 2.1)
		var sample := 0.0

		if mode == "pistol":
			sample = (randf_range(-1.0, 1.0) * 0.55 + sin(TAU * (260.0 - 150.0 * (t / duration)) * t) * 0.55) * env * 0.65
		elif mode == "smg":
			sample = (randf_range(-1.0, 1.0) * 0.58 + sin(TAU * (210.0 - 120.0 * (t / duration)) * t) * 0.45) * env * 0.62
		elif mode == "rifle":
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
			var freq := 680.0 if t < duration * 0.45 else 1040.0
			sample = sin(TAU * freq * t) * env * 0.58

		var b := int(clampf(sample, -1.0, 1.0) * 127.0)
		data[i] = b & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = rate
	wav.stereo = false
	wav.data = data
	return wav


func _init_audio() -> void:
	sfx_pistol = _gen_sfx(0.09, "pistol")
	sfx_smg = _gen_sfx(0.08, "smg")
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
		_make_mat(Color(0.68, 0.14, 0.14), 0.78),
		_make_mat(Color(0.76, 0.36, 0.10), 0.72),
		_make_mat(Color(0.10, 0.22, 0.48), 0.65)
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

	mat_tracer_player = _make_mat(Color(1.0, 0.90, 0.35), 0.1)
	mat_tracer_player.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_tracer_enemy = _make_mat(Color(1.0, 0.25, 0.20), 0.1)
	mat_tracer_enemy.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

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

	mat_crate_closed = _make_mat(Color(0.32, 0.38, 0.24), 0.85)
	mat_crate_opened = _make_mat(Color(0.22, 0.22, 0.24), 0.95)
	mat_crate_trim = _make_mat(Color(0.96, 0.64, 0.16), 0.40)
	mat_crate_trim.emission_enabled = true
	mat_crate_trim.emission = Color(0.55, 0.34, 0.05)

	mat_wpn_glow = _make_mat(Color(0.84, 0.38, 1.0), 0.20)
	mat_wpn_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_gun_metal = _make_mat(Color(0.12, 0.13, 0.15), 0.45)


func _init_tracer_pool() -> void:
	var shared_box := BoxMesh.new()
	shared_box.size = Vector3(0.042, 0.042, 1.0)
	for i in range(TRACER_POOL_SIZE):
		var mi := MeshInstance3D.new()
		mi.mesh = shared_box
		mi.material_override = mat_tracer_player
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		tracer_pool.append({"node": mi, "ttl": 0.0, "active": false})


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
	env.ambient_light_energy = 0.28
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.84
	env.fog_enabled = true
	env.fog_light_color = Color(0.64, 0.71, 0.78)
	env.fog_density = 0.0026
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -35.0, 0.0)
	sun.light_energy = 0.68
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 62.0
	add_child(sun)


func _build_walkin_garage(parent: Node3D, cx: float, cz: float, qx: float, qz: float, wall_mat: Material, roof_mat: Material, floor_mat: Material, sign_mat: Material) -> void:
	# 10x10 walk-in building with TWO 4.2m wide open doorways (street -> inside -> alley)
	var h := 5.0
	var hy := h * 0.5
	var t := 0.6

	# Visual interior floor
	_add_box(parent, Vector3(cx, 0.05, cz), Vector3(9.6, 0.06, 9.6), floor_mat, false)

	# Solid wall 1 (facing Z main road)
	_add_box(parent, Vector3(cx, hy, cz - qz * 4.7), Vector3(10.0, h, t), wall_mat, true)
	# Solid wall 2 (facing outer X alley)
	_add_box(parent, Vector3(cx + qx * 4.7, hy, cz), Vector3(t, h, 10.0), wall_mat, true)

	# Doorway wall 3 (facing main road X: wide 4.2m entrance)
	var wx := cx - qx * 4.7
	_add_box(parent, Vector3(wx, hy, cz - 3.55), Vector3(t, h, 2.9), wall_mat, true)
	_add_box(parent, Vector3(wx, hy, cz + 3.55), Vector3(t, h, 2.9), wall_mat, true)
	_add_box(parent, Vector3(wx, 4.15, cz), Vector3(t, 1.7, 4.2), wall_mat, true)
	_add_box(parent, Vector3(wx - qx * 0.35, 3.55, cz), Vector3(0.14, 0.24, 3.2), sign_mat, false)

	# Doorway wall 4 (facing inner alley Z: wide 4.2m exit into the alley)
	var wz := cz + qz * 4.7
	_add_box(parent, Vector3(cx - 3.55, hy, wz), Vector3(2.9, h, t), wall_mat, true)
	_add_box(parent, Vector3(cx + 3.55, hy, wz), Vector3(2.9, h, t), wall_mat, true)
	_add_box(parent, Vector3(cx, 4.15, wz), Vector3(4.2, 1.7, t), wall_mat, true)
	_add_box(parent, Vector3(cx, 3.55, wz + qz * 0.35), Vector3(3.2, 0.24, 0.14), sign_mat, false)

	# Roof
	_add_box(parent, Vector3(cx, h + 0.2, cz), Vector3(10.4, 0.4, 10.4), roof_mat, true)
	interior_rects.append(Rect2(cx - 5.0, cz - 5.0, 10.0, 10.0))


func _build_city() -> void:
	var city := Node3D.new()
	city.name = "City"
	add_child(city)

	var mat_asphalt := _make_mat(Color(0.16, 0.17, 0.19), 0.96)
	var mat_sidewalk := _make_mat(Color(0.40, 0.38, 0.35), 0.96)
	var mat_alley_floor := _make_mat(Color(0.28, 0.28, 0.29), 0.95)
	var mat_stripe := _make_mat(Color(0.74, 0.73, 0.66), 0.90)
	var mat_ochre := _make_mat(Color(0.64, 0.41, 0.24), 0.92)
	var mat_cream := _make_mat(Color(0.64, 0.58, 0.48), 0.92)
	var mat_terra := _make_mat(Color(0.58, 0.25, 0.18), 0.92)
	var mat_stone := _make_mat(Color(0.56, 0.56, 0.54), 0.92)
	var mat_roof := _make_mat(Color(0.28, 0.27, 0.26), 0.95)
	var mat_crate := _make_mat(Color(0.44, 0.29, 0.15), 0.92)
	var mat_trunk := _make_mat(Color(0.32, 0.21, 0.12), 0.96)
	var mat_leaf := _make_mat(Color(0.16, 0.40, 0.18), 0.90)
	var mat_water := _make_mat(Color(0.12, 0.46, 0.64), 0.30)

	var mat_door_sign := _make_mat(Color(0.24, 0.86, 0.96), 0.2)
	mat_door_sign.emission_enabled = true
	mat_door_sign.emission = Color(0.12, 0.55, 0.68)

	var mat_shop := _make_mat(Color(0.14, 0.78, 0.68), 0.30)
	mat_shop.emission_enabled = true
	mat_shop.emission = Color(0.08, 0.46, 0.40)

	var mat_stash := _make_mat(Color(0.98, 0.78, 0.16), 0.25)
	mat_stash.emission_enabled = true
	mat_stash.emission = Color(0.62, 0.48, 0.06)

	# Continuous smooth ground plane (no snagging edges anywhere!)
	_add_box(city, Vector3(0, -0.5, 0), Vector3(120, 1, 120), mat_asphalt, true)

	# Road markings
	for i in range(-50, 55, 10):
		if abs(i) > 10:
			_add_box(city, Vector3(0, 0.02, i), Vector3(0.45, 0.03, 4.5), mat_stripe, false)
			_add_box(city, Vector3(i, 0.02, 0), Vector3(4.5, 0.03, 0.45), mat_stripe, false)

	# Central Plaza (smooth walk-on platform + fountain)
	_add_box(city, Vector3(0, 0.03, 0), Vector3(12, 0.06, 12), mat_sidewalk, false)
	_add_box(city, Vector3(0, 0.42, 0), Vector3(6.8, 0.84, 6.8), mat_cream, true)
	_add_box(city, Vector3(0, 0.86, 0), Vector3(5.6, 0.06, 5.6), mat_water, false)
	_add_box(city, Vector3(0, 1.8, 0), Vector3(1.5, 2.4, 1.5), mat_ochre, true)

	# South Plaza: Cyan Supply Shop
	_add_box(city, Vector3(shop_world_pos.x, 0.65, shop_world_pos.z), Vector3(1.6, 1.1, 1.0), mat_roof, true)
	_add_box(city, Vector3(shop_world_pos.x, 1.35, shop_world_pos.z), Vector3(1.2, 0.24, 0.75), mat_shop, false)

	# North Plaza: Gold Safe Stash Vault
	_add_box(city, Vector3(stash_world_pos.x, 0.75, stash_world_pos.z), Vector3(1.8, 1.3, 1.1), mat_roof, true)
	_add_box(city, Vector3(stash_world_pos.x, 1.55, stash_world_pos.z), Vector3(1.4, 0.28, 0.85), mat_stash, false)

	var block_mats := [mat_ochre, mat_cream, mat_terra, mat_stone]
	var quadrants := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]

	for q_idx in range(quadrants.size()):
		var q: Vector2 = quadrants[q_idx]

		# Visual-only sidewalk base (zero collision edge so you run smoothly into every alley!)
		_add_box(city, Vector3(q.x * 33.5, 0.025, q.y * 33.5), Vector3(49, 0.05, 49), mat_sidewalk, false)

		# Darker alley lanes visually guiding the player between buildings
		_add_box(city, Vector3(q.x * 33.5, 0.032, q.y * 28.0), Vector3(47, 0.03, 7.5), mat_alley_floor, false)
		_add_box(city, Vector3(q.x * 28.0, 0.032, q.y * 33.5), Vector3(7.5, 0.03, 47), mat_alley_floor, false)

		# 1) Corner Walk-In Shop/Garage with 2 open doors (street <-> alley)
		_build_walkin_garage(
			city,
			q.x * 18.0, q.y * 18.0,
			q.x, q.y,
			block_mats[q_idx], mat_roof, mat_alley_floor, mat_door_sign
		)

		# 2) Solid mid-block buildings separated by wide 10m open alleys
		var b_specs := [
			[Vector3(q.x * 39.0, 0, q.y * 18.0), Vector3(12, 8.5 + q_idx * 1.4, 10), block_mats[(q_idx + 1) % 4]],
			[Vector3(q.x * 18.0, 0, q.y * 39.0), Vector3(10, 11.0, 12), block_mats[(q_idx + 2) % 4]]
		]
		for spec in b_specs:
			var b_pos: Vector3 = spec[0]
			var b_size: Vector3 = spec[1]
			var b_mat: Material = spec[2]
			_add_box(city, Vector3(b_pos.x, b_size.y * 0.5, b_pos.z), b_size, b_mat, true)
			_add_box(city, Vector3(b_pos.x, b_size.y + 0.25, b_pos.z), Vector3(b_size.x + 0.4, 0.5, b_size.z + 0.4), mat_roof, false)
			building_rects.append(Rect2(b_pos.x - b_size.x * 0.5, b_pos.z - b_size.z * 0.5, b_size.x, b_size.z))

		# Tactical street & courtyard cover crates (plenty of room to walk around)
		_add_box(city, Vector3(q.x * 10.6, 0.60, q.y * 11.2), Vector3(1.6, 1.2, 1.6), mat_crate, true)
		_add_box(city, Vector3(q.x * 35.0, 0.55, q.y * 37.0), Vector3(2.2, 1.1, 1.4), mat_crate, true)

		# Courtyard tree
		var tx: float = q.x * 34.0
		var tz: float = q.y * 45.0
		_add_box(city, Vector3(tx, 2.2, tz), Vector3(0.65, 4.4, 0.65), mat_trunk, true)
		_add_box(city, Vector3(tx, 4.7, tz), Vector3(3.4, 1.4, 3.4), mat_leaf, false)
		_add_box(city, Vector3(tx, 5.6, tz), Vector3(2.2, 1.0, 2.2), mat_leaf, false)

	# Perimeter walls
	_add_box(city, Vector3(0, 2.0, -59), Vector3(120, 4, 2), mat_cream, true)
	_add_box(city, Vector3(0, 2.0, 59), Vector3(120, 4, 2), mat_cream, true)
	_add_box(city, Vector3(-59, 2.0, 0), Vector3(2, 4, 120), mat_cream, true)
	_add_box(city, Vector3(59, 2.0, 0), Vector3(2, 4, 120), mat_cream, true)


func _build_player() -> void:
	player = CharacterBody3D.new()
	player.name = "Player"
	player.position = Vector3(0.0, 0.5, 14.0)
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

	gun_barrel = _add_box(gun_root, Vector3(0, 0.04, -0.20), Vector3(0.08, 0.10, 0.40), mat_gun_metal, false) as MeshInstance3D
	gun_accent = _add_box(gun_root, Vector3(0, 0.03, -0.02), Vector3(0.09, 0.10, 0.20), _make_mat(Color(0.45, 0.48, 0.52), 0.75), false) as MeshInstance3D
	_add_box(gun_root, Vector3(0, -0.06, -0.06), Vector3(0.06, 0.15, 0.08), mat_gun_metal, false)

	muzzle_point = Node3D.new()
	muzzle_point.position = Vector3(0, 0.04, -0.45)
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
	spring_arm.spring_length = 4.35
	spring_arm.margin = 0.25
	spring_arm.collision_mask = 1
	spring_arm.add_excluded_object(player.get_rid())
	cam_pitch_node.add_child(spring_arm)

	cam = Camera3D.new()
	cam.fov = 66.0
	cam.current = true
	spring_arm.add_child(cam)


func _apply_weapon_visuals() -> void:
	var w := _get_active_weapon()
	var spec: Dictionary = WEAPON_DB[String(w["id"])]
	var blen := float(spec["barrel_len"])
	var bmesh := gun_barrel.mesh as BoxMesh
	if bmesh:
		bmesh.size = Vector3(0.085, 0.105, blen)
	gun_barrel.position = Vector3(0.0, 0.04, -blen * 0.42)
	muzzle_point.position = Vector3(0.0, 0.04, -blen * 0.92 - 0.05)
	var acc_mat := gun_accent.material_override as StandardMaterial3D
	if acc_mat:
		acc_mat.albedo_color = spec["accent"]


func _select_slot(idx: int) -> void:
	if idx < 0 or idx > 2:
		return
	if loadout_slots[idx] == null:
		_show_banner("EMPTY SLOT - SEARCH GARAGES & ALLEYS")
		return
	if idx == current_slot:
		return
	is_reloading = false
	reload_timer = 0.0
	is_aiming = false
	_set_panel_bg(aim_btn, Color(0.08, 0.11, 0.16, 0.62))
	current_slot = idx
	_apply_weapon_visuals()
	_play_sfx(sfx_reload, -8.0)
	_update_hud()


func _set_auto_run(active: bool) -> void:
	auto_run_locked = active
	if auto_run_locked:
		is_aiming = false
		is_crouching = false
		_set_panel_bg(aim_btn, Color(0.08, 0.11, 0.16, 0.62))
		_set_panel_bg(crouch_btn, Color(0.08, 0.11, 0.16, 0.58))
		_set_panel_bg(sprint_btn, Color(0.95, 0.62, 0.10, 0.90), Color(1.0, 0.92, 0.55, 1.0))
		sprint_lbl.text = "RUN ON"
	else:
		_set_panel_bg(sprint_btn, Color(0.08, 0.11, 0.16, 0.62), Color(1, 1, 1, 0.45))
		sprint_lbl.text = "RUN >>"


func _spawn_ground_weapon(pos: Vector3, w_data: Dictionary) -> void:
	var w_id := String(w_data["id"])
	var spec: Dictionary = WEAPON_DB[w_id]
	var root := Node3D.new()
	root.position = Vector3(pos.x, 0.52, pos.z)
	add_child(root)

	var blen := float(spec["barrel_len"]) * 1.25
	_add_box(root, Vector3(0, 0.08, 0), Vector3(0.14, 0.16, blen), mat_gun_metal, false)
	_add_box(root, Vector3(0, 0.06, 0.12), Vector3(0.16, 0.15, 0.28), _make_mat(spec["accent"], 0.6), false)
	_add_box(root, Vector3(0, -0.22, 0), Vector3(0.65, 0.05, 0.65), mat_wpn_glow, false)

	ground_weapons.append({
		"node": root,
		"weapon": w_data,
		"base_y": 0.52,
		"t": randf() * TAU
	})


func _spawn_search_crate(pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = Vector3(pos.x, 0.05, pos.z)
	add_child(root)

	var body := _add_box(root, Vector3(0, 0.42, 0), Vector3(1.15, 0.84, 0.85), mat_crate_closed, true) as StaticBody3D
	var body_mesh := body.get_child(1) as MeshInstance3D
	var trim := _add_box(root, Vector3(0, 0.86, 0), Vector3(1.20, 0.10, 0.90), mat_crate_trim, false) as MeshInstance3D

	search_crates.append({
		"node": root,
		"body_mesh": body_mesh,
		"trim": trim,
		"pos": Vector3(pos.x, 0.55, pos.z),
		"opened": false
	})


func _spawn_city_loot_and_crates() -> void:
	var quadrants := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]

	# 8 Searchable Crates: 4 inside the Walk-In Garages + 4 in Outer Courtyards
	for q in quadrants:
		_spawn_search_crate(Vector3(q.x * 20.4, 0.05, q.y * 15.6))
		_spawn_search_crate(Vector3(q.x * 41.0, 0.05, q.y * 41.0))

	# 12 Random Ground Spots across open alleys & rooms (RNG: weapon, loot, or EMPTY!)
	var ground_spots: Array[Vector3] = []
	for q in quadrants:
		ground_spots.append(Vector3(q.x * 16.2, 0.05, q.y * 19.8)) # Inside walk-in garage
		ground_spots.append(Vector3(q.x * 27.5, 0.05, q.y * 18.0)) # North-South alley
		ground_spots.append(Vector3(q.x * 18.0, 0.05, q.y * 27.5)) # East-West alley

	var guaranteed_weapons := 0
	for spot in ground_spots:
		var roll := randf()
		if roll < 0.34:
			continue
		elif roll < 0.68:
			var w_id := PRIMARY_IDS[randi_range(0, PRIMARY_IDS.size() - 1)]
			_spawn_ground_weapon(spot, _create_weapon_instance(w_id))
			guaranteed_weapons += 1
		else:
			_spawn_loot(spot)

	if guaranteed_weapons < 2:
		for k in range(2 - guaranteed_weapons):
			var sp := ground_spots[randi_range(0, ground_spots.size() - 1)]
			var w_id := PRIMARY_IDS[randi_range(0, PRIMARY_IDS.size() - 1)]
			_spawn_ground_weapon(sp, _create_weapon_instance(w_id))


func _prepare_match_world() -> void:
	for e in enemies:
		(e["body"] as CharacterBody3D).queue_free()
	enemies.clear()
	for d in dead_enemies:
		(d["body"] as Node).queue_free()
	dead_enemies.clear()
	for pk in pickups:
		(pk["node"] as Node).queue_free()
	pickups.clear()
	for gw in ground_weapons:
		(gw["node"] as Node).queue_free()
	ground_weapons.clear()
	for cr in search_crates:
		(cr["node"] as Node).queue_free()
	search_crates.clear()
	respawn_enemy_timers.clear()

	loadout_slots = [null, null, _create_weapon_instance("pistol")]
	if armory_loadout[0] != "" and WEAPON_DB.has(armory_loadout[0]):
		loadout_slots[0] = _create_weapon_instance(armory_loadout[0])
	if armory_loadout[1] != "" and WEAPON_DB.has(armory_loadout[1]):
		loadout_slots[1] = _create_weapon_instance(armory_loadout[1])

	current_slot = 0 if loadout_slots[0] != null else (1 if loadout_slots[1] != null else 2)
	_apply_weapon_visuals()

	player_hp = MAX_HP
	player_armor = armory_start_armor
	medkits = armory_start_medkits
	armor_plates = 0
	pocket_cash = 0
	kills = 0
	wanted_stars = 1
	is_reloading = false
	is_healing = false
	is_aiming = false
	is_crouching = false
	_set_auto_run(false)
	visuals.visible = true
	scope_ctrl.visible = false
	player.position = Vector3(0.0, 0.5, 14.0)
	player.velocity = Vector3.ZERO
	_set_panel_bg(aim_btn, Color(0.08, 0.11, 0.16, 0.62))
	_set_panel_bg(crouch_btn, Color(0.08, 0.11, 0.16, 0.58))

	_spawn_city_loot_and_crates()
	_spawn_target_enemies()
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
	best_pos += Vector3(randf_range(-2.0, 2.0), 0.0, randf_range(-2.0, 2.0))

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
	if roll < 0.28:
		kind = "medkit"
		mat = mat_loot_med
	elif roll < 0.54:
		kind = "plate"
		mat = mat_loot_arm
	elif roll < 0.78:
		kind = "ammo"
		mat = mat_loot_ammo
	else:
		kind = "cash"
		mat = mat_loot_cash

	var root := Node3D.new()
	root.position = Vector3(pos.x, 0.45, pos.z)
	add_child(root)
	_add_box(root, Vector3.ZERO, Vector3(0.44, 0.32, 0.44), mat, false)
	pickups.append({"node": root, "kind": kind, "base_y": 0.45, "t": randf() * TAU, "ttl": 45.0})


func _spawn_floating_text(world_pos: Vector3, text_str: String, col: Color, font_sz := 20) -> void:
	if floating_texts.size() >= 12:
		var old_lbl: Label = floating_texts[0]["label"]
		old_lbl.queue_free()
		floating_texts.remove_at(0)
	var lbl := _make_hud_label(text_str, font_sz, col)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.size = Vector2(180, 32)
	hud_layer_root.add_child(lbl)
	floating_texts.append({"label": lbl, "world_pos": world_pos, "ttl": 0.75, "max_ttl": 0.75})


func _show_banner(msg: String) -> void:
	banner_label.text = msg
	banner_timer = 2.2


func _bag_used() -> int:
	return medkits + armor_plates


func _make_circle_panel(sz: Vector2, bg: Color, border_col: Color, text_str := "", font_sz := 17) -> Panel:
	var p := Panel.new()
	p.size = sz
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.layout_direction = Control.LAYOUT_DIRECTION_LTR
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border_col
	sb.set_border_width_all(2)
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
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lbl


func _make_button_panel(sz: Vector2, bg: Color, text_str: String, font_sz := 17, border_col := Color(1, 1, 1, 0.40), radius := 10) -> Panel:
	var p := _make_rect_panel(sz, bg, radius, border_col)
	var lbl := _make_hud_label(text_str, font_sz)
	lbl.name = "Lbl"
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.size = sz
	p.add_child(lbl)
	return p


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

	scope_ctrl = ScopeControl.new()
	scope_ctrl.set_anchors_preset(Control.PRESET_FULL_RECT)
	scope_ctrl.visible = false
	scope_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer_root.add_child(scope_ctrl)

	damage_overlay = ColorRect.new()
	damage_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	damage_overlay.color = Color(0.85, 0.08, 0.08, 0.0)
	damage_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer_root.add_child(damage_overlay)

	dmg_arc = DamageArcControl.new()
	dmg_arc.size = Vector2(220, 220)
	dmg_arc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer_root.add_child(dmg_arc)

	# --- TOP-LEFT: Square GTA Minimap + Clean Stats Strip ---
	minimap = MinimapControl.new()
	minimap.size = Vector2(132, 132)
	minimap.clip_contents = true
	minimap.building_rects = building_rects
	minimap.interior_rects = interior_rects
	minimap.shop_pos = Vector2(shop_world_pos.x, shop_world_pos.z)
	minimap.stash_pos = Vector2(stash_world_pos.x, stash_world_pos.z)
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer_root.add_child(minimap)

	stats_pill = _make_rect_panel(Vector2(174, 48), Color(0.05, 0.07, 0.11, 0.74), 8, Color(1, 1, 1, 0.22))
	hud_layer_root.add_child(stats_pill)

	stars_label = _make_hud_label("★ ☆ ☆ ☆ ☆", 16, Color(1.0, 0.86, 0.22))
	stars_label.position = Vector2(10, 3)
	stars_label.size = Vector2(154, 22)
	stats_pill.add_child(stars_label)

	cash_kills_label = _make_hud_label("$0   •   0 KILLS", 14, Color(0.66, 0.98, 0.76))
	cash_kills_label.position = Vector2(10, 24)
	cash_kills_label.size = Vector2(154, 20)
	stats_pill.add_child(cash_kills_label)

	# --- TOP-CENTER: PUBG Compass + Clean Space Below for Notifications ---
	compass = CompassControl.new()
	compass.size = Vector2(300, 26)
	compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer_root.add_child(compass)

	banner_label = _make_hud_label("", 19, Color(1.0, 0.90, 0.34))
	banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_label.size = Vector2(520, 30)
	hud_layer_root.add_child(banner_label)

	# --- TOP-RIGHT: FPS + Pause + Classic Free Fire Weapon Cards ---
	fps_label = _make_hud_label("v0.6 | -- FPS", 15, Color(0.86, 0.92, 0.98))
	fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	fps_label.size = Vector2(132, 24)
	hud_layer_root.add_child(fps_label)

	pause_btn = _make_button_panel(Vector2(44, 40), Color(0.06, 0.08, 0.12, 0.76), "||", 17, Color(1, 1, 1, 0.36), 8)
	hud_layer_root.add_child(pause_btn)

	for i in range(3):
		var card := _make_rect_panel(Vector2(184, 48), Color(0.05, 0.08, 0.12, 0.74), 8, Color(1, 1, 1, 0.24))
		hud_layer_root.add_child(card)

		var bar := ColorRect.new()
		bar.position = Vector2(0, 6)
		bar.size = Vector2(4, 36)
		bar.color = Color(1, 1, 1, 0.20)
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(bar)
		wpn_slot_bars.append(bar)

		var n_lbl := _make_hud_label("EMPTY", 15, Color(0.95, 0.97, 1.0))
		n_lbl.position = Vector2(12, 4)
		n_lbl.size = Vector2(110, 22)
		card.add_child(n_lbl)
		wpn_slot_names.append(n_lbl)

		var a_lbl := _make_hud_label("-- / --", 14, Color(1.0, 0.90, 0.52))
		a_lbl.position = Vector2(12, 24)
		a_lbl.size = Vector2(160, 20)
		card.add_child(a_lbl)
		wpn_slot_ammos.append(a_lbl)

		var idx_lbl := _make_hud_label(str(i + 1), 13, Color(0.65, 0.72, 0.80))
		idx_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		idx_lbl.position = Vector2(146, 5)
		idx_lbl.size = Vector2(28, 18)
		card.add_child(idx_lbl)

		wpn_slots.append(card)

	# --- CENTER: Crosshair, Headshot Feedback, Channel Bar ---
	crosshair_root = Control.new()
	crosshair_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer_root.add_child(crosshair_root)
	var parts_specs := [
		[Vector2(-2, -14), Vector2(4, 8)],
		[Vector2(-2, 6), Vector2(4, 8)],
		[Vector2(-14, -2), Vector2(8, 4)],
		[Vector2(6, -2), Vector2(8, 4)],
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
	feedback_label.size = Vector2(260, 32)
	hud_layer_root.add_child(feedback_label)

	action_bar_bg = _make_rect_panel(Vector2(204, 22), Color(0.05, 0.07, 0.10, 0.84), 6, Color(1, 1, 1, 0.32))
	action_bar_bg.visible = false
	hud_layer_root.add_child(action_bar_bg)
	action_bar_fill = ColorRect.new()
	action_bar_fill.position = Vector2(3, 3)
	action_bar_fill.size = Vector2(198, 16)
	action_bar_fill.color = Color(0.95, 0.72, 0.15, 0.95)
	action_bar_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	action_bar_bg.add_child(action_bar_fill)
	action_bar_lbl = _make_hud_label("RELOADING", 12)
	action_bar_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action_bar_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	action_bar_lbl.size = Vector2(204, 22)
	action_bar_bg.add_child(action_bar_lbl)

	# --- BOTTOM-CENTER: Slim Vital Bars + Smart Interact Button ---
	vital_bars = VitalBarsControl.new()
	vital_bars.size = Vector2(310, 34)
	vital_bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_layer_root.add_child(vital_bars)

	interact_btn = _make_button_panel(Vector2(260, 48), Color(0.08, 0.56, 0.44, 0.92), "INTERACT", 16, Color(0.75, 1.0, 0.88, 0.95), 10)
	interact_btn.visible = false
	interact_lbl = interact_btn.get_node("Lbl") as Label
	hud_layer_root.add_child(interact_btn)

	# --- LEFT SIDE: Joystick + RUN>> Lock + Compact Medkit & BAG (NO Left Fire!) ---
	joy_base = _make_circle_panel(Vector2(158, 158), Color(0.06, 0.08, 0.12, 0.34), Color(1, 1, 1, 0.40))
	hud_layer_root.add_child(joy_base)
	joy_knob = _make_circle_panel(Vector2(64, 64), Color(1, 1, 1, 0.52), Color(1, 1, 1, 0.88))
	hud_layer_root.add_child(joy_knob)

	sprint_btn = _make_button_panel(Vector2(96, 42), Color(0.08, 0.11, 0.16, 0.62), "RUN >>", 15, Color(1, 1, 1, 0.45), 20)
	sprint_lbl = sprint_btn.get_node("Lbl") as Label
	hud_layer_root.add_child(sprint_btn)

	bag_btn = _make_circle_panel(Vector2(70, 70), Color(0.08, 0.12, 0.18, 0.64), Color(0.65, 0.88, 1.0, 0.72), "BAG\n1/10", 13)
	bag_btn_lbl = bag_btn.get_node("Lbl") as Label
	hud_layer_root.add_child(bag_btn)

	medkit_btn = _make_circle_panel(Vector2(70, 70), Color(0.10, 0.46, 0.24, 0.68), Color(0.65, 1.0, 0.75, 0.82), "+HP\n1", 15)
	medkit_lbl = medkit_btn.get_node("Lbl") as Label
	hud_layer_root.add_child(medkit_btn)

	# --- RIGHT SIDE: Sleek 5-Button Arc ---
	fire_btn = _make_circle_panel(Vector2(120, 120), Color(0.86, 0.18, 0.16, 0.70), Color(1.0, 0.78, 0.76, 0.92), "FIRE", 23)
	hud_layer_root.add_child(fire_btn)
	aim_btn = _make_circle_panel(Vector2(82, 82), Color(0.08, 0.11, 0.16, 0.62), Color(1, 1, 1, 0.72), "AIM", 18)
	hud_layer_root.add_child(aim_btn)
	reload_btn = _make_circle_panel(Vector2(74, 74), Color(0.12, 0.14, 0.18, 0.64), Color(1.0, 0.84, 0.42, 0.82), "R", 22)
	hud_layer_root.add_child(reload_btn)
	jump_btn = _make_circle_panel(Vector2(82, 82), Color(0.08, 0.14, 0.22, 0.64), Color(0.65, 0.88, 1.0, 0.80), "JUMP", 16)
	hud_layer_root.add_child(jump_btn)
	crouch_btn = _make_circle_panel(Vector2(74, 74), Color(0.08, 0.11, 0.16, 0.58), Color(0.84, 0.88, 0.94, 0.72), "DUCK", 15)
	hud_layer_root.add_child(crouch_btn)

	# --- 1. TITLE OVERLAY (Clean GTA 6 Glass Card) ---
	title_overlay = _make_rect_panel(Vector2(520, 320), Color(0.04, 0.06, 0.10, 0.88), 16, Color(1, 1, 1, 0.22))
	ui_root.add_child(title_overlay)

	var t_name := _make_hud_label("BM: BATTLE CITY", 38, Color(1.0, 0.88, 0.30))
	t_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_name.position = Vector2(0, 26)
	t_name.size = Vector2(520, 48)
	title_overlay.add_child(t_name)

	var t_sub := _make_hud_label("v0.6  •  OPEN STREETS & INTERIORS", 15, Color(0.74, 0.84, 0.96))
	t_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t_sub.position = Vector2(0, 74)
	t_sub.size = Vector2(520, 24)
	title_overlay.add_child(t_sub)

	title_stats_lbl = _make_hud_label("BANK $0   •   BEST 0 KILLS", 18, Color(0.55, 0.96, 0.68))
	title_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_stats_lbl.position = Vector2(0, 114)
	title_stats_lbl.size = Vector2(520, 26)
	title_overlay.add_child(title_stats_lbl)

	title_loadout_lbl = _make_hud_label("[EMPTY]  •  [EMPTY]  •  [PISTOL]", 15, Color(0.95, 0.94, 0.76))
	title_loadout_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_loadout_lbl.position = Vector2(0, 148)
	title_loadout_lbl.size = Vector2(520, 24)
	title_overlay.add_child(title_loadout_lbl)

	title_play_btn = _make_button_panel(Vector2(215, 62), Color(0.14, 0.72, 0.38, 0.96), "PLAY", 24, Color(0.75, 1.0, 0.84, 0.90), 12)
	ui_root.add_child(title_play_btn)

	title_armory_btn = _make_button_panel(Vector2(215, 62), Color(0.12, 0.34, 0.56, 0.94), "ARMORY", 21, Color(0.68, 0.88, 1.0, 0.84), 12)
	ui_root.add_child(title_armory_btn)

	# --- 2. ARMORY OVERLAY (Clean Organized Cards + Power Bars) ---
	armory_overlay = _make_rect_panel(Vector2(720, 510), Color(0.04, 0.06, 0.10, 0.94), 16, Color(1, 1, 1, 0.24))
	armory_overlay.visible = false
	ui_root.add_child(armory_overlay)

	var ar_title := _make_hud_label("ARMORY", 26, Color(1.0, 0.86, 0.26))
	ar_title.position = Vector2(24, 18)
	ar_title.size = Vector2(220, 36)
	armory_overlay.add_child(ar_title)

	armory_bank_lbl = _make_hud_label("BANK $0", 22, Color(0.45, 0.98, 0.62))
	armory_bank_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	armory_bank_lbl.position = Vector2(250, 20)
	armory_bank_lbl.size = Vector2(220, 34)
	armory_overlay.add_child(armory_bank_lbl)

	armory_back_btn = _make_button_panel(Vector2(116, 42), Color(0.76, 0.22, 0.20, 0.92), "BACK", 17, Color(1, 1, 1, 0.45), 9)
	armory_back_btn.visible = false
	ui_root.add_child(armory_back_btn)

	for s_i in range(2):
		var sb_p := _make_button_panel(Vector2(204, 48), Color(0.08, 0.12, 0.18, 0.94), "SLOT %d: EMPTY" % [s_i + 1], 14, Color(1, 1, 1, 0.28), 9)
		sb_p.visible = false
		ui_root.add_child(sb_p)
		armory_slot_btns.append(sb_p)
		armory_slot_lbls.append(sb_p.get_node("Lbl") as Label)

	armory_clear_btn = _make_button_panel(Vector2(106, 48), Color(0.28, 0.18, 0.18, 0.92), "CLEAR", 15, Color(1, 1, 1, 0.32), 9)
	armory_clear_btn.visible = false
	ui_root.add_child(armory_clear_btn)

	var p_fixed := _make_hud_label("SLOT 3: PISTOL", 14, Color(0.70, 0.86, 0.98))
	p_fixed.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p_fixed.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p_fixed.position = Vector2(564, 78)
	p_fixed.size = Vector2(134, 48)
	armory_overlay.add_child(p_fixed)

	for w_i in range(PRIMARY_IDS.size()):
		var wid := PRIMARY_IDS[w_i]
		var spec: Dictionary = WEAPON_DB[wid]
		var card := _make_rect_panel(Vector2(326, 94), Color(0.08, 0.11, 0.16, 0.94), 10, Color(1, 1, 1, 0.24))
		card.visible = false
		ui_root.add_child(card)

		var wt := _make_hud_label(String(spec["name"]), 20, Color.WHITE)
		wt.position = Vector2(16, 12)
		wt.size = Vector2(170, 28)
		card.add_child(wt)
		armory_wpn_titles.append(wt)

		var tag := _make_hud_label("$%d" % int(spec["price"]), 15, Color(1.0, 0.84, 0.28))
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tag.position = Vector2(170, 14)
		tag.size = Vector2(140, 24)
		card.add_child(tag)
		armory_wpn_tags.append(tag)

		var pwr_lbl := _make_hud_label("POWER", 12, Color(0.68, 0.76, 0.86))
		pwr_lbl.position = Vector2(16, 54)
		pwr_lbl.size = Vector2(64, 18)
		card.add_child(pwr_lbl)

		var p_bg := ColorRect.new()
		p_bg.position = Vector2(84, 58)
		p_bg.size = Vector2(224, 10)
		p_bg.color = Color(0.18, 0.22, 0.28, 0.90)
		p_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(p_bg)

		var p_fill := ColorRect.new()
		p_fill.position = Vector2(84, 58)
		p_fill.size = Vector2(224.0 * float(spec["power"]), 10)
		p_fill.color = Color(0.28, 0.80, 1.0, 0.95)
		p_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(p_fill)

		armory_wpn_btns.append(card)

	armory_med_btn = _make_button_panel(Vector2(326, 48), Color(0.10, 0.42, 0.24, 0.92), "MEDKITS: 1/5   (+1 $50)", 15, Color(0.55, 0.95, 0.68, 0.65), 10)
	armory_med_btn.visible = false
	armory_med_lbl = armory_med_btn.get_node("Lbl") as Label
	ui_root.add_child(armory_med_btn)

	armory_arm_btn = _make_button_panel(Vector2(326, 48), Color(0.10, 0.34, 0.56, 0.92), "ARMOR: 0/100   (+50 $80)", 15, Color(0.55, 0.85, 1.0, 0.65), 10)
	armory_arm_btn.visible = false
	armory_arm_lbl = armory_arm_btn.get_node("Lbl") as Label
	ui_root.add_child(armory_arm_btn)

	armory_hint_lbl = _make_hud_label("STASH FOUND WEAPONS AT THE GOLD VAULT TO UNLOCK FREE", 13, Color(0.92, 0.88, 0.64))
	armory_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	armory_hint_lbl.position = Vector2(20, 466)
	armory_hint_lbl.size = Vector2(680, 26)
	armory_overlay.add_child(armory_hint_lbl)

	# --- 3. BACKPACK OVERLAY ---
	bag_overlay = _make_rect_panel(Vector2(620, 430), Color(0.04, 0.06, 0.10, 0.94), 16, Color(0.32, 0.78, 0.96, 0.55))
	bag_overlay.visible = false
	ui_root.add_child(bag_overlay)

	bag_title_lbl = _make_hud_label("BACKPACK  (1/10)", 24, Color(0.45, 0.90, 1.0))
	bag_title_lbl.position = Vector2(24, 18)
	bag_title_lbl.size = Vector2(280, 32)
	bag_overlay.add_child(bag_title_lbl)

	bag_cash_lbl = _make_hud_label("POCKET $0   •   BANK $0", 16, Color(0.55, 0.98, 0.68))
	bag_cash_lbl.position = Vector2(24, 54)
	bag_cash_lbl.size = Vector2(400, 24)
	bag_overlay.add_child(bag_cash_lbl)

	bag_close_btn = _make_button_panel(Vector2(116, 42), Color(0.14, 0.70, 0.36, 0.95), "CLOSE", 17, Color(1, 1, 1, 0.45), 9)
	bag_close_btn.visible = false
	ui_root.add_child(bag_close_btn)

	for b_i in range(3):
		var sl_l := _make_hud_label("SLOT %d: EMPTY" % [b_i + 1], 17)
		sl_l.position = Vector2(24, 102 + b_i * 48)
		sl_l.size = Vector2(340, 34)
		bag_overlay.add_child(sl_l)
		bag_slot_lbls.append(sl_l)

	for d_i in range(2):
		var db := _make_button_panel(Vector2(104, 38), Color(0.76, 0.22, 0.18, 0.92), "DROP", 15, Color(1, 1, 1, 0.35), 8)
		db.visible = false
		ui_root.add_child(db)
		bag_drop_btns.append(db)

	bag_swap_btn = _make_button_panel(Vector2(142, 40), Color(0.18, 0.40, 0.64, 0.92), "SWAP 1 <-> 2", 14, Color(1, 1, 1, 0.35), 8)
	bag_swap_btn.visible = false
	ui_root.add_child(bag_swap_btn)

	bag_med_lbl = _make_hud_label("MEDKITS: 1", 18, Color(0.42, 0.96, 0.56))
	bag_med_lbl.position = Vector2(24, 270)
	bag_med_lbl.size = Vector2(260, 34)
	bag_overlay.add_child(bag_med_lbl)

	bag_use_med_btn = _make_button_panel(Vector2(200, 42), Color(0.14, 0.64, 0.32, 0.94), "USE (+50 HP)", 16, Color(1, 1, 1, 0.4), 9)
	bag_use_med_btn.visible = false
	ui_root.add_child(bag_use_med_btn)

	bag_plate_lbl = _make_hud_label("ARMOR PLATES: 0", 18, Color(0.40, 0.80, 1.0))
	bag_plate_lbl.position = Vector2(24, 328)
	bag_plate_lbl.size = Vector2(260, 34)
	bag_overlay.add_child(bag_plate_lbl)

	bag_use_plate_btn = _make_button_panel(Vector2(200, 42), Color(0.14, 0.48, 0.82, 0.94), "EQUIP (+50 ARMOR)", 15, Color(1, 1, 1, 0.4), 9)
	bag_use_plate_btn.visible = false
	ui_root.add_child(bag_use_plate_btn)

	# --- 4. PAUSE OVERLAY ---
	pause_overlay = _make_rect_panel(Vector2(420, 346), Color(0.04, 0.06, 0.10, 0.94), 16, Color(1, 1, 1, 0.24))
	pause_overlay.visible = false
	ui_root.add_child(pause_overlay)

	var pa_title := _make_hud_label("PAUSED", 28, Color(1.0, 0.88, 0.30))
	pa_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pa_title.position = Vector2(0, 18)
	pa_title.size = Vector2(420, 36)
	pause_overlay.add_child(pa_title)

	sens_val_lbl = _make_hud_label("SENSITIVITY: 47%", 17)
	sens_val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sens_val_lbl.position = Vector2(0, 70)
	sens_val_lbl.size = Vector2(420, 26)
	pause_overlay.add_child(sens_val_lbl)

	sens_minus_btn = _make_button_panel(Vector2(62, 42), Color(0.18, 0.22, 0.30, 0.95), "-", 26, Color(1, 1, 1, 0.45), 9)
	sens_minus_btn.visible = false
	ui_root.add_child(sens_minus_btn)

	sens_plus_btn = _make_button_panel(Vector2(62, 42), Color(0.18, 0.22, 0.30, 0.95), "+", 26, Color(1, 1, 1, 0.45), 9)
	sens_plus_btn.visible = false
	ui_root.add_child(sens_plus_btn)

	resume_btn = _make_button_panel(Vector2(228, 48), Color(0.14, 0.72, 0.38, 0.96), "RESUME", 20, Color(1, 1, 1, 0.45), 10)
	resume_btn.visible = false
	ui_root.add_child(resume_btn)

	pause_armory_btn = _make_button_panel(Vector2(228, 46), Color(0.14, 0.40, 0.66, 0.94), "ARMORY", 18, Color(1, 1, 1, 0.40), 10)
	pause_armory_btn.visible = false
	ui_root.add_child(pause_armory_btn)

	restart_btn = _make_button_panel(Vector2(228, 46), Color(0.76, 0.22, 0.20, 0.92), "RESTART", 18, Color(1, 1, 1, 0.35), 10)
	restart_btn.visible = false
	ui_root.add_child(restart_btn)

	# --- 5. ELIMINATED OVERLAY ---
	dead_overlay = _make_rect_panel(Vector2(490, 250), Color(0.05, 0.06, 0.10, 0.94), 16, Color(1.0, 0.30, 0.30, 0.55))
	dead_overlay.visible = false
	ui_root.add_child(dead_overlay)

	var dead_title := _make_hud_label("ELIMINATED", 30, Color(1.0, 0.34, 0.34))
	dead_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dead_title.position = Vector2(0, 22)
	dead_title.size = Vector2(490, 38)
	dead_overlay.add_child(dead_title)

	dead_stats_lbl = _make_hud_label("KILLS: 0  •  LOST $0\nSAFE BANK: $0", 17, Color(0.95, 0.97, 1.0))
	dead_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dead_stats_lbl.position = Vector2(0, 74)
	dead_stats_lbl.size = Vector2(490, 48)
	dead_overlay.add_child(dead_stats_lbl)

	respawn_btn = _make_button_panel(Vector2(200, 56), Color(0.14, 0.72, 0.38, 0.96), "PLAY AGAIN", 19, Color(1, 1, 1, 0.45), 10)
	respawn_btn.visible = false
	ui_root.add_child(respawn_btn)

	dead_armory_btn = _make_button_panel(Vector2(200, 56), Color(0.14, 0.40, 0.66, 0.94), "ARMORY", 19, Color(1, 1, 1, 0.45), 10)
	dead_armory_btn.visible = false
	ui_root.add_child(dead_armory_btn)


func _refresh_title_ui() -> void:
	title_stats_lbl.text = "BANK $%d   •   BEST %d KILLS" % [bank_cash, best_kills]
	var s0 := "EMPTY" if armory_loadout[0] == "" else String(WEAPON_DB[armory_loadout[0]]["name"])
	var s1 := "EMPTY" if armory_loadout[1] == "" else String(WEAPON_DB[armory_loadout[1]]["name"])
	title_loadout_lbl.text = "[%s]   •   [%s]   •   [PISTOL]" % [s0, s1]


func _refresh_armory_ui() -> void:
	armory_bank_lbl.text = "BANK $%d" % bank_cash
	for s_i in range(2):
		var wid := armory_loadout[s_i]
		var wname := "EMPTY" if wid == "" else String(WEAPON_DB[wid]["name"])
		armory_slot_lbls[s_i].text = "SLOT %d: %s" % [s_i + 1, wname]
		var active := (s_i == armory_selected_slot)
		_set_panel_bg(armory_slot_btns[s_i], Color(0.14, 0.38, 0.58, 0.95) if active else Color(0.08, 0.12, 0.18, 0.92), Color(1.0, 0.86, 0.25, 1.0) if active else Color(1, 1, 1, 0.28))

	for w_i in range(PRIMARY_IDS.size()):
		var wid := PRIMARY_IDS[w_i]
		var spec: Dictionary = WEAPON_DB[wid]
		var owned := unlocked_weapons.has(wid)
		var equipped := (armory_loadout[0] == wid or armory_loadout[1] == wid)
		var price := int(spec["price"])

		if owned:
			armory_wpn_tags[w_i].text = "EQUIPPED" if equipped else "EQUIP"
			armory_wpn_tags[w_i].add_theme_color_override("font_color", Color(0.42, 0.98, 0.58) if equipped else Color(0.45, 0.86, 1.0))
			_set_panel_bg(armory_wpn_btns[w_i], Color(0.10, 0.32, 0.22, 0.94) if equipped else Color(0.08, 0.16, 0.26, 0.94), Color(0.42, 0.98, 0.58, 0.92) if equipped else Color(0.55, 0.82, 1.0, 0.55))
		else:
			armory_wpn_tags[w_i].text = "BUY $%d" % price
			armory_wpn_tags[w_i].add_theme_color_override("font_color", Color(1.0, 0.84, 0.28) if bank_cash >= price else Color(0.70, 0.72, 0.76))
			_set_panel_bg(armory_wpn_btns[w_i], Color(0.10, 0.10, 0.13, 0.92), Color(1.0, 0.72, 0.24, 0.70) if bank_cash >= price else Color(1, 1, 1, 0.18))

	armory_med_lbl.text = "MEDKITS: %d/5   (+1 $50)" % armory_start_medkits
	armory_arm_lbl.text = "ARMOR: %d/100   (+50 $80)" % armory_start_armor


func _refresh_bag_ui() -> void:
	bag_title_lbl.text = "BACKPACK  (%d/%d)" % [_bag_used(), MAX_BAG_ITEMS]
	bag_cash_lbl.text = "POCKET $%d   •   BANK $%d" % [pocket_cash, bank_cash]

	for i in range(3):
		if loadout_slots[i] == null:
			bag_slot_lbls[i].text = "SLOT %d:  EMPTY" % [i + 1]
		else:
			var w: Dictionary = loadout_slots[i]
			var spec: Dictionary = WEAPON_DB[String(w["id"])]
			bag_slot_lbls[i].text = "SLOT %d:  %s  (%d/%d)" % [i + 1, String(spec["name"]), int(w["mag"]), int(w["reserve"])]

	bag_drop_btns[0].visible = (game_state == "BAG" and loadout_slots[0] != null)
	bag_drop_btns[1].visible = (game_state == "BAG" and loadout_slots[1] != null)
	bag_med_lbl.text = "MEDKITS:  %d" % medkits
	bag_plate_lbl.text = "ARMOR PLATES:  %d" % armor_plates


func _set_game_state(new_state: String) -> void:
	game_state = new_state
	var is_playing := (game_state == "PLAYING")
	var is_title := (game_state == "TITLE")
	var is_armory := (game_state == "ARMORY")
	var is_bag := (game_state == "BAG")
	var is_paused := (game_state == "PAUSED")
	var is_dead := (game_state == "DEAD")

	hud_layer_root.visible = (not is_title and not is_armory)

	title_overlay.visible = is_title
	title_play_btn.visible = is_title
	title_armory_btn.visible = is_title
	if is_title:
		_refresh_title_ui()

	armory_overlay.visible = is_armory
	armory_back_btn.visible = is_armory
	armory_clear_btn.visible = is_armory
	armory_med_btn.visible = is_armory
	armory_arm_btn.visible = is_armory
	for b in armory_slot_btns:
		b.visible = is_armory
	for wb in armory_wpn_btns:
		wb.visible = is_armory
	if is_armory:
		_refresh_armory_ui()

	bag_overlay.visible = is_bag
	bag_close_btn.visible = is_bag
	bag_swap_btn.visible = is_bag
	bag_use_med_btn.visible = is_bag
	bag_use_plate_btn.visible = is_bag
	bag_drop_btns[0].visible = false
	bag_drop_btns[1].visible = false
	if is_bag:
		_refresh_bag_ui()

	pause_overlay.visible = is_paused
	sens_minus_btn.visible = is_paused
	sens_plus_btn.visible = is_paused
	resume_btn.visible = is_paused
	pause_armory_btn.visible = is_paused
	restart_btn.visible = is_paused
	if is_paused:
		sens_val_lbl.text = "SENSITIVITY: %d%%" % int(round((cam_sensitivity / 0.0090) * 100.0))

	dead_overlay.visible = is_dead
	respawn_btn.visible = is_dead
	dead_armory_btn.visible = is_dead

	if not is_playing:
		is_firing = false
		joy_vec = Vector2.ZERO
		joy_touch_index = -1
		cam_touch_index = -1
		fire_touch_index = -1
		jump_touch_index = -1
		_set_auto_run(false)
		if is_dead or is_title or is_armory:
			is_aiming = false
			visuals.visible = true
			scope_ctrl.visible = false


func _layout_ui() -> void:
	var vp := get_viewport().get_visible_rect().size
	var cx := vp.x * 0.5
	var cy := vp.y * 0.5

	# Top-Left: Square Minimap + Compact Stats Strip
	minimap.position = Vector2(18.0, 14.0)
	stats_pill.position = Vector2(18.0, 152.0)

	# Top-Center: Compass + Transient Banner
	compass.position = Vector2(cx - 150.0, 12.0)
	banner_label.position = Vector2(cx - 260.0, 48.0)

	# Top-Right: FPS + Pause + Classic Free Fire Weapon Cards
	pause_btn.position = Vector2(vp.x - 62.0, 14.0)
	fps_label.position = Vector2(vp.x - 202.0, 22.0)
	for i in range(3):
		wpn_slots[i].position = Vector2(vp.x - 202.0, 64.0 + float(i) * 56.0)

	# Center Elements
	crosshair_root.position = Vector2(cx, cy)
	dmg_arc.position = Vector2(cx - 110.0, cy - 110.0)
	feedback_label.position = Vector2(cx - 130.0, cy - 62.0)
	action_bar_bg.position = Vector2(cx - 102.0, cy + 54.0)

	# Bottom-Center: Slim Armor/HP + Context Interact
	vital_bars.position = Vector2(cx - 155.0, vp.y - 52.0)
	interact_btn.position = Vector2(cx - 130.0, vp.y - 114.0)

	# Left Side: Joystick + RUN>> + Medkit + BAG
	joy_base.position = Vector2(52.0, vp.y - 196.0)
	joy_center = joy_base.position + joy_base.size * 0.5
	if joy_touch_index == -1:
		joy_knob.position = joy_center - joy_knob.size * 0.5
	sprint_btn.position = Vector2(83.0, vp.y - 252.0)
	medkit_btn.position = Vector2(228.0, vp.y - 118.0)
	bag_btn.position = Vector2(228.0, vp.y - 200.0)

	# Right Side: Clean 5-Button Combat Arc
	fire_btn.position = Vector2(vp.x - 176.0, vp.y - 190.0)
	aim_btn.position = Vector2(vp.x - 116.0, vp.y - 298.0)
	reload_btn.position = Vector2(vp.x - 216.0, vp.y - 290.0)
	jump_btn.position = Vector2(vp.x - 284.0, vp.y - 206.0)
	crouch_btn.position = Vector2(vp.x - 274.0, vp.y - 112.0)

	# Title Overlay
	var t_pos := Vector2(cx - 260.0, cy - 160.0)
	title_overlay.position = t_pos
	title_play_btn.position = Vector2(cx - 227.0, t_pos.y + 214.0)
	title_armory_btn.position = Vector2(cx + 12.0, t_pos.y + 214.0)

	# Armory Overlay
	var a_pos := Vector2(cx - 360.0, cy - 255.0)
	armory_overlay.position = a_pos
	armory_back_btn.position = Vector2(a_pos.x + 582.0, a_pos.y + 16.0)
	armory_slot_btns[0].position = Vector2(a_pos.x + 24.0, a_pos.y + 78.0)
	armory_slot_btns[1].position = Vector2(a_pos.x + 236.0, a_pos.y + 78.0)
	armory_clear_btn.position = Vector2(a_pos.x + 448.0, a_pos.y + 78.0)
	for w_i in range(4):
		var col_i := w_i % 2
		var row_i := w_i / 2
		armory_wpn_btns[w_i].position = Vector2(a_pos.x + 24.0 + float(col_i) * 346.0, a_pos.y + 148.0 + float(row_i) * 108.0)
	armory_med_btn.position = Vector2(a_pos.x + 24.0, a_pos.y + 382.0)
	armory_arm_btn.position = Vector2(a_pos.x + 370.0, a_pos.y + 382.0)

	# Bag Overlay
	var b_pos := Vector2(cx - 310.0, cy - 215.0)
	bag_overlay.position = b_pos
	bag_close_btn.position = Vector2(b_pos.x + 482.0, b_pos.y + 16.0)
	bag_drop_btns[0].position = Vector2(b_pos.x + 378.0, b_pos.y + 98.0)
	bag_drop_btns[1].position = Vector2(b_pos.x + 378.0, b_pos.y + 146.0)
	bag_swap_btn.position = Vector2(b_pos.x + 454.0, b_pos.y + 196.0)
	bag_use_med_btn.position = Vector2(b_pos.x + 396.0, b_pos.y + 266.0)
	bag_use_plate_btn.position = Vector2(b_pos.x + 396.0, b_pos.y + 324.0)

	# Pause Overlay
	var p_pos := Vector2(cx - 210.0, cy - 173.0)
	pause_overlay.position = p_pos
	sens_minus_btn.position = Vector2(cx - 134.0, p_pos.y + 102.0)
	sens_plus_btn.position = Vector2(cx + 72.0, p_pos.y + 102.0)
	resume_btn.position = Vector2(cx - 114.0, p_pos.y + 164.0)
	pause_armory_btn.position = Vector2(cx - 114.0, p_pos.y + 222.0)
	restart_btn.position = Vector2(cx - 114.0, p_pos.y + 278.0)

	# Dead Overlay
	var d_pos := Vector2(cx - 245.0, cy - 125.0)
	dead_overlay.position = d_pos
	respawn_btn.position = Vector2(cx - 212.0, d_pos.y + 162.0)
	dead_armory_btn.position = Vector2(cx + 12.0, d_pos.y + 162.0)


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
	cash_kills_label.text = "$%d   •   %d KILLS" % [pocket_cash, kills]

	bag_btn_lbl.text = "BAG\n%d/%d" % [_bag_used(), MAX_BAG_ITEMS]
	medkit_lbl.text = "+HP\n%d" % medkits
	_set_panel_bg(medkit_btn, Color(0.10, 0.50, 0.26, 0.72) if medkits > 0 else Color(0.10, 0.12, 0.16, 0.45))

	for i in range(3):
		var active := (i == current_slot)
		if loadout_slots[i] == null:
			wpn_slot_names[i].text = "EMPTY"
			wpn_slot_ammos[i].text = "-- / --"
			wpn_slot_bars[i].color = Color(1, 1, 1, 0.12)
			_set_panel_bg(wpn_slots[i], Color(0.05, 0.07, 0.10, 0.54), Color(1, 1, 1, 0.14))
		else:
			var w: Dictionary = loadout_slots[i]
			var spec: Dictionary = WEAPON_DB[String(w["id"])]
			wpn_slot_names[i].text = String(spec["name"])
			wpn_slot_ammos[i].text = "%d / %d" % [int(w["mag"]), int(w["reserve"])]
			if active:
				wpn_slot_bars[i].color = Color(1.0, 0.84, 0.22, 1.0)
				_set_panel_bg(wpn_slots[i], Color(0.10, 0.24, 0.36, 0.88), Color(1.0, 0.84, 0.22, 0.94))
			else:
				wpn_slot_bars[i].color = Color(0.55, 0.70, 0.85, 0.45)
				_set_panel_bg(wpn_slots[i], Color(0.05, 0.08, 0.12, 0.72), Color(1, 1, 1, 0.24))


func _update_joystick(touch_pos: Vector2) -> void:
	var delta := (touch_pos - joy_center).limit_length(joy_radius)
	joy_vec = delta / joy_radius
	joy_knob.position = joy_center + delta - joy_knob.size * 0.5
	if auto_run_locked and joy_vec.y > 0.35:
		_set_auto_run(false)


func _start_reload() -> void:
	var w := _get_active_weapon()
	var spec: Dictionary = WEAPON_DB[String(w["id"])]
	if is_reloading or int(w["mag"]) >= int(spec["mag_size"]) or int(w["reserve"]) <= 0:
		return
	is_healing = false
	is_reloading = true
	reload_timer = float(spec["reload"])
	_play_sfx(sfx_reload, -6.0)


func _finish_reload() -> void:
	var w := _get_active_weapon()
	var spec: Dictionary = WEAPON_DB[String(w["id"])]
	var needed := int(spec["mag_size"]) - int(w["mag"])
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


func _use_armor_plate_now() -> void:
	if armor_plates <= 0 or player_armor >= MAX_ARMOR:
		return
	armor_plates -= 1
	player_armor = mini(MAX_ARMOR, player_armor + 50)
	_play_sfx(sfx_pickup, -3.0)
	_update_hud()
	if game_state == "BAG":
		_refresh_bag_ui()


func _drop_weapon_from_slot(slot_idx: int) -> void:
	if slot_idx < 0 or slot_idx > 1 or loadout_slots[slot_idx] == null:
		return
	var w: Dictionary = loadout_slots[slot_idx]
	loadout_slots[slot_idx] = null
	var fwd := -cam_pivot.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length_squared() < 0.01:
		fwd = Vector3.FORWARD
	var drop_pos := player.global_position + fwd.normalized() * 1.8
	_spawn_ground_weapon(drop_pos, w)
	if current_slot == slot_idx:
		current_slot = 0 if loadout_slots[0] != null else (1 if loadout_slots[1] != null else 2)
		_apply_weapon_visuals()
	_play_sfx(sfx_reload, -6.0)
	_update_hud()
	if game_state == "BAG":
		_refresh_bag_ui()


func _interact_take_weapon(gw: Dictionary) -> void:
	var w_data: Dictionary = gw["weapon"]
	var w_id := String(w_data["id"])
	var w_name := String(WEAPON_DB[w_id]["name"])
	var drop_pos := (gw["node"] as Node3D).global_position

	(gw["node"] as Node3D).queue_free()
	ground_weapons.erase(gw)

	var target_slot := -1
	if loadout_slots[0] == null:
		target_slot = 0
	elif loadout_slots[1] == null:
		target_slot = 1
	else:
		target_slot = current_slot if (current_slot == 0 or current_slot == 1) else 0
		var old_w: Dictionary = loadout_slots[target_slot]
		_spawn_ground_weapon(drop_pos, old_w)

	loadout_slots[target_slot] = w_data
	current_slot = target_slot
	is_reloading = false
	_apply_weapon_visuals()
	_play_sfx(sfx_pickup, -3.0)
	var hint := "  •  STASH AT VAULT TO KEEP" if not unlocked_weapons.has(w_id) else ""
	_show_banner("EQUIPPED %s%s" % [w_name, hint])
	_update_hud()


func _interact_open_crate(cr: Dictionary) -> void:
	if bool(cr["opened"]):
		return
	cr["opened"] = true
	(cr["body_mesh"] as MeshInstance3D).material_override = mat_crate_opened
	(cr["trim"] as MeshInstance3D).visible = false

	var c_pos: Vector3 = cr["pos"]
	var roll := randf()
	if roll < 0.30:
		_play_sfx(sfx_reload, -8.0)
		_show_banner("EMPTY CRATE")
		_spawn_floating_text(c_pos + Vector3(0, 0.8, 0), "EMPTY!", Color(0.80, 0.80, 0.84), 20)
	elif roll < 0.62:
		var w_id := PRIMARY_IDS[randi_range(0, PRIMARY_IDS.size() - 1)]
		var w_name := String(WEAPON_DB[w_id]["name"])
		var dir_to_p := (player.global_position - c_pos)
		dir_to_p.y = 0.0
		var offset := dir_to_p.normalized() * 1.35 if dir_to_p.length() > 0.1 else Vector3(0, 0, 1.35)
		_spawn_ground_weapon(c_pos + offset, _create_weapon_instance(w_id))
		_play_sfx(sfx_pickup, -2.0)
		_show_banner("FOUND %s!" % w_name)
	elif roll < 0.85:
		var sub := randf()
		if sub < 0.40 and _bag_used() < MAX_BAG_ITEMS:
			medkits += 1
			_show_banner("+1 MEDKIT")
		elif sub < 0.75 and _bag_used() < MAX_BAG_ITEMS:
			armor_plates += 1
			_show_banner("+1 ARMOR PLATE")
		else:
			var w := _get_active_weapon()
			var spec: Dictionary = WEAPON_DB[String(w["id"])]
			w["reserve"] = mini(int(spec["max_reserve"]), int(w["reserve"]) + int(spec["mag_size"]) * 2)
			_show_banner("+AMMO BOX")
		_play_sfx(sfx_pickup, -3.0)
		_update_hud()
	else:
		var bonus := randi_range(75, 130)
		pocket_cash += bonus
		_play_sfx(sfx_pickup, -2.0)
		_show_banner("FOUND +$%d!" % bonus)
		_update_hud()


func _interact_safe_stash() -> void:
	var banked_now := pocket_cash
	bank_cash += pocket_cash
	pocket_cash = 0

	var new_unlocks: Array[String] = []
	for i in range(2):
		if loadout_slots[i] != null:
			var wid := String(loadout_slots[i]["id"])
			if not unlocked_weapons.has(wid):
				unlocked_weapons.append(wid)
				new_unlocks.append(String(WEAPON_DB[wid]["name"]))

	if banked_now == 0 and new_unlocks.is_empty():
		_show_banner("NOTHING NEW TO STORE")
		return

	_write_save()
	_play_sfx(sfx_pickup, -1.0)
	if not new_unlocks.is_empty():
		_show_banner("STORED +$%d  •  UNLOCKED %s" % [banked_now, ", ".join(new_unlocks)])
	else:
		_show_banner("BANKED +$%d SAFELY!" % banked_now)
	_update_hud()


func _interact_supply_shop() -> void:
	if pocket_cash < 100:
		_show_banner("NEED $100 POCKET CASH")
		return
	pocket_cash -= 100
	player_armor = mini(MAX_ARMOR, player_armor + 50)
	if _bag_used() < MAX_BAG_ITEMS:
		medkits += 1
	for i in range(3):
		if loadout_slots[i] != null:
			var w: Dictionary = loadout_slots[i]
			var spec: Dictionary = WEAPON_DB[String(w["id"])]
			w["reserve"] = mini(int(spec["max_reserve"]), int(w["reserve"]) + int(spec["mag_size"]) * 2)
	_play_sfx(sfx_pickup, -2.0)
	_show_banner("SUPPLY PACK ACQUIRED")
	_update_hud()


func _execute_smart_interact() -> void:
	if interact_mode == "weapon" and not interact_target.is_empty():
		_interact_take_weapon(interact_target)
	elif interact_mode == "crate" and not interact_target.is_empty():
		_interact_open_crate(interact_target)
	elif interact_mode == "stash":
		_interact_safe_stash()
	elif interact_mode == "shop":
		_interact_supply_shop()


func _spawn_tracer(from_pos: Vector3, to_pos: Vector3, is_player: bool) -> void:
	var diff := to_pos - from_pos
	var dist := diff.length()
	if dist < 0.05:
		return
	var slot: Dictionary = tracer_pool[tracer_cursor]
	tracer_cursor = (tracer_cursor + 1) % TRACER_POOL_SIZE
	var mi: MeshInstance3D = slot["node"]
	mi.material_override = mat_tracer_player if is_player else mat_tracer_enemy

	var dir := diff / dist
	var up_vec := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	mi.global_position = (from_pos + to_pos) * 0.5
	mi.basis = Basis.looking_at(dir, up_vec)
	mi.scale = Vector3(1.0, 1.0, dist)
	mi.visible = true
	slot["ttl"] = 0.06
	slot["active"] = true


func _fire_player_weapon() -> void:
	if is_reloading or game_state != "PLAYING":
		return
	var w := _get_active_weapon()
	var w_id := String(w["id"])
	var spec: Dictionary = WEAPON_DB[w_id]
	if int(w["mag"]) <= 0:
		_start_reload()
		return

	if auto_run_locked:
		_set_auto_run(false)
	is_healing = false
	w["mag"] = int(w["mag"]) - 1
	fire_cooldown = float(spec["rate"])
	combat_stance_timer = 0.80
	muzzle_timer = 0.05
	var sniper_scoped := (is_aiming and w_id == "sniper")
	muzzle_flash.visible = not sniper_scoped
	_update_hud()

	if w_id == "pistol":
		_play_sfx(sfx_pistol, -5.0)
	elif w_id == "smg":
		_play_sfx(sfx_smg, -6.0)
	elif w_id == "akm":
		_play_sfx(sfx_rifle, -5.0)
	elif w_id == "shotgun":
		_play_sfx(sfx_shotgun, -2.0)
	else:
		_play_sfx(sfx_sniper, -2.0)

	var cam_fwd := -cam.global_transform.basis.z
	var cam_right := cam.global_transform.basis.x
	var cam_up := cam.global_transform.basis.y
	var start_offset := 0.25 if sniper_scoped else maxf(0.3, spring_arm.get_hit_length() - 0.1)
	var ray_from := cam.global_position + cam_fwd * start_offset
	var space := get_world_3d().direct_space_state

	var pellets := int(spec["pellets"])
	var spread := float(spec["spread"]) * (0.52 if is_aiming else 1.0) * (0.65 if is_crouching else 1.0)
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
					var dmg := float(spec["head_dmg"]) if headshot else float(spec["dmg"])
					_damage_enemy(e_data, dmg, headshot, hit_pos)
					any_hit = true
					if headshot:
						any_hs = true

		var tracer_start := (cam.global_position + cam_fwd * 0.6 - cam_up * 0.12) if sniper_scoped else muzzle_point.global_position
		_spawn_tracer(tracer_start, hit_pos, true)

	if any_hs:
		_play_sfx(sfx_headshot, -3.0)
	elif any_hit:
		_play_sfx(sfx_hit, -5.0)

	var rec := float(spec["recoil"]) * (0.65 if is_aiming else 1.0) * (0.68 if is_crouching else 1.0)
	cam_pitch = clampf(cam_pitch + deg_to_rad(rec), deg_to_rad(-55.0), deg_to_rad(25.0))

	if not bool(spec["auto"]):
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
		_show_banner("WANTED ★ %d" % wanted_stars)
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
		pocket_cash += int(e_data["cash"])
		if kills > best_kills:
			best_kills = kills
			_write_save()

		if randf() < 0.20:
			var drop_wid := PRIMARY_IDS[randi_range(0, PRIMARY_IDS.size() - 1)]
			_spawn_ground_weapon(b.global_position, _create_weapon_instance(drop_wid))
		else:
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
		dead_stats_lbl.text = "KILLS: %d   •   LOST $%d\nSAFE BANK: $%d   •   WANTED ★ %d" % [kills, pocket_cash, bank_cash, wanted_stars]
		_set_game_state("DEAD")


func _handle_armory_touch(pos: Vector2) -> void:
	if armory_back_btn.get_global_rect().has_point(pos):
		_write_save()
		_set_game_state("TITLE")
		return
	for s_i in range(2):
		if armory_slot_btns[s_i].get_global_rect().has_point(pos):
			armory_selected_slot = s_i
			_refresh_armory_ui()
			return
	if armory_clear_btn.get_global_rect().has_point(pos):
		armory_loadout[armory_selected_slot] = ""
		_write_save()
		_refresh_armory_ui()
		return
	for w_i in range(PRIMARY_IDS.size()):
		if armory_wpn_btns[w_i].get_global_rect().has_point(pos):
			var wid := PRIMARY_IDS[w_i]
			var spec: Dictionary = WEAPON_DB[wid]
			if unlocked_weapons.has(wid):
				var other := 1 - armory_selected_slot
				if armory_loadout[other] == wid:
					armory_loadout[other] = ""
				armory_loadout[armory_selected_slot] = wid
				_play_sfx(sfx_reload, -6.0)
				_write_save()
				_refresh_armory_ui()
			else:
				var price := int(spec["price"])
				if bank_cash >= price:
					bank_cash -= price
					unlocked_weapons.append(wid)
					armory_loadout[armory_selected_slot] = wid
					_play_sfx(sfx_pickup, -2.0)
					_write_save()
					_refresh_armory_ui()
				else:
					armory_hint_lbl.text = "NEED $%d IN BANK — OR FIND %s IN THE CITY" % [price, String(spec["name"])]
			return
	if armory_med_btn.get_global_rect().has_point(pos):
		if armory_start_medkits < 5 and bank_cash >= 50:
			bank_cash -= 50
			armory_start_medkits += 1
			_play_sfx(sfx_pickup, -4.0)
			_write_save()
			_refresh_armory_ui()
		return
	if armory_arm_btn.get_global_rect().has_point(pos):
		if armory_start_armor < 100 and bank_cash >= 80:
			bank_cash -= 80
			armory_start_armor = mini(100, armory_start_armor + 50)
			_play_sfx(sfx_pickup, -4.0)
			_write_save()
			_refresh_armory_ui()


func _handle_bag_touch(pos: Vector2) -> void:
	if bag_close_btn.get_global_rect().has_point(pos):
		_set_game_state("PLAYING")
		return
	if bag_drop_btns[0].visible and bag_drop_btns[0].get_global_rect().has_point(pos):
		_drop_weapon_from_slot(0)
		return
	if bag_drop_btns[1].visible and bag_drop_btns[1].get_global_rect().has_point(pos):
		_drop_weapon_from_slot(1)
		return
	if bag_swap_btn.get_global_rect().has_point(pos):
		var tmp = loadout_slots[0]
		loadout_slots[0] = loadout_slots[1]
		loadout_slots[1] = tmp
		if current_slot == 0 and loadout_slots[0] == null and loadout_slots[1] != null:
			current_slot = 1
		elif current_slot == 1 and loadout_slots[1] == null and loadout_slots[0] != null:
			current_slot = 0
		_apply_weapon_visuals()
		_play_sfx(sfx_reload, -6.0)
		_update_hud()
		_refresh_bag_ui()
		return
	if bag_use_med_btn.get_global_rect().has_point(pos):
		if medkits > 0 and player_hp < MAX_HP:
			medkits -= 1
			player_hp = mini(MAX_HP, player_hp + 50)
			_play_sfx(sfx_pickup, -3.0)
			_update_hud()
			_refresh_bag_ui()
		return
	if bag_use_plate_btn.get_global_rect().has_point(pos):
		_use_armor_plate_now()


func _input(event: InputEvent) -> void:
	var vp := get_viewport().get_visible_rect().size

	if event is InputEventScreenTouch:
		var pos: Vector2 = event.position

		if game_state == "TITLE":
			if event.pressed:
				if title_play_btn.get_global_rect().has_point(pos):
					_prepare_match_world()
					_set_game_state("PLAYING")
				elif title_armory_btn.get_global_rect().has_point(pos):
					_set_game_state("ARMORY")
			return

		if game_state == "ARMORY":
			if event.pressed:
				_handle_armory_touch(pos)
			return

		if game_state == "BAG":
			if event.pressed:
				_handle_bag_touch(pos)
			return

		if game_state == "PAUSED":
			if event.pressed:
				if resume_btn.get_global_rect().has_point(pos):
					_set_game_state("PLAYING")
				elif pause_armory_btn.get_global_rect().has_point(pos):
					_set_game_state("ARMORY")
				elif restart_btn.get_global_rect().has_point(pos):
					_prepare_match_world()
					_set_game_state("PLAYING")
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
			if event.pressed:
				if respawn_btn.get_global_rect().has_point(pos):
					_prepare_match_world()
					_set_game_state("PLAYING")
				elif dead_armory_btn.get_global_rect().has_point(pos):
					_set_game_state("ARMORY")
			return

		# PLAYING STATE
		if event.pressed:
			if pause_btn.get_global_rect().has_point(pos):
				_set_game_state("PAUSED")
				return
			if bag_btn.get_global_rect().has_point(pos):
				_set_game_state("BAG")
				return
			if sprint_btn.get_global_rect().has_point(pos):
				_set_auto_run(not auto_run_locked)
				return
			if interact_btn.visible and interact_btn.get_global_rect().has_point(pos):
				_execute_smart_interact()
				return
			for i in range(3):
				if wpn_slots[i].get_global_rect().has_point(pos):
					_select_slot(i)
					return
			if fire_btn.get_global_rect().has_point(pos):
				fire_touch_index = event.index
				is_firing = true
				_set_panel_bg(fire_btn, Color(1.0, 0.26, 0.22, 0.92))
				return
			if aim_btn.get_global_rect().has_point(pos):
				is_aiming = not is_aiming
				if is_aiming and auto_run_locked:
					_set_auto_run(false)
				_set_panel_bg(aim_btn, Color(0.14, 0.66, 0.42, 0.86) if is_aiming else Color(0.08, 0.11, 0.16, 0.62))
				return
			if crouch_btn.get_global_rect().has_point(pos):
				is_crouching = not is_crouching
				if is_crouching and auto_run_locked:
					_set_auto_run(false)
				_set_panel_bg(crouch_btn, Color(0.92, 0.56, 0.14, 0.84) if is_crouching else Color(0.08, 0.11, 0.16, 0.58))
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
				_set_panel_bg(crouch_btn, Color(0.08, 0.11, 0.16, 0.58))
				_set_panel_bg(jump_btn, Color(0.18, 0.68, 0.96, 0.88))
				return
			if pos.x < vp.x * 0.38 and pos.y > vp.y * 0.42 and joy_touch_index == -1:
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
				_set_panel_bg(fire_btn, Color(0.86, 0.18, 0.16, 0.70))
			elif event.index == jump_touch_index:
				jump_touch_index = -1
				_set_panel_bg(jump_btn, Color(0.08, 0.14, 0.22, 0.64))

	elif event is InputEventScreenDrag and game_state == "PLAYING":
		if event.index == joy_touch_index:
			_update_joystick(event.position)
		elif event.index == cam_touch_index or event.index == fire_touch_index:
			var w_id := String(_get_active_weapon()["id"])
			var sens_mult := 1.0
			if is_aiming:
				sens_mult = 0.28 if w_id == "sniper" else 0.58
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
				_spawn_tracer(eye_from, end_pt, false)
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

	for i in range(dead_enemies.size() - 1, -1, -1):
		var d := dead_enemies[i]
		d["ttl"] = float(d["ttl"]) - delta
		var v: Node3D = d["visuals"]
		v.rotation.x = lerpf(v.rotation.x, deg_to_rad(-88.0), 9.0 * delta)
		v.position.y = lerpf(v.position.y, 0.25, 9.0 * delta)
		if float(d["ttl"]) <= 0.0:
			(d["body"] as Node).queue_free()
			dead_enemies.remove_at(i)


func _update_pickups_and_interact(delta: float) -> void:
	var p_pos := player.global_position
	var p_2d := Vector2(p_pos.x, p_pos.z)

	for i in range(pickups.size() - 1, -1, -1):
		var pk := pickups[i]
		var nd: Node3D = pk["node"]
		pk["ttl"] = float(pk["ttl"]) - delta
		pk["t"] = float(pk["t"]) + delta * 2.8
		nd.rotation.y += delta * 2.2
		nd.position.y = float(pk["base_y"]) + sin(float(pk["t"])) * 0.14

		if Vector2(nd.position.x - p_pos.x, nd.position.z - p_pos.z).length() < 1.85:
			var kind: String = pk["kind"]
			var consumed := true
			if kind == "medkit":
				if _bag_used() < MAX_BAG_ITEMS:
					medkits += 1
					_spawn_floating_text(nd.global_position + Vector3(0, 0.5, 0), "+1 MEDKIT", Color(0.25, 0.96, 0.45), 18)
				else:
					consumed = false
			elif kind == "plate":
				if _bag_used() < MAX_BAG_ITEMS:
					armor_plates += 1
					_spawn_floating_text(nd.global_position + Vector3(0, 0.5, 0), "+1 PLATE", Color(0.32, 0.78, 1.0), 18)
				elif player_armor < MAX_ARMOR:
					player_armor = mini(MAX_ARMOR, player_armor + 35)
					_spawn_floating_text(nd.global_position + Vector3(0, 0.5, 0), "+35 ARMOR", Color(0.32, 0.78, 1.0), 18)
				else:
					consumed = false
			elif kind == "ammo":
				var w := _get_active_weapon()
				var spec: Dictionary = WEAPON_DB[String(w["id"])]
				w["reserve"] = mini(int(spec["max_reserve"]), int(w["reserve"]) + int(spec["mag_size"]))
				_spawn_floating_text(nd.global_position + Vector3(0, 0.5, 0), "+AMMO", Color(1.0, 0.88, 0.28), 18)
			else:
				pocket_cash += 65
				_spawn_floating_text(nd.global_position + Vector3(0, 0.5, 0), "+$65", Color(0.40, 0.98, 0.55), 18)

			if consumed:
				_play_sfx(sfx_pickup, -4.0)
				_update_hud()
				nd.queue_free()
				pickups.remove_at(i)
		elif float(pk["ttl"]) <= 0.0:
			nd.queue_free()
			pickups.remove_at(i)

	interact_mode = ""
	interact_target = {}
	var best_gw: Dictionary = {}
	var best_gw_d := 3.0
	for gw in ground_weapons:
		var nd: Node3D = gw["node"]
		gw["t"] = float(gw["t"]) + delta * 2.4
		nd.rotation.y += delta * 1.8
		nd.position.y = float(gw["base_y"]) + sin(float(gw["t"])) * 0.10
		var d := Vector2(nd.position.x, nd.position.z).distance_to(p_2d)
		if d < best_gw_d:
			best_gw_d = d
			best_gw = gw

	if not best_gw.is_empty():
		interact_mode = "weapon"
		interact_target = best_gw
		var w_name := String(WEAPON_DB[String(best_gw["weapon"]["id"])]["name"])
		var has_empty := (loadout_slots[0] == null or loadout_slots[1] == null)
		interact_lbl.text = ("TAKE %s" % w_name) if has_empty else ("SWAP -> %s" % w_name)
		_set_panel_bg(interact_btn, Color(0.46, 0.18, 0.68, 0.92), Color(0.90, 0.68, 1.0, 0.95))
		interact_btn.visible = true
		return

	var best_cr: Dictionary = {}
	var best_cr_d := 3.2
	for cr in search_crates:
		if not bool(cr["opened"]):
			var cp: Vector3 = cr["pos"]
			var d := Vector2(cp.x, cp.z).distance_to(p_2d)
			if d < best_cr_d:
				best_cr_d = d
				best_cr = cr

	if not best_cr.is_empty():
		interact_mode = "crate"
		interact_target = best_cr
		interact_lbl.text = "SEARCH CRATE"
		_set_panel_bg(interact_btn, Color(0.76, 0.44, 0.10, 0.92), Color(1.0, 0.85, 0.48, 0.95))
		interact_btn.visible = true
		return

	if Vector2(stash_world_pos.x, stash_world_pos.z).distance_to(p_2d) < 4.0:
		interact_mode = "stash"
		interact_lbl.text = "SAFE STASH  (SAVE)"
		_set_panel_bg(interact_btn, Color(0.72, 0.54, 0.08, 0.94), Color(1.0, 0.92, 0.42, 0.98))
		interact_btn.visible = true
		return

	if Vector2(shop_world_pos.x, shop_world_pos.z).distance_to(p_2d) < 4.0:
		interact_mode = "shop"
		interact_lbl.text = "SUPPLY PACK  ($100)"
		_set_panel_bg(interact_btn, Color(0.08, 0.56, 0.46, 0.92) if pocket_cash >= 100 else Color(0.24, 0.26, 0.30, 0.80), Color(0.65, 1.0, 0.88, 0.90))
		interact_btn.visible = true
		return

	interact_btn.visible = false


func _physics_process(delta: float) -> void:
	if game_state == "TITLE" or game_state == "ARMORY":
		cam_yaw += delta * 0.20
		cam_pivot.rotation.y = cam_yaw
		cam_pitch_node.rotation.x = deg_to_rad(-16.0)
		return

	if game_state == "PAUSED" or game_state == "BAG":
		return

	var w := _get_active_weapon()
	var w_id := String(w["id"])
	var spec: Dictionary = WEAPON_DB[w_id]
	var sniper_scoped := is_aiming and w_id == "sniper" and game_state == "PLAYING"
	var target_fov := float(spec["aim_fov"]) if is_aiming else 66.0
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

	if is_reloading:
		reload_timer -= delta
		action_bar_bg.visible = true
		action_bar_lbl.text = "RELOADING..."
		action_bar_fill.color = Color(0.95, 0.74, 0.15, 0.95)
		action_bar_fill.size.x = 198.0 * clampf(1.0 - reload_timer / float(spec["reload"]), 0.0, 1.0)
		if reload_timer <= 0.0:
			_finish_reload()
	elif is_healing:
		heal_timer -= delta
		action_bar_bg.visible = true
		action_bar_lbl.text = "HEALING +50 HP..."
		action_bar_fill.color = Color(0.18, 0.85, 0.38, 0.95)
		action_bar_fill.size.x = 198.0 * clampf(1.0 - heal_timer / HEAL_TIME, 0.0, 1.0)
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

	for slot in tracer_pool:
		if bool(slot["active"]):
			slot["ttl"] = float(slot["ttl"]) - delta
			if float(slot["ttl"]) <= 0.0:
				slot["active"] = false
				(slot["node"] as MeshInstance3D).visible = false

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
				lbl.position = scr - Vector2(90.0, 16.0)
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
			elif auto_run_locked:
				input_vec = Vector2(0.0, -1.0)

		var sprinting_now := (auto_run_locked or input_vec.y < -0.84) and not is_aiming and not is_crouching and not is_firing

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
		elif sprinting_now:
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

			walk_time += delta * (13.5 if sprinting_now else 9.0) * mag
			var swing := sin(walk_time) * (0.74 if sprinting_now else 0.48)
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
		_update_pickups_and_interact(delta)

	_update_enemies(delta)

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

		var w_pts: Array[Vector2] = []
		for gw in ground_weapons:
			var nd: Node3D = gw["node"]
			w_pts.append(Vector2(nd.position.x, nd.position.z))
		minimap.weapon_positions = w_pts

		var c_pts: Array[Vector2] = []
		for cr in search_crates:
			if not bool(cr["opened"]):
				var cp: Vector3 = cr["pos"]
				c_pts.append(Vector2(cp.x, cp.z))
		minimap.crate_positions = c_pts

		minimap.queue_redraw()

	fps_timer += delta
	if fps_timer >= 0.25:
		fps_timer = 0.0
		fps_label.text = "v0.6 | %d FPS" % Engine.get_frames_per_second()
