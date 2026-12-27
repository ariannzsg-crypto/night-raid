extends CanvasLayer
# HUD + menus. Everything is built in code so the project has no scene files to edit.

signal start_pressed
signal quit_pressed
signal resume_pressed
signal retry_pressed
signal settings_changed

const FONT_PATH := "res://assets/fonts/Vazirmatn-Bold.ttf"

const VIGNETTE_SHADER := """
shader_type canvas_item;
uniform float strength : hint_range(0.0, 1.0) = 0.0;
void fragment() {
	vec2 p = UV - vec2(0.5);
	float d = length(p * vec2(1.12, 1.0));
	float v = smoothstep(0.3, 0.8, d);
	COLOR = vec4(0.62, 0.02, 0.02, v * strength);
}
"""


class Crosshair:
	extends Control
	var spread_px := 8.0
	var ads := 0.0
	var hit_t := 0.0
	var kill_t := 0.0
	var reloading := false
	var visible_cross := true

	func _draw() -> void:
		if not visible_cross:
			return
		var c := size * 0.5
		var a := 1.0 - ads * 0.72
		var col := Color(1, 1, 1, a)
		var gap := spread_px
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			var p1: Vector2 = c + d * gap
			var p2: Vector2 = c + d * (gap + 9.0)
			draw_line(p1, p2, Color(0, 0, 0, 0.55 * a), 4.0)
			draw_line(p1, p2, col, 2.0)
		draw_circle(c, 1.9, Color(0, 0, 0, 0.65 * a))
		draw_circle(c, 1.1, col)
		if hit_t > 0.0:
			var hc := Color(1.0, 0.25, 0.2) if kill_t > 0.0 else Color(1, 1, 1)
			hc.a = clampf(hit_t * 6.0, 0.0, 1.0)
			for d in [Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1), Vector2(-1, -1)]:
				draw_line(c + d * 5.0, c + d * 12.0, hc, 2.6)


var font: Font
var root: Control
var game_layer: Control
var crosshair: Crosshair
var vignette: ColorRect
var vignette_mat: ShaderMaterial
var obj_title: Label
var obj_text: Label
var target_label: Label
var notify_box: VBoxContainer
var banner_title: Label
var banner_sub: Label
var banner_box: VBoxContainer
var banner_tween: Tween
var ammo_label: Label
var reserve_label: Label
var weapon_label: Label
var health_label: Label
var health_fill: ColorRect
var health_bg: ColorRect
var menu_root: Control
var pause_root: Control
var end_root: Control
var end_title: Label
var end_reason: Label
var end_stats: Label
var start_btn: Button
var retry_btn: Button

var settings_root: Control
var sens_slider: HSlider
var sens_value: Label
var vol_slider: HSlider
var vol_value: Label
var quality_opt: OptionButton
var fullscreen_chk: CheckButton
var settings_back_btn: Button
var _settings_from_pause := false
var _loading_settings := false

var _dmg_flash := 0.0
var _health_ratio := 1.0
var _low_health := false


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_font()
	_build()
	show_menu()


func _load_font() -> void:
	font = null
	if ResourceLoader.exists(FONT_PATH):
		var res = load(FONT_PATH)
		if res is Font:
			font = res
	if font == null:
		var ff := FontFile.new()
		var err := ff.load_dynamic_font(FONT_PATH)
		if err == OK:
			font = ff
	if font == null:
		font = ThemeDB.fallback_font


func _theme() -> Theme:
	var th := Theme.new()
	th.default_font = font
	th.default_font_size = 22
	return th


