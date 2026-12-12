extends Node

const FLIP_CAR_FRONT: bool = false
const FLIP_CHAR_FRONT: bool = true
const FLIP_GUN_FRONT: bool = false

const TARGET_CAR_LENGTH: float = 4.50
const TARGET_PALM_HEIGHT: float = 6.80
const TARGET_OLIVE_HEIGHT: float = 4.20
const TARGET_CHAR_HEIGHT: float = 1.82
const TARGET_GUN_LENGTH: float = 0.86

var m
var applied: bool = false
var wait_frames: int = 12
var status_lbl: Label
var fps_shifted: bool = false

var animated_taxis: Array = []
var animated_chars: Array = []

var char_glb_path: String = ""
var char_packed_scene: PackedScene = null
var char_glb_bytes: PackedByteArray = PackedByteArray()
var char_bounds_cached: Dictionary = {}

var player_gun_pivot: Node3D = null
var gun_recoil_z: float = 0.0


func _ready() -> void:
	process_priority = 20
	m = get_parent()


func _process(delta: float) -> void:
	if not applied:
		wait_frames -= 1
		if wait_frames <= 0:
			applied = true
			_upgrade_lighting_aces()
			_fix_fps_label_pos()
			_upgrade_vehicles_to_glb()
			_upgrade_street_and_facade_pbr()
			_upgrade_trees_to_3d()
			_init_characters_and_weapon()
		return

	if m != null and "fps_label" in m and m.fps_label != null:
		m.fps_label.text = "BM v0.95 | %d FPS" % Engine.get_frames_per_second()

	_animate_taxi_wheels(delta)
	_update_character_animations(delta)
	_update_weapon_recoil(delta)


func _fix_fps_label_pos() -> void:
	if fps_shifted or m == null or not ("fps_label" in m) or m.fps_label == null:
		return
	fps_shifted = true
	m.fps_label.position.x -= 56.0


func _upgrade_lighting_aces() -> void:
	if m == null:
		return
	for ch in m.get_children():
		if ch is WorldEnvironment:
			var we: WorldEnvironment = ch as WorldEnvironment
			if we.environment != null:
				we.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
				we.environment.tonemap_exposure = 0.76
				we.environment.tonemap_white = 4.5
				we.environment.ambient_light_energy = 0.44
				we.environment.adjustment_enabled = true
				we.environment.adjustment_brightness = 0.94
				we.environment.adjustment_contrast = 1.12
				we.environment.adjustment_saturation = 1.14
		elif ch is DirectionalLight3D:
			var dl: DirectionalLight3D = ch as DirectionalLight3D
			dl.light_energy = minf(dl.light_energy, 1.05)
			dl.light_color = Color(1.0, 0.94, 0.84)


func _find_first_existing(paths: Array[String]) -> String:
	for p in paths:
		if ResourceLoader.exists(p) or FileAccess.file_exists(p):
			return p
	return ""


func _strip_embedded_cameras_and_lights(node: Node) -> void:
	var to_remove: Array[Node] = []
	for ch in node.get_children():
		if ch is Camera3D or ch is Light3D:
			to_remove.append(ch)
		else:
			_strip_embedded_cameras_and_lights(ch)
	for rem in to_remove:
		node.remove_child(rem)
		rem.queue_free()


func _instantiate_glb(path: String) -> Node3D:
	if path == "":
		return null
	var out: Node3D = null
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is PackedScene:
			var inst: Node = (res as PackedScene).instantiate()
			if inst is Node3D:
				out = inst as Node3D

	if out == null and FileAccess.file_exists(path):
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
		if bytes.size() > 0:
			var doc: GLTFDocument = GLTFDocument.new()
			var state: GLTFState = GLTFState.new()
			var err: Error = doc.append_from_buffer(bytes, "", state)
			if err == OK:
				var gen: Node = doc.generate_scene(state)
				if gen is Node3D:
					out = gen as Node3D

	if out != null:
		_strip_embedded_cameras_and_lights(out)
	return out


func _instantiate_cached_char() -> Node3D:
	var out: Node3D = null
	if char_packed_scene != null:
		var inst: Node = char_packed_scene.instantiate()
		if inst is Node3D:
			out = inst as Node3D
	elif char_glb_bytes.size() > 0:
		var doc: GLTFDocument = GLTFDocument.new()
		var state: GLTFState = GLTFState.new()
		var err: Error = doc.append_from_buffer(char_glb_bytes, "", state)
		if err == OK:
			var gen: Node = doc.generate_scene(state)
			if gen is Node3D:
				out = gen as Node3D
	if out != null:
		_strip_embedded_cameras_and_lights(out)
	return out


