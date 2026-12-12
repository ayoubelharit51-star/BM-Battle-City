extends Node

var m
var built: bool = false
var wait_frames: int = 8
var use_ouled_hamdan: bool = true
var prev_state: String = ""

var map_root: Node3D
var chunks: Dictionary = {}
var old_city_nodes: Array = []
var old_city_cols: Array = []

var road_segments: Array = []
var road_spawn_points: Array = []
var building_rects: Array = []

var mat_asphalt: StandardMaterial3D
var mat_stripe: StandardMaterial3D
var mat_curb: StandardMaterial3D
var mat_ground: StandardMaterial3D
var mat_roof: StandardMaterial3D
var mat_ramp: StandardMaterial3D
var mat_trunk: StandardMaterial3D
var mat_olive: StandardMaterial3D
var mat_palm: StandardMaterial3D
var facade_mats: Array[StandardMaterial3D] = []
var awning_mats: Array[StandardMaterial3D] = []

var lobby_map_btn: Panel
var lobby_map_lbl: Label
var loc_pill: Panel
var loc_lbl: Label


func _ready() -> void:
	process_priority = 10
	m = get_parent()
	_build_ui()
	get_viewport().size_changed.connect(_layout_ui)
	_layout_ui.call_deferred()


func _process(_delta: float) -> void:
	if not built:
		wait_frames -= 1
		if wait_frames <= 0:
			built = true
			_init_ouled_hamdan()
		return

	if m != null and "fps_label" in m and m.fps_label != null:
		var tag: String = "OULED HAMDAN v0.85" if use_ouled_hamdan else "CLASSIC v0.85"
		m.fps_label.text = "%s | %d FPS" % [tag, Engine.get_frames_per_second()]

	if m == null:
		return
	var st: String = String(m.game_state)
	if loc_pill != null:
		loc_pill.visible = (st == "PLAYING") and use_ouled_hamdan

	if st == "PLAYING" and (prev_state == "TITLE" or prev_state == "DEAD"):
		if use_ouled_hamdan:
			_place_entities_on_streets.call_deferred()
	prev_state = st


func _make_btn(sz: Vector2, bg: Color, border: Color, txt: String, font_sz: int = 15, rad: int = 10) -> Panel:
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
	if m == null:
		return
	if "lobby_root" in m and m.lobby_root != null:
		lobby_map_btn = _make_btn(
			Vector2(210, 48),
			Color(0.54, 0.34, 0.10, 0.92),
			Color(1.0, 0.84, 0.38, 0.94),
			"MAP: OULED HAMDAN",
			15,
			12
		)
		lobby_map_lbl = lobby_map_btn.get_node("Lbl") as Label
		m.lobby_root.add_child(lobby_map_btn)

	if "hud_layer_root" in m and m.hud_layer_root != null:
		loc_pill = _make_btn(
			Vector2(212, 26),
			Color(0.06, 0.08, 0.12, 0.78),
			Color(0.98, 0.78, 0.16, 0.85),
			"OULED HAMDAN • BENI MELLAL",
			11,
			7
		)
		loc_lbl = loc_pill.get_node("Lbl") as Label
		loc_pill.visible = false
		m.hud_layer_root.add_child(loc_pill)


func _layout_ui() -> void:
	if lobby_map_btn != null:
		lobby_map_btn.position = Vector2(20.0, 300.0)
	if loc_pill != null:
		if m != null and "minimap" in m and m.minimap != null:
			loc_pill.position = Vector2(m.minimap.position.x, m.minimap.position.y + m.minimap.size.y + 6.0)
		else:
			loc_pill.position = Vector2(18.0, 186.0)


func _input(event: InputEvent) -> void:
	if m == null or String(m.game_state) != "TITLE":
		return
	if event is InputEventScreenTouch:
		var tev: InputEventScreenTouch = event as InputEventScreenTouch
		if tev.pressed and lobby_map_btn != null and lobby_map_btn.get_global_rect().has_point(tev.position):
			_toggle_map_mode()
			get_viewport().set_input_as_handled()


