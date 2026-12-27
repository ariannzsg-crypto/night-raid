extends Node3D
# Builds the night highway, the city blocks and the target compound from primitives and procedural textures.

var rng := RandomNumberGenerator.new()
var lightning: DirectionalLight3D
var env: Environment
var moon: DirectionalLight3D

const SKY_SHADER := """
shader_type sky;
uniform vec3 top_color : source_color = vec3(0.004, 0.008, 0.03);
uniform vec3 horizon_color : source_color = vec3(0.028, 0.04, 0.085);
uniform vec3 ground_color : source_color = vec3(0.003, 0.004, 0.008);
uniform vec3 moon_dir = vec3(0.557, 0.5, -0.663);
uniform vec3 moon_color : source_color = vec3(0.85, 0.92, 1.0);
uniform float star_brightness = 2.9;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

vec3 hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

vec3 stars(vec3 dir, float scale, float threshold, float size, float bright) {
	vec3 p = dir * scale;
	vec3 cell = floor(p);
	vec3 f = fract(p) - 0.5;
	float h = hash13(cell);
	if (h < threshold) {
		return vec3(0.0);
	}
	vec3 off = (hash33(cell) - 0.5) * 0.55;
	float d = length(f - off);
	float core = smoothstep(size, size * 0.25, d);
	float glow = smoothstep(size * 2.6, 0.0, d) * 0.12;
	float tw = 0.72 + 0.28 * sin(TIME * (1.2 + h * 3.0) + h * 50.0);
	float k = (h - threshold) / (1.0 - threshold);
	vec3 tint = mix(vec3(0.72, 0.84, 1.0), vec3(1.0, 0.88, 0.72), hash13(cell + 17.0));
	return tint * (core + glow) * tw * bright * (0.35 + 0.9 * k);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = clamp(d.y, 0.0, 1.0);
	vec3 col = mix(horizon_color, top_color, pow(up, 0.42));
	// faint drifting cloud haze high in the sky
	float cl = 0.5 + 0.5 * sin(d.x * 9.0 + d.z * 4.0 + 0.7 + TIME * 0.01) * sin(d.z * 7.0 - d.x * 3.0);
	col += vec3(0.02, 0.024, 0.038) * cl * smoothstep(0.03, 0.35, d.y);
	// moon halo + moon disc with simple crater shading
	vec3 md = normalize(moon_dir);
	float mdot = dot(d, md);
	col += moon_color * pow(max(mdot, 0.0), 220.0) * 0.55;
	col += moon_color * pow(max(mdot, 0.0), 24.0) * 0.06;
	float disc = smoothstep(0.99955, 0.99972, mdot);
	vec3 tang = normalize(cross(md, vec3(0.0, 1.0, 0.0)));
	vec3 bit = cross(md, tang);
	vec2 muv = vec2(dot(d, tang), dot(d, bit)) * 70.0;
	float crater = 0.85 + 0.15 * sin(muv.x * 2.3) * sin(muv.y * 2.9 + 1.0);
	col += moon_color * disc * 2.8 * crater;
	if (d.y > -0.02) {
		float sf = smoothstep(0.0, 0.16, d.y);
		vec3 st = vec3(0.0);
		st += stars(d, 120.0, 0.88, 0.10, 0.9) * star_brightness;
		st += stars(d + vec3(1.7, 0.3, 0.9), 210.0, 0.92, 0.12, 0.7) * star_brightness;
		st += stars(d + vec3(0.4, 2.2, 1.3), 48.0, 0.972, 0.055, 2.2) * star_brightness;
		st *= 1.0 - smoothstep(0.985, 0.999, mdot) * 0.9;
		col += st * sf;
	}
	if (d.y < 0.0) {
		col = mix(col, ground_color, clamp(-d.y * 8.0, 0.0, 1.0));
	}
	COLOR = col;
}
"""


var ground_mat: StandardMaterial3D
var asphalt: StandardMaterial3D
var concrete: StandardMaterial3D
var yard_mat: StandardMaterial3D
var dark_metal: StandardMaterial3D
var roof_mat: StandardMaterial3D
var rust_red: StandardMaterial3D
var blue_metal: StandardMaterial3D
var green_metal: StandardMaterial3D
var sandbag: StandardMaterial3D
var barrel_mat: StandardMaterial3D
var barrier_mat: StandardMaterial3D
var pole_mat: StandardMaterial3D
var lamp_mat: StandardMaterial3D
var wall_mat: StandardMaterial3D
var lane_mat: StandardMaterial3D
var tail_mat: StandardMaterial3D
var beacon_mat: StandardMaterial3D
var amber_mat: StandardMaterial3D
var olive_mat: StandardMaterial3D


