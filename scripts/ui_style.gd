extends RefCounted
# Единый стиль окон: тёмный фон с картинкой, золотой градиент, неоновый шрифт.

const GOLD := Color(1.0, 0.78, 0.30)
const GOLD_SOFT := Color(1.0, 0.88, 0.55)
const GOLD_LINE := Color(1.0, 0.75, 0.25, 0.55)
const DARK_BG := Color(0.05, 0.045, 0.04, 0.90)
const PICTURE := "res://assets/menu_bg.png"

static func panel_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = DARK_BG
	sb.border_color = GOLD
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(16)
	sb.shadow_color = Color(GOLD.r, GOLD.g, GOLD.b, 0.35)
	sb.shadow_size = 14
	sb.set_content_margin_all(18)
	return sb

static func button_style(hover: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 0.72, 0.25, 0.10) if not hover else Color(1.0, 0.78, 0.3, 0.28)
	sb.border_color = GOLD if not hover else Color(1.0, 0.9, 0.5, 1.0)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	if hover:
		sb.shadow_color = Color(1.0, 0.8, 0.3, 0.6)
		sb.shadow_size = 12
	sb.set_content_margin_all(10)
	return sb

static func apply_button(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", button_style(false))
	btn.add_theme_stylebox_override("hover", button_style(true))
	btn.add_theme_stylebox_override("pressed", button_style(true))
	btn.add_theme_stylebox_override("focus", button_style(false))
	btn.add_theme_color_override("font_color", GOLD_SOFT)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color(0.55, 0.5, 0.45))
	if btn.get_theme_font_size("font_size") < 16:
		btn.add_theme_font_size_override("font_size", 16)

static func apply_title(label: Label) -> void:
	var fs: int = label.get_theme_font_size("font_size")
	label.add_theme_color_override("font_color", Color(1.0, 0.93, 0.72))
	label.add_theme_color_override("font_outline_color", Color(1.0, 0.72, 0.2, 0.85))
	label.add_theme_constant_override("outline_size", maxi(6, fs / 4))

# Рекурсивно стилизует дерево: панели, кнопки, заголовки, разделители, прогресс-бары.
# with_picture = true — класть картинку-фон внутрь панели.
static func style_tree(node: Node, with_picture: bool = false) -> void:
	if node is PanelContainer or node is Panel:
		(node as Control).add_theme_stylebox_override("panel", panel_style())
		if with_picture and node is PanelContainer:
			_add_picture(node as PanelContainer)
	elif node is Button:
		apply_button(node as Button)
	elif node is Label:
		var l := node as Label
		if l.get_theme_font_size("font_size") >= 24:
			apply_title(l)
		else:
			l.add_theme_color_override("font_color", Color(0.93, 0.87, 0.72))
	elif node is HSeparator or node is VSeparator:
		var line := StyleBoxLine.new()
		line.color = GOLD_LINE
		line.thickness = 1
		(node as Control).add_theme_stylebox_override("separator", line)
	elif node is ProgressBar:
		var pb := node as ProgressBar
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.12, 0.10, 0.07, 0.95)
		bg.border_color = GOLD_LINE
		bg.set_border_width_all(1)
		bg.set_corner_radius_all(8)
		pb.add_theme_stylebox_override("background", bg)
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(1.0, 0.75, 0.25, 0.95)
		fill.set_corner_radius_all(8)
		fill.shadow_color = Color(1.0, 0.8, 0.3, 0.5)
		fill.shadow_size = 8
		pb.add_theme_stylebox_override("fill", fill)
	for c in node.get_children():
		style_tree(c, with_picture)

static func _add_picture(panel: PanelContainer) -> void:
	if panel.get_node_or_null("__bgpic") != null:
		return
	if not ResourceLoader.exists(PICTURE):
		return
	var tr := TextureRect.new()
	tr.name = "__bgpic"
	tr.texture = load(PICTURE)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.modulate = Color(1.0, 1.0, 1.0, 0.25)
	panel.add_child(tr)
	panel.move_child(tr, 0)

# Полноэкранная картинка-фон + тёмный градиент поверх (для меню/загрузки).
static func add_background(root: Control) -> void:
	if not ResourceLoader.exists(PICTURE):
		return
	var img := TextureRect.new()
	img.name = "__bg"
	img.texture = load(PICTURE)
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	img.set_anchors_preset(Control.PRESET_FULL_RECT)
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	img.modulate = Color(0.9, 0.88, 0.85, 1.0)
	root.add_child(img)
	root.move_child(img, 1)

	var grad := Gradient.new()
	if grad.get_point_count() < 2:
		grad.add_point(0.5, Color.WHITE)
	grad.set_offset(0, 0.0)
	grad.set_color(0, Color(0.02, 0.02, 0.03, 0.25))
	grad.set_offset(1, 1.0)
	grad.set_color(1, Color(0.02, 0.02, 0.03, 0.92))
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	var ov := TextureRect.new()
	ov.name = "__bggrad"
	ov.texture = tex
	ov.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(ov)
	root.move_child(ov, 2)