func _toggle_map_mode() -> void:
	use_ouled_hamdan = not use_ouled_hamdan
	_apply_map_visibility()
	var sb: StyleBoxFlat = lobby_map_btn.get_theme_stylebox("panel") as StyleBoxFlat
	if use_ouled_hamdan:
		lobby_map_lbl.text = "MAP: OULED HAMDAN"
		if sb:
			sb.bg_color = Color(0.54, 0.34, 0.10, 0.92)
			sb.border_color = Color(1.0, 0.84, 0.38, 0.94)
	else:
		lobby_map_lbl.text = "MAP: CLASSIC CITY"
		if sb:
			sb.bg_color = Color(0.16, 0.22, 0.30, 0.88)
			sb.border_color = Color(0.65, 0.78, 0.94, 0.88)


func _hash_noise(x: int, y: int) -> float:
	var n: int = (x * 374761393 + y * 668265263) ^ (x * y * 1274126177)
	n = (n ^ (n >> 13)) * 1274126177
	return float(n & 0xFF) / 255.0


func _make_tri_mat(tex: ImageTexture, scale_val: float, rough: float) -> StandardMaterial3D:
	var mt: StandardMaterial3D = StandardMaterial3D.new()
	mt.albedo_texture = tex
	mt.roughness = rough
	mt.uv1_triplanar = true
	mt.uv1_world_triplanar = true
	mt.uv1_scale = Vector3(scale_val, scale_val, scale_val)
	mt.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	return mt


func _make_solid_mat(col: Color, rough: float = 0.85) -> StandardMaterial3D:
	var mt: StandardMaterial3D = StandardMaterial3D.new()
	mt.albedo_color = col
	mt.roughness = rough
	return mt


func _build_materials() -> void:
	var sz: int = 128

	# Asphalt
	var img_a: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var v: float = clampf(0.18 + (_hash_noise(x, y) - 0.5) * 0.08, 0.11, 0.27)
			img_a.set_pixel(x, y, Color(v, v, v + 0.01, 1.0))
	img_a.generate_mipmaps()
	mat_asphalt = _make_tri_mat(ImageTexture.create_from_image(img_a), 0.25, 0.92)

	# Ground earth / Beni Mellal warm pavement
	var img_g: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var n: float = (_hash_noise(x, y) - 0.5) * 0.06
			var c: Color = Color(0.62 + n, 0.54 + n, 0.44 + n, 1.0)
			if (x % 32) == 0 or (y % 32) == 0:
				c = c.darkened(0.12)
			img_g.set_pixel(x, y, c)
	img_g.generate_mipmaps()
	mat_ground = _make_tri_mat(ImageTexture.create_from_image(img_g), 0.18, 0.95)

	# Red & White Moroccan Curb
	var img_c: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	for y in range(sz):
		for x in range(sz):
			var is_red: bool = ((x / 32) % 2) == 0
			var c: Color = Color(0.80, 0.14, 0.14, 1.0) if is_red else Color(0.94, 0.93, 0.90, 1.0)
			img_c.set_pixel(x, y, c)
	img_c.generate_mipmaps()
	mat_curb = _make_tri_mat(ImageTexture.create_from_image(img_c), 0.40, 0.80)

	# Facades (Ochre, Terracotta, Warm Cream)
	var palettes: Array = [
		[Color(0.85, 0.67, 0.44), Color(0.95, 0.90, 0.80)],
		[Color(0.80, 0.49, 0.37), Color(0.94, 0.88, 0.80)],
		[Color(0.90, 0.84, 0.74), Color(0.72, 0.55, 0.39)]
	]
	for pal in palettes:
		var base_c: Color = pal[0]
		var trim_c: Color = pal[1]
		var img_f: Image = Image.create(sz, sz, false, Image.FORMAT_RGBA8)
		for y in range(sz):
			for x in range(sz):
				var n: float = (_hash_noise(x, y) - 0.5) * 0.05
				var col: Color = Color(
					clampf(base_c.r + n, 0.0, 1.0),
					clampf(base_c.g + n, 0.0, 1.0),
					clampf(base_c.b + n, 0.0, 1.0),
					1.0
				)
				if y < 8 or (y >= 62 and y < 68):
					col = trim_c.darkened(0.06)
				else:
					var lx: int = x % 64
					var ly: int = y % 64
					if lx >= 16 and lx <= 48 and ly >= 16 and ly <= 50:
						if lx <= 19 or lx >= 45 or ly <= 19 or ly >= 47:
							col = trim_c
						else:
							col = Color(0.11, 0.16, 0.23, 1.0)
							if lx == 32 or ly == 33:
								col = Color(0.20, 0.18, 0.16, 1.0)
				img_f.set_pixel(x, y, col)
		img_f.generate_mipmaps()
		facade_mats.append(_make_tri_mat(ImageTexture.create_from_image(img_f), 0.17, 0.86))

	mat_stripe = _make_solid_mat(Color(0.92, 0.90, 0.82), 0.65)
	mat_roof = _make_solid_mat(Color(0.74, 0.69, 0.61), 0.92)
	mat_ramp = _make_solid_mat(Color(0.58, 0.54, 0.49), 0.90)
	mat_trunk = _make_solid_mat(Color(0.38, 0.27, 0.18), 0.95)
	mat_olive = _make_solid_mat(Color(0.28, 0.42, 0.22), 0.90)
	mat_palm = _make_solid_mat(Color(0.19, 0.44, 0.17), 0.88)

	awning_mats.append(_make_solid_mat(Color(0.12, 0.46, 0.26), 0.75))
	awning_mats.append(_make_solid_mat(Color(0.76, 0.18, 0.16), 0.75))
	awning_mats.append(_make_solid_mat(Color(0.14, 0.36, 0.66), 0.75))