func build() -> void:
	rng.seed = 20261227
	_make_materials()
	_make_environment()
	_make_ground()
	_make_road()
	_make_city()
	_make_compound()


# ---------------------------------------------------------------- materials

func _noise_tex(freq: float, octaves: int, as_normal: bool = false, size: int = 512) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = octaves
	var t := NoiseTexture2D.new()
	t.width = size
	t.height = size
	t.seamless = true
	t.as_normal_map = as_normal
	t.noise = n
	return t


func _puddle_tex(freq: float, lo: float = 0.3) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = 3
	n.fractal_gain = 0.45
	var g := Gradient.new()
	g.set_color(0, Color(lo, lo, lo, 1.0))
	g.set_color(1, Color(1.0, 1.0, 1.0, 1.0))
	g.set_offset(0, 0.42)
	g.set_offset(1, 0.86)
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.noise = n
	t.color_ramp = g
	return t


func apply_quality(q: int) -> void:
	if env == null or moon == null:
		return
	var vp := get_viewport()
	if vp == null:
		return
	match q:
		0:
			# low
			vp.scaling_3d_scale = 0.7
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			vp.positional_shadow_atlas_size = 1024
			RenderingServer.directional_shadow_atlas_set_size(1024, true)
			env.ssao_enabled = false
			env.ssil_enabled = false
			env.ssr_enabled = false
			env.volumetric_fog_enabled = false
			env.fog_density = 0.0035
			env.glow_intensity = 0.55
			moon.directional_shadow_max_distance = 70.0
		1:
			# medium
			vp.scaling_3d_scale = 0.85
			vp.msaa_3d = Viewport.MSAA_2X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			vp.positional_shadow_atlas_size = 2048
			RenderingServer.directional_shadow_atlas_set_size(2048, true)
			env.ssao_enabled = true
			env.ssil_enabled = false
			env.ssr_enabled = true
			env.ssr_max_steps = 32
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = 0.006
			env.fog_density = 0.0025
			env.glow_intensity = 0.65
			moon.directional_shadow_max_distance = 100.0
		2:
			# high (default)
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_4X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			vp.positional_shadow_atlas_size = 4096
			RenderingServer.directional_shadow_atlas_set_size(4096, true)
			env.ssao_enabled = true
			env.ssil_enabled = true
			env.ssil_intensity = 0.8
			env.ssr_enabled = true
			env.ssr_max_steps = 72
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = 0.008
			env.fog_density = 0.0025
			env.glow_intensity = 0.7
			moon.directional_shadow_max_distance = 130.0
		_:
			# ultra
			vp.scaling_3d_scale = 1.0
			vp.msaa_3d = Viewport.MSAA_8X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			vp.positional_shadow_atlas_size = 8192
			RenderingServer.directional_shadow_atlas_set_size(8192, true)
			env.ssao_enabled = true
			env.ssil_enabled = true
			env.ssil_intensity = 1.0
			env.ssr_enabled = true
			env.ssr_max_steps = 96
			env.volumetric_fog_enabled = true
			env.volumetric_fog_density = 0.009
			env.fog_density = 0.0025
			env.glow_intensity = 0.75
			moon.directional_shadow_max_distance = 190.0


func flash_lightning() -> void:
	if lightning == null:
		return
	var tw := create_tween()
	tw.tween_property(lightning, "light_energy", 5.5, 0.04)
	tw.tween_property(lightning, "light_energy", 0.7, 0.07)
	tw.tween_property(lightning, "light_energy", 4.0, 0.05)
	tw.tween_property(lightning, "light_energy", 0.0, 0.5).set_ease(Tween.EASE_OUT)