func _optimize_glb_for_mobile(node: Node, is_vehicle: bool) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			var surf_cnt: int = mi.mesh.get_surface_count()
			for i in range(surf_cnt):
				var mat: Material = mi.get_active_material(i)
				if mat is StandardMaterial3D:
					var sm: StandardMaterial3D = mat as StandardMaterial3D
					sm.clearcoat_enabled = false
					sm.ao_enabled = false
					sm.rim_enabled = false
					sm.subsurf_scatter_enabled = false
					sm.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
					if sm.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
						sm.cull_mode = BaseMaterial3D.CULL_BACK
					if is_vehicle:
						var mname: String = sm.resource_name.to_lower()
						if mname.contains("undercar") or mname.contains("parts") or mname.contains("material"):
							sm.normal_enabled = false
						if sm.emission_enabled and sm.emission_energy_multiplier > 2.0:
							sm.emission_energy_multiplier = 1.5
	for ch in node.get_children():
		_optimize_glb_for_mobile(ch, is_vehicle)


func _measure_meshes(node: Node, parent_xform: Transform3D, bounds: Dictionary) -> void:
	var cur_xform: Transform3D = parent_xform
	if node is Node3D:
		cur_xform = parent_xform * (node as Node3D).transform

	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if mi.mesh != null:
			var aabb: AABB = mi.mesh.get_aabb()
			var p: Vector3 = aabb.position
			var s: Vector3 = aabb.size
			var corners: Array[Vector3] = [
				p,
				p + Vector3(s.x, 0.0, 0.0),
				p + Vector3(0.0, s.y, 0.0),
				p + Vector3(0.0, 0.0, s.z),
				p + Vector3(s.x, s.y, 0.0),
				p + Vector3(s.x, 0.0, s.z),
				p + Vector3(0.0, s.y, s.z),
				p + s
			]
			for c in corners:
				var wc: Vector3 = cur_xform * c
				if not bool(bounds["valid"]):
					bounds["min"] = wc
					bounds["max"] = wc
					bounds["valid"] = true
				else:
					var bmin: Vector3 = bounds["min"]
					var bmax: Vector3 = bounds["max"]
					bounds["min"] = Vector3(minf(bmin.x, wc.x), minf(bmin.y, wc.y), minf(bmin.z, wc.z))
					bounds["max"] = Vector3(maxf(bmax.x, wc.x), maxf(bmax.y, wc.y), maxf(bmax.z, wc.z))

	for ch in node.get_children():
		_measure_meshes(ch, cur_xform, bounds)


func _show_lobby_note(txt: String, col: Color) -> void:
	if m == null or not ("lobby_root" in m) or m.lobby_root == null:
		return
	if status_lbl == null:
		status_lbl = Label.new()
		status_lbl.position = Vector2(20.0, 356.0)
		status_lbl.add_theme_font_size_override("font_size", 14)
		m.lobby_root.add_child(status_lbl)
	status_lbl.text = txt
	status_lbl.add_theme_color_override("font_color", col)