func _collect_protected_nodes() -> Dictionary:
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


func _is_gold_vault(node: Node) -> bool:
	var nm: String = node.name.to_lower()
	if nm.contains("vault") or nm.contains("bank") or nm.contains("safe"):
		return true
	for ch in node.get_children():
		if ch is MeshInstance3D:
			var mi: MeshInstance3D = ch as MeshInstance3D
			var mat: Material = mi.material_override if mi.material_override != null else mi.get_active_material(0)
			if mat is StandardMaterial3D:
				var c: Color = (mat as StandardMaterial3D).albedo_color
				if c.r > 0.82 and c.g > 0.65 and c.b < 0.28:
					return true
	return false


func _catalog_old_city() -> void:
	old_city_nodes.clear()
	old_city_cols.clear()
	if m == null:
		return
	var skip: Dictionary = _collect_protected_nodes()
	for ch in m.get_children():
		if ch == self or ch == map_root or ch.name == "AtlasHorizon":
			continue
		if skip.has(ch):
			continue
		if ch is CharacterBody3D or ch is Area3D or ch is DirectionalLight3D or ch is WorldEnvironment or ch is CanvasLayer or ch is AudioStreamPlayer or ch is Camera3D:
			continue
		if ch.get_script() != null:
			continue
		if _is_gold_vault(ch):
			continue
		if ch is Node3D:
			old_city_nodes.append(ch)
			_collect_colliders_recursive(ch)


func _collect_colliders_recursive(node: Node) -> void:
	if node is CollisionShape3D:
		old_city_cols.append(node)
	for ch in node.get_children():
		_collect_colliders_recursive(ch)


func _get_chunk(pos: Vector3) -> Node3D:
	var cx: int = int(floor(pos.x / 28.0))
	var cz: int = int(floor(pos.z / 28.0))
	var key: String = "%d_%d" % [cx, cz]
	if not chunks.has(key):
		var cnode: Node3D = Node3D.new()
		cnode.name = "Chunk_%s" % key
		map_root.add_child(cnode)
		chunks[key] = cnode
	return chunks[key] as Node3D


