extends Node3D
# Primitive-built vehicles. "truck" = the player's military truck, "technical" = enemy pickup.

var wheels: Array[Node3D] = []
var wheel_radius := 0.5
var kind := "truck"
var body: StaticBody3D
var _mats: Dictionary = {}


func _mat(color: Color, metal: float = 0.6, rough: float = 0.5, emis: Color = Color.BLACK, emis_e: float = 0.0) -> StandardMaterial3D:
	var key := "%s_%s_%s_%s_%s" % [color.to_html(), metal, rough, emis.to_html(), emis_e]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metal
	m.roughness = rough
	if emis_e > 0.0:
		m.emission_enabled = true
		m.emission = emis
		m.emission_energy_multiplier = emis_e
	_mats[key] = m
	return m


func build(k: String, collision_layer_bits: int = 1) -> void:
	kind = k
	body = StaticBody3D.new()
	body.name = "Body"
	body.collision_layer = collision_layer_bits
	body.collision_mask = 0
	body.set_meta("vehicle", true)
	add_child(body)
	if k == "truck":
		_build_truck()
	else:
		_build_technical()


func tick_wheels(dist: float) -> void:
	for w in wheels:
		if is_instance_valid(w):
			w.rotate_x(-dist / wheel_radius)


func _part(size: Vector3, pos: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	var host: Node3D = parent if parent != null else self
	host.add_child(mi)
	mi.position = pos
	return mi


func _add_wheel(pos: Vector3, radius: float, width: float, tire_mat: Material, hub_mat: Material) -> void:
	var w := Node3D.new()
	add_child(w)
	w.position = pos
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = width
	cm.radial_segments = 20
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = tire_mat
	mi.rotation.z = PI * 0.5
	w.add_child(mi)
	var hub := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = radius * 0.5
	hm.bottom_radius = radius * 0.5
	hm.height = width + 0.04
	hm.radial_segments = 12
	hub.mesh = hm
	hub.material_override = hub_mat
	hub.rotation.z = PI * 0.5
	w.add_child(hub)
	wheels.append(w)


func _add_collider(size: Vector3, pos: Vector3) -> void:
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	cs.position = pos
	body.add_child(cs)


func _add_headlight(pos: Vector3, energy: float, rng_m: float, angle: float, color: Color, shadows: bool = false) -> void:
	var sl := SpotLight3D.new()
	sl.light_color = color
	sl.light_energy = energy
	sl.spot_range = rng_m
	sl.spot_angle = angle
	sl.spot_angle_attenuation = 0.9
	sl.spot_attenuation = 0.9
	sl.shadow_enabled = shadows
	sl.light_volumetric_fog_energy = 1.8
	sl.light_specular = 0.75
	add_child(sl)
	sl.position = pos
	sl.rotation_degrees = Vector3(-5.0, 0.0, 0.0)


func _build_truck() -> void:
	wheel_radius = 0.62
	var olive := _mat(Color(0.13, 0.16, 0.1), 0.35, 0.6)
	var olive_dark := _mat(Color(0.09, 0.11, 0.075), 0.35, 0.65)
	var canvas := _mat(Color(0.16, 0.17, 0.12), 0.0, 0.95)
	var metal := _mat(Color(0.06, 0.065, 0.075), 0.8, 0.4)
	var glass := _mat(Color(0.02, 0.04, 0.06), 0.9, 0.08)
	var rubber := _mat(Color(0.02, 0.02, 0.022), 0.0, 0.9)
	var rubber_hub := _mat(Color(0.12, 0.12, 0.13), 0.7, 0.45)
	var light_warm := _mat(Color(1.0, 0.92, 0.75), 0.0, 0.3, Color(1.0, 0.9, 0.7), 7.0)
	var light_red := _mat(Color(1.0, 0.1, 0.05), 0.0, 0.3, Color(1.0, 0.1, 0.05), 6.0)
	# chassis
	_part(Vector3(2.45, 0.5, 7.4), Vector3(0, 1.05, 0), metal)
	# cab
	_part(Vector3(2.45, 1.85, 2.2), Vector3(0, 2.2, -2.45), olive)
	_part(Vector3(2.3, 0.8, 0.5), Vector3(0, 1.85, -3.85), olive_dark)
	_part(Vector3(2.25, 0.72, 0.08), Vector3(0, 2.62, -3.56), glass)
	_part(Vector3(2.6, 0.28, 0.3), Vector3(0, 1.2, -3.95), metal)
	_part(Vector3(0.5, 0.5, 0.06), Vector3(0.0, 1.45, -4.1), metal)
	# cargo bed
	_part(Vector3(2.6, 0.26, 4.7), Vector3(0, 1.45, 1.15), olive_dark)
	_part(Vector3(0.12, 0.95, 4.7), Vector3(1.28, 2.0, 1.15), olive)
	_part(Vector3(0.12, 0.95, 4.7), Vector3(-1.28, 2.0, 1.15), olive)
	_part(Vector3(2.6, 0.95, 0.12), Vector3(0, 2.0, 3.48), olive)
	_part(Vector3(2.6, 0.95, 0.12), Vector3(0, 2.0, -1.18), olive)
	# canvas roof on poles (player stands on top)
	for cx in [-1.2, 1.2]:
		for cz in [-1.05, 1.15, 3.35]:
			_part(Vector3(0.08, 1.5, 0.08), Vector3(cx, 3.15, cz), metal)
	_part(Vector3(2.85, 0.09, 4.95), Vector3(0, 3.93, 1.15), canvas)
	# front lamps
	_part(Vector3(0.42, 0.24, 0.06), Vector3(0.85, 1.95, -3.6), light_warm)
	_part(Vector3(0.42, 0.24, 0.06), Vector3(-0.85, 1.95, -3.6), light_warm)
	_part(Vector3(0.36, 0.16, 0.06), Vector3(0.95, 1.9, 3.56), light_red)
	_part(Vector3(0.36, 0.16, 0.06), Vector3(-0.95, 1.9, 3.56), light_red)
	for sx in [1.22, -1.22]:
		for wz in [-2.6, 0.95, 2.55]:
			_add_wheel(Vector3(sx, 0.62, wz), 0.62, 0.46, rubber, rubber_hub)
	_add_headlight(Vector3(0.85, 1.95, -3.7), 17.0, 62.0, 34.0, Color(1.0, 0.95, 0.82), true)
	_add_headlight(Vector3(-0.85, 1.95, -3.7), 17.0, 62.0, 34.0, Color(1.0, 0.95, 0.82), false)
	_add_collider(Vector3(2.6, 3.6, 7.8), Vector3(0, 1.85, 0.05))


func _build_technical() -> void:
	wheel_radius = 0.48
	var paint := _mat(Color(0.2, 0.11, 0.07), 0.45, 0.5)
	var paint_dark := _mat(Color(0.07, 0.07, 0.08), 0.6, 0.45)
	var glass := _mat(Color(0.02, 0.04, 0.06), 0.9, 0.08)
	var rubber := _mat(Color(0.02, 0.02, 0.022), 0.0, 0.9)
	var rubber_hub := _mat(Color(0.12, 0.12, 0.13), 0.7, 0.45)
	var light_warm := _mat(Color(1.0, 0.92, 0.75), 0.0, 0.3, Color(1.0, 0.9, 0.7), 7.0)
	var light_red := _mat(Color(1.0, 0.1, 0.05), 0.0, 0.3, Color(1.0, 0.1, 0.05), 6.0)
	_part(Vector3(2.05, 0.62, 5.2), Vector3(0, 0.98, 0), paint)
	_part(Vector3(1.95, 0.3, 1.5), Vector3(0, 1.38, -1.75), paint)
	_part(Vector3(1.95, 0.92, 1.55), Vector3(0, 1.75, -0.85), paint)
	_part(Vector3(1.8, 0.5, 0.06), Vector3(0, 1.92, -1.64), glass)
	_part(Vector3(0.06, 0.42, 1.2), Vector3(0.93, 1.92, -0.85), glass)
	_part(Vector3(0.06, 0.42, 1.2), Vector3(-0.93, 1.92, -0.85), glass)
	# bed walls
	_part(Vector3(0.1, 0.55, 2.5), Vector3(0.98, 1.55, 1.15), paint_dark)
	_part(Vector3(0.1, 0.55, 2.5), Vector3(-0.98, 1.55, 1.15), paint_dark)
	_part(Vector3(2.05, 0.55, 0.1), Vector3(0, 1.55, 2.42), paint_dark)
	# roll bar
	_part(Vector3(0.09, 1.5, 0.09), Vector3(0.85, 2.0, -0.02), paint_dark)
	_part(Vector3(0.09, 1.5, 0.09), Vector3(-0.85, 2.0, -0.02), paint_dark)
	_part(Vector3(1.8, 0.09, 0.09), Vector3(0, 2.75, -0.02), paint_dark)
	_part(Vector3(2.3, 0.22, 0.25), Vector3(0, 0.85, -2.7), paint_dark)
	# lamps
	_part(Vector3(0.36, 0.2, 0.06), Vector3(0.62, 1.36, -2.52), light_warm)
	_part(Vector3(0.36, 0.2, 0.06), Vector3(-0.62, 1.36, -2.52), light_warm)
	_part(Vector3(0.3, 0.14, 0.06), Vector3(0.75, 1.3, 2.66), light_red)
	_part(Vector3(0.3, 0.14, 0.06), Vector3(-0.75, 1.3, 2.66), light_red)
	for sx in [1.02, -1.02]:
		for wz in [-1.72, 1.62]:
			_add_wheel(Vector3(sx, 0.48, wz), 0.48, 0.34, rubber, rubber_hub)
	_add_headlight(Vector3(0.62, 1.36, -2.6), 9.0, 40.0, 34.0, Color(1.0, 0.95, 0.82), false)
	_add_headlight(Vector3(-0.62, 1.36, -2.6), 9.0, 40.0, 34.0, Color(1.0, 0.95, 0.82), false)
	_add_collider(Vector3(2.2, 2.0, 5.3), Vector3(0, 1.3, 0))