func _add_contact_shadow(cb: Node3D, sz: Vector3) -> void:
	if cb.get_node_or_null("ContactShadow") != null:
		return
	var smat: StandardMaterial3D = StandardMaterial3D.new()
	smat.albedo_color = Color(0.0, 0.0, 0.0, 0.42)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var bm: BoxMesh = BoxMesh.new()
	bm.size = sz

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "ContactShadow"
	mi.mesh = bm
	mi.material_override = smat
	mi.position = Vector3(0.0, 0.03, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cb.add_child(mi)


func _find_wheel_nodes(node: Node, out_wheels: Array) -> void:
	if node is Node3D:
		var nm: String = node.name.to_lower()
		if nm.contains("wfl") or nm.contains("wfr") or nm.contains("wrl") or nm.contains("wrr"):
			var is_left: bool = nm.contains("wfl") or nm.contains("wrl")
			out_wheels.append({"node": node as Node3D, "left": is_left})
	for ch in node.get_children():
		_find_wheel_nodes(ch, out_wheels)


func _animate_taxi_wheels(delta: float) -> void:
	for entry in animated_taxis:
		var cb: CharacterBody3D = entry["body"]
		if not is_instance_valid(cb):
			continue
		var fwd_dir: Vector3 = -cb.global_transform.basis.z
		var fwd_speed: float = cb.velocity.dot(fwd_dir)
		if absf(fwd_speed) < 0.08:
			continue
		var spin: float = (fwd_speed * delta) / 0.36
		var wlist: Array = entry["wheels"]
		for wi in wlist:
			var wn: Node3D = wi["node"]
			if is_instance_valid(wn):
				if bool(wi["left"]):
					wn.rotate_x(spin)
				else:
					wn.rotate_x(-spin)


func _convert_logan_to_civilian(node: Node, body_col: Color) -> void:
	if node is Node3D:
		var nm: String = node.name.to_lower()
		if nm.contains("sign"):
			(node as Node3D).visible = false
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh != null:
			for i in range(mi.mesh.get_surface_count()):
				var mat: Material = mi.get_active_material(i)
				if mat is StandardMaterial3D:
					var sm: StandardMaterial3D = mat as StandardMaterial3D
					if sm.resource_name.to_lower() == "body":
						var dup_mat: StandardMaterial3D = sm.duplicate() as StandardMaterial3D
						dup_mat.albedo_texture = null
						dup_mat.albedo_color = body_col
						dup_mat.metallic = 0.35
						dup_mat.roughness = 0.32
						mi.set_surface_override_material(i, dup_mat)
	for ch in node.get_children():
		_convert_logan_to_civilian(ch, body_col)


func _upgrade_vehicles_to_glb() -> void:
	if m == null:
		return
	var glb_path: String = _find_first_existing([
		"res://assets/models/taxi.glb",
		"res://assets/models/taxi_2.glb",
		"res://assets/models/Taxi.glb",
		"res://models/taxi.glb"
	])
	if glb_path == "":
		_show_lobby_note("3D TAXI: PUT taxi.glb IN assets/models/", Color(1.0, 0.65, 0.25))
		return

	var template: Node3D = _instantiate_glb(glb_path)
	if template == null:
		return

	_optimize_glb_for_mobile(template, true)
	var bounds: Dictionary = {"valid": false, "min": Vector3.ZERO, "max": Vector3.ZERO}
	_measure_meshes(template, Transform3D.IDENTITY, bounds)
	if not bool(bounds["valid"]):
		template.queue_free()
		return

	var bmin: Vector3 = bounds["min"]
	var bmax: Vector3 = bounds["max"]
	var bsize: Vector3 = bmax - bmin
	var bcenter: Vector3 = (bmin + bmax) * 0.5

	var rot_y: float = 0.0
	var horiz_len: float = bsize.z
	if bsize.x > bsize.z * 1.05:
		rot_y = PI * 0.5
		horiz_len = bsize.x
	if FLIP_CAR_FRONT:
		rot_y += PI
	var sc: float = TARGET_CAR_LENGTH / maxf(horiz_len, 0.001)

	animated_taxis.clear()
	var civ_colors: Array[Color] = [
		Color(0.12, 0.28, 0.58),
		Color(0.75, 0.77, 0.80),
		Color(0.58, 0.14, 0.16)
	]
	var civ_idx: int = 0

	for ch in m.get_children():
		if "cars" in ch:
			var car_list: Array = ch.cars
			for c in car_list:
				var cb: CharacterBody3D = c["body"]
				if not is_instance_valid(cb):
					continue
				var is_taxi: bool = String(c["name"]).contains("TAXI")

				var model_root: Node3D = template.duplicate() as Node3D
				if model_root == null:
					continue

				if not is_taxi:
					_convert_logan_to_civilian(model_root, civ_colors[civ_idx % civ_colors.size()])
					civ_idx += 1

				for sub in cb.get_children():
					if sub is MeshInstance3D:
						(sub as MeshInstance3D).visible = false

				var pivot: Node3D = Node3D.new()
				pivot.name = "Taxi3DModel"
				pivot.rotation.y = rot_y
				pivot.scale = Vector3(sc, sc, sc)

				model_root.position = Vector3(-bcenter.x, -bmin.y, -bcenter.z)
				pivot.add_child(model_root)
				cb.add_child(pivot)

				var wheels: Array = []
				_find_wheel_nodes(model_root, wheels)
				if not wheels.is_empty():
					animated_taxis.append({"body": cb, "wheels": wheels})

				_add_contact_shadow(cb, Vector3(2.20, 0.02, 4.55))

	template.queue_free()


func _hide_blocky_body_meshes(node: Node, root_body: Node) -> void:
	for ch in node.get_children():
		var nm: String = ch.name.to_lower()
		if nm == "char3dmodel" or nm == "gun3dmodel" or nm == "contactshadow":
			continue
		if ch is Camera3D or ch is SpringArm3D or ch is CollisionShape3D or ch is Label3D or ch is Sprite3D:
			continue
		if nm.contains("hp") or nm.contains("bar") or nm.contains("health") or nm.contains("muzzle") or nm.contains("flash"):
			continue
		if ch is MeshInstance3D:
			var mi: MeshInstance3D = ch as MeshInstance3D
			if mi.position.y > 1.95 and ch.get_parent() == root_body:
				continue
			mi.visible = false
		elif ch is Node3D:
			_hide_blocky_body_meshes(ch, root_body)


func _find_anim_player(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for ch in node.get_children():
		var found: AnimationPlayer = _find_anim_player(ch)
		if found != null:
			return found
	return null


func _pick_anim_name(ap: AnimationPlayer, keywords: Array[String], fallback_first: bool) -> String:
	if ap == null:
		return ""
	var list: PackedStringArray = ap.get_animation_list()
	for kw in keywords:
		for aname in list:
			if String(aname).to_lower().contains(kw):
				return String(aname)
	if fallback_first and list.size() > 0:
		return String(list[0])
	return ""


func _attach_3d_character(body: CharacterBody3D) -> Node3D:
	if not is_instance_valid(body) or body.get_node_or_null("Char3DModel") != null:
		return null
	if char_bounds_cached.is_empty():
		return null

	var model_root: Node3D = _instantiate_cached_char()
	if model_root == null:
		return null

	_optimize_glb_for_mobile(model_root, false)

	var bmin: Vector3 = char_bounds_cached["min"]
	var bmax: Vector3 = char_bounds_cached["max"]
	var bsize: Vector3 = bmax - bmin
	var bcenter: Vector3 = (bmin + bmax) * 0.5
	var sc: float = TARGET_CHAR_HEIGHT / maxf(bsize.y, 0.01)

	_hide_blocky_body_meshes(body, body)

	var pivot: Node3D = Node3D.new()
	pivot.name = "Char3DModel"
	pivot.rotation.y = PI if FLIP_CHAR_FRONT else 0.0
	pivot.scale = Vector3(sc, sc, sc)
	model_root.position = Vector3(-bcenter.x, -bmin.y, -bcenter.z)
	pivot.add_child(model_root)
	body.add_child(pivot)

	var ap: AnimationPlayer = _find_anim_player(model_root)
	var idle_a: String = _pick_anim_name(ap, ["idle_gun", "idle", "stand", "mixamo"], true)
	var run_a: String = _pick_anim_name(ap, ["run_shoot", "run", "sprint", "walk"], false)
	if ap != null:
		for aname in [idle_a, run_a]:
			if aname != "" and ap.has_animation(aname):
				ap.get_animation(aname).loop_mode = Animation.LOOP_LINEAR
		if idle_a != "":
			ap.play(idle_a)

	animated_chars.append({
		"body": body,
		"pivot": pivot,
		"ap": ap,
		"idle": idle_a,
		"run": run_a,
		"playing": idle_a,
		"phase": 0.0
	})
	_add_contact_shadow(body, Vector3(0.75, 0.02, 0.75))
	return pivot


func _attach_3d_gun_to_player() -> bool:
	if m == null or not ("player" in m) or not is_instance_valid(m.player):
		return false
	var gun_path: String = _find_first_existing([
		"res://assets/models/gun.glb",
		"res://assets/models/ak47.glb",
		"res://assets/models/rifle.glb",
		"res://assets/models/Gun.glb"
	])
	if gun_path == "":
		return false

	var gun_raw: Node3D = _instantiate_glb(gun_path)
	if gun_raw == null:
		return false

	_optimize_glb_for_mobile(gun_raw, false)
	var gb: Dictionary = {"valid": false, "min": Vector3.ZERO, "max": Vector3.ZERO}
	_measure_meshes(gun_raw, Transform3D.IDENTITY, gb)
	if not bool(gb["valid"]):
		gun_raw.queue_free()
		return false

	var bmin: Vector3 = gb["min"]
	var bmax: Vector3 = gb["max"]
	var bsize: Vector3 = bmax - bmin
	var bcenter: Vector3 = (bmin + bmax) * 0.5

	var rot_y: float = 0.0
	var gun_len: float = bsize.z
	if bsize.x > bsize.z * 1.1:
		rot_y = PI * 0.5
		gun_len = bsize.x
	if FLIP_GUN_FRONT:
		rot_y += PI
	var sc: float = TARGET_GUN_LENGTH / maxf(gun_len, 0.01)

	player_gun_pivot = Node3D.new()
	player_gun_pivot.name = "Gun3DModel"
	player_gun_pivot.position = Vector3(0.28, 1.16, -0.40)

	var inner: Node3D = Node3D.new()
	inner.rotation.y = rot_y
	inner.scale = Vector3(sc, sc, sc)
	gun_raw.position = Vector3(-bcenter.x, -bcenter.y, -bcenter.z)
	inner.add_child(gun_raw)
	player_gun_pivot.add_child(inner)
	m.player.add_child(player_gun_pivot)
	return true


func _init_characters_and_weapon() -> void:
	if m == null:
		return
	char_glb_path = _find_first_existing([
		"res://assets/models/player.glb",
		"res://assets/models/soldier.glb",
		"res://assets/models/swat.glb",
		"res://assets/models/Player.glb"
	])

	var char_ok: bool = false
	if char_glb_path != "":
		if ResourceLoader.exists(char_glb_path):
			var res: Resource = ResourceLoader.load(char_glb_path)
			if res is PackedScene:
				char_packed_scene = res as PackedScene
		if char_packed_scene == null and FileAccess.file_exists(char_glb_path):
			char_glb_bytes = FileAccess.get_file_as_bytes(char_glb_path)

		var probe: Node3D = _instantiate_cached_char()
		if probe != null:
			var b: Dictionary = {"valid": false, "min": Vector3.ZERO, "max": Vector3.ZERO}
			_measure_meshes(probe, Transform3D.IDENTITY, b)
			probe.queue_free()
			if bool(b["valid"]):
				char_bounds_cached = b
				if "player" in m and is_instance_valid(m.player):
					_attach_3d_character(m.player)
					char_ok = true

	var gun_ok: bool = _attach_3d_gun_to_player()

	if char_ok and gun_ok:
		_show_lobby_note("3D REALISM: LOGAN + SWAT + AK47 READY", Color(0.45, 1.0, 0.62))
	elif char_ok:
		_show_lobby_note("3D SWAT READY | ADD gun.glb", Color(0.95, 0.85, 0.35))
	elif gun_ok:
		_show_lobby_note("3D AK47 READY | ADD player.glb", Color(0.95, 0.85, 0.35))
	else:
		_show_lobby_note("3D CARS READY | ADD player.glb & gun.glb", Color(1.0, 0.72, 0.30))


func _update_character_animations(delta: float) -> void:
	for entry in animated_chars:
		var cb: CharacterBody3D = entry["body"]
		var pv: Node3D = entry["pivot"]
		if not is_instance_valid(cb) or not is_instance_valid(pv):
			continue
		var spd: float = Vector2(cb.velocity.x, cb.velocity.z).length()
		var ap: AnimationPlayer = entry["ap"]
		var idle_a: String = String(entry["idle"])
		var run_a: String = String(entry["run"])

		if ap != null and run_a != "":
			var target: String = run_a if spd > 0.45 else idle_a
			if target != "" and String(entry["playing"]) != target:
				ap.play(target, 0.14)
				entry["playing"] = target
			ap.speed_scale = clampf(spd / 5.5, 0.85, 1.45) if target == run_a else 1.0
		else:
			if spd > 0.45:
				entry["phase"] = float(entry["phase"]) + delta * 11.5
				pv.position.y = absf(sin(float(entry["phase"]))) * 0.08
				pv.rotation.z = sin(float(entry["phase"])) * 0.045
			else:
				pv.position.y = lerpf(pv.position.y, 0.0, delta * 10.0)
				pv.rotation.z = lerpf(pv.rotation.z, 0.0, delta * 10.0)


func _update_weapon_recoil(delta: float) -> void:
	if player_gun_pivot == null or not is_instance_valid(player_gun_pivot) or m == null:
		return
	var is_firing: bool = false
	if "is_shooting" in m and bool(m.is_shooting):
		is_firing = true
	if is_firing:
		gun_recoil_z = lerpf(gun_recoil_z, 0.08, delta * 26.0)
	else:
		gun_recoil_z = lerpf(gun_recoil_z, 0.0, delta * 14.0)
	player_gun_pivot.position = Vector3(0.28, 1.16, -0.40 + gun_recoil_z)


func _hash_n(x: int, y: int) -> float:
	var n: int = (x * 374761393 + y * 668265263) ^ (x * y * 1274126177)
	n = (n ^ (n >> 13)) * 1274126177
	return float(n & 0xFF) / 255.0


func _build_normal_from_height(heights: PackedFloat32Array, sz: int, strength: float) -> ImageTexture:
	var nimg: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		var ym: int = (y - 1 + sz) % sz
		var yp: int = (y + 1) % sz
		for x in range(sz):
			var xm: int = (x - 1 + sz) % sz
			var xp: int = (x + 1) % sz
			var dx: float = (heights[y * sz + xp] - heights[y * sz + xm]) * strength
			var dy: float = (heights[yp * sz + x] - heights[ym * sz + x]) * strength
			var n: Vector3 = Vector3(-dx, -dy, 1.0).normalized()
			nimg.set_pixel(x, y, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, 1.0))
	nimg.generate_mipmaps()
	return ImageTexture.create_from_image(nimg)


func _upgrade_street_and_facade_pbr() -> void:
	if m == null:
		return
	var oh_node: Node = null
	for ch in m.get_children():
		if "mat_asphalt" in ch and "facade_mats" in ch:
			oh_node = ch
			break
	if oh_node == null:
		return

	var sz: int = 128

	if oh_node.mat_asphalt != null:
		var img_a: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
		var ha: PackedFloat32Array = PackedFloat32Array()
		ha.resize(sz * sz)
		for y in range(sz):
			for x in range(sz):
				var fine: float = _hash_n(x, y)
				var coarse: float = _hash_n(x / 4, y / 4)
				var wear: float = 0.025 * sin(float(x) * 0.098)
				var crack: float = 0.0
				if ((x + y * 2) % 97) == 0 and coarse > 0.55:
					crack = -0.07
				var val: float = clampf(0.13 + fine * 0.06 + coarse * 0.03 + wear + crack, 0.06, 0.24)
				img_a.set_pixel(x, y, Color(val, val, val + 0.01, 1.0))
				ha[y * sz + x] = fine * 0.55 + coarse * 0.45 + crack * 2.5
		img_a.generate_mipmaps()
		var ma: StandardMaterial3D = oh_node.mat_asphalt as StandardMaterial3D
		ma.albedo_texture = ImageTexture.create_from_image(img_a)
		ma.normal_enabled = true
		ma.normal_texture = _build_normal_from_height(ha, sz, 2.2)
		ma.normal_scale = 0.65
		ma.roughness = 0.88

	if oh_node.mat_ground != null:
		var img_g: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
		var hg: PackedFloat32Array = PackedFloat32Array()
		hg.resize(sz * sz)
		for y in range(sz):
			for x in range(sz):
				var fine: float = _hash_n(x, y)
				var tile_var: float = (_hash_n(x / 32, y / 32) - 0.5) * 0.05
				var groove: bool = (x % 32) <= 1 or (y % 32) <= 1
				var c: Color = Color(0.41 + tile_var + fine * 0.04, 0.36 + tile_var + fine * 0.04, 0.30 + tile_var + fine * 0.03, 1.0)
				var hval: float = 0.75 + fine * 0.2
				if groove:
					c = c.darkened(0.26)
					hval = 0.15
				img_g.set_pixel(x, y, c)
				hg[y * sz + x] = hval
		img_g.generate_mipmaps()
		var mg: StandardMaterial3D = oh_node.mat_ground as StandardMaterial3D
		mg.albedo_texture = ImageTexture.create_from_image(img_g)
		mg.normal_enabled = true
		mg.normal_texture = _build_normal_from_height(hg, sz, 2.4)
		mg.normal_scale = 0.60
		mg.roughness = 0.94

	if oh_node.mat_curb != null:
		var img_c: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
		var hc: PackedFloat32Array = PackedFloat32Array()
		hc.resize(sz * sz)
		for y in range(sz):
			for x in range(sz):
				var fine: float = (_hash_n(x, y) - 0.5) * 0.07
				var is_red: bool = ((x / 32) % 2) == 0
				var joint: bool = (x % 32) == 0
				var c: Color = Color(0.70 + fine, 0.14 + fine * 0.3, 0.12 + fine * 0.3, 1.0) if is_red else Color(0.78 + fine, 0.76 + fine, 0.72 + fine, 1.0)
				var hval: float = 0.8 + fine
				if joint:
					c = c.darkened(0.32)
					hval = 0.1
				img_c.set_pixel(x, y, c)
				hc[y * sz + x] = hval
		img_c.generate_mipmaps()
		var mc: StandardMaterial3D = oh_node.mat_curb as StandardMaterial3D
		mc.albedo_texture = ImageTexture.create_from_image(img_c)
		mc.normal_enabled = true
		mc.normal_texture = _build_normal_from_height(hc, sz, 2.0)
		mc.normal_scale = 0.50
		mc.roughness = 0.88

	var palettes: Array = [
		[Color(0.74, 0.57, 0.37), Color(0.84, 0.78, 0.68), Color(0.28, 0.21, 0.15)],
		[Color(0.68, 0.41, 0.31), Color(0.82, 0.76, 0.68), Color(0.22, 0.32, 0.26)],
		[Color(0.76, 0.71, 0.62), Color(0.60, 0.46, 0.33), Color(0.18, 0.26, 0.36)]
	]
	var fmats: Array = oh_node.facade_mats
	for idx in range(mini(fmats.size(), palettes.size())):
		var base_c: Color = palettes[idx][0]
		var trim_c: Color = palettes[idx][1]
		var shut_c: Color = palettes[idx][2]
		var img_f: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
		var hf: PackedFloat32Array = PackedFloat32Array()
		hf.resize(sz * sz)
		for y in range(sz):
			for x in range(sz):
				var stucco: float = (_hash_n(x, y) - 0.5) * 0.06 + (_hash_n(x / 2, y / 2) - 0.5) * 0.04
				var col: Color = Color(
					clampf(base_c.r + stucco, 0.0, 1.0),
					clampf(base_c.g + stucco, 0.0, 1.0),
					clampf(base_c.b + stucco, 0.0, 1.0),
					1.0
				)
				var hval: float = 0.72 + stucco * 1.4

				if y < 6 or (y >= 62 and y < 67):
					col = trim_c.darkened(0.05)
					hval = 0.95
				elif y == 6 or y == 7 or y == 67 or y == 68:
					col = col.darkened(0.22)
					hval = 0.55
				else:
					var lx: int = x % 64
					var ly: int = y % 64
					if lx >= 12 and lx <= 52 and ly >= 14 and ly <= 50:
						if lx <= 18 or lx >= 46:
							col = shut_c.darkened(0.08 if (ly % 4 == 0) else 0.0)
							hval = 0.86
						elif lx <= 21 or lx >= 43 or ly <= 17 or ly >= 47:
							col = trim_c
							hval = 0.90
						else:
							var refl: float = float(50 - ly) / 36.0 * 0.14
							col = Color(0.07 + refl * 0.5, 0.12 + refl * 0.8, 0.19 + refl, 1.0)
							hval = 0.15
							if lx == 32 or ly == 32:
								col = Color(0.24, 0.20, 0.16, 1.0)
								hval = 0.45
				img_f.set_pixel(x, y, col)
				hf[y * sz + x] = hval
		img_f.generate_mipmaps()
		var fm: StandardMaterial3D = fmats[idx] as StandardMaterial3D
		fm.albedo_texture = ImageTexture.create_from_image(img_f)
		fm.normal_enabled = true
		fm.normal_texture = _build_normal_from_height(hf, sz, 2.5)
		fm.normal_scale = 0.72
		fm.roughness = 0.88

	var map_root: Node = m.get_node_or_null("OuledHamdanMap")
	if map_root != null:
		_clean_curb_intersections(map_root)


func _clean_curb_intersections(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh is BoxMesh:
			var sz: Vector3 = (mi.mesh as BoxMesh).size
			if absf(sz.x - 0.45) < 0.03 and absf(sz.y - 0.20) < 0.03 and sz.z > 3.5:
				mi.scale.z = 0.76
	for ch in node.get_children():
		_clean_curb_intersections(ch)


func _build_smooth_olive_fallback() -> Node3D:
	var root: Node3D = Node3D.new()
	var m_trunk: StandardMaterial3D = StandardMaterial3D.new()
	m_trunk.albedo_color = Color(0.36, 0.25, 0.16)
	m_trunk.roughness = 0.95

	var m_leaf: StandardMaterial3D = StandardMaterial3D.new()
	m_leaf.albedo_color = Color(0.24, 0.39, 0.19)
	m_leaf.roughness = 0.88

	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 0.14
	cyl.bottom_radius = 0.24
	cyl.height = 2.2
	cyl.radial_segments = 8
	var tmi: MeshInstance3D = MeshInstance3D.new()
	tmi.mesh = cyl
	tmi.material_override = m_trunk
	tmi.position = Vector3(0.0, 1.1, 0.0)
	tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tmi)

	var offsets: Array[Vector3] = [
		Vector3(0.0, 2.8, 0.0),
		Vector3(0.7, 2.45, 0.35),
		Vector3(-0.65, 2.5, -0.3)
	]
	var radii: Array[float] = [1.25, 0.95, 0.92]
	for i in range(offsets.size()):
		var sph: SphereMesh = SphereMesh.new()
		sph.radius = radii[i]
		sph.height = radii[i] * 1.55
		sph.radial_segments = 10
		sph.rings = 6
		var lmi: MeshInstance3D = MeshInstance3D.new()
		lmi.mesh = sph
		lmi.material_override = m_leaf
		lmi.position = offsets[i]
		lmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(lmi)
	return root


func _build_smooth_palm_fallback() -> Node3D:
	var root: Node3D = Node3D.new()
	var m_trunk: StandardMaterial3D = StandardMaterial3D.new()
	m_trunk.albedo_color = Color(0.42, 0.30, 0.19)
	m_trunk.roughness = 0.95

	var m_leaf: StandardMaterial3D = StandardMaterial3D.new()
	m_leaf.albedo_color = Color(0.18, 0.44, 0.15)
	m_leaf.roughness = 0.85

	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 0.15
	cyl.bottom_radius = 0.28
	cyl.height = 5.8
	cyl.radial_segments = 8
	var tmi: MeshInstance3D = MeshInstance3D.new()
	tmi.mesh = cyl
	tmi.material_override = m_trunk
	tmi.position = Vector3(0.0, 2.9, 0.0)
	tmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tmi)

	for i in range(6):
		var ang: float = float(i) * (TAU / 6.0)
		var frond: BoxMesh = BoxMesh.new()
		frond.size = Vector3(0.55, 0.12, 2.4)
		var fmi: MeshInstance3D = MeshInstance3D.new()
		fmi.mesh = frond
		fmi.material_override = m_leaf
		fmi.position = Vector3(sin(ang) * 1.15, 5.75, cos(ang) * 1.15)
		fmi.rotation = Vector3(-0.34, ang, 0.0)
		fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(fmi)
	return root