func _add_box_mesh(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material, rot_y: float = 0.0, shadows: bool = false) -> MeshInstance3D:
	var bm: BoxMesh = BoxMesh.new()
	bm.size = sz
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = rot_y
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_static_box(parent: Node3D, pos: Vector3, sz: Vector3, mat: Material, rot_y: float = 0.0, shadows: bool = false) -> StaticBody3D:
	var sb: StaticBody3D = StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 1
	sb.position = pos
	sb.rotation.y = rot_y

	var col: CollisionShape3D = CollisionShape3D.new()
	var sh: BoxShape3D = BoxShape3D.new()
	sh.size = sz
	col.shape = sh
	sb.add_child(col)

	var bm: BoxMesh = BoxMesh.new()
	bm.size = sz
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat
	if not shadows:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)

	parent.add_child(sb)
	return sb


func _load_geojson_path() -> String:
	var candidates: Array[String] = [
		"res://maps/ouled_hamdan.json",
		"res://maps/ouled_hamdan.geojson",
		"res://maps/export.geojson"
	]
	for p in candidates:
		if FileAccess.file_exists(p):
			return p
	return ""


func _parse_and_build_ouled_hamdan() -> bool:
	var path: String = _load_geojson_path()
	if path == "":
		return false

	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var txt: String = f.get_as_text()
	f.close()

	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var root_dict: Dictionary = parsed as Dictionary
	if not root_dict.has("features") or typeof(root_dict["features"]) != TYPE_ARRAY:
		return false

	var features: Array = root_dict["features"]
	var raw_lines: Array = []
	var sum_lat: float = 0.0
	var sum_lon: float = 0.0
	var pt_count: int = 0

	for feat in features:
		if typeof(feat) != TYPE_DICTIONARY:
			continue
		var fd: Dictionary = feat as Dictionary
		if not fd.has("geometry") or typeof(fd["geometry"]) != TYPE_DICTIONARY:
			continue
		var geom: Dictionary = fd["geometry"] as Dictionary
		if String(geom.get("type", "")) != "LineString":
			continue
		var coords: Variant = geom.get("coordinates", [])
		if typeof(coords) != TYPE_ARRAY or (coords as Array).size() < 2:
			continue
		var props: Dictionary = fd.get("properties", {}) if typeof(fd.get("properties", {})) == TYPE_DICTIONARY else {}
		var hw: String = String(props.get("highway", "residential"))
		raw_lines.append({"hw": hw, "coords": coords})
		for c in coords:
			if typeof(c) == TYPE_ARRAY and (c as Array).size() >= 2:
				sum_lon += float(c[0])
				sum_lat += float(c[1])
				pt_count += 1

	if pt_count == 0:
		return false

	var c_lat: float = sum_lat / float(pt_count)
	var c_lon: float = sum_lon / float(pt_count)
	var m_per_lat: float = 111320.0
	var m_per_lon: float = 111320.0 * cos(deg_to_rad(c_lat))
	# Fit real Ouled Hamdan core network neatly into playable arena (-54..+54m)
	var world_scale: float = 0.42
	var bound: float = 55.0

	road_segments.clear()
	road_spawn_points.clear()
	building_rects.clear()

	# Base solid ground
	var ground_body: StaticBody3D = StaticBody3D.new()
	ground_body.name = "OuledHamdanGround"
	ground_body.collision_layer = 1
	ground_body.collision_mask = 1
	var gcol: CollisionShape3D = CollisionShape3D.new()
	var gsh: BoxShape3D = BoxShape3D.new()
	gsh.size = Vector3(140.0, 1.0, 140.0)
	gcol.shape = gsh
	gcol.position = Vector3(0.0, -0.5, 0.0)
	ground_body.add_child(gcol)
	_add_box_mesh(ground_body, Vector3(0.0, -0.05, 0.0), Vector3(124.0, 0.1, 124.0), mat_ground, 0.0, false)
	map_root.add_child(ground_body)

	# Perimeter low boundary walls matching arena limits
	var wall_h: float = 2.4
	_add_static_box(map_root, Vector3(0.0, wall_h * 0.5, -57.5), Vector3(116.0, wall_h, 1.2), facade_mats[2])
	_add_static_box(map_root, Vector3(0.0, wall_h * 0.5, 57.5), Vector3(116.0, wall_h, 1.2), facade_mats[2])
	_add_static_box(map_root, Vector3(-57.5, wall_h * 0.5, 0.0), Vector3(1.2, wall_h, 116.0), facade_mats[2])
	_add_static_box(map_root, Vector3(57.5, wall_h * 0.5, 0.0), Vector3(1.2, wall_h, 116.0), facade_mats[2])

	# Step 1: Build real Ouled Hamdan streets
	for line in raw_lines:
		var hw: String = String(line["hw"])
		var is_main: bool = (hw == "primary" or hw == "secondary" or hw == "tertiary" or hw == "trunk" or hw == "unclassified")
		var road_w: float = 7.4 if is_main else 4.6
		var coords: Array = line["coords"]

		var prev_pt: Vector2 = Vector2.ZERO
		var has_prev: bool = false
		for c in coords:
			if typeof(c) != TYPE_ARRAY or (c as Array).size() < 2:
				continue
			var lon: float = float(c[0])
			var lat: float = float(c[1])
			var wx: float = (lon - c_lon) * m_per_lon * world_scale
			var wz: float = -(lat - c_lat) * m_per_lat * world_scale
			var pt: Vector2 = Vector2(wx, wz)

			if has_prev:
				var seg_len: float = prev_pt.distance_to(pt)
				if seg_len >= 1.6:
					var mid: Vector2 = (prev_pt + pt) * 0.5
					if absf(mid.x) <= bound and absf(mid.y) <= bound:
						var dir: Vector2 = (pt - prev_pt) / seg_len
						var yaw: float = atan2(-dir.x, -dir.y)
						var chunk: Node3D = _get_chunk(Vector3(mid.x, 0.0, mid.y))

						# Asphalt strip
						_add_box_mesh(
							chunk,
							Vector3(mid.x, 0.03, mid.y),
							Vector3(road_w, 0.06, seg_len + road_w * 0.42),
							mat_asphalt,
							yaw,
							false
						)

						# Center dashed line on main avenues
						if is_main and seg_len >= 5.0:
							_add_box_mesh(
								chunk,
								Vector3(mid.x, 0.068, mid.y),
								Vector3(0.18, 0.015, seg_len * 0.65),
								mat_stripe,
								yaw,
								false
							)

						# Moroccan red/white curbs on sides of main streets
						if is_main and seg_len >= 4.0:
							var nrm: Vector2 = Vector2(-dir.y, dir.x)
							var curb_off: float = road_w * 0.5 + 0.28
							for sgn in [-1.0, 1.0]:
								var cp: Vector2 = mid + nrm * (curb_off * sgn)
								_add_box_mesh(
									chunk,
									Vector3(cp.x, 0.10, cp.y),
									Vector3(0.45, 0.20, seg_len),
									mat_curb,
									yaw,
									false
								)

						road_segments.append({"a": prev_pt, "b": pt, "w": road_w, "main": is_main, "yaw": yaw})
						if absf(mid.x) <= 46.0 and absf(mid.y) <= 46.0:
							road_spawn_points.append({"pos": mid, "yaw": yaw, "main": is_main})
						prev_pt = pt
			else:
				prev_pt = pt
				has_prev = true

	# Step 2: Populate authentic Moroccan buildings along real Ouled Hamdan streets
	var max_buildings: int = 62
	var built_count: int = 0
	var ramp_count: int = 0
	var tree_count: int = 0

	for seg in road_segments:
		if built_count >= max_buildings:
			break
		var a: Vector2 = seg["a"]
		var b: Vector2 = seg["b"]
		var seg_len: float = a.distance_to(b)
		if seg_len < 6.5:
			continue

		var dir: Vector2 = (b - a) / seg_len
		var nrm: Vector2 = Vector2(-dir.y, dir.x)
		var road_w: float = float(seg["w"])
		var yaw: float = float(seg["yaw"])
		var steps: int = maxi(1, int(floor(seg_len / 13.0)))

		for i in range(steps):
			if built_count >= max_buildings:
				break
			var t: float = (float(i) + 0.5) / float(steps)
			var base_pt: Vector2 = a.lerp(b, t)

			for side in [-1.0, 1.0]:
				if built_count >= max_buildings:
					break
				var h_seed: int = int(abs(round(base_pt.x * 13.0 + base_pt.y * 29.0 + side * 7.0)))
				var bw: float = 6.2 + float(h_seed % 4) * 1.1
				var bd: float = 5.8 + float((h_seed / 3) % 3) * 1.1
				var floors: int = 2 + (h_seed % 2)
				var bh: float = float(floors) * 3.25
				var offset_d: float = road_w * 0.5 + bd * 0.5 + 1.45
				var cand: Vector2 = base_pt + nrm * (offset_d * side)

				if not _can_place_building(cand, maxf(bw, bd) * 0.52):
					# Try placing an olive or palm tree in tighter roadside gaps
					if tree_count < 26 and _can_place_tree(base_pt + nrm * ((road_w * 0.5 + 1.8) * side)):
						_spawn_moroccan_tree(base_pt + nrm * ((road_w * 0.5 + 1.8) * side), (h_seed % 3 == 0))
						tree_count += 1
					continue

				var chunk: Node3D = _get_chunk(Vector3(cand.x, 0.0, cand.y))
				var fmat: StandardMaterial3D = facade_mats[h_seed % facade_mats.size()]

				# Building body with solid collider
				_add_static_box(chunk, Vector3(cand.x, bh * 0.5, cand.y), Vector3(bw, bh, bd), fmat, yaw, false)

				# Moroccan flat rooftop (Stah) slab + cover parapet walls
				_add_box_mesh(chunk, Vector3(cand.x, bh + 0.08, cand.y), Vector3(bw + 0.15, 0.16, bd + 0.15), mat_roof, yaw, false)
				var para_h: float = 0.85
				var para_y: float = bh + para_h * 0.5
				var r_fwd: Vector2 = Vector2(-sin(yaw), -cos(yaw))
				var r_rgt: Vector2 = Vector2(cos(yaw), -sin(yaw))
				_add_box_mesh(chunk, Vector3(cand.x + r_fwd.x * (bd * 0.47), para_y, cand.y + r_fwd.y * (bd * 0.47)), Vector3(bw, para_h, 0.25), fmat, yaw, false)
				_add_box_mesh(chunk, Vector3(cand.x - r_fwd.x * (bd * 0.47), para_y, cand.y - r_fwd.y * (bd * 0.47)), Vector3(bw, para_h, 0.25), fmat, yaw, false)
				_add_box_mesh(chunk, Vector3(cand.x + r_rgt.x * (bw * 0.47), para_y, cand.y + r_rgt.y * (bw * 0.47)), Vector3(0.25, para_h, bd), fmat, yaw, false)
				_add_box_mesh(chunk, Vector3(cand.x - r_rgt.x * (bw * 0.47), para_y, cand.y - r_rgt.y * (bw * 0.47)), Vector3(0.25, para_h, bd), fmat, yaw, false)

				# Ground floor shop awning facing street (Hanout / Cafe / Snack)
				if h_seed % 2 == 0:
					var awn_pt: Vector2 = cand - nrm * ((bd * 0.5 + 0.65) * side)
					_add_box_mesh(
						chunk,
						Vector3(awn_pt.x, 2.75, awn_pt.y),
						Vector3(bw * 0.72, 0.16, 1.35),
						awning_mats[h_seed % awning_mats.size()],
						yaw,
						false
					)

				# Add climbable ramp to selected 2-floor rooftops for Free Fire sniping
				if floors == 2 and ramp_count < 8 and (h_seed % 5 == 0):
					var ramp_pt: Vector2 = cand + r_rgt * (bw * 0.5 + 0.95)
					if _can_place_tree(ramp_pt):
						_spawn_rooftop_ramp(chunk, ramp_pt, bh, yaw)
						ramp_count += 1

				building_rects.append({"pos": cand, "rad": maxf(bw, bd) * 0.55})
				built_count += 1

	return road_segments.size() > 0