func _label(text: String, size_px: int, color: Color = Color(1, 1, 1)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _rect(c: Control, anchor: Vector4, offsets: Vector4) -> void:
	c.anchor_left = anchor.x
	c.anchor_top = anchor.y
	c.anchor_right = anchor.z
	c.anchor_bottom = anchor.w
	c.offset_left = offsets.x
	c.offset_top = offsets.y
	c.offset_right = offsets.z
	c.offset_bottom = offsets.w


func _style_button(b: Button) -> void:
	b.add_theme_font_override("font", font)
	b.add_theme_font_size_override("font_size", 30)
	b.custom_minimum_size = Vector2(440, 70)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_color_override("font_color", Color(0.96, 0.95, 0.92))
	b.add_theme_color_override("font_hover_color", Color(0.05, 0.05, 0.06))
	b.add_theme_color_override("font_focus_color", Color(0.96, 0.95, 0.92))
	b.add_theme_color_override("font_pressed_color", Color(0.05, 0.05, 0.06))
	var n := StyleBoxFlat.new()
	n.bg_color = Color(0.08, 0.09, 0.12, 0.92)
	n.border_color = Color(1.0, 0.68, 0.3, 0.55)
	n.set_border_width_all(2)
	n.set_corner_radius_all(8)
	var h := StyleBoxFlat.new()
	h.bg_color = Color(1.0, 0.68, 0.3, 1.0)
	h.set_corner_radius_all(8)
	var p := StyleBoxFlat.new()
	p.bg_color = Color(1.0, 0.82, 0.5, 1.0)
	p.set_corner_radius_all(8)
	var f := StyleBoxFlat.new()
	f.bg_color = Color(0.1, 0.11, 0.15, 0.95)
	f.border_color = Color(1.0, 0.72, 0.36, 1.0)
	f.set_border_width_all(3)
	f.set_corner_radius_all(8)
	b.add_theme_stylebox_override("normal", n)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_stylebox_override("pressed", p)
	b.add_theme_stylebox_override("focus", f)


func _build() -> void:
	root = Control.new()
	root.name = "Root"
	root.theme = _theme()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect(root, Vector4(0, 0, 1, 1), Vector4(0, 0, 0, 0))
	add_child(root)

	# damage / low health vignette
	vignette = ColorRect.new()
	vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette.color = Color(1, 1, 1, 1)
	vignette_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = VIGNETTE_SHADER
	vignette_mat.shader = sh
	vignette_mat.set_shader_parameter("strength", 0.0)
	vignette.material = vignette_mat
	_rect(vignette, Vector4(0, 0, 1, 1), Vector4(0, 0, 0, 0))
	root.add_child(vignette)

	# ---- in-game layer
	game_layer = Control.new()
	game_layer.name = "GameLayer"
	game_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect(game_layer, Vector4(0, 0, 1, 1), Vector4(0, 0, 0, 0))
	root.add_child(game_layer)

	crosshair = Crosshair.new()
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect(crosshair, Vector4(0, 0, 1, 1), Vector4(0, 0, 0, 0))
	game_layer.add_child(crosshair)

	# objective (top-left)
	var obj_panel := PanelContainer.new()
	obj_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.02, 0.025, 0.04, 0.62)
	sb.border_color = Color(1.0, 0.68, 0.3, 0.9)
	sb.border_width_left = 4
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 18
	sb.content_margin_right = 22
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	obj_panel.add_theme_stylebox_override("panel", sb)
	_rect(obj_panel, Vector4(0, 0, 0, 0), Vector4(28, 24, 640, 190))
	game_layer.add_child(obj_panel)
	var obj_vb := VBoxContainer.new()
	obj_vb.add_theme_constant_override("separation", 4)
	obj_panel.add_child(obj_vb)
	obj_title = _label("عملیات شب‌گرد", 18, Color(1.0, 0.72, 0.38))
	obj_vb.add_child(obj_title)
	obj_text = _label("هدف", 30, Color(0.97, 0.97, 0.95))
	obj_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	obj_vb.add_child(obj_text)
	target_label = _label("", 22, Color(1.0, 0.8, 0.45))
	obj_vb.add_child(target_label)

	# notifications (top-center)
	notify_box = VBoxContainer.new()
	notify_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	notify_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	notify_box.add_theme_constant_override("separation", 2)
	_rect(notify_box, Vector4(0.5, 0, 0.5, 0), Vector4(-420, 118, 420, 360))
	game_layer.add_child(notify_box)

	# stage banner
	banner_box = VBoxContainer.new()
	banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	banner_box.add_theme_constant_override("separation", 0)
	banner_box.modulate = Color(1, 1, 1, 0)
	_rect(banner_box, Vector4(0.5, 0, 0.5, 0), Vector4(-560, 185, 560, 330))
	game_layer.add_child(banner_box)
	banner_title = _label("", 54, Color(1.0, 0.78, 0.42))
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_box.add_child(banner_title)
	banner_sub = _label("", 28, Color(0.95, 0.95, 0.97))
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_box.add_child(banner_sub)

	# ammo (bottom-right)
	var ammo_vb := VBoxContainer.new()
	ammo_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ammo_vb.alignment = BoxContainer.ALIGNMENT_END
	ammo_vb.add_theme_constant_override("separation", 0)
	_rect(ammo_vb, Vector4(1, 1, 1, 1), Vector4(-460, -160, -36, -26))
	game_layer.add_child(ammo_vb)
	weapon_label = _label("کاربین تهاجمی  M4", 20, Color(1.0, 0.72, 0.38))
	weapon_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	ammo_vb.add_child(weapon_label)
	var ammo_hb := HBoxContainer.new()
	ammo_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ammo_hb.alignment = BoxContainer.ALIGNMENT_END
	ammo_hb.add_theme_constant_override("separation", 10)
	ammo_vb.add_child(ammo_hb)
	ammo_label = _label("30", 60, Color(0.97, 0.97, 0.95))
	ammo_hb.add_child(ammo_label)
	reserve_label = _label("/ 240", 28, Color(0.75, 0.78, 0.82))
	reserve_label.size_flags_vertical = Control.SIZE_SHRINK_END
	ammo_hb.add_child(reserve_label)

	# health (bottom-left)
	var hp_vb := VBoxContainer.new()
	hp_vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_vb.add_theme_constant_override("separation", 6)
	_rect(hp_vb, Vector4(0, 1, 0, 1), Vector4(32, -104, 400, -28))
	game_layer.add_child(hp_vb)
	health_label = _label("سلامت  100", 22, Color(0.92, 0.94, 0.97))
	hp_vb.add_child(health_label)
	health_bg = ColorRect.new()
	health_bg.color = Color(0.02, 0.03, 0.05, 0.7)
	health_bg.custom_minimum_size = Vector2(270, 16)
	health_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hp_vb.add_child(health_bg)
	health_fill = ColorRect.new()
	health_fill.color = Color(0.35, 0.85, 0.55)
	health_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	health_fill.position = Vector2(2, 2)
	health_fill.size = Vector2(266, 12)
	health_bg.add_child(health_fill)

	# ---- menu overlay
	menu_root = _make_overlay(true)
	var mv: VBoxContainer = menu_root.get_meta("box")
	var t1 := _label("شب‌گرد", 112, Color(1.0, 0.74, 0.36))
	t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(t1)
	var t2 := _label("NIGHT RAID  —  عملیات ویژه", 28, Color(0.86, 0.9, 0.97))
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(t2)
	var t3 := _label("ترور هدف در قلب شهر دشمن. اول از کامیون، بعد پیاده.", 24, Color(0.72, 0.76, 0.84))
	t3.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(t3)
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(10, 18)
	mv.add_child(sp)
	start_btn = Button.new()
	start_btn.text = "شروع عملیات"
	_style_button(start_btn)
	start_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	start_btn.pressed.connect(func() -> void: start_pressed.emit())
	mv.add_child(start_btn)
	var settings_btn := Button.new()
	settings_btn.text = "تنظیمات"
	_style_button(settings_btn)
	settings_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	settings_btn.pressed.connect(func() -> void: _open_settings(false))
	mv.add_child(settings_btn)
	var quit_btn := Button.new()
	quit_btn.text = "خروج"
	_style_button(quit_btn)
	quit_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	quit_btn.pressed.connect(func() -> void: quit_pressed.emit())
	mv.add_child(quit_btn)
	var ctrl := _label("WASD حرکت  •  ماوس نشانه‌گیری  •  کلیک چپ شلیک  •  راست‌کلیک نشانه‌روی دقیق\nR خشاب  •  Shift دویدن  •  Space پرش  •  E تعامل  •  Esc توقف", 20, Color(0.68, 0.72, 0.8))
	ctrl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(ctrl)

	# ---- pause overlay
	pause_root = _make_overlay(true)
	var pv: VBoxContainer = pause_root.get_meta("box")
	var pt := _label("توقف بازی", 68, Color(1.0, 0.74, 0.36))
	pt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(pt)
	var resume_btn := Button.new()
	resume_btn.text = "ادامه"
	_style_button(resume_btn)
	resume_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	resume_btn.pressed.connect(func() -> void: resume_pressed.emit())
	pv.add_child(resume_btn)
	var restart_btn := Button.new()
	restart_btn.text = "شروع دوباره"
	_style_button(restart_btn)
	restart_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	restart_btn.pressed.connect(func() -> void: retry_pressed.emit())
	pv.add_child(restart_btn)
	var psettings := Button.new()
	psettings.text = "تنظیمات"
	_style_button(psettings)
	psettings.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	psettings.pressed.connect(func() -> void: _open_settings(true))
	pv.add_child(psettings)
	var pquit := Button.new()
	pquit.text = "خروج"
	_style_button(pquit)
	pquit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pquit.pressed.connect(func() -> void: quit_pressed.emit())
	pv.add_child(pquit)

	# ---- end overlay (win / fail)
	end_root = _make_overlay(true)
	var ev: VBoxContainer = end_root.get_meta("box")
	end_title = _label("", 72, Color(1.0, 0.78, 0.42))
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(end_title)
	end_reason = _label("", 30, Color(0.92, 0.93, 0.96))
	end_reason.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(end_reason)
	end_stats = _label("", 28, Color(0.8, 0.85, 0.92))
	end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ev.add_child(end_stats)
	var es := Control.new()
	es.custom_minimum_size = Vector2(10, 14)
	ev.add_child(es)
	retry_btn = Button.new()
	retry_btn.text = "تلاش مجدد"
	_style_button(retry_btn)
	retry_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	retry_btn.pressed.connect(func() -> void: retry_pressed.emit())
	ev.add_child(retry_btn)
	var equit := Button.new()
	equit.text = "خروج"
	_style_button(equit)
	equit.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	equit.pressed.connect(func() -> void: quit_pressed.emit())
	ev.add_child(equit)

	_build_settings()


