class_name Dialog
extends RefCounted
## Reusable modal dialog builder for the in-game UI.
##
## Pure static factory functions: each builds a self-contained modal dialog
## node tree, parents it under a given CanvasLayer (or Control), and returns
## the root Control. A full-screen dim ColorRect swallows clicks to the game
## beneath; a centred dark PanelContainer holds the title, body and buttons.
## Clicking any button frees the whole dialog and then runs that button's
## callback. No instance state is kept — call the static funcs directly.

const PANEL_W := 360
const BODY_W := 330

## Single "OK" dialog. `on_ok` (if valid) runs after the dialog closes.
static func info(parent: Node, title: String, body: String, on_ok := Callable()) -> Control:
	var built := _build(parent, title, body)
	var root: Control = built["root"]
	var bar: HBoxContainer = built["buttonbar"]
	_add_button(bar, root, "OK", on_ok)
	root.set_meta("cancel_cb", on_ok)   # Esc = OK/close
	return root

## "Yes"/"No" dialog. `on_yes` runs on Yes, `on_no` (if valid) runs on No.
static func yes_no(parent: Node, title: String, body: String, on_yes: Callable, on_no := Callable()) -> Control:
	var built := _build(parent, title, body)
	var root: Control = built["root"]
	var bar: HBoxContainer = built["buttonbar"]
	_add_button(bar, root, "Yes", on_yes)
	_add_button(bar, root, "No", on_no)
	root.set_meta("cancel_cb", on_no)   # Esc = No
	return root

## Arbitrary set of buttons. `buttons` is an Array of
## `{ "text": String, "cb": Callable }`; one button is built for each entry.
static func choices(parent: Node, title: String, body: String, buttons: Array) -> Control:
	var built := _build(parent, title, body)
	var root: Control = built["root"]
	var bar: HBoxContainer = built["buttonbar"]
	for i in range(buttons.size()):
		var spec: Dictionary = buttons[i]
		var txt: String = spec["text"]
		var cb: Callable = spec["cb"]
		_add_button(bar, root, txt, cb)
	return root

# ---------------------------------------------------------------- internals

## Builds the shared dim + panel + title + body layout, parents it under
## `parent`, and returns `{ "root": Control, "buttonbar": HBoxContainer }`.
static func _build(parent: Node, title: String, body: String) -> Dictionary:
	# full-screen dim that blocks the game beneath
	var root := ColorRect.new()
	root.color = Color(0, 0, 0, 0.5)
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_to_group("modal_dialog")   # so Esc can dismiss the topmost dialog
	root.set_meta("cancel_cb", Callable())

	# centred dark panel
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.custom_minimum_size = Vector2(PANEL_W, 0)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.10, 0.13, 0.96)
	bg.set_border_width_all(1)
	bg.border_color = Color(0.4, 0.5, 0.6, 0.8)
	bg.set_content_margin_all(14)
	panel.add_theme_stylebox_override("panel", bg)
	root.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	panel.add_child(vbox)

	# title
	var title_lbl := Label.new()
	title_lbl.text = TranslationServer.translate(title)
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 18)
	title_lbl.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(title_lbl)

	# body
	var body_lbl := Label.new()
	body_lbl.text = body
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.custom_minimum_size = Vector2(BODY_W, 0)
	body_lbl.add_theme_color_override("font_color", Color(0.9, 0.93, 0.97))
	vbox.add_child(body_lbl)

	# button row
	var buttonbar := HBoxContainer.new()
	buttonbar.alignment = BoxContainer.ALIGNMENT_CENTER
	buttonbar.add_theme_constant_override("separation", 8)
	vbox.add_child(buttonbar)

	parent.add_child(root)
	return { "root": root, "buttonbar": buttonbar }

## Adds one button that frees the whole dialog, then runs `cb` if valid.
static func _add_button(bar: HBoxContainer, root: Control, text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = TranslationServer.translate(text)
	b.pressed.connect(func():
		root.queue_free()
		if cb.is_valid():
			cb.call())
	bar.add_child(b)
