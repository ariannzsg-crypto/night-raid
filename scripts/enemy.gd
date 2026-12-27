extends CharacterBody3D
# Enemy soldier. Guard = holds the compound. Target = the assassination target, runs when exposed.

signal died(enemy, headshot)

var game
var player
var kind := "guard"
var hp := 100.0
var max_hp := 100.0
var alive := true
var mounted := false
var mode := "idle"
var speed := 3.4
var fire_interval := 1.25
var fire_timer := 0.6
var burst_left := 0
var burst_timer := 0.0
var reaction := 0.0
var dmg := 5.0
var spread_deg := 3.0
var aggro_range := 55.0
var pref_range := 15.0
var sees_player := false
var los_timer := 0.0
var last_seen := Vector3.ZERO
var alert := false
var strafe_dir := 1.0
var strafe_timer := 0.0
var flee_path: Array[Vector3] = []
var flee_index := 0
var gun_tip: Node3D
var muzzle_mesh: MeshInstance3D
var muzzle_light: OmniLight3D
var muzzle_t := 0.0
var rng := RandomNumberGenerator.new()
var _mats: Dictionary = {}


func setup(g, p, kind_: String, pos: Vector3, yaw_deg: float = 0.0) -> void:
	game = g
	player = p
	kind = kind_
	rng.seed = hash(pos) + 17
	position = pos
	rotation.y = deg_to_rad(yaw_deg)
	if kind == "target":
		hp = 170.0
		speed = 4.7
		fire_interval = 999.0
		flee_path = [Vector3(0, 0, -838), Vector3(0, 0, -801), Vector3(0, 0, -722), Vector3(0, 0, -684)]
	else:
		hp = 100.0
		reaction = rng.randf_range(0.5, 1.0)
		last_seen = pos
	max_hp = hp


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1 if not mounted else 0
	floor_snap_length = 0.3
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.36
	cap.height = 1.8
	cs.shape = cap
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	_build_model()


func _mat(color: Color, metal: float, rough: float, emis: Color = Color.BLACK, emis_e: float = 0.0) -> StandardMaterial3D:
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


func _part(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	parent.add_child(mi)
	mi.position = pos
	mi.rotation = rot
	return mi


func _build_model() -> void:
	var cloth_col := Color(0.17, 0.2, 0.13)
	var vest_col := Color(0.07, 0.08, 0.07)
	var helmet_col := Color(0.09, 0.1, 0.09)
	var skin := Color(0.45, 0.33, 0.26)
	if kind == "target":
		cloth_col = Color(0.06, 0.06, 0.07)
		vest_col = Color(0.78, 0.78, 0.82)
		helmet_col = Color(0.6, 0.05, 0.05)
	var m_cloth := _mat(cloth_col, 0.0, 0.9)
	var m_vest := _mat(vest_col, 0.0, 0.8)
	var m_skin := _mat(skin, 0.0, 0.7)
	var m_boot := _mat(Color(0.03, 0.03, 0.032), 0.1, 0.8)
	var m_gun := _mat(Color(0.035, 0.035, 0.04), 0.75, 0.4)
	var visual := Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	# legs + boots
	_part(visual, Vector3(0.19, 0.86, 0.23), Vector3(0.135, 0.48, 0.0), m_cloth)
	_part(visual, Vector3(0.19, 0.86, 0.23), Vector3(-0.135, 0.48, 0.0), m_cloth)
	_part(visual, Vector3(0.21, 0.2, 0.32), Vector3(0.135, 0.1, -0.04), m_boot)
	_part(visual, Vector3(0.21, 0.2, 0.32), Vector3(-0.135, 0.1, -0.04), m_boot)
	# torso
	var torso := Node3D.new()
	torso.position = Vector3(0, 0.92, 0)
	visual.add_child(torso)
	_part(torso, Vector3(0.52, 0.62, 0.3), Vector3(0, 0.3, 0), m_cloth)
	_part(torso, Vector3(0.56, 0.44, 0.34), Vector3(0, 0.36, 0), m_vest)
	# arms holding the rifle forward
	_part(torso, Vector3(0.15, 0.56, 0.17), Vector3(0.32, 0.34, -0.12), m_cloth, Vector3(deg_to_rad(-52.0), 0.0, deg_to_rad(-8.0)))
	_part(torso, Vector3(0.15, 0.56, 0.17), Vector3(-0.3, 0.34, -0.16), m_cloth, Vector3(deg_to_rad(-62.0), 0.0, deg_to_rad(22.0)))
	_part(torso, Vector3(0.1, 0.1, 0.1), Vector3(0.22, 0.2, -0.4), m_skin)
	_part(torso, Vector3(0.1, 0.1, 0.1), Vector3(0.0, 0.2, -0.62), m_skin)
	# rifle
	_part(torso, Vector3(0.07, 0.13, 0.72), Vector3(0.16, 0.3, -0.5), m_gun)
	_part(torso, Vector3(0.035, 0.035, 0.42), Vector3(0.16, 0.33, -0.95), m_gun)
	_part(torso, Vector3(0.05, 0.2, 0.09), Vector3(0.16, 0.16, -0.48), m_gun)
	# head + helmet
	_part(torso, Vector3(0.2, 0.14, 0.2), Vector3(0, 0.68, 0), m_skin)
	var head_mi := MeshInstance3D.new()
	var hs := SphereMesh.new()
	hs.radius = 0.135
	hs.height = 0.27
	hs.radial_segments = 16
	hs.rings = 8
	head_mi.mesh = hs
	head_mi.material_override = m_skin
	torso.add_child(head_mi)
	head_mi.position = Vector3(0, 0.83, 0)
	var helm := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.16
	hm.height = 0.24
	hm.radial_segments = 16
	hm.rings = 8
	helm.mesh = hm
	helm.material_override = _mat(helmet_col, 0.1, 0.7)
	torso.add_child(helm)
	helm.position = Vector3(0, 0.89, 0.02)
	# muzzle + flash
	gun_tip = Node3D.new()
	gun_tip.position = Vector3(0.16, 0.33, -1.18)
	torso.add_child(gun_tip)
	muzzle_mesh = MeshInstance3D.new()
	var ms := SphereMesh.new()
	ms.radius = 0.11
	ms.height = 0.22
	ms.radial_segments = 8
	ms.rings = 4
	muzzle_mesh.mesh = ms
	muzzle_mesh.material_override = game.fx.add_mat(Color(1.0, 0.72, 0.35, 1.0))
	muzzle_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	muzzle_mesh.visible = false
	gun_tip.add_child(muzzle_mesh)
	muzzle_light = OmniLight3D.new()
	muzzle_light.light_color = Color(1.0, 0.68, 0.36)
	muzzle_light.light_energy = 0.0
	muzzle_light.omni_range = 9.0
	gun_tip.add_child(muzzle_light)
	if kind == "target":
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.16, 0.12)
		l.light_energy = 2.4
		l.omni_range = 5.5
		l.position = Vector3(0, 2.3, 0)
		add_child(l)