func _make_overlay(show_dim: bool) -> Control:
	var holder := Control.new()
	_rect(holder, Vector4(0, 0, 1, 1), Vector4(0, 0, 0, 0))
	holder.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(holder)
	if show_dim:
		var dim := ColorRect.new()
		dim.color = Color(0.008, 0.012, 0.025, 0.8)
		dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_rect(dim, Vector4(0, 0, 1, 1), Vector4(0, 0, 0, 0))
		holder.add_child(dim)
	var cc := CenterContainer.new()
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect(cc, Vector4(0, 0, 1, 1), Vector4(0, 0, 0, 0))
	holder.add_child(cc)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	box.custom_minimum_size = Vector2(900, 0)
	cc.add_child(box)
	holder.set_meta("box", box)
	return holder


# ---------------------------------------------------------------- settings panel

func _build_settings() -> void:
	settings_root = _make_overlay(true)
	var sv: VBoxContainer = settings_root.get_meta("box")
	var st := _label("تنظیمات", 64, Color(1.0, 0.74, 0.36))
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sv.add_child(st)
	var gap0 := Control.new()
	gap0.custom_minimum_size = Vector2(10, 8)
	sv.add_child(gap0)

	sens_slider = HSlider.new()
	sens_slider.min_value = 0.2
	sens_slider.max_value = 3.0
	sens_slider.step = 0.05
	sens_slider.value = 1.0
	sens_slider.custom_minimum_size = Vector2(380, 36)
	sens_slider.value_changed.connect(func(_v: float) -> void: _on_setting_changed())
	sens_value = _label("1.00×", 26, Color(1.0, 0.8, 0.45))
	_setting_row(sv, "حساسیت ماوس", sens_slider, sens_value)

	vol_slider = HSlider.new()
	vol_slider.min_value = 0.0
	vol_slider.max_value = 100.0
	vol_slider.step = 5.0
	vol_slider.value = 100.0
	vol_slider.custom_minimum_size = Vector2(380, 36)
	vol_slider.value_changed.connect(func(_v: float) -> void: _on_setting_changed())
	vol_value = _label("100%", 26, Color(1.0, 0.8, 0.45))
	_setting_row(sv, "صدای بازی", vol_slider, vol_value)

	quality_opt = OptionButton.new()
	quality_opt.add_theme_font_override("font", font)
	quality_opt.add_theme_font_size_override("font_size", 26)
	for qn in ["کم", "متوسط", "بالا", "فوق‌العاده"]:
		quality_opt.add_item(qn)
	quality_opt.select(2)
	quality_opt.custom_minimum_size = Vector2(380, 54)
	quality_opt.item_selected.connect(func(_i: int) -> void: _on_setting_changed())
	_setting_row(sv, "کیفیت گرافیک", quality_opt, null)

	fullscreen_chk = CheckButton.new()
	fullscreen_chk.add_theme_font_override("font", font)
	fullscreen_chk.add_theme_font_size_override("font_size", 26)
	fullscreen_chk.text = "روشن"
	fullscreen_chk.toggled.connect(func(_p: bool) -> void: _on_setting_changed())
	_setting_row(sv, "تمام‌صفحه", fullscreen_chk, null)

	var hint := _label("تغییرات همان لحظه اعمال و خودکار ذخیره می‌شوند.", 20, Color(0.66, 0.7, 0.8))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sv.add_child(hint)
	var gap1 := Control.new()
	gap1.custom_minimum_size = Vector2(10, 6)
	sv.add_child(gap1)
	settings_back_btn = Button.new()
	settings_back_btn.text = "بازگشت"
	_style_button(settings_back_btn)
	settings_back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	settings_back_btn.pressed.connect(_close_settings)
	sv.add_child(settings_back_btn)


