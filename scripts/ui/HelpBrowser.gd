class_name HelpBrowser
extends PanelContainer
## In-game help browser for the ported lincity-ng help system.
##
## Loads the original game's help documents from res://assets/help/<topic>.xml,
## parses them with XMLParser, and renders them as BBCode into a RichTextLabel.
## Links (<a href="topic">label</a>) become clickable [url] tags that navigate
## to the referenced document; a small history stack powers the Back button.
##
## This Control builds its own UI in _ready(); no .tscn is required. Drop it
## under a CanvasLayer and call open()/toggle() to use it.

const HELP_DIR := "res://assets/help/"
const LINK_COLOR := "#6cf"
const VERSION_STRING := "LinCity-NG Godot Port v1\nPorted from LinCity-NG 2.15.0 (git, 2025-05-30)"

var _label: RichTextLabel
var _back_btn: Button
var _history: Array[String] = []
var _current: String = ""
# href tracking for nested <a> open/close (lincity docs never nest, but this is safe)
var _link_stack: Array[String] = []
var _built := false
var _drag := false
var _resizing := false
var _drag_last := Vector2.ZERO   # last global mouse pos while dragging/resizing

# Drag/resize use GLOBAL-mouse-delta polling in _process rather than gui_input
# motion events: motion events stop arriving the instant the cursor leaves the
# small grip, which made the window barely move. Polling the global position
# every frame while the button is held tracks the cursor anywhere on screen.
func _on_drag(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		_drag = true
		_drag_last = get_global_mouse_position()

func _process(_dt: float) -> void:
	if not (_drag or _resizing):
		return
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_drag = false
		_resizing = false
		return
	var mp := get_global_mouse_position()
	var d := mp - _drag_last
	_drag_last = mp
	if _drag:
		offset_left += d.x; offset_right += d.x
		offset_top += d.y; offset_bottom += d.y
	elif _resizing:
		offset_right = maxf(offset_left + 320.0, offset_right + d.x)
		offset_bottom = maxf(offset_top + 240.0, offset_bottom + d.y)

func _ready() -> void:
	_ensure_built()

## Builds the UI lazily so open()/toggle() are safe even before _ready runs.
func _ensure_built() -> void:
	if _built:
		return
	_built = true
	# Centred, fixed-size, semi-opaque panel that swallows clicks.
	custom_minimum_size = Vector2(560, 600)
	set_anchors_preset(Control.PRESET_CENTER)
	# Re-anchor to keep the panel centred about its own size.
	anchor_left = 0.5
	anchor_top = 0.5
	anchor_right = 0.5
	anchor_bottom = 0.5
	offset_left = -280
	offset_top = -300
	offset_right = 280
	offset_bottom = 300
	mouse_filter = Control.MOUSE_FILTER_STOP

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.10, 0.13, 0.95)
	bg.set_border_width_all(1)
	bg.border_color = Color(0.4, 0.5, 0.6, 0.8)
	bg.set_content_margin_all(10)
	add_theme_stylebox_override("panel", bg)

	var vbox := VBoxContainer.new()
	add_child(vbox)

	# --- title bar: a dead-centred ⠿⠿ drag grip across the very TOP ---
	var bar := HBoxContainer.new()
	vbox.add_child(bar)
	var grip_move := Label.new()
	grip_move.text = "⠿⠿"
	grip_move.tooltip_text = tr("Drag to move")
	grip_move.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	grip_move.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grip_move.mouse_filter = Control.MOUSE_FILTER_STOP
	grip_move.mouse_default_cursor_shape = Control.CURSOR_MOVE
	grip_move.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	grip_move.gui_input.connect(_on_drag)
	bar.add_child(grip_move)

	# --- version header (with a divider under it) ---
	var ver := Label.new()
	ver.text = VERSION_STRING
	ver.add_theme_color_override("font_color", Color(0.8, 0.85, 0.95))
	vbox.add_child(ver)
	vbox.add_child(HSeparator.new())

	# --- document view ---
	_label = RichTextLabel.new()
	_label.bbcode_enabled = true
	_label.fit_content = false
	_label.scroll_active = true
	_label.scroll_following = false
	_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.meta_clicked.connect(_on_meta_clicked)
	vbox.add_child(_label)

	# --- bottom bar: Back + Close (green, full width) + resize grip ---
	var grip_row := HBoxContainer.new()
	vbox.add_child(grip_row)
	_back_btn = Button.new()
	_back_btn.text = "Back"
	_back_btn.custom_minimum_size = Vector2(0, 34)
	_back_btn.pressed.connect(_on_back)
	grip_row.add_child(_back_btn)
	var close_btn := Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(0, 34)
	close_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiIcons.style_primary_button(close_btn)
	close_btn.pressed.connect(_on_close)
	grip_row.add_child(close_btn)
	var grip := Label.new()
	grip.text = "  ⤡ " + tr("resize")
	grip.tooltip_text = tr("Drag to resize")
	grip.mouse_filter = Control.MOUSE_FILTER_STOP
	grip.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
	grip.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	grip.gui_input.connect(_on_resize)
	grip_row.add_child(grip)

	visible = false

