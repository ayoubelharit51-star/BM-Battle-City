extends Node

var m
var applied: bool = false
var wait_frames: int = 4
var label_timer: float = 0.0

var mat_asphalt: StandardMaterial3D
var mat_ground: StandardMaterial3D
var mat_curb: StandardMaterial3D
var mat_wall: StandardMaterial3D
var facade_mats: Array[StandardMaterial3D] = []


func _ready() -> void:
	m = get_parent()


func _process(delta: float) -> void:
	if not applied:
		wait_frames -= 1
		if wait_frames <= 0:
			applied = true
			_apply_city_realism()
			_build_atlas_horizon()
			_tune_atlas_lighting()
		return

	label_timer += delta
	if label_timer >= 0.25:
		label_timer = 0.0
		if m != null and "fps_label" in m and m.fps_label != null:
			m.fps_label.text = "v0.8 FULL | %d FPS" % Engine.get_frames_per_second()
		if m != null and String(m.game_state) == "TITLE" and "lobby_profile_lbl" in m and m.lobby_profile_lbl != null:
			m.lobby_profile_lbl.text = "BM: BATTLE CITY  •  BENI MELLAL v0.8"


func _make_triplanar_mat(tex: ImageTexture, scale_val: float, rough: float) -> StandardMaterial3D:
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = rough
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3(scale_val, scale_val, scale_val)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return mat


func _hash_noise(x: int, y: int) -> float:
	var n: int = (x * 374761393 + y * 668265263) ^ (x * y * 1274126177)
	n = (n ^ (n >> 13)) * 1274126177
	return float(n & 0xFF) / 255.0