func _setting_row(parent: VBoxContainer, title: String, control: Control, value_label: Label) -> void:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 18)
	hb.custom_minimum_size = Vector2(820, 0)
	parent.add_child(hb)
	var l := _label(title, 28, Color(0.94, 0.95, 0.98))
	l.custom_minimum_size = Vector2(300, 0)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(control)
	if value_label != null:
		value_label.custom_minimum_size = Vector2(100, 0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hb.add_child(value_label)


func _open_settings(from_pause: bool) -> void:
	if _loading_settings:
		return
	_settings_from_pause = from_pause
	menu_root.visible = false
	pause_root.visible = false
	end_root.visible = false
	settings_root.visible = true
	_refresh_setting_labels()
	settings_back_btn.grab_focus()


func open_settings() -> void:
	_open_settings(false)


func _close_settings() -> void:
	settings_root.visible = false
	if _settings_from_pause:
		pause_root.visible = true
		var pv: VBoxContainer = pause_root.get_meta("box")
		(pv.get_child(1) as Control).grab_focus()
	else:
		menu_root.visible = true
		start_btn.grab_focus()


func set_settings(s: Dictionary) -> void:
	_loading_settings = true
	sens_slider.value = float(s.get("sens", 1.0))
	vol_slider.value = float(s.get("volume", 100.0))
	quality_opt.select(clampi(int(s.get("quality", 2)), 0, 3))
	fullscreen_chk.button_pressed = bool(s.get("fullscreen", false))
	_refresh_setting_labels()
	_loading_settings = false


func get_settings() -> Dictionary:
	return {
		"sens": sens_slider.value,
		"volume": vol_slider.value,
		"quality": quality_opt.selected,
		"fullscreen": fullscreen_chk.button_pressed,
	}


func _refresh_setting_labels() -> void:
	if sens_value != null and sens_slider != null:
		sens_value.text = "%.2f×" % sens_slider.value
	if vol_value != null and vol_slider != null:
		vol_value.text = "%d%%" % int(round(vol_slider.value))


func _on_setting_changed() -> void:
	_refresh_setting_labels()
	if not _loading_settings:
		settings_changed.emit()


# ---------------------------------------------------------------- API

func show_menu() -> void:
	menu_root.visible = true
	pause_root.visible = false
	end_root.visible = false
	settings_root.visible = false
	game_layer.visible = false
	banner_box.modulate = Color(1, 1, 1, 0)
	start_btn.grab_focus()


func show_game_hud() -> void:
	menu_root.visible = false
	pause_root.visible = false
	end_root.visible = false
	game_layer.visible = true
	_dmg_flash = 0.0


func show_pause(v: bool) -> void:
	pause_root.visible = v
	settings_root.visible = false
	if v:
		(pause_root.get_meta("box") as VBoxContainer).get_child(1).grab_focus()
	else:
		(pause_root.get_meta("box") as VBoxContainer).get_child(1).release_focus()


func show_end(victory: bool, reason: String, stats: Dictionary) -> void:
	game_layer.visible = false
	pause_root.visible = false
	settings_root.visible = false
	end_root.visible = true
	if victory:
		end_title.text = "عملیات با موفقیت انجام شد"
		end_title.add_theme_color_override("font_color", Color(0.5, 0.95, 0.6))
	else:
		end_title.text = "عملیات شکست خورد"
		end_title.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3))
	end_reason.text = reason
	var acc := 0.0
	if stats.get("shots", 0) > 0:
		acc = float(stats.get("hits", 0)) / float(stats.get("shots", 1)) * 100.0
	var t := float(stats.get("time", 0.0))
	end_stats.text = "دشمنان حذف‌شده: %d    •    شلیک به سر: %d    •    دقت: %d%%\nزمان عملیات: %02d:%02d" % [stats.get("kills", 0), stats.get("headshots", 0), int(round(acc)), int(t) / 60, int(t) % 60]
	retry_btn.grab_focus()