func _can_place_building(pt: Vector2, rad: float) -> bool:
	if absf(pt.x) > 51.0 or absf(pt.y) > 51.0:
		return false
	# Keep central spawn plaza clear
	if pt.length() < 8.0:
		return false
	for seg in road_segments:
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(pt, seg["a"], seg["b"])
		var min_clear: float = float(seg["w"]) * 0.5 + rad + 0.85
		if pt.distance_to(closest) < min_clear:
			return false
	for br in building_rects:
		var d: float = pt.distance_to(br["pos"])
		if d < rad + float(br["rad"]) + 1.2:
			return false
	return true


func _can_place_tree(pt: Vector2) -> bool:
	if absf(pt.x) > 52.0 or absf(pt.y) > 52.0:
		return false
	for seg in road_segments:
		var closest: Vector2 = Geometry2D.get_closest_point_to_segment(pt, seg["a"], seg["b"])
		if pt.distance_to(closest) < float(seg["w"]) * 0.5 + 1.0:
			return false
	for br in building_rects:
		if pt.distance_to(br["pos"]) < float(br["rad"]) + 1.1:
			return false
	return true


func _spawn_moroccan_tree(pt: Vector2, is_palm: bool) -> void:
	var chunk: Node3D = _get_chunk(Vector3(pt.x, 0.0, pt.y))
	if is_palm:
		_add_box_mesh(chunk, Vector3(pt.x, 2.8, pt.y), Vector3(0.42, 5.6, 0.42), mat_trunk, 0.0, false)
		_add_box_mesh(chunk, Vector3(pt.x, 5.7, pt.y), Vector3(3.4, 0.45, 0.9), mat_palm, 0.3, false)
		_add_box_mesh(chunk, Vector3(pt.x, 5.7, pt.y), Vector3(0.9, 0.45, 3.4), mat_palm, 0.3, false)
	else:
		# Beni Mellal Olive / Citrus tree
		_add_box_mesh(chunk, Vector3(pt.x, 1.2, pt.y), Vector3(0.38, 2.4, 0.38), mat_trunk, 0.0, false)
		_add_box_mesh(chunk, Vector3(pt.x, 2.9, pt.y), Vector3(2.3, 1.8, 2.3), mat_olive, 0.4, false)


