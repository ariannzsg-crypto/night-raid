extends Node3D
# Visual effects hub. Lives at the world origin; all effects are spawned in global space.

var _mat_cache: Dictionary = {}


func add_mat(color: Color) -> StandardMaterial3D:
	var key := "add_" + color.to_html()
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = color
	m.disable_receive_shadows = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_cache[key] = m
	return m


func flash_mat() -> StandardMaterial3D:
	if _mat_cache.has("flash"):
		return _mat_cache["flash"]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(1.0, 0.78, 0.42, 1.0)
	m.albedo_texture = _soft_dot()
	m.disable_receive_shadows = true
	_mat_cache["flash"] = m
	return m


func particle_mat(color: Color) -> StandardMaterial3D:
	var key := "part_" + color.to_html()
	if _mat_cache.has(key):
		return _mat_cache[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = color
	m.albedo_texture = _soft_dot()
	m.disable_receive_shadows = true
	_mat_cache[key] = m
	return m


func _smoke_mat() -> StandardMaterial3D:
	if _mat_cache.has("smoke"):
		return _mat_cache["smoke"]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1, 1, 1, 1)
	m.albedo_texture = _soft_dot()
	m.disable_receive_shadows = true
	_mat_cache["smoke"] = m
	return m


func _soft_dot() -> Texture2D:
	if _mat_cache.has("dot"):
		return _mat_cache["dot"]
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	_mat_cache["dot"] = t
	return t


func _free_later(n: Node, t: float) -> void:
	var timer := get_tree().create_timer(t)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(n):
			n.queue_free())


func tracer(from: Vector3, to: Vector3, color: Color = Color(1.0, 0.72, 0.36), width: float = 0.03) -> void:
	var d := to - from
	var length := d.length()
	if length < 0.6:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(width, width, length)
	mi.mesh = bm
	mi.material_override = add_mat(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var up := Vector3.UP if absf(d.normalized().y) < 0.98 else Vector3.RIGHT
	mi.look_at_from_position((from + to) * 0.5, to, up)
	_free_later(mi, 0.055)


func sparks(pos: Vector3, normal: Vector3, color: Color = Color(1.0, 0.62, 0.25), amount: int = 9, speed: float = 5.0, size: float = 0.05, life: float = 0.35) -> void:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.95
	p.direction = normal
	p.spread = 60.0
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -13.0, 0)
	p.damping_min = 2.0
	p.damping_max = 7.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.4
	var qm := QuadMesh.new()
	qm.size = Vector2(size, size)
	qm.material = particle_mat(color)
	p.mesh = qm
	add_child(p)
	p.global_position = pos + normal * 0.05
	p.emitting = true
	_free_later(p, life + 0.4)


func blood(pos: Vector3, dir: Vector3 = Vector3.UP) -> void:
	sparks(pos, dir, Color(0.95, 0.1, 0.07), 7, 3.0, 0.07, 0.3)


func explosion(pos: Vector3, scale: float = 1.0) -> void:
	# fireball
	var ball := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.6 * scale
	sm.height = 1.2 * scale
	sm.radial_segments = 24
	sm.rings = 12
	ball.mesh = sm
	ball.material_override = add_mat(Color(1.0, 0.55, 0.2, 1.0))
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ball)
	ball.global_position = pos
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(ball, "scale", Vector3.ONE * 3.4, 0.38).from(Vector3.ONE * 0.4).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(ball, "transparency", 1.0, 0.42).set_delay(0.08)
	tw.chain().tween_callback(ball.queue_free)
	# light
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.62, 0.3)
	l.light_energy = 16.0 * scale
	l.omni_range = 34.0 * scale
	l.light_volumetric_fog_energy = 2.0
	l.shadow_enabled = false
	add_child(l)
	l.global_position = pos + Vector3(0, 1.0, 0)
	var tw2 := create_tween()
	tw2.tween_property(l, "light_energy", 0.0, 0.55).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw2.tween_callback(l.queue_free)
	# smoke + sparks
	_smoke(pos, scale)
	sparks(pos, Vector3.UP, Color(1.0, 0.6, 0.25), int(26 * scale), 14.0 * scale, 0.09, 0.9)
	# sound
	var host = get_tree().current_scene
	if host != null and host.has_method("sfx"):
		host.sfx("explosion", pos, 4.0, randf_range(0.85, 1.05), 40.0, 400.0)


func _smoke(pos: Vector3, scale: float = 1.0) -> void:
	var p := CPUParticles3D.new()
	p.amount = 22
	p.lifetime = 2.6
	p.one_shot = true
	p.explosiveness = 0.9
	p.direction = Vector3.UP
	p.spread = 80.0
	p.initial_velocity_min = 1.5 * scale
	p.initial_velocity_max = 5.0 * scale
	p.gravity = Vector3(0, 1.4, 0)
	p.damping_min = 1.5
	p.damping_max = 2.5
	p.scale_amount_min = 1.4 * scale
	p.scale_amount_max = 3.2 * scale
	var g := Gradient.new()
	g.set_color(0, Color(0.5, 0.46, 0.44, 0.9))
	g.set_color(1, Color(0.12, 0.12, 0.13, 0.0))
	p.color_ramp = g
	var qm := QuadMesh.new()
	qm.size = Vector2(1.0, 1.0)
	qm.material = _smoke_mat()
	p.mesh = qm
	add_child(p)
	p.global_position = pos + Vector3(0, 0.5, 0)
	p.emitting = true
	_free_later(p, 3.2)


func attach_fire(parent: Node3D, local_pos: Vector3 = Vector3.ZERO, scale: float = 1.0) -> void:
	var p := CPUParticles3D.new()
	p.amount = 46
	p.lifetime = 0.9
	p.explosiveness = 0.0
	p.direction = Vector3.UP
	p.spread = 18.0
	p.initial_velocity_min = 1.5 * scale
	p.initial_velocity_max = 3.8 * scale
	p.gravity = Vector3(0, 2.5, 0)
	p.scale_amount_min = 0.7 * scale
	p.scale_amount_max = 1.7 * scale
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.45, 1.0))
	g.set_color(1, Color(0.9, 0.15, 0.02, 0.0))
	p.color_ramp = g
	var qm := QuadMesh.new()
	qm.size = Vector2(0.55, 0.55)
	qm.material = particle_mat(Color(1, 1, 1, 1))
	p.mesh = qm
	parent.add_child(p)
	p.position = local_pos
	p.emitting = true
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.5, 0.2)
	l.light_energy = 3.5
	l.omni_range = 13.0
	parent.add_child(l)
	l.position = local_pos + Vector3(0, 1.2, 0)


func _casing_mat() -> StandardMaterial3D:
	if _mat_cache.has("casing"):
		return _mat_cache["casing"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.78, 0.56, 0.22)
	m.metallic = 0.9
	m.roughness = 0.28
	m.emission_enabled = true
	m.emission = Color(0.75, 0.5, 0.15)
	m.emission_energy_multiplier = 0.35
	_mat_cache["casing"] = m
	return m


func eject_casing(pos: Vector3, vel: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.013, 0.013, 0.045)
	mi.mesh = bm
	mi.material_override = _casing_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = pos
	mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_method(func(t: float) -> void:
		if is_instance_valid(mi):
			mi.global_position = pos + vel * t + Vector3(0.0, -15.0 * 0.5 * t * t, 0.0)
	, 0.0, 0.62, 0.62)
	tw.tween_property(mi, "rotation", mi.rotation + Vector3(20.0, 28.0, 16.0), 0.62)
	tw.chain().tween_callback(mi.queue_free)