func set_objective(text: String, color: Color = Color(0.97, 0.97, 0.95)) -> void:
	obj_text.text = text
	obj_text.add_theme_color_override("font_color", color)


func set_target(text: String, color: Color = Color(1.0, 0.8, 0.45)) -> void:
	target_label.text = text
	target_label.add_theme_color_override("font_color", color)


func set_ammo(m: int, r: int, reloading: bool) -> void:
	ammo_label.text = "..." if reloading else str(m)
	ammo_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3) if (m <= 6 and not reloading) else Color(0.97, 0.97, 0.95))
	reserve_label.text = "/ %d" % r


func set_health(hp: float, max_hp: float) -> void:
	_health_ratio = clampf(hp / max_hp, 0.0, 1.0)
	health_label.text = "سلامت  %d" % int(ceil(hp))
	health_fill.size = Vector2(266.0 * _health_ratio, 12)
	var col := Color(0.35, 0.85, 0.55)
	if _health_ratio < 0.35:
		col = Color(0.95, 0.25, 0.2)
	elif _health_ratio < 0.65:
		col = Color(0.95, 0.72, 0.25)
	health_fill.color = col


func hitmarker(kill: bool, _head: bool) -> void:
	crosshair.hit_t = 0.38
	crosshair.kill_t = 0.38 if kill else 0.0