func _prepare_tree_template(glb_path: String, target_h: float, fallback_is_palm: bool) -> Node3D:
	var raw: Node3D = _instantiate_glb(glb_path)
	if raw == null:
		return _build_smooth_palm_fallback() if fallback_is_palm else _build_smooth_olive_fallback()

	_optimize_glb_for_mobile(raw, false)
	var bounds: Dictionary = {"valid": false, "min": Vector3.ZERO, "max": Vector3.ZERO}
	_measure_meshes(raw, Transform3D.IDENTITY, bounds)
	if not bool(bounds["valid"]):
		raw.queue_free()
		return _build_smooth_palm_fallback() if fallback_is_palm else _build_smooth_olive_fallback()

	var bmin: Vector3 = bounds["min"]
	var bmax: Vector3 = bounds["max"]
	var bsize: Vector3 = bmax - bmin
	var bcenter: Vector3 = (bmin + bmax) * 0.5
	var sc: float = target_h / maxf(bsize.y, 0.01)

	var holder: Node3D = Node3D.new()
	holder.scale = Vector3(sc, sc, sc)
	raw.position = Vector3(-bcenter.x, -bmin.y, -bcenter.z)
	holder.add_child(raw)
	return holder


func _collect_blocky_trees(node: Node, palm_spots: Array, olive_spots: Array) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh is BoxMesh:
			var sz: Vector3 = (mi.mesh as BoxMesh).size
			if absf(sz.x - 0.42) < 0.02 and absf(sz.y - 5.6) < 0.05:
				palm_spots.append({"parent": mi.get_parent(), "pos": Vector3(mi.position.x, 0.0, mi.position.z)})
				mi.visible = false
			elif (absf(sz.x - 3.4) < 0.05 and absf(sz.y - 0.45) < 0.03) or (absf(sz.z - 3.4) < 0.05 and absf(sz.y - 0.45) < 0.03):
				mi.visible = false
			elif absf(sz.x - 0.38) < 0.02 and absf(sz.y - 2.4) < 0.05:
				olive_spots.append({"parent": mi.get_parent(), "pos": Vector3(mi.position.x, 0.0, mi.position.z)})
				mi.visible = false
			elif absf(sz.x - 2.3) < 0.05 and absf(sz.y - 1.8) < 0.05:
				mi.visible = false

	for ch in node.get_children():
		_collect_blocky_trees(ch, palm_spots, olive_spots)