## Drag the bottom-right grip to resize (grows right/down from the centre anchor).
## Press starts a resize; the actual sizing happens in _process (see _on_drag).
func _on_resize(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
		_resizing = true
		_drag_last = get_global_mouse_position()

# -------------------------------------------------------------- public API

## Load, parse and display the named help topic (an xml basename, e.g. "market").
## Pushes the previously shown topic onto the history stack so Back can return.
func open(topic: String = "help") -> void:
	_ensure_built()
	if topic == "":
		topic = "help"
	if _current != "" and _current != topic:
		_history.append(_current)
	_show(topic)
	visible = true
	move_to_front()   # always above other UI (pause menu, panels) so it's usable

## Show the browser if hidden, hide it if shown. When re-showing, returns to the
## last viewed topic (or "help" the first time).
func toggle() -> void:
	_ensure_built()
	if visible:
		visible = false
	else:
		if _current != "":
			_show(_current)
		else:
			_show("help")
		visible = true
		move_to_front()   # always above other UI so it's usable

# -------------------------------------------------------------- navigation

func _on_meta_clicked(meta: Variant) -> void:
	var target := str(meta)
	# external links open in the system browser; otherwise navigate help topics
	if target.begins_with("http://") or target.begins_with("https://"):
		OS.shell_open(target)
	else:
		open(target)

func _on_back() -> void:
	if _history.is_empty():
		return
	var prev: String = _history.pop_back()
	_show(prev)

func _on_close() -> void:
	visible = false

func _show(topic: String) -> void:
	_current = topic
	_back_btn.disabled = _history.is_empty()
	_label.text = _render(topic)
	_label.scroll_to_line(0)

# -------------------------------------------------------------- parse + render

## Resolve a topic to a file path, preferring the current language, then English.
func _topic_path(topic: String) -> String:
	if Config.language != "en":
		var localized := HELP_DIR + Config.language + "/" + topic + ".xml"
		if FileAccess.file_exists(localized):
			return localized
	return HELP_DIR + topic + ".xml"   # English (and fallback for untranslated pages)

func _render(topic: String) -> String:
	var path := _topic_path(topic)
	if not FileAccess.file_exists(path):
		return "[font_size=22][b]Not found[/b][/font_size]\nNo help document for '%s'." % topic

	var parser := XMLParser.new()
	var err: int = parser.open(path)
	if err != OK:
		return "[font_size=22][b]Error[/b][/font_size]\nCould not read '%s' (error %d)." % [topic, err]

	var out := ""
	# State for the element currently collecting text/inline tags.
	var elem: String = ""          # "p" or "li" while inside one we care about
	var style: String = ""         # the "style" attribute of the current <p>
	var buf: String = ""           # accumulated inline BBCode for the element

	while parser.read() == OK:
		var node_type: int = parser.get_node_type()

		if node_type == XMLParser.NODE_ELEMENT:
			var node_name: String = parser.get_node_name()
			match node_name:
				"p", "li":
					elem = node_name
					style = parser.get_named_attribute_value_safe("style")
					buf = ""
				"a":
					var href: String = parser.get_named_attribute_value_safe("href")
					if elem != "" and href != "":
						buf += "[url=%s][color=%s]" % [href, LINK_COLOR]
						_link_stack.append(href)
				"b":
					if elem != "":
						buf += "[b]"
				_:
					# img and any other tags are ignored
					pass

		elif node_type == XMLParser.NODE_TEXT:
			if elem != "":
				buf += _escape_bbcode(_decode_entities(parser.get_node_data()))

		elif node_type == XMLParser.NODE_ELEMENT_END:
			var end_name: String = parser.get_node_name()
			match end_name:
				"a":
					if not _link_stack.is_empty():
						_link_stack.pop_back()
						buf += "[/color][/url]"
				"b":
					if elem != "":
						buf += "[/b]"
				"p":
					out += _format_paragraph(style, buf)
					elem = ""
					style = ""
					buf = ""
				"li":
					out += "  • " + buf.strip_edges() + "\n"
					elem = ""
					style = ""
					buf = ""
				_:
					pass

	return out

func _format_paragraph(style: String, body: String) -> String:
	var text := body.strip_edges()
	match style:
		"htitle":
			return "[font_size=22][b]%s[/b][/font_size]\n" % text
		"hsubtitle":
			return "[font_size=16][b]%s[/b][/font_size]\n" % text
		_:
			# "hp" and anything else -> normal paragraph
			return text + "\n\n"

## Escape the BBCode meta-character so document text can't inject tags. Only "["
## needs escaping; the tags we emit ourselves are added after this step.
func _escape_bbcode(s: String) -> String:
	return s.replace("[", "[lb]")

## Decode the basic XML entities that appear in the help documents.
func _decode_entities(s: String) -> String:
	var r := s
	r = r.replace("&lt;", "<")
	r = r.replace("&gt;", ">")
	r = r.replace("&quot;", "\"")
	r = r.replace("&apos;", "'")
	r = r.replace("&amp;", "&")
	return r