func _spawn_rooftop_ramp(chunk: Node3D, pt: Vector2, bh: float, yaw: float) -> void:
	var sb: StaticBody3D = StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 1
	var ramp_len: float = sqrt(bh * bh + (bh * 1.45) * (bh * 1.45))
	var tilt: float = atan2(bh, bh * 1.45)

	sb.position = Vector3(pt.x, bh * 0.5, pt.y)
	sb.rotation = Vector3(tilt, yaw, 0.0)

	var col: CollisionShape3D = CollisionShape3D.new()
	var sh: BoxShape3D = BoxShape3D.new()
	sh.size = Vector3(1.55, 0.30, ramp_len)
	col.shape = sh
	sb.add_child(col)

	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(1.55, 0.30, ramp_len)
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = bm
	mi.material_override = mat_ramp
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sb.add_child(mi)
	chunk.add_child(sb)


func _apply_map_visibility() -> void:
	if map_root != null:
		map_root.visible = use_ouled_hamdan
		_set_tree_colliders(map_root, not use_ouled_hamdan)

	for nd in old_city_nodes:
		if is_instance_valid(nd):
			(nd as Node3D).visible = not use_ouled_hamdan
	for c in old_city_cols:
		if is_instance_valid(c):
			(c as CollisionShape3D).disabled = use_ouled_hamdan


