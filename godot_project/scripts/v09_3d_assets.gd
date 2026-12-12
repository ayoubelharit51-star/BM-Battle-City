extends Node

const FLIP_CAR_FRONT: bool = false
const TARGET_CAR_LENGTH: float = 4.50

var m
var applied: bool = false
var wait_frames: int = 12
var status_lbl: Label


func _ready() -> void:
	m = get_parent()


func _process(_delta: float) -> void:
	if applied:
		return
	wait_frames -= 1
	if wait_frames <= 0:
		applied = true
		_upgrade_lighting_aces()
		_upgrade_taxis_to_glb()


func _upgrade_lighting_aces() -> void:
	if m == null:
		return
	for ch in m.get_children():
		if ch is WorldEnvironment:
			var we: WorldEnvironment = ch as WorldEnvironment
			if we.environment != null:
				we.environment.tonemap_mode = Environment.TONE_MAPPER_ACES
				we.environment.tonemap_exposure = 1.05
				we.environment.adjustment_enabled = true
				we.environment.adjustment_contrast = 1.08
				we.environment.adjustment_saturation = 1.12


func _find_taxi_glb_path() -> String:
	var paths: Array[String] = [
		"res://assets/models/taxi.glb",
		"res://assets/models/taxi_2.glb",
		"res://assets/models/Taxi.glb",
		"res://models/taxi.glb",
		"res://models/taxi_2.glb"
	]
	for p in paths:
		if ResourceLoader.exists(p) or FileAccess.file_exists(p):
			return p
	return ""


func _instantiate_glb(path: String) -> Node3D:
	if ResourceLoader.exists(path):
		var res: Resource = ResourceLoader.load(path)
		if res is PackedScene:
			var inst: Node = (res as PackedScene).instantiate()
			if inst is Node3D:
				return inst as Node3D

	if FileAccess.file_exists(path):
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
		if bytes.size() > 0:
			var doc: GLTFDocument = GLTFDocument.new()
			var state: GLTFState = GLTFState.new()
			var err: Error = doc.append_from_buffer(bytes, "", state)
			if err == OK:
				var gen: Node = doc.generate_scene(state)
				if gen is Node3D:
					return gen as Node3D
	return null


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


func _add_contact_shadow(cb: CharacterBody3D) -> void:
	if cb.get_node_or_null("ContactShadow") != null:
		return
	var smat: StandardMaterial3D = StandardMaterial3D.new()
	smat.albedo_color = Color(0.0, 0.0, 0.0, 0.44)
	smat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	var bm: BoxMesh = BoxMesh.new()
	bm.size = Vector3(2.20, 0.02, 4.55)

	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.name = "ContactShadow"
	mi.mesh = bm
	mi.material_override = smat
	mi.position = Vector3(0.0, 0.03, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cb.add_child(mi)


func _upgrade_taxis_to_glb() -> void:
	if m == null:
		return
	var glb_path: String = _find_taxi_glb_path()
	if glb_path == "":
		_show_lobby_note("3D TAXI: PUT taxi.glb IN assets/models/", Color(1.0, 0.65, 0.25))
		return

	var upgraded_count: int = 0
	for ch in m.get_children():
		if "cars" in ch:
			var car_list: Array = ch.cars
			for c in car_list:
				var cb: CharacterBody3D = c["body"]
				if not is_instance_valid(cb):
					continue
				if not String(c["name"]).contains("TAXI"):
					continue

				var model_root: Node3D = _instantiate_glb(glb_path)
				if model_root == null:
					continue

				var bounds: Dictionary = {"valid": false, "min": Vector3.ZERO, "max": Vector3.ZERO}
				_measure_meshes(model_root, Transform3D.IDENTITY, bounds)
				if not bool(bounds["valid"]):
					model_root.queue_free()
					continue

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

				_add_contact_shadow(cb)
				upgraded_count += 1

	if upgraded_count > 0:
		_show_lobby_note("3D DACIA LOGAN TAXI: READY (%d)" % upgraded_count, Color(0.45, 1.0, 0.62))
	else:
		_show_lobby_note("3D TAXI: LOAD FAILED", Color(1.0, 0.38, 0.38))