func _std(albedo: Color, rough: float, metal: float = 0.0, emis: Color = Color.BLACK, emis_e: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.roughness = rough
	m.metallic = metal
	if emis_e > 0.0:
		m.emission_enabled = true
		m.emission = emis
		m.emission_energy_multiplier = emis_e
	return m


func _make_materials() -> void:
	# wet night surfaces: a puddle map drives roughness, so flat areas act like mirrors (SSR + light streaks)
	ground_mat = _std(Color(0.095, 0.1, 0.125), 0.55, 0.0)
	ground_mat.albedo_texture = _noise_tex(0.1, 3)
	ground_mat.uv1_scale = Vector3(140, 380, 1)
	ground_mat.roughness_texture = _puddle_tex(0.06, 0.5)
	ground_mat.metallic_specular = 0.55

	asphalt = _std(Color(0.05, 0.055, 0.068), 0.42, 0.0)
	asphalt.albedo_texture = _noise_tex(0.12, 4)
	asphalt.uv1_scale = Vector3(6, 216, 1)
	asphalt.roughness_texture = _puddle_tex(0.05, 0.24)
	asphalt.metallic_specular = 0.78

	concrete = _std(Color(0.22, 0.23, 0.255), 0.55, 0.0)
	concrete.albedo_texture = _noise_tex(0.04, 4)
	concrete.uv1_scale = Vector3(6, 24, 1)
	concrete.roughness_texture = _puddle_tex(0.08, 0.4)
	concrete.metallic_specular = 0.6

	yard_mat = _std(Color(0.23, 0.235, 0.26), 0.72, 0.0)
	yard_mat.albedo_texture = _noise_tex(0.09, 4)
	yard_mat.uv1_scale = Vector3(26, 46, 1)
	yard_mat.roughness_texture = _puddle_tex(0.07, 0.6)
	yard_mat.metallic_specular = 0.5

	dark_metal = _std(Color(0.07, 0.075, 0.085), 0.42, 0.8)
	roof_mat = _std(Color(0.09, 0.1, 0.115), 0.5, 0.6)
	roof_mat.albedo_texture = _noise_tex(0.25, 2)
	rust_red = _std(Color(0.3, 0.095, 0.065), 0.55, 0.5)
	rust_red.albedo_texture = _noise_tex(0.12, 3)
	blue_metal = _std(Color(0.065, 0.15, 0.29), 0.45, 0.55)
	blue_metal.albedo_texture = _noise_tex(0.12, 3)
	green_metal = _std(Color(0.09, 0.2, 0.12), 0.5, 0.5)
	green_metal.albedo_texture = _noise_tex(0.12, 3)
	sandbag = _std(Color(0.34, 0.29, 0.19), 0.95, 0.0)
	sandbag.albedo_texture = _noise_tex(0.4, 2)
	sandbag.uv1_scale = Vector3(3, 1, 3)
	barrel_mat = _std(Color(0.4, 0.075, 0.045), 0.4, 0.6)
	barrier_mat = _std(Color(0.4, 0.4, 0.38), 0.85, 0.0)
	barrier_mat.albedo_texture = _noise_tex(0.08, 3)
	pole_mat = _std(Color(0.12, 0.13, 0.15), 0.35, 0.8)
	lamp_mat = _std(Color(1.0, 0.85, 0.6), 0.3, 0.0, Color(1.0, 0.66, 0.34), 6.0)
	wall_mat = _std(Color(0.21, 0.22, 0.24), 0.9, 0.0)
	wall_mat.albedo_texture = _noise_tex(0.06, 4)
	wall_mat.uv1_scale = Vector3(6, 2, 1)
	lane_mat = _std(Color(0.62, 0.62, 0.58), 0.32, 0.0, Color(0.5, 0.5, 0.45), 0.35)
	tail_mat = _std(Color(1.0, 0.1, 0.05), 0.3, 0.0, Color(1.0, 0.12, 0.06), 5.0)
	beacon_mat = _std(Color(1.0, 0.1, 0.06), 0.3, 0.0, Color(1.0, 0.12, 0.06), 9.0)
	amber_mat = _std(Color(1.0, 0.65, 0.2), 0.3, 0.0, Color(1.0, 0.55, 0.15), 8.0)
	olive_mat = _std(Color(0.12, 0.15, 0.1), 0.55, 0.3)


func _make_environment() -> void:
	env = Environment.new()
	var sky := Sky.new()
	var sh := Shader.new()
	sh.code = SKY_SHADER
	var sm := ShaderMaterial.new()
	sm.shader = sh
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.25, 0.32, 0.52)
	env.ambient_light_energy = 0.88
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.22
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_strength = 1.0
	env.glow_bloom = 0.06
	env.glow_hdr_threshold = 0.95
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.ssao_enabled = true
	env.ssao_radius = 1.5
	env.ssao_intensity = 2.0
	env.ssao_power = 1.4
	env.ssil_enabled = true
	env.ssil_intensity = 0.8
	env.ssr_enabled = true
	env.ssr_max_steps = 72
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.06, 0.075, 0.13)
	env.fog_density = 0.0025
	env.fog_sky_affect = 0.12
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.008
	env.volumetric_fog_albedo = Color(0.42, 0.46, 0.62)
	env.volumetric_fog_emission = Color(0.01, 0.012, 0.022)
	env.volumetric_fog_anisotropy = 0.55
	env.volumetric_fog_length = 90.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_gi_inject = 0.5
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.06
	env.adjustment_brightness = 1.0
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)

	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.52, 0.66, 1.0)
	moon.light_energy = 0.6
	moon.rotation_degrees = Vector3(-30.0, 140.0, 0.0)
	moon.shadow_enabled = true
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	moon.directional_shadow_max_distance = 130.0
	moon.light_volumetric_fog_energy = 0.2
	add_child(moon)

	lightning = DirectionalLight3D.new()
	lightning.name = "Lightning"
	lightning.light_color = Color(0.78, 0.86, 1.0)
	lightning.light_energy = 0.0
	lightning.rotation_degrees = Vector3(-58.0, 60.0, 0.0)
	lightning.shadow_enabled = false
	lightning.light_volumetric_fog_energy = 2.5
	lightning.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(lightning)