func alert_to(pos: Vector3, insta: bool = false) -> void:
	if not alive or kind == "target":
		return
	last_seen = pos
	if not alert:
		alert = true
		if not mounted:
			mode = "combat"
			reaction = 0.15 if insta else rng.randf_range(0.45, 0.95)
	elif not mounted and mode == "idle":
		mode = "combat"


func start_flee() -> void:
	if kind != "target" or not alive:
		return
	alert = true
	mode = "flee"
	flee_index = 0


func _physics_process(delta: float) -> void:
	if not alive:
		return
	if muzzle_t > 0.0:
		muzzle_t -= delta
		if muzzle_t <= 0.0:
			muzzle_mesh.visible = false
			muzzle_light.light_energy = 0.0
	if player == null or not is_instance_valid(player):
		if not mounted and not is_on_floor():
			velocity.y -= 22.0 * delta
			move_and_slide()
		return
	if mounted:
		_aim_at_player(delta)
		_shoot_logic(delta, true)
		return
	# --- on foot ---
	los_timer -= delta
	if los_timer <= 0.0:
		los_timer = 0.2
		sees_player = _check_los()
	if mode == "idle":
		if alert and sees_player and global_position.distance_to(player.global_position) < aggro_range:
			mode = "combat"
		else:
			velocity.x = 0.0
			velocity.z = 0.0
			if is_on_floor():
				velocity.y = -0.5
			else:
				velocity.y -= 22.0 * delta
			move_and_slide()
			return
	if mode == "combat":
		if sees_player:
			last_seen = player.global_position
		_shoot_logic(delta, false)
		_move_combat(delta)
	elif mode == "flee":
		_move_flee(delta)


func _shoot_logic(delta: float, always_see: bool) -> void:
	if kind == "target":
		return
	if reaction > 0.0:
		reaction -= delta
		return
	if burst_left > 0:
		burst_timer -= delta
		if burst_timer <= 0.0:
			burst_timer = 0.105
			burst_left -= 1
			_fire()
		return
	fire_timer -= delta
	if fire_timer <= 0.0:
		if always_see or sees_player:
			burst_left = rng.randi_range(1, 2) if always_see else rng.randi_range(2, 4)
			burst_timer = 0.0
			fire_timer = fire_interval * rng.randf_range(0.85, 1.35)
		else:
			fire_timer = 0.2