func _upgrade_trees_to_3d() -> void:
	if m == null:
		return
	var map_root: Node = m.get_node_or_null("OuledHamdanMap")
	if map_root == null:
		return

	var palm_spots: Array = []
	var olive_spots: Array = []
	_collect_blocky_trees(map_root, palm_spots, olive_spots)

	var palm_path: String = _find_first_existing([
		"res://assets/models/palm.glb",
		"res://assets/models/Palm.glb",
		"res://assets/models/palm_tree.glb"
	])
	var olive_path: String = _find_first_existing([
		"res://assets/models/tree.glb",
		"res://assets/models/olive.glb",
		"res://assets/models/Tree.glb",
		"res://assets/models/olive_tree.glb"
	])

	var palm_tpl: Node3D = _prepare_tree_template(palm_path, TARGET_PALM_HEIGHT, true)
	var olive_tpl: Node3D = _prepare_tree_template(olive_path, TARGET_OLIVE_HEIGHT, false)

	var idx: int = 0
	for spot in palm_spots:
		var par: Node = spot["parent"]
		if is_instance_valid(par):
			var inst: Node3D = palm_tpl.duplicate() as Node3D
			inst.position = spot["pos"]
			inst.rotation.y = float(idx) * 1.15
			var s_var: float = 0.90 + float(idx % 4) * 0.07
			inst.scale *= s_var
			par.add_child(inst)
			idx += 1

	for spot in olive_spots:
		var par: Node = spot["parent"]
		if is_instance_valid(par):
			var inst: Node3D = olive_tpl.duplicate() as Node3D
			inst.position = spot["pos"]
			inst.rotation.y = float(idx) * 1.37
			var s_var: float = 0.88 + float(idx % 3) * 0.08
			inst.scale *= s_var
			par.add_child(inst)
			idx += 1

	palm_tpl.queue_free()
	olive_tpl.queue_free()