# ---------------------------------------------------------------- helpers

func _box(size: Vector3, pos: Vector3, mat: Material, collide: bool = true, parent: Node = null, rot_y: float = 0.0) -> Node3D:
	var host: Node3D
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		host = sb
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		cs.shape = shape
		sb.add_child(cs)
	else:
		host = Node3D.new()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	host.add_child(mi)
	host.position = pos
	host.rotation.y = rot_y
	var p: Node = parent if parent != null else self
	p.add_child(host)
	return host


func _cyl(radius: float, height: float, pos: Vector3, mat: Material, collide: bool = false, parent: Node = null, rot: Vector3 = Vector3.ZERO) -> Node3D:
	var host: Node3D
	if collide:
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.collision_mask = 0
		host = sb
		var cs := CollisionShape3D.new()
		var shape := CylinderShape3D.new()
		shape.radius = radius
		shape.height = height
		cs.shape = shape
		sb.add_child(cs)
	else:
		host = Node3D.new()
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 16
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	host.add_child(mi)
	host.position = pos
	host.rotation = rot
	var p: Node = parent if parent != null else self
	p.add_child(host)
	return host


func _sphere(radius: float, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	mi.material_override = mat
	add_child(mi)
	mi.position = pos
	return mi


func _omni(pos: Vector3, color: Color, energy: float, rng_m: float, shadows: bool = false, fog_energy: float = 0.8) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng_m
	l.omni_attenuation = 1.1
	l.shadow_enabled = shadows
	l.light_volumetric_fog_energy = fog_energy
	add_child(l)
	l.position = pos
	return l


func _spot(pos: Vector3, target: Vector3, color: Color, energy: float, rng_m: float, angle: float, shadows: bool = true, fog_energy: float = 1.8) -> SpotLight3D:
	var sl := SpotLight3D.new()
	sl.light_color = color
	sl.light_energy = energy
	sl.spot_range = rng_m
	sl.spot_angle = angle
	sl.spot_angle_attenuation = 1.0
	sl.spot_attenuation = 1.0
	sl.shadow_enabled = shadows
	sl.shadow_bias = 0.06
	sl.light_volumetric_fog_energy = fog_energy
	add_child(sl)
	sl.position = pos
	var dirv := target - pos
	var upv := Vector3.UP if absf(dirv.normalized().y) < 0.99 else Vector3(0, 0, -1)
	sl.look_at(target, upv)
	return sl


# ---------------------------------------------------------------- ground + road

func _make_ground() -> void:
	var g := _box(Vector3(700.0, 2.0, 1900.0), Vector3(0, -1.0, -400.0), ground_mat, true)
	g.name = "Ground"


func _make_road() -> void:
	var road := _box(Vector3(24.0, 0.04, 866.0), Vector3(0, 0.02, -281.0), asphalt, false)
	road.name = "Road"
	_box(Vector3(5.0, 0.03, 866.0), Vector3(14.5, 0.025, -281.0), concrete, false)
	_box(Vector3(5.0, 0.03, 866.0), Vector3(-14.5, 0.025, -281.0), concrete, false)
	_box(Vector3(0.18, 0.005, 866.0), Vector3(11.0, 0.047, -281.0), lane_mat, false)
	_box(Vector3(0.18, 0.005, 866.0), Vector3(-11.0, 0.047, -281.0), lane_mat, false)
	_box(Vector3(0.13, 0.005, 866.0), Vector3(0.0, 0.047, -281.0), lane_mat, false)
	_box(Vector3(0.13, 0.005, 866.0), Vector3(0.32, 0.047, -281.0), lane_mat, false)
	var z := 150.0
	while z > -700.0:
		_box(Vector3(0.13, 0.005, 3.4), Vector3(5.6, 0.047, z), lane_mat, false)
		_box(Vector3(0.13, 0.005, 3.4), Vector3(-5.6, 0.047, z), lane_mat, false)
		z -= 9.5


# ---------------------------------------------------------------- city

func _facade_mat(cols: int, rows: int) -> StandardMaterial3D:
	var cw := 8
	var img := Image.create_empty(cols * cw, rows * cw, false, Image.FORMAT_RGB8)
	var em := Image.create_empty(cols * cw, rows * cw, false, Image.FORMAT_RGB8)
	var wall := Color(0.055 + rng.randf() * 0.05, 0.06 + rng.randf() * 0.05, 0.075 + rng.randf() * 0.05)
	img.fill(wall)
	em.fill(Color(0, 0, 0))
	for r in rows:
		for c in cols:
			var lit := rng.randf() < 0.32
			var col := Color(1.0, 0.72 + rng.randf() * 0.2, 0.38 + rng.randf() * 0.22)
			if rng.randf() < 0.22:
				col = Color(0.5, 0.72, 1.0)
			var inten := rng.randf_range(0.35, 1.0)
			for y in range(r * cw + 2, r * cw + cw - 2):
				for x in range(c * cw + 2, c * cw + cw - 2):
					if lit:
						img.set_pixel(x, y, col * inten * 0.85)
						em.set_pixel(x, y, col * inten)
					else:
						img.set_pixel(x, y, Color(0.012, 0.016, 0.03))
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(img)
	mat.emission_enabled = true
	mat.emission_texture = ImageTexture.create_from_image(em)
	mat.emission_energy_multiplier = 2.8
	mat.roughness = 0.7
	mat.metallic_specular = 0.5
	return mat


func _streetlight(z: float, side: float, shadows: bool) -> void:
	var base := Vector3(side * 12.3, 0, z)
	_cyl(0.11, 8.6, base + Vector3(0, 4.3, 0), pole_mat, false)
	var arm_x := -side * 2.3
	_box(Vector3(2.6, 0.1, 0.1), base + Vector3(arm_x * 0.5, 8.55, 0), pole_mat, false)
	var lx := side * 12.3 + arm_x
	_box(Vector3(0.85, 0.12, 0.34), Vector3(lx, 8.46, z), lamp_mat, false)
	_spot(Vector3(lx, 8.35, z), Vector3(lx, 0.0, z), Color(1.0, 0.68, 0.38), 22.0, 40.0, 56.0, shadows, 1.7)


func _make_city() -> void:
	var city := Node3D.new()
	city.name = "City"
	add_child(city)
	# buildings on both sides of the highway
	for side in [-1.0, 1.0]:
		var z := 60.0
		while z > -690.0:
			var d := rng.randf_range(19.0, 26.0)
			var w := rng.randf_range(14.0, 26.0)
			var h := rng.randf_range(12.0, 46.0)
			if rng.randf() < 0.2:
				h = rng.randf_range(5.0, 8.0)
			var cz := z - d * 0.5
			var cx: float = side * (20.0 + w * 0.5 + rng.randf_range(0.0, 2.5))
			var cols := clampi(int(round(w / 2.7)), 4, 12)
			var rows := clampi(int(round(h / 3.3)), 3, 16)
			var mat := _facade_mat(cols, rows)
			var b := _box(Vector3(w, h, d), Vector3(cx, h * 0.5, cz), mat, true, city)
			b.name = "Building"
			_box(Vector3(w + 0.5, 0.6, d + 0.5), Vector3(cx, h + 0.3, cz), roof_mat, false, city)
			if h > 30.0 and rng.randf() < 0.6:
				_sphere(0.24, Vector3(cx, h + 1.3, cz + d * 0.3), beacon_mat)
				_omni(Vector3(cx, h + 1.5, cz), Color(1.0, 0.12, 0.08), 2.0, 12.0, false, 1.0)
			z -= d + rng.randf_range(1.5, 4.0)
	# street lights
	var zl := 20.0
	var idx := 0
	while zl > -700.0:
		for side in [-1.0, 1.0]:
			_streetlight(zl, side, idx % 3 == 0)
			idx += 1
		zl -= 30.0


# ---------------------------------------------------------------- compound

func _container(pos: Vector3, rot_deg: float, mat: Material) -> void:
	_box(Vector3(6.2, 2.6, 2.5), pos + Vector3(0, 1.3, 0), mat, true, null, deg_to_rad(rot_deg))


func _barrel(pos: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.collision_layer = 1
	sb.collision_mask = 0
	sb.set_meta("barrel", true)
	sb.add_to_group("barrels")
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.34
	shape.height = 0.98
	cs.shape = shape
	cs.position = Vector3(0, 0.49, 0)
	sb.add_child(cs)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.33
	cm.bottom_radius = 0.33
	cm.height = 0.98
	cm.radial_segments = 14
	mi.mesh = cm
	mi.material_override = barrel_mat
	mi.position = Vector3(0, 0.49, 0)
	sb.add_child(mi)
	# hazard band
	var band := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.345
	bm.bottom_radius = 0.345
	bm.height = 0.16
	bm.radial_segments = 14
	band.mesh = bm
	band.material_override = amber_mat
	band.position = Vector3(0, 0.68, 0)
	sb.add_child(band)
	add_child(sb)
	sb.position = pos


func _tower(pos: Vector3, look_target: Vector3) -> void:
	var root := Node3D.new()
	root.name = "Tower"
	add_child(root)
	root.position = pos
	_box(Vector3(4.2, 5.4, 4.2), pos + Vector3(0, 2.7, 0), dark_metal, true)
	_box(Vector3(5.0, 2.8, 5.0), pos + Vector3(0, 6.8, 0), roof_mat, true)
	_box(Vector3(5.8, 0.3, 5.8), pos + Vector3(0, 8.35, 0), dark_metal, true)
	# window strip (glowing)
	_box(Vector3(4.6, 0.5, 0.08), pos + Vector3(0, 7.3, 2.52), lamp_mat, false)
	_box(Vector3(4.6, 0.5, 0.08), pos + Vector3(0, 7.3, -2.52), lamp_mat, false)
	_box(Vector3(0.08, 0.5, 4.6), pos + Vector3(2.52, 7.3, 0), lamp_mat, false)
	_box(Vector3(0.08, 0.5, 4.6), pos + Vector3(-2.52, 7.3, 0), lamp_mat, false)
	_sphere(0.2, pos + Vector3(0, 8.9, 0), beacon_mat)
	# searchlight
	_box(Vector3(0.7, 0.5, 0.7), pos + Vector3(0, 8.8, 1.8), dark_metal, false)
	_spot(pos + Vector3(0, 8.8, 2.2), look_target, Color(0.8, 0.9, 1.0), 18.0, 90.0, 16.0, true, 1.4)


func _warehouse() -> void:
	var cz := -852.0
	# walls
	_box(Vector3(30.6, 11.0, 0.9), Vector3(0, 5.5, -863.0), wall_mat, true)
	_box(Vector3(0.9, 11.0, 22.6), Vector3(-15.3, 5.5, cz), wall_mat, true)
	_box(Vector3(0.9, 11.0, 22.6), Vector3(15.3, 5.5, cz), wall_mat, true)
	_box(Vector3(9.8, 11.0, 0.9), Vector3(-10.4, 5.5, -841.0), wall_mat, true)
	_box(Vector3(9.8, 11.0, 0.9), Vector3(10.4, 5.5, -841.0), wall_mat, true)
	_box(Vector3(11.0, 4.5, 0.9), Vector3(0, 8.75, -841.0), wall_mat, true)
	# roof
	_box(Vector3(31.6, 0.8, 23.6), Vector3(0, 11.4, cz), roof_mat, true)
	# interior floor slab (visual) + stage
	_box(Vector3(30.0, 0.04, 22.0), Vector3(0, 0.03, cz), concrete, false)
	_box(Vector3(7.5, 0.4, 3.6), Vector3(0, 0.2, -860.8), dark_metal, true)
	# red strip behind the stage
	_box(Vector3(9.0, 0.16, 0.1), Vector3(0, 5.6, -862.5), beacon_mat, false)
	_box(Vector3(0.16, 4.0, 0.1), Vector3(-4.5, 3.6, -862.5), beacon_mat, false)
	_box(Vector3(0.16, 4.0, 0.1), Vector3(4.5, 3.6, -862.5), beacon_mat, false)
	# crates inside
	for c in [[-10.0, -857.0], [10.2, -857.5], [11.7, -856.2]]:
		_box(Vector3(1.4, 1.4, 1.4), Vector3(c[0], 0.7, c[1]), olive_mat, true)
	_box(Vector3(1.4, 1.4, 1.4), Vector3(-10.0, 2.1, -857.0), olive_mat, true)
	_box(Vector3(1.4, 1.4, 1.4), Vector3(10.9, 2.1, -856.8), olive_mat, true)
	# hanging lamps + light
	for lz in [-845.0, -852.0, -859.0]:
		_box(Vector3(2.2, 0.1, 0.5), Vector3(0, 8.9, lz), lamp_mat, false)
		_cyl(0.02, 1.4, Vector3(0, 9.6, lz), dark_metal, false)
		_omni(Vector3(0, 8.4, lz), Color(1.0, 0.8, 0.55), 5.5, 22.0, lz == -852.0, 0.7)
	_omni(Vector3(-8.0, 8.0, -854.0), Color(1.0, 0.78, 0.5), 3.5, 18.0, false, 0.5)
	_omni(Vector3(8.0, 8.0, -854.0), Color(1.0, 0.78, 0.5), 3.5, 18.0, false, 0.5)
	# floodlights over the yard from the front wall
	_box(Vector3(0.6, 0.4, 0.4), Vector3(-7.6, 9.6, -840.2), lamp_mat, false)
	_box(Vector3(0.6, 0.4, 0.4), Vector3(7.6, 9.6, -840.2), lamp_mat, false)
	_spot(Vector3(-7.6, 9.5, -840.6), Vector3(-12.0, 0.0, -795.0), Color(0.82, 0.9, 1.0), 18.0, 70.0, 32.0, true, 1.2)
	_spot(Vector3(7.6, 9.5, -840.6), Vector3(12.0, 0.0, -795.0), Color(0.82, 0.9, 1.0), 18.0, 70.0, 32.0, true, 1.2)


func _make_compound() -> void:
	var comp := Node3D.new()
	comp.name = "Compound"
	add_child(comp)
	# yard slab
	_box(Vector3(104.0, 0.05, 186.0), Vector3(0, 0.025, -798.0), yard_mat, false, comp)
	# perimeter walls with north gate (x -6..6) and south gate
	_box(Vector3(36.0, 4.4, 0.9), Vector3(-24.0, 2.2, -715.0), wall_mat, true, comp)
	_box(Vector3(36.0, 4.4, 0.9), Vector3(24.0, 2.2, -715.0), wall_mat, true, comp)
	_box(Vector3(0.9, 4.4, 168.0), Vector3(-42.0, 2.2, -799.0), wall_mat, true, comp)
	_box(Vector3(0.9, 4.4, 168.0), Vector3(42.0, 2.2, -799.0), wall_mat, true, comp)
	_box(Vector3(37.0, 4.4, 0.9), Vector3(-23.5, 2.2, -883.0), wall_mat, true, comp)
	_box(Vector3(37.0, 4.4, 0.9), Vector3(23.5, 2.2, -883.0), wall_mat, true, comp)
	# wall caps (visual)
	_box(Vector3(36.4, 0.2, 1.2), Vector3(-24.0, 4.5, -715.0), roof_mat, false, comp)
	_box(Vector3(36.4, 0.2, 1.2), Vector3(24.0, 4.5, -715.0), roof_mat, false, comp)
	_box(Vector3(1.2, 0.2, 168.4), Vector3(-42.0, 4.5, -799.0), roof_mat, false, comp)
	_box(Vector3(1.2, 0.2, 168.4), Vector3(42.0, 4.5, -799.0), roof_mat, false, comp)
	_box(Vector3(37.4, 0.2, 1.2), Vector3(-23.5, 4.5, -883.0), roof_mat, false, comp)
	_box(Vector3(37.4, 0.2, 1.2), Vector3(23.5, 4.5, -883.0), roof_mat, false, comp)
	# north gate pylons
	_box(Vector3(1.8, 6.8, 1.8), Vector3(-6.8, 3.4, -715.0), dark_metal, true, comp)
	_box(Vector3(1.8, 6.8, 1.8), Vector3(6.8, 3.4, -715.0), dark_metal, true, comp)
	_sphere(0.22, Vector3(-6.8, 7.0, -715.0), amber_mat)
	_sphere(0.22, Vector3(6.8, 7.0, -715.0), amber_mat)
	_omni(Vector3(-6.8, 6.6, -713.0), Color(1.0, 0.62, 0.28), 3.5, 18.0, false, 0.6)
	_omni(Vector3(6.8, 6.6, -713.0), Color(1.0, 0.62, 0.28), 3.5, 18.0, false, 0.6)
	# gate floodlights: paint the approach road and the yard entrance
	_spot(Vector3(-6.8, 6.5, -716.2), Vector3(-3.0, 0.0, -737.0), Color(1.0, 0.8, 0.56), 12.0, 55.0, 44.0, true, 0.7)
	_spot(Vector3(6.8, 6.5, -716.2), Vector3(3.0, 0.0, -737.0), Color(1.0, 0.8, 0.56), 12.0, 55.0, 44.0, true, 0.7)
	_spot(Vector3(-6.6, 6.2, -713.8), Vector3(-5.0, 0.0, -694.0), Color(0.9, 0.9, 0.95), 9.0, 38.0, 48.0, false, 0.5)
	_spot(Vector3(6.6, 6.2, -713.8), Vector3(5.0, 0.0, -694.0), Color(0.9, 0.9, 0.95), 9.0, 38.0, 48.0, false, 0.5)
	# north gate sign
	_box(Vector3(13.8, 1.2, 0.3), Vector3(0, 6.9, -715.0), dark_metal, false, comp)
	_box(Vector3(12.0, 0.14, 0.36), Vector3(0, 7.1, -715.0), beacon_mat, false, comp)
	# south gate posts
	_box(Vector3(1.4, 5.4, 1.4), Vector3(-5.6, 2.7, -883.0), dark_metal, true, comp)
	_box(Vector3(1.4, 5.4, 1.4), Vector3(5.6, 2.7, -883.0), dark_metal, true, comp)
	_sphere(0.2, Vector3(-5.6, 5.6, -883.0), beacon_mat)
	_sphere(0.2, Vector3(5.6, 5.6, -883.0), beacon_mat)

	_tower(Vector3(-32.0, 0, -730.0), Vector3(0.0, 1.5, -790.0))
	_tower(Vector3(32.0, 0, -730.0), Vector3(0.0, 1.5, -790.0))
	_warehouse()

	# containers
	_container(Vector3(-17.0, 0, -748.0), 8.0, rust_red)
	_container(Vector3(15.0, 0, -752.0), -12.0, blue_metal)
	_container(Vector3(-23.0, 0, -778.0), 35.0, green_metal)
	_container(Vector3(19.0, 0, -784.0), 82.0, rust_red)
	_container(Vector3(-10.0, 0, -812.0), -65.0, blue_metal)
	_container(Vector3(24.0, 0, -822.0), 12.0, green_metal)
	_container(Vector3(9.5, 0, -830.0), 0.0, rust_red)
	# concrete barriers
	for b in [[-8.2, -729.0, 20.0], [8.4, -731.0, -15.0], [-3.2, -766.0, 5.0], [4.5, -790.0, -8.0], [-14.0, -826.0, 30.0], [13.0, -820.0, -25.0], [-28.0, -740.0, 0.0], [28.0, -745.0, 0.0]]:
		_box(Vector3(2.4, 1.0, 0.55), Vector3(b[0], 0.5, b[1]), barrier_mat, true, comp, deg_to_rad(b[2]))
	# sandbags
	for s in [[-6.0, -776.0, 0.0], [6.5, -806.0, 10.0], [-20.0, -800.0, -20.0], [20.0, -762.0, 15.0], [-26.0, -812.0, 5.0], [26.0, -800.0, -8.0]]:
		_box(Vector3(3.0, 0.95, 0.8), Vector3(s[0], 0.475, s[1]), sandbag, true, comp, deg_to_rad(s[2]))
	# explosive barrels
	for bp in [[-11.5, -752.0], [-12.5, -753.2], [12.5, -760.0], [13.3, -761.0], [-15.0, -790.0], [10.0, -795.0], [-6.8, -838.5], [7.2, -838.8], [-24.0, -806.0], [26.0, -810.0], [-18.5, -768.0], [16.0, -774.0]]:
		_barrel(Vector3(bp[0], 0.0, bp[1]))