func _make_asphalt_tex() -> ImageTexture:
	var sz: int = 128
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var fine: float = (_hash_noise(x, y) - 0.5) * 0.09
			var coarse: float = (_hash_noise(x / 4, y / 4) - 0.5) * 0.05
			var v: float = clampf(0.19 + fine + coarse, 0.11, 0.30)
			img.set_pixel(x, y, Color(v, v, v + 0.012, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _make_ground_tex() -> ImageTexture:
	var sz: int = 128
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var n: float = (_hash_noise(x, y) - 0.5) * 0.06
			var base: Color = Color(0.56 + n, 0.52 + n, 0.45 + n, 1.0)
			if (x % 32) == 0 or (y % 32) == 0:
				base = base.darkened(0.15)
			img.set_pixel(x, y, base)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _make_curb_tex() -> ImageTexture:
	var sz: int = 128
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var n: float = (_hash_noise(x, y) - 0.5) * 0.04
			if y < 34:
				var is_red: bool = ((x / 32) % 2) == 0
				var c: Color = Color(0.78 + n, 0.14, 0.14, 1.0) if is_red else Color(0.92 + n, 0.91 + n, 0.88 + n, 1.0)
				img.set_pixel(x, y, c)
			else:
				var tile: Color = Color(0.75 + n, 0.71 + n, 0.65 + n, 1.0)
				if (x % 32) == 0 or (y % 32) == 0:
					tile = tile.darkened(0.16)
				img.set_pixel(x, y, tile)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _make_facade_tex(base_col: Color, trim_col: Color) -> ImageTexture:
	var sz: int = 128
	var img: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var n: float = (_hash_noise(x, y) - 0.5) * 0.055
			var col: Color = Color(
				clampf(base_col.r + n, 0.0, 1.0),
				clampf(base_col.g + n, 0.0, 1.0),
				clampf(base_col.b + n, 0.0, 1.0),
				1.0
			)
			if y < 8 or (y >= 62 and y < 68):
				col = trim_col.darkened(0.06)
			else:
				var lx: int = x % 64
				var ly: int = y % 64
				if lx >= 16 and lx <= 48 and ly >= 16 and ly <= 50:
					if lx <= 19 or lx >= 45 or ly <= 19 or ly >= 47:
						col = trim_col
					else:
						var grad: float = float(ly - 20) / 28.0
						col = Color(0.10 + grad * 0.06, 0.15 + grad * 0.08, 0.22 + grad * 0.08, 1.0)
						if lx == 32 or ly == 33:
							col = Color(0.18, 0.16, 0.14, 1.0)
			img.set_pixel(x, y, col)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _init_materials() -> void:
	mat_asphalt = _make_triplanar_mat(_make_asphalt_tex(), 0.22, 0.92)
	mat_ground = _make_triplanar_mat(_make_ground_tex(), 0.20, 0.95)
	mat_curb = _make_triplanar_mat(_make_curb_tex(), 0.35, 0.85)

	# Beni Mellal architectural tones: Ochre, Atlas Terracotta, Warm Cream
	facade_mats.append(_make_triplanar_mat(_make_facade_tex(Color(0.84, 0.66, 0.44), Color(0.94, 0.89, 0.78)), 0.16, 0.86))
	facade_mats.append(_make_triplanar_mat(_make_facade_tex(Color(0.79, 0.49, 0.38), Color(0.93, 0.87, 0.79)), 0.16, 0.86))
	facade_mats.append(_make_triplanar_mat(_make_facade_tex(Color(0.88, 0.82, 0.72), Color(0.70, 0.54, 0.38)), 0.16, 0.86))

	var wall_tex: ImageTexture = _make_ground_tex()
	mat_wall = _make_triplanar_mat(wall_tex, 0.30, 0.88)
	mat_wall.albedo_color = Color(0.94, 0.85, 0.72)


func _collect_skip_nodes() -> Dictionary:
	var skip: Dictionary = {}
	if m == null:
		return skip
	if "player" in m and m.player != null:
		skip[m.player] = true
	if "search_crates" in m:
		for cr in m.search_crates:
			if "node" in cr and is_instance_valid(cr["node"]):
				skip[cr["node"]] = true
	if "ground_weapons" in m:
		for gw in m.ground_weapons:
			if "node" in gw and is_instance_valid(gw["node"]):
				skip[gw["node"]] = true
	if "pickups" in m:
		for pk in m.pickups:
			if "node" in pk and is_instance_valid(pk["node"]):
				skip[pk["node"]] = true
	return skip


func _paint_recursive(node: Node, skip: Dictionary) -> void:
	if node == null or skip.has(node):
		return
	if node is CharacterBody3D or node is Area3D or node.name == "AtlasHorizon":
		return
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if mi.mesh is BoxMesh:
			var bm: BoxMesh = mi.mesh as BoxMesh
			var sx: float = bm.size.x * absf(mi.scale.x)
			var sy: float = bm.size.y * absf(mi.scale.y)
			var sz: float = bm.size.z * absf(mi.scale.z)
			var max_h: float = maxf(sx, sz)
			var min_h: float = minf(sx, sz)

			var orig_v: float = 0.5
			var orig_sat: float = 0.0
			var orig_col: Color = Color(0.5, 0.5, 0.5)
			var existing_mat: Material = mi.material_override if mi.material_override != null else mi.get_active_material(0)
			if existing_mat is StandardMaterial3D:
				var sm: StandardMaterial3D = existing_mat as StandardMaterial3D
				if sm.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					return
				orig_col = sm.albedo_color
				orig_v = orig_col.v
				orig_sat = orig_col.s

			# Protect white road stripes, green trees, fountain water, and gold vault
			if orig_v > 0.85 and sy < 0.25 and min_h < 1.2:
				return
			if orig_col.g > orig_col.r + 0.12 and orig_col.g > orig_col.b + 0.08:
				return
			if orig_sat > 0.45 and max_h < 12.0:
				return

			if sy <= 0.9 and max_h >= 16.0:
				if orig_v < 0.36:
					mi.material_override = mat_asphalt
				elif min_h >= 36.0:
					mi.material_override = mat_ground
				else:
					mi.material_override = mat_asphalt
			elif sy <= 1.2 and max_h >= 5.0 and min_h <= 4.5:
				mi.material_override = mat_curb
			elif sy >= 3.0 and sx >= 2.6 and sz >= 2.6:
				var gp: Vector3 = mi.global_position
				var idx: int = int(abs(round(gp.x * 3.0 + gp.z * 7.0))) % facade_mats.size()
				mi.material_override = facade_mats[idx]
			elif sy >= 1.2 and sy < 3.0 and max_h >= 3.0:
				mi.material_override = mat_wall

	for ch in node.get_children():
		_paint_recursive(ch, skip)


func _apply_city_realism() -> void:
	if m == null:
		return
	_init_materials()
	var skip: Dictionary = _collect_skip_nodes()
	_paint_recursive(m, skip)


func _build_atlas_horizon() -> void:
	if m == null or m.get_node_or_null("AtlasHorizon") != null:
		return
	var holder: Node3D = Node3D.new()
	holder.name = "AtlasHorizon"
	m.add_child(holder)

	var mat_mtn_near: StandardMaterial3D = StandardMaterial3D.new()
	mat_mtn_near.albedo_color = Color(0.58, 0.45, 0.39)
	mat_mtn_near.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var mat_mtn_far: StandardMaterial3D = StandardMaterial3D.new()
	mat_mtn_far.albedo_color = Color(0.49, 0.44, 0.48)
	mat_mtn_far.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var peak_count: int = 16
	for i in range(peak_count):
		var ang: float = (float(i) / float(peak_count)) * TAU
		var dist: float = 138.0 if (i % 2 == 0) else 156.0
		var h: float = 34.0 + float((i * 19) % 32)
		var rad: float = 28.0 + float((i * 11) % 18)

		var cm: CylinderMesh = CylinderMesh.new()
		cm.top_radius = 1.8
		cm.bottom_radius = rad
		cm.height = h
		cm.radial_segments = 5

		var mi: MeshInstance3D = MeshInstance3D.new()
		mi.mesh = cm
		mi.material_override = mat_mtn_near if (i % 2 == 0) else mat_mtn_far
		mi.position = Vector3(cos(ang) * dist, h * 0.42, sin(ang) * dist)
		mi.rotation.y = float(i) * 0.7
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)

	# Ain Asserdoun Kasbah landmark silhouette on the Atlas ridge
	var kasbah_mat: StandardMaterial3D = StandardMaterial3D.new()
	kasbah_mat.albedo_color = Color(0.92, 0.86, 0.76)
	kasbah_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var kb: MeshInstance3D = MeshInstance3D.new()
	var kbm: BoxMesh = BoxMesh.new()
	kbm.size = Vector3(8.5, 5.0, 5.5)
	kb.mesh = kbm
	kb.material_override = kasbah_mat
	kb.position = Vector3(95.0, 26.0, -96.0)
	kb.rotation.y = deg_to_rad(38.0)
	kb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(kb)


func _tune_atlas_lighting() -> void:
	if m == null:
		return
	for ch in m.get_children():
		if ch is DirectionalLight3D:
			var dl: DirectionalLight3D = ch as DirectionalLight3D
			dl.light_color = Color(1.0, 0.94, 0.82)
			dl.light_energy = 1.22
		elif ch is WorldEnvironment:
			var we: WorldEnvironment = ch as WorldEnvironment
			if we.environment != null:
				we.environment.ambient_light_color = Color(0.86, 0.84, 0.78)
				we.environment.fog_enabled = true
				we.environment.fog_light_color = Color(0.84, 0.82, 0.76)
				we.environment.fog_density = 0.0028