func _fire() -> void:
	if not is_instance_valid(player):
		return
	var from := gun_tip.global_position
	var target: Vector3 = player.global_position + Vector3(0, 1.15, 0)
	var dir: Vector3 = (target - from).normalized()
	var extra := 0.0
	if mounted:
		extra += 3.4
	extra += clampf(Vector2(player.velocity.x, player.velocity.z).length() * 0.35, 0.0, 2.2)
	if player.is_sprinting:
		extra += 0.8
	dir = _spread(dir, spread_deg + extra)
	var end: Vector3 = from + dir * 150.0
	var q := PhysicsRayQueryParameters3D.create(from, end, 3)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit:
		end = hit.position
		if hit.collider == player:
			player.take_damage(dmg)
			game.fx.sparks(end, -dir, Color(1.0, 0.15, 0.1), 5, 3.0, 0.05, 0.25)
		else:
			game.fx.sparks(end, hit.normal, Color(1.0, 0.62, 0.28), 5, 4.0, 0.045, 0.3)
	game.fx.tracer(from, end, Color(1.0, 0.52, 0.28), 0.022)
	muzzle_mesh.visible = true
	muzzle_light.light_energy = 4.0
	muzzle_t = 0.05
	game.sfx("rifle_enemy", from, -3.0, rng.randf_range(0.92, 1.08))


func _spread(dir: Vector3, deg: float) -> Vector3:
	var r := deg_to_rad(deg)
	var right := dir.cross(Vector3.UP)
	if right.length() < 0.01:
		right = Vector3.RIGHT
	right = right.normalized()
	var up := right.cross(dir).normalized()
	var a := rng.randf() * TAU
	var m := sqrt(rng.randf()) * tan(r)
	return (dir + right * cos(a) * m + up * sin(a) * m).normalized()


func _check_los() -> bool:
	var from := global_position + Vector3(0, 1.6, 0)
	var to: Vector3 = player.global_position + Vector3(0, 1.3, 0)
	if from.distance_to(to) > 95.0:
		return false
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty()


func _aim_at_player(delta: float) -> void:
	var to: Vector3 = player.global_position - global_position
	to.y = 0.0
	if to.length() > 0.5:
		var target_yaw := atan2(-to.x, -to.z)
		var parent_yaw := 0.0
		if get_parent() is Node3D:
			parent_yaw = (get_parent() as Node3D).global_rotation.y
		rotation.y = lerp_angle(rotation.y, target_yaw - parent_yaw, clampf(delta * 7.0, 0.0, 1.0))


func _move_combat(delta: float) -> void:
	var to: Vector3 = last_seen - global_position
	to.y = 0.0
	var dist := to.length()
	var dir := to / maxf(dist, 0.001)
	var target_yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 6.0, 0.0, 1.0))
	var move := Vector3.ZERO
	if not sees_player:
		if dist > 2.0:
			move = dir * speed
	else:
		if dist > pref_range:
			move = dir * speed
		elif dist < pref_range * 0.45:
			move = -dir * speed * 0.7
		else:
			strafe_timer -= delta
			if strafe_timer <= 0.0:
				strafe_timer = rng.randf_range(1.0, 2.2)
				strafe_dir = -strafe_dir
			move = dir.cross(Vector3.UP) * strafe_dir * speed * 0.65
	velocity.x = move.x
	velocity.z = move.z
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= 22.0 * delta
	move_and_slide()


func _move_flee(delta: float) -> void:
	if flee_index >= flee_path.size():
		return
	var wp := flee_path[flee_index]
	var to: Vector3 = wp - global_position
	to.y = 0.0
	var dist := to.length()
	if dist < 1.4:
		flee_index += 1
		return
	var dir := to / dist
	var target_yaw := atan2(-dir.x, -dir.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * 8.0, 0.0, 1.0))
	velocity.x = dir.x * speed
	velocity.z = dir.z * speed
	if is_on_floor():
		velocity.y = -0.5
	else:
		velocity.y -= 22.0 * delta
	move_and_slide()
	if global_position.z > -684.0 and global_position.x > -8.0 and global_position.x < 8.0:
		if game != null and game.has_method("_on_target_escaped"):
			game._on_target_escaped(self)


func take_damage(amount: float, hit_pos: Vector3, head: bool, _dir: Vector3) -> void:
	if not alive:
		return
	var real := amount * (2.6 if head else 1.0)
	hp -= real
	game.fx.blood(hit_pos)
	if hp <= 0.0:
		_die(head)
		return
	if not alert:
		alert = true
		reaction = 0.15
		if kind == "target":
			start_flee()
			if game.has_method("notify_target_fleeing"):
				game.notify_target_fleeing()
		else:
			if not mounted:
				mode = "combat"
			if game.has_method("alert_all_guards"):
				game.alert_all_guards()
	else:
		if not mounted and mode == "idle":
			mode = "combat"
			reaction = 0.1


func _die(head: bool) -> void:
	alive = false
	velocity = Vector3.ZERO
	set_deferred("collision_layer", 0)
	set_deferred("collision_mask", 0)
	if muzzle_mesh != null:
		muzzle_mesh.visible = false
	if muzzle_light != null:
		muzzle_light.light_energy = 0.0
	died.emit(self, head)
	var fall_rot := PI * 0.5 * (1.0 if rng.randf() < 0.6 else -1.0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "rotation:x", fall_rot, 0.42).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tw.tween_property(self, "position:y", global_position.y + 0.16, 0.42)
	var timer := get_tree().create_timer(9.0)
	timer.timeout.connect(func() -> void:
		if is_instance_valid(self):
			queue_free())