func damage_flash(amount: float) -> void:
	_dmg_flash = clampf(_dmg_flash + 0.18 + amount * 0.05, 0.0, 1.0)


func notify(text: String, color: Color = Color.WHITE, size_px: int = 26) -> void:
	var l := _label(text, size_px, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	notify_box.add_child(l)
	while notify_box.get_child_count() > 4:
		var old := notify_box.get_child(0)
		notify_box.remove_child(old)
		old.queue_free()
	l.modulate = Color(1, 1, 1, 1)
	var tw := create_tween()
	tw.tween_interval(1.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.5)
	tw.tween_callback(l.queue_free)


func banner(title: String, sub: String) -> void:
	banner_title.text = title
	banner_sub.text = sub
	if banner_tween != null and banner_tween.is_valid():
		banner_tween.kill()
	banner_box.modulate = Color(1, 1, 1, 0)
	banner_tween = create_tween()
	banner_tween.tween_property(banner_box, "modulate:a", 1.0, 0.35)
	banner_tween.tween_interval(2.6)
	banner_tween.tween_property(banner_box, "modulate:a", 0.0, 0.7)


func set_crosshair(spread: float, ads: float, reloading: bool, show_cross: bool) -> void:
	crosshair.spread_px = 5.0 + spread * 5.0 + (4.0 if ads < 0.3 and spread > 0.3 else 0.0)
	crosshair.ads = ads
	crosshair.reloading = reloading
	crosshair.visible_cross = show_cross


func _process(delta: float) -> void:
	if crosshair.hit_t > 0.0:
		crosshair.hit_t = maxf(0.0, crosshair.hit_t - delta)
	if crosshair.kill_t > 0.0:
		crosshair.kill_t = maxf(0.0, crosshair.kill_t - delta)
	crosshair.queue_redraw()
	_dmg_flash = maxf(0.0, _dmg_flash - delta * 1.6)
	_low_health = _health_ratio < 0.35 and game_layer.visible
	var pulse := 0.0
	if _low_health:
		pulse = 0.28 + 0.12 * sin(Time.get_ticks_msec() * 0.008)
	vignette_mat.set_shader_parameter("strength", clampf(_dmg_flash + pulse, 0.0, 1.0))