func _set_tree_colliders(node: Node, disable_flag: bool) -> void:
	if node is CollisionShape3D:
		(node as CollisionShape3D).disabled = disable_flag
	for ch in node.get_children():
		_set_tree_colliders(ch, disable_flag)


func _nearest_road_point(from_pos: Vector2, prefer_main: bool = false) -> Dictionary:
	if road_spawn_points.is_empty():
		return {"pos": Vector2.ZERO, "yaw": 0.0}
	var best: Dictionary = road_spawn_points[0]
	var best_d: float = 99999.0
	for rp in road_spawn_points:
		if prefer_main and not bool(rp["main"]):
			continue
		var d: float = from_pos.distance_to(rp["pos"])
		if d < best_d:
			best_d = d
			best = rp
	if best_d > 90000.0 and prefer_main:
		return _nearest_road_point(from_pos, false)
	return best


func _place_entities_on_streets() -> void:
	if m == null or road_spawn_points.is_empty():
		return

	# Place player safely on a central Ouled Hamdan street
	var p_rp: Dictionary = _nearest_road_point(Vector2.ZERO, true)
	var p2: Vector2 = p_rp["pos"]
	if m.player != null:
		m.player.global_position = Vector3(p2.x, 0.5, p2.y)
		m.player.velocity = Vector3.ZERO

	# Align Petit Taxis BM & cars cleanly onto real Ouled Hamdan avenues
	for ch in m.get_children():
		if "cars" in ch:
			var car_list: Array = ch.cars
			var targets: Array[Vector2] = [
				p2 + Vector2(6.5, 4.0),
				Vector2(-24.0, -14.0),
				Vector2(24.0, 14.0)
			]
			for i in range(car_list.size()):
				var c: Dictionary = car_list[i]
				var cb: CharacterBody3D = c["body"]
				if not is_instance_valid(cb):
					continue
				var tpos: Vector2 = targets[i % targets.size()]
				var crp: Dictionary = _nearest_road_point(tpos, true)
				var cp2: Vector2 = crp["pos"]
				if cp2.distance_to(p2) < 4.5:
					cp2 += Vector2(5.5, 0.0)
				cb.global_position = Vector3(cp2.x, 0.12, cp2.y)
				cb.rotation = Vector3(0.0, float(crp["yaw"]), 0.0)
				cb.velocity = Vector3.ZERO
				c["spawn_pos"] = cb.global_position
				c["spawn_yaw"] = cb.rotation.y

	# Unstuck enemies that spawned inside buildings -> move to nearest alley
	if "enemies" in m:
		for e in m.enemies:
			var eb: CharacterBody3D = e["body"]
			if not is_instance_valid(eb):
				continue
			var ep: Vector2 = Vector2(eb.global_position.x, eb.global_position.z)
			for br in building_rects:
				if ep.distance_to(br["pos"]) < float(br["rad"]) + 0.9:
					var erp: Dictionary = _nearest_road_point(ep, false)
					var ep2: Vector2 = erp["pos"]
					eb.global_position = Vector3(ep2.x, 0.5, ep2.y)
					break


func _init_ouled_hamdan() -> void:
	if m == null:
		return
	_build_materials()
	map_root = Node3D.new()
	map_root.name = "OuledHamdanMap"
	m.add_child(map_root)

	_catalog_old_city()
	var ok: bool = _parse_and_build_ouled_hamdan()
	if not ok:
		use_ouled_hamdan = false
		if lobby_map_lbl != null:
			lobby_map_lbl.text = "MAP: CLASSIC (NO JSON)"
		return

	_apply_map_visibility()
