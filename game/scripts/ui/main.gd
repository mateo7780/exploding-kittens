extends Control
## Exploding Cats — main UI controller (stage 3: UI + Pass & Play).
##
## Screens: main menu (2-5 slots, Human / AI Easy|Medium|Hard, Persian
## how-to-play), game table, pass-device cover, Nope-window overlay,
## target / future / defuse overlays, result screen. All game rules live in
## EKGameEngine; this script only renders view_for(viewer) and forwards
## actions. AI: uses scripts/ai/game_ai.gd (class EKAI, static
## choose_action(engine, player_id, difficulty) -> Dictionary) when that
## module exists; otherwise a simple legal-move fallback picker is used.
## Difficulty strings passed to the AI: "easy" / "medium" / "hard".
## An empty Dictionary from choose_action during a Nope window = pass.

const PENDING_WINDOW_MS := 5000
const FA_DIGITS := ["۰", "۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹"]
const KIND_LABELS := ["انسان 🙋", "هوش مصنوعی آسان 🤖", "هوش مصنوعی متوسط 🤖",
	"هوش مصنوعی سخت 🤖"]
const KIND_VALUES := [
	{"kind": "human", "difficulty": ""},
	{"kind": "ai", "difficulty": "easy"},
	{"kind": "ai", "difficulty": "medium"},
	{"kind": "ai", "difficulty": "hard"},
]

var engine: EKGameEngine
var configs: Array = [] # [{kind, difficulty, name}] indexed by player id
var viewer_id := -1 # whose hand is on screen (-1 = nobody / AI turn)
var selected_ids: Array = []
var log_lines: Array[String] = []
var fast_mode := false # smoke test / screenshot: near-zero delays

var _generation := 0 # invalidates stale AI coroutines on restart/menu
var _ai_busy := false
var _nope_handled_signature := ""
var _cover_mode := "" # "" | "pass" | "privacy"
var _cover_for := -1
var _ai_script: GDScript = null
var _font: Font
var _font_bold: Font
var _click_player: AudioStreamPlayer

# --- menu nodes
var _menu_panel: Control
var _count_option: OptionButton
var _slots_box: VBoxContainer
var _slot_kinds: Array[int] = [0, 2, 1, 2, 3] # index into KIND_VALUES
var _slot_names: Array[String] = ["بازیکن ۱", "بازیکن ۲", "بازیکن ۳",
	"بازیکن ۴", "بازیکن ۵"]
# --- game nodes
var _game_panel: Control
var _players_row: HBoxContainer
var _status_label: Label
var _piles_row: HBoxContainer
var _log_label: Label
var _log_scroll: ScrollContainer
var _hand_title: Label
var _hand_box: HBoxContainer
var _hand_scroll: ScrollContainer
var _desc_label: Label
var _play_button: Button
var _draw_button: Button
var _give_banner: PanelContainer
var _give_label: Label
# --- overlays (dim + centre box rebuilt on refresh)
var _cover_overlay: Control
var _cover_box: VBoxContainer
var _nope_overlay: Control
var _nope_box: VBoxContainer
var _nope_bar: ProgressBar
var _target_overlay: Control
var _target_box: VBoxContainer
var _future_overlay: Control
var _future_box: VBoxContainer
var _defuse_overlay: Control
var _defuse_box: VBoxContainer
var _result_overlay: Control
var _result_box: VBoxContainer
# Refresh signatures: rebuilding controls (Persian text shaping, card views)
# is the expensive part, so unchanged sections are not rebuilt.
var _sig_players := ""
var _sig_piles := ""
var _sig_hand := ""
var _sig_overlays := ""
var _sig_log := ""
var _hand_views: Dictionary = {} # card_id -> EKCardView (reused)
var _player_widgets: Array = [] # [{panel, label}] reused per player
var _pile_widgets: Dictionary = {} # reused draw/discard/info widgets


func _ready() -> void:
	_setup_fonts_and_theme()
	_setup_click_sound()
	_load_ai_module()
	_build_ui()
	_show_menu()
	var args := OS.get_cmdline_user_args()
	if "--smoke" in args:
		var ok: bool = await run_smoke()
		get_tree().quit(0 if ok else 1)
	elif _arg_value(args, "--screenshot-menu=") != "":
		await _take_screenshot(_arg_value(args, "--screenshot-menu="))
	elif _arg_value(args, "--screenshot-cover=") != "":
		fast_mode = true
		start_game([
			{"kind": "human", "difficulty": "", "name": "حسین"},
			{"kind": "human", "difficulty": "", "name": "سارا"},
			{"kind": "ai", "difficulty": "medium", "name": "ربات"},
		], 20261225, PENDING_WINDOW_MS)
		await get_tree().create_timer(0.6).timeout
		await _take_screenshot(_arg_value(args, "--screenshot-cover="))
	elif _arg_value(args, "--screenshot-game=") != "":
		fast_mode = true
		start_game([
			{"kind": "human", "difficulty": "", "name": "حسین"},
			{"kind": "ai", "difficulty": "medium", "name": "ربات ۱"},
			{"kind": "ai", "difficulty": "hard", "name": "ربات ۲"},
		], 20261225, PENDING_WINDOW_MS)
		await get_tree().create_timer(0.6).timeout
		await _take_screenshot(_arg_value(args, "--screenshot-game="))


func _arg_value(args: PackedStringArray, prefix: String) -> String:
	for a in args:
		if a.begins_with(prefix):
			return a.trim_prefix(prefix)
	return ""


func _take_screenshot(path: String) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("SCREENSHOT ", path, " err=", err, " size=", img.get_size())
	get_tree().quit(0 if err == OK else 1)


# ------------------------------------------------------------------- setup

func _setup_fonts_and_theme() -> void:
	# Vazirmatn (OFL, assets/fonts/) — Godot's default font has no Persian.
	var regular := load("res://assets/fonts/Vazirmatn-Regular.ttf") as FontFile
	var bold := load("res://assets/fonts/Vazirmatn-Bold.ttf") as FontFile
	var system := SystemFont.new() # emoji fallback
	if regular != null:
		regular.fallbacks = [system]
	if bold != null:
		bold.fallbacks = [system]
	_font = regular
	_font_bold = bold if bold != null else regular
	var theme := Theme.new()
	if _font != null:
		theme.default_font = _font
	theme.default_font_size = 24
	self.theme = theme


func _setup_click_sound() -> void:
	# Tiny generated UI click (no audio exists in the source repo).
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_8_BITS
	stream.mix_rate = 22050
	var data := PackedByteArray()
	var frames := 1400
	for i in frames:
		var t := float(i) / 22050.0
		var env := 1.0 - float(i) / float(frames)
		var sample := sin(TAU * 880.0 * t) * env * 0.5
		data.append(int(clampf(128.0 + sample * 110.0, 0.0, 255.0)))
	stream.data = data
	_click_player = AudioStreamPlayer.new()
	_click_player.stream = stream
	add_child(_click_player)


func _click() -> void:
	if _click_player != null and not fast_mode:
		_click_player.play()


func _load_ai_module() -> void:
	var path := "res://scripts/ai/game_ai.gd"
	if not ResourceLoader.exists(path):
		return
	var script: Resource = load(path)
	if script is GDScript and (script as GDScript).can_instantiate():
		for m in (script as GDScript).get_script_method_list():
			if String(m.get("name", "")) == "choose_action":
				_ai_script = script
				return


func _notification(what: int) -> void:
	# Privacy: hide the hand the moment the app loses focus / is paused.
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_APPLICATION_PAUSED \
			or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if engine != null and _game_panel.visible and _cover_mode == "" \
				and engine.state.phase == EKGameState.PHASE_PLAY:
			_show_privacy_cover()


# ------------------------------------------------------------ small helpers

func fa_num(n: int) -> String:
	var s := str(n)
	var out := ""
	for ch in s:
		if ch >= "0" and ch <= "9":
			out += FA_DIGITS[int(ch)]
		else:
			out += ch
	return out


func is_human(pid: int) -> bool:
	return pid >= 0 and pid < configs.size() \
		and String(configs[pid].get("kind", "human")) == "human"


func human_count() -> int:
	var n := 0
	for c in configs:
		if String(c.get("kind", "")) == "human":
			n += 1
	return n


func sole_human_id() -> int:
	if human_count() != 1:
		return -1
	for i in configs.size():
		if is_human(i):
			return i
	return -1


func player_label(pid: int) -> String:
	if pid < 0 or pid >= configs.size():
		return "؟"
	var nm := String(configs[pid].get("name", "بازیکن"))
	return nm if is_human(pid) else "🤖 " + nm


func _label(text: String, size := 24, bold := false,
		align := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.text_direction = Control.TEXT_DIRECTION_RTL
	# Autowrap only for long paragraphs: in an HBox a wrapping label
	# collapses to minimum width and stacks letters vertically.
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if text.length() > 60 \
		else TextServer.AUTOWRAP_OFF
	l.add_theme_font_size_override("font_size", size)
	if bold and _font_bold != null:
		l.add_theme_font_override("font", _font_bold)
	return l


func _big_button(text: String, color := Color(0.75, 0.18, 0.18)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 72)
	b.add_theme_font_size_override("font_size", 28)
	if _font_bold != null:
		b.add_theme_font_override("font", _font_bold)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = color if state != "disabled" else Color(0.3, 0.3, 0.35)
		if state == "pressed":
			sb.bg_color = color.darkened(0.25)
		sb.set_corner_radius_all(16)
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.75, 0.75, 0.8))
	return b


func _panel_style(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(18)
	sb.set_content_margin_all(18)
	return sb


# ---------------------------------------------------------------- build UI

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.10, 0.09, 0.16)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	_build_menu()
	_build_game()
	_cover_overlay = _make_overlay()
	_cover_box = _overlay_box(_cover_overlay)
	_nope_overlay = _make_overlay()
	_nope_box = _overlay_box(_nope_overlay)
	_target_overlay = _make_overlay()
	_target_box = _overlay_box(_target_overlay)
	_future_overlay = _make_overlay()
	_future_box = _overlay_box(_future_overlay)
	_defuse_overlay = _make_overlay()
	_defuse_box = _overlay_box(_defuse_overlay)
	_result_overlay = _make_overlay()
	_result_box = _overlay_box(_result_overlay)
	for o in [_cover_overlay, _nope_overlay, _target_overlay, _future_overlay,
			_defuse_overlay, _result_overlay]:
		o.visible = false


func _make_overlay() -> Control:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.78)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel",
		_panel_style(Color(0.16, 0.15, 0.24, 0.98)))
	center.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.custom_minimum_size = Vector2(560, 0)
	margin.add_child(box)
	return dim


func _overlay_box(overlay: Control) -> VBoxContainer:
	return overlay.get_child(0).get_child(0).get_child(0).get_child(0)


func _clear_box(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _build_menu() -> void:
	_menu_panel = ScrollContainer.new()
	_menu_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_menu_panel)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	_menu_panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	margin.add_child(box)

	box.add_child(_label("🐱💥", 72))
	box.add_child(_label("Exploding Cats", 54, true))
	box.add_child(_label("گربه‌های انفجاری — بازی کارتی آفلاین", 28, true))
	box.add_child(_label("روی یک گوشی، نوبتی با هم بازی کنید (Pass & Play) یا با ربات‌ها.", 22))

	var count_row := HBoxContainer.new()
	count_row.add_theme_constant_override("separation", 14)
	count_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var count_label := _label("تعداد بازیکن:", 26, true)
	count_row.add_child(count_label)
	_count_option = OptionButton.new()
	_count_option.custom_minimum_size = Vector2(150, 64)
	_count_option.add_theme_font_size_override("font_size", 28)
	for n in range(2, 6):
		_count_option.add_item(fa_num(n) + " نفر", n)
	_count_option.selected = 1 # 3 players
	_count_option.item_selected.connect(func(_i: int) -> void:
		_click()
		_rebuild_slots())
	count_row.add_child(_count_option)
	box.add_child(count_row)

	_slots_box = VBoxContainer.new()
	_slots_box.add_theme_constant_override("separation", 10)
	box.add_child(_slots_box)
	_rebuild_slots()

	var start := _big_button("🎮 شروع بازی", Color(0.75, 0.18, 0.18))
	start.custom_minimum_size = Vector2(0, 88)
	start.pressed.connect(func() -> void:
		_click()
		start_game(_menu_configs()))
	box.add_child(start)

	var how := PanelContainer.new()
	how.add_theme_stylebox_override("panel", _panel_style(Color(0.15, 0.14, 0.22)))
	var how_label := _label(HOW_TO_PLAY, 21, false, HORIZONTAL_ALIGNMENT_RIGHT)
	how.add_child(how_label)
	box.add_child(how)
	box.add_child(_label("نسخهٔ خصوصی و آفلاین — بدون اینترنت بازی می‌شود.", 18))


const HOW_TO_PLAY := """📖 چطور بازی کنیم؟
هر بازیکن با ۸ کارت شروع می‌کند (۷ کارت + ۱ «خنثی»). در نوبتت هرچقدر خواستی کارت بازی کن، بعد برای پایان نوبت از دسته کارت بکش. اگر «گربهٔ انفجاری» 💥 بکشی و «خنثی» نداشته باشی، حذف می‌شوی؛ آخرین بازمانده برنده است!

⚔️ حمله: نوبتت بدون کشیدن تمام می‌شود و نفر بعدی ۲ نوبت بازی می‌کند (انباشته می‌شود).
⏭️ رد کردن: نوبتت بدون کشیدن تمام می‌شود.
🙏 لطف: یک بازیکن دیگر یک کارت به انتخاب خودش به تو می‌دهد.
🔀 بر زدن: دستهٔ کشیدن بر زده می‌شود.
🔮 دیدن آینده: ۳ کارت روی دسته را خصوصی می‌بینی.
🐱 جفت گربهٔ هم‌گونه: یک کارت تصادفی از یک بازیکن می‌دزدی.
🚫 نه!: خارج از نوبت، در پنجرهٔ واکنش، اثر کارت دیگران را خنثی می‌کنی؛ «نه» روی «نه» اثر را برمی‌گرداند.
🧯 خنثی: فقط هنگام کشیدن گربهٔ انفجاری؛ گربه را مخفیانه هر جای دسته برمی‌گردانی.

در حالت چندنفره روی یک گوشی، بین نوبت‌ها صفحهٔ پوشاننده می‌آید تا دست هرکس مخفی بماند؛ گوشی را به بازیکن بعدی بده و او دکمه را می‌زند."""


func _rebuild_slots() -> void:
	_clear_box(_slots_box)
	var count: int = _count_option.get_selected_id()
	for i in count:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var name_edit := LineEdit.new()
		name_edit.text = _slot_names[i]
		name_edit.custom_minimum_size = Vector2(190, 60)
		name_edit.add_theme_font_size_override("font_size", 24)
		name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
		var idx := i
		name_edit.text_changed.connect(func(t: String) -> void:
			_slot_names[idx] = t)
		row.add_child(name_edit)
		var kind := OptionButton.new()
		kind.custom_minimum_size = Vector2(300, 60)
		kind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		kind.add_theme_font_size_override("font_size", 23)
		for k in KIND_LABELS.size():
			kind.add_item(KIND_LABELS[k], k)
		kind.selected = _slot_kinds[i]
		kind.item_selected.connect(func(sel: int) -> void:
			_slot_kinds[idx] = kind.get_item_id(sel))
		row.add_child(kind)
		_slots_box.add_child(row)


func _menu_configs() -> Array:
	var count: int = _count_option.get_selected_id()
	var out: Array = []
	for i in count:
		var kv: Dictionary = KIND_VALUES[_slot_kinds[i]]
		var nm := _slot_names[i].strip_edges()
		if nm == "":
			nm = "بازیکن " + fa_num(i + 1)
		out.append({"kind": kv["kind"], "difficulty": kv["difficulty"],
			"name": nm})
	return out


func _build_game() -> void:
	_game_panel = MarginContainer.new()
	_game_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		_game_panel.add_theme_constant_override("margin_" + side, 18)
	_game_panel.add_theme_constant_override("margin_top", 14)
	_game_panel.add_theme_constant_override("margin_bottom", 14)
	add_child(_game_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_game_panel.add_child(box)

	var top := HBoxContainer.new()
	var menu_btn := _big_button("🏠 منو", Color(0.25, 0.25, 0.38))
	menu_btn.custom_minimum_size = Vector2(150, 58)
	menu_btn.pressed.connect(func() -> void:
		_click()
		_show_menu())
	top.add_child(menu_btn)
	var title := _label("🐱 Exploding Cats", 30, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	box.add_child(top)

	_players_row = HBoxContainer.new()
	_players_row.add_theme_constant_override("separation", 8)
	_players_row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_players_row)

	_status_label = _label("", 26, true)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.custom_minimum_size = Vector2(0, 64)
	box.add_child(_status_label)

	_piles_row = HBoxContainer.new()
	_piles_row.add_theme_constant_override("separation", 26)
	_piles_row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_piles_row)

	var log_panel := PanelContainer.new()
	log_panel.add_theme_stylebox_override("panel",
		_panel_style(Color(0.13, 0.12, 0.20)))
	log_panel.custom_minimum_size = Vector2(0, 168)
	_log_scroll = ScrollContainer.new()
	_log_label = _label("", 20, false, HORIZONTAL_ALIGNMENT_RIGHT)
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_scroll.add_child(_log_label)
	log_panel.add_child(_log_scroll)
	box.add_child(log_panel)

	_hand_title = _label("", 24, true)
	box.add_child(_hand_title)
	_hand_scroll = ScrollContainer.new()
	_hand_scroll.custom_minimum_size = Vector2(0, 172)
	_hand_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_hand_box = HBoxContainer.new()
	_hand_box.add_theme_constant_override("separation", 8)
	_hand_scroll.add_child(_hand_box)
	box.add_child(_hand_scroll)

	_desc_label = _label("", 20, false, HORIZONTAL_ALIGNMENT_RIGHT)
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.custom_minimum_size = Vector2(0, 58)
	box.add_child(_desc_label)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	_play_button = _big_button("بازی کن", Color(0.16, 0.55, 0.30))
	_play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_play_button.pressed.connect(_on_play_button)
	actions.add_child(_play_button)
	_draw_button = _big_button("🃏 کارت بکش", Color(0.75, 0.18, 0.18))
	_draw_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_draw_button.pressed.connect(_on_draw_button)
	actions.add_child(_draw_button)
	box.add_child(actions)

	# Favor give-card banner: sits above the hand, does not block card taps.
	_give_banner = PanelContainer.new()
	_give_banner.add_theme_stylebox_override("panel",
		_panel_style(Color(0.45, 0.25, 0.65, 0.96)))
	_give_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_give_banner.offset_left = -320
	_give_banner.offset_right = 320
	_give_banner.offset_top = 300
	_give_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_give_label = _label("", 24, true)
	_give_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_give_banner.add_child(_give_label)
	_give_banner.visible = false
	add_child(_give_banner)


# --------------------------------------------------------------- game flow

func _show_menu() -> void:
	_generation += 1
	engine = null
	_cover_mode = ""
	_menu_panel.visible = true
	_game_panel.visible = false
	_give_banner.visible = false
	for o in [_cover_overlay, _nope_overlay, _target_overlay, _future_overlay,
			_defuse_overlay, _result_overlay]:
		if o != null:
			o.visible = false


func start_game(p_configs: Array, seed_value := 0,
		pending_ms := PENDING_WINDOW_MS) -> void:
	_generation += 1
	configs = p_configs.duplicate(true)
	engine = EKGameEngine.new()
	var names: Array = []
	for c in configs:
		names.append(String(c.get("name", "")))
	var result := engine.setup(configs.size(), seed_value, names,
		{"pending_window_ms": pending_ms})
	if not bool(result.get("ok", false)):
		push_error("setup failed: " + str(result))
		return
	viewer_id = sole_human_id()
	selected_ids.clear()
	log_lines.clear()
	_nope_handled_signature = ""
	_cover_mode = ""
	_ai_busy = false
	_menu_panel.visible = false
	_game_panel.visible = true
	_result_overlay.visible = false
	_drain_events_to_log()
	_refresh()
	_drive()


func _process(delta: float) -> void:
	if engine == null or not _game_panel.visible:
		return
	if engine.pending_open() and _cover_mode == "":
		var was_open := true
		engine.advance_time(int(delta * 1000.0))
		if was_open and not engine.pending_open():
			_drain_events_to_log()
			selected_ids.clear()
			_refresh()
			_drive()
		elif _nope_bar != null and is_instance_valid(_nope_bar) \
				and _nope_overlay.visible:
			var pending: Dictionary = engine.state.pending
			var total := maxi(1, int(pending.get("expires_at_ms", 0))
				- int(pending.get("started_at_ms", 0)))
			var left := maxi(0, int(pending.get("expires_at_ms", 0))
				- engine.now_ms)
			_nope_bar.max_value = total
			_nope_bar.value = left


## Decide what happens next: cover screen, AI move, Nope bots, result.
func _drive() -> void:
	if engine == null:
		return
	if engine.state.phase == EKGameState.PHASE_GAME_OVER:
		viewer_id = -1
		_refresh()
		return
	if engine.pending_open():
		_refresh()
		_schedule_bot_nopes()
		return
	var acting := engine.acting_player_id()
	if acting < 0:
		_refresh()
		return
	if is_human(acting):
		if human_count() > 1 and viewer_id != acting:
			_show_pass_cover(acting)
			_refresh()
			return
		viewer_id = acting
		_refresh()
		return
	# AI turn: show the sole human's hand (planning), else nobody's.
	viewer_id = sole_human_id()
	_refresh()
	_schedule_ai_move(acting)


func _delay(seconds: float) -> void:
	await get_tree().create_timer(0.02 if fast_mode else seconds).timeout


func _schedule_ai_move(pid: int) -> void:
	if _ai_busy:
		return
	_ai_busy = true
	var gen := _generation
	await _delay(0.85)
	_ai_busy = false
	if gen != _generation or engine == null:
		return
	if engine.pending_open() or engine.acting_player_id() != pid:
		_drive()
		return
	var action := _choose_ai_action(pid)
	if action.is_empty():
		action = _fallback_action(pid)
	apply_ui_action(action)


func _pending_signature() -> String:
	var p: Dictionary = engine.state.pending
	return "%d:%d:%d" % [int(p.get("started_at_ms", 0)),
		int(p.get("nope_count", 0)), int(p.get("played_by", -1))]


func _schedule_bot_nopes() -> void:
	var sig := _pending_signature()
	if sig == _nope_handled_signature:
		return
	_nope_handled_signature = sig
	var gen := _generation
	_bot_nope_sequence(gen, sig)


func _bot_nope_sequence(gen: int, sig: String) -> void:
	await _delay(0.8)
	for pid in configs.size():
		if gen != _generation or engine == null or not engine.pending_open():
			return
		if _pending_signature() != sig:
			return # a Nope restarted the window; _drive reschedules
		if is_human(pid):
			continue
		if not _can_nope(pid):
			continue
		var action := _choose_ai_action(pid) # {} = pass
		if action.is_empty() and _ai_script == null:
			action = _fallback_nope(pid)
		if not action.is_empty() \
				and String(action.get("type", "")) == "play_nope":
			apply_ui_action(action)
			return
		await _delay(0.45)
	# No bot noped. If no human can Nope either, don't make anyone wait
	# out the whole window — fast-forward after a short beat.
	if gen != _generation or engine == null or not engine.pending_open():
		return
	if _pending_signature() != sig:
		return
	if _eligible_humans().is_empty():
		await _delay(0.7)
		if gen == _generation and engine != null and engine.pending_open() \
				and _pending_signature() == sig:
			engine.advance_time(PENDING_WINDOW_MS + 1000)
			_drain_events_to_log()
			selected_ids.clear()
			_refresh()
			_drive()


func _can_nope(pid: int) -> bool:
	for m in engine.legal_moves(pid):
		if String(m.get("type", "")) == "play_nope":
			return true
	return false


func _eligible_humans() -> Array:
	var out: Array = []
	for pid in configs.size():
		if is_human(pid) and _can_nope(pid):
			out.append(pid)
	return out


func apply_ui_action(action: Dictionary) -> Dictionary:
	if engine == null:
		return {"ok": false, "error": "no_game"}
	var result := engine.apply_action(action)
	if bool(result.get("ok", false)):
		_click()
		selected_ids.clear()
		_drain_events_to_log()
	else:
		_status_label.text = "این حرکت ممکن نیست: " + String(result.get("error", ""))
	_refresh()
	_drive()
	return result


# --------------------------------------------------------------------- AI

func _choose_ai_action(pid: int) -> Dictionary:
	if _ai_script == null:
		return {}
	var difficulty := String(configs[pid].get("difficulty", "medium"))
	var result: Variant = _ai_script.choose_action(engine, pid, difficulty)
	if result is Dictionary:
		return result
	return {}


func _fallback_action(pid: int) -> Dictionary:
	var moves := engine.legal_moves(pid)
	if moves.is_empty():
		return {}
	# Stage actions first.
	for m in moves:
		match String(m.get("type", "")):
			"close_future":
				return m
			"defuse":
				var mid: Dictionary = moves[moves.size() / 2]
				return mid
			"choose_target":
				var best: Dictionary = m
				var best_size := -1
				for t in moves:
					var size: int = engine.state.player_by_id(
						int(t["target_id"])).hand_size()
					if size > best_size:
						best_size = size
						best = t
				return best
			"give_card":
				# Give away a lone cat / least useful card.
				for g in moves:
					var card: EKCard = engine.state.player_by_id(pid) \
						.find_card(int(g["card_id"]))
					if card != null and card.is_cat():
						return g
				return moves[0]
	# Normal turn: play something useful, else draw.
	var hand_size: int = engine.state.player_by_id(pid).hand_size()
	for wanted in ["attack", "see_the_future", "shuffle", "skip", "favor"]:
		for m in moves:
			if String(m.get("type", "")) == "play_card":
				var card: EKCard = engine.state.player_by_id(pid) \
					.find_card(int(m["card_id"]))
				if card != null and card.card_name == wanted:
					if wanted == "skip" and engine.owed_turns() < 2 \
							and randf() < 0.6:
						continue
					return m
	for m in moves:
		if String(m.get("type", "")) == "play_cat_pair" and hand_size >= 5:
			return m
	for m in moves:
		if String(m.get("type", "")) == "draw_card":
			return m
	return moves[0]


func _fallback_nope(pid: int) -> Dictionary:
	var pending: Dictionary = engine.state.pending
	var difficulty := String(configs[pid].get("difficulty", "medium"))
	var chance := 0.25
	if difficulty == "medium":
		chance = 0.55
	elif difficulty == "hard":
		chance = 0.9
	var want := false
	if bool(pending.get("is_noped", false)):
		# Restore my own noped card.
		want = int(pending.get("played_by", -1)) == pid
	else:
		var card_name := String(pending.get("card_name", ""))
		want = card_name in ["attack", "favor", "cat_card"] \
			and randf() < chance
	if not want:
		return {}
	for m in engine.legal_moves(pid):
		if String(m.get("type", "")) == "play_nope":
			return m
	return {}


# ------------------------------------------------------------------ render

func _refresh() -> void:
	if engine == null:
		return
	var view := engine.view_for(viewer_id)
	_refresh_players(view)
	_refresh_status(view)
	_refresh_piles(view)
	_refresh_hand(view)
	_refresh_actions(view)
	_refresh_overlays(view)
	var log_sig := "%d|%s" % [log_lines.size(),
		log_lines[log_lines.size() - 1] if not log_lines.is_empty() else ""]
	if log_sig != _sig_log:
		_sig_log = log_sig
		_log_label.text = "\n".join(log_lines.slice(maxi(0, log_lines.size() - 14)))
		await get_tree().process_frame
		if is_instance_valid(_log_scroll):
			_log_scroll.scroll_vertical = int(
				_log_scroll.get_v_scroll_bar().max_value)


func _refresh_players(view: Dictionary) -> void:
	var sig := "%s|%d|%d" % [engine.state.phase, engine.owed_turns(),
		engine.state.current_player_id()]
	for pv in view["players"]:
		sig += "|%d:%d:%s" % [int(pv["id"]), int(pv["hand_size"]),
			str(bool(pv["is_alive"]))]
	if sig == _sig_players and _player_widgets.size() == view["players"].size():
		return
	_sig_players = sig
	if _player_widgets.size() != view["players"].size():
		_clear_box(_players_row)
		_player_widgets.clear()
		for pv in view["players"]:
			var panel := PanelContainer.new()
			panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var label := _label("", 19)
			panel.add_child(label)
			_players_row.add_child(panel)
			_player_widgets.append({"panel": panel, "label": label,
				"text": "", "color": Color.TRANSPARENT})
	for i in view["players"].size():
		var pv: Dictionary = view["players"][i]
		var pid := int(pv["id"])
		var is_current := bool(pv["is_current"]) \
			and engine.state.phase == EKGameState.PHASE_PLAY
		var color := Color(0.55, 0.40, 0.10) if is_current \
			else Color(0.16, 0.15, 0.24)
		if not bool(pv["is_alive"]):
			color = Color(0.25, 0.10, 0.10)
		var avatar := "🙋" if is_human(pid) else "🤖"
		if not bool(pv["is_alive"]):
			avatar = "💀"
		var text := "%s %s\n🃏 %s کارت" % [avatar, player_label(pid),
			fa_num(int(pv["hand_size"]))]
		if is_current:
			text += "\n▶ نوبت اوست"
			if engine.owed_turns() > 1:
				text += " (بدهکار %s نوبت)" % fa_num(engine.owed_turns())
		if not bool(pv["is_alive"]):
			text += "\nحذف شده"
		var w: Dictionary = _player_widgets[i]
		if w["text"] != text:
			w["text"] = text
			(w["label"] as Label).text = text
		if w["color"] != color:
			w["color"] = color
			(w["panel"] as PanelContainer).add_theme_stylebox_override(
				"panel", _panel_style(color))


func _refresh_status(view: Dictionary) -> void:
	if engine.state.phase == EKGameState.PHASE_GAME_OVER:
		_status_label.text = "🏆 %s برنده شد!" % player_label(engine.state.winner_id)
		return
	if engine.pending_open():
		var p: Dictionary = engine.state.pending
		var card_fa := EKCardCatalog.fa_name(
			{"name": p["card_name"], "variant": p["variant"]})
		_status_label.text = "%s «%s» بازی کرد%s — فرصت «نه!» 🚫" % [
			player_label(int(p["played_by"])), card_fa,
			" (فعلاً خنثی شده)" if bool(p["is_noped"]) else ""]
		return
	var acting := engine.acting_player_id()
	var stage := String(view["stage"])
	var owed := ""
	if engine.owed_turns() > 1:
		owed = " — %s نوبت بدهکار است!" % fa_num(engine.owed_turns())
	match stage:
		EKGameState.STAGE_VIEWING_FUTURE:
			_status_label.text = "🔮 %s آینده را می‌بیند…" % player_label(acting)
		EKGameState.STAGE_CHOOSE_STEAL_TARGET, \
		EKGameState.STAGE_CHOOSE_FAVOR_TARGET:
			_status_label.text = "🎯 %s هدف را انتخاب می‌کند…" % player_label(acting)
		EKGameState.STAGE_CHOOSE_CARD_TO_GIVE:
			_status_label.text = "🙏 %s باید یک کارت بدهد…" % player_label(acting)
		EKGameState.STAGE_DEFUSE:
			_status_label.text = "💥 %s گربهٔ انفجاری کشید! خنثی می‌کند…" \
				% player_label(acting)
		_:
			if is_human(acting):
				_status_label.text = "نوبت %s است%s" % [player_label(acting), owed]
			else:
				_status_label.text = "🤖 %s فکر می‌کند…%s" % [player_label(acting), owed]


func _pile_column(title: String, card_view: EKCardView,
		caption: String) -> VBoxContainer:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.add_child(_label(title, 20, true))
	card_view.disabled = true
	card_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(card_view)
	col.add_child(_label(caption, 19))
	return col


func _refresh_piles(view: Dictionary) -> void:
	var discard: Array = view["discard_pile"]
	var top_id := -1
	if not discard.is_empty():
		top_id = int(discard[discard.size() - 1]["id"])
	var sig := "%d|%d|%d|%d|%d" % [int(view["draw_pile_size"]),
		discard.size(), top_id, int(view["turn_number"]),
		engine.owed_turns()]
	if sig == _sig_piles and not _pile_widgets.is_empty():
		return
	_sig_piles = sig
	if _pile_widgets.is_empty():
		_clear_box(_piles_row)
		var draw_view := EKCardView.new({}, true, Vector2(104, 146))
		var draw_col := _pile_column("دستهٔ کشیدن", draw_view, "")
		_piles_row.add_child(draw_col)
		var discard_view := EKCardView.new({}, true, Vector2(104, 146))
		var discard_col := _pile_column("دورریز", discard_view, "")
		_piles_row.add_child(discard_col)
		var info_label := _label("", 20, true)
		info_label.custom_minimum_size = Vector2(210, 0)
		_piles_row.add_child(info_label)
		_pile_widgets = {
			"draw_caption": draw_col.get_child(2),
			"discard_view": discard_view,
			"discard_caption": discard_col.get_child(2),
			"info": info_label, "texts": {},
		}
	var texts: Dictionary = _pile_widgets["texts"]
	var draw_caption := "%s کارت" % fa_num(int(view["draw_pile_size"]))
	if texts.get("draw") != draw_caption:
		texts["draw"] = draw_caption
		(_pile_widgets["draw_caption"] as Label).text = draw_caption
	var discard_view: EKCardView = _pile_widgets["discard_view"]
	if discard.is_empty():
		discard_view.set_card({}, false)
		discard_view.modulate = Color(0.35, 0.35, 0.4, 0.6)
	else:
		discard_view.set_card(discard[discard.size() - 1], false)
		discard_view.modulate = Color.WHITE
	var discard_caption := "خالی" if discard.is_empty() \
		else "%s کارت" % fa_num(discard.size())
	if texts.get("discard") != discard_caption:
		texts["discard"] = discard_caption
		(_pile_widgets["discard_caption"] as Label).text = discard_caption
	var info := "نوبت شمارهٔ %s" % fa_num(int(view["turn_number"]))
	if engine.owed_turns() > 1:
		info += "\n⚔️ بدهی نوبت: %s" % fa_num(engine.owed_turns())
	info += "\nآخرین بازمانده برنده است 🏆"
	if texts.get("info") != info:
		texts["info"] = info
		(_pile_widgets["info"] as Label).text = info


func _legal_card_ids(pid: int) -> Dictionary:
	# {card_id: true} for single plays; cat pairs listed separately.
	var singles := {}
	var pair_variants := {}
	for m in engine.legal_moves(pid):
		if String(m.get("type", "")) == "play_card":
			singles[int(m["card_id"])] = true
		elif String(m.get("type", "")) == "play_cat_pair":
			pair_variants[int(m.get("variant", -1))] = true
	return {"singles": singles, "pair_variants": pair_variants}


func _refresh_hand(view: Dictionary) -> void:
	var hand_sig := ""
	if viewer_id >= 0:
		for card in view["players"][viewer_id].get("hand", []):
			hand_sig += "%d," % int(card["id"])
	var sig := "%d|%d|%s|%s|%s|%s" % [viewer_id,
		engine.acting_player_id(), String(view["stage"]),
		str(engine.pending_open()), str(selected_ids), hand_sig]
	if sig == _sig_hand:
		return
	_sig_hand = sig
	var scroll_pos := _hand_scroll.scroll_horizontal
	for child in _hand_box.get_children():
		if not (child is EKCardView):
			_hand_box.remove_child(child)
			child.queue_free()
	if viewer_id < 0:
		for cid in _hand_views.keys():
			var stale = _hand_views[cid]
			if is_instance_valid(stale):
				stale.queue_free()
		_hand_views.clear()
		_hand_title.text = "🙈 دست‌ها مخفی‌اند"
		_hand_box.add_child(_label(
			"نوبت ربات است؛ دست هیچ‌کس نشان داده نمی‌شود.", 22))
		_desc_label.text = ""
		return
	_hand_title.text = "🃏 دست %s (%s کارت)" % [player_label(viewer_id),
		fa_num(int(view["players"][viewer_id]["hand_size"]))]
	var legal := _legal_card_ids(viewer_id)
	var acting := engine.acting_player_id()
	var stage := String(view["stage"])
	var hand: Array = view["players"][viewer_id].get("hand", [])
	var seen := {}
	for i in hand.size():
		var card: Dictionary = hand[i]
		var cid := int(card["id"])
		seen[cid] = true
		var cv = _hand_views.get(cid)
		if cv == null or not is_instance_valid(cv):
			cv = EKCardView.new(card, false, Vector2(104, 146))
			cv.pressed.connect(_on_card_tapped.bind(card))
			_hand_views[cid] = cv
		if cv.get_parent() != _hand_box:
			if cv.get_parent() != null:
				cv.get_parent().remove_child(cv)
			_hand_box.add_child(cv)
		_hand_box.move_child(cv, i)
		var playable := false
		if stage == EKGameState.STAGE_CHOOSE_CARD_TO_GIVE \
				and viewer_id == acting:
			playable = true
		elif viewer_id == acting and not engine.pending_open():
			if legal["singles"].has(cid):
				playable = true
			elif String(card["name"]) == "cat_card" \
					and legal["pair_variants"].has(int(card["variant"])):
				playable = true
		cv.set_playable(playable)
		cv.set_selected(cid in selected_ids)
	for cid in _hand_views.keys():
		if not seen.has(cid):
			var stale = _hand_views[cid]
			_hand_views.erase(cid)
			if is_instance_valid(stale):
				stale.queue_free()
	_hand_scroll.scroll_horizontal = scroll_pos
	_update_desc(hand)


func _card_in_hand(cid: int) -> Dictionary:
	if viewer_id < 0:
		return {}
	for card in engine.view_for(viewer_id)["players"][viewer_id].get("hand", []):
		if int(card["id"]) == cid:
			return card
	return {}


func _update_desc(hand: Array) -> void:
	if selected_ids.is_empty():
		_desc_label.text = "یک کارت را لمس کن تا توضیحش را ببینی." \
			if viewer_id >= 0 else ""
		return
	var names: Array[String] = []
	var desc := ""
	for cid in selected_ids:
		for card in hand:
			if int(card["id"]) == int(cid):
				names.append(EKCardCatalog.fa_name(card))
				desc = String(EKCardCatalog.info(String(card["name"]))["desc"])
	_desc_label.text = "«%s»: %s" % [" + ".join(names), desc]


func _refresh_actions(view: Dictionary) -> void:
	var acting := engine.acting_player_id()
	var stage := String(view["stage"])
	var my_turn := viewer_id >= 0 and viewer_id == acting \
		and is_human(viewer_id) and not engine.pending_open() \
		and _cover_mode == ""
	_draw_button.disabled = not (my_turn and stage == EKGameState.STAGE_NONE)
	_play_button.disabled = true
	_play_button.text = "بازی کن"
	if not my_turn:
		return
	if stage == EKGameState.STAGE_CHOOSE_CARD_TO_GIVE:
		_play_button.text = "🙏 این کارت را بده"
		_play_button.disabled = selected_ids.size() != 1
		return
	if stage != EKGameState.STAGE_NONE:
		return
	if selected_ids.size() == 2:
		_play_button.text = "🐱🐱 جفت گربه: بدزد!"
		_play_button.disabled = _selected_pair_move().is_empty()
	elif selected_ids.size() == 1:
		var card := _card_in_hand(int(selected_ids[0]))
		if not card.is_empty():
			_play_button.text = "بازی کن: %s" % EKCardCatalog.fa_name(card)
			_play_button.disabled = not _legal_card_ids(viewer_id)["singles"] \
				.has(int(selected_ids[0]))


func _selected_pair_move() -> Dictionary:
	if selected_ids.size() != 2 or viewer_id < 0:
		return {}
	for m in engine.legal_moves(viewer_id):
		if String(m.get("type", "")) == "play_cat_pair" \
				and int(m["card_id"]) in selected_ids \
				and int(m["second_card_id"]) in selected_ids:
			return m
	return {}


# ---------------------------------------------------------------- overlays

func _refresh_overlays(view: Dictionary) -> void:
	var stage := String(view["stage"])
	var acting := engine.acting_player_id()
	var sig := "%s|%d|%s|%d|%s|%d|%d" % [_cover_mode, _cover_for, stage,
		acting, engine.state.phase, viewer_id,
		engine.state.winner_id]
	if engine.pending_open():
		sig += "|" + _pending_signature() + "|" + str(_eligible_humans())
	var rebuild := sig != _sig_overlays
	_sig_overlays = sig
	# Cover (pass-device / privacy) has top priority.
	_cover_overlay.visible = _cover_mode != ""
	if _cover_mode != "" and rebuild:
		_build_cover()
	_nope_overlay.visible = engine.pending_open() and _cover_mode == ""
	if _nope_overlay.visible and rebuild:
		_build_nope()
	var human_stage := acting >= 0 and is_human(acting) \
		and viewer_id == acting and _cover_mode == "" \
		and not engine.pending_open()
	_target_overlay.visible = human_stage and stage in [
		EKGameState.STAGE_CHOOSE_STEAL_TARGET,
		EKGameState.STAGE_CHOOSE_FAVOR_TARGET]
	if _target_overlay.visible and rebuild:
		_build_target(stage)
	_future_overlay.visible = human_stage \
		and stage == EKGameState.STAGE_VIEWING_FUTURE
	if _future_overlay.visible and rebuild:
		_build_future(view)
	_defuse_overlay.visible = human_stage \
		and stage == EKGameState.STAGE_DEFUSE
	if _defuse_overlay.visible and rebuild:
		_build_defuse(view)
	_give_banner.visible = human_stage \
		and stage == EKGameState.STAGE_CHOOSE_CARD_TO_GIVE
	if _give_banner.visible:
		_give_label.text = "🙏 %s، یک کارت از دستت انتخاب کن و «این کارت را بده» را بزن." \
			% player_label(acting)
	_result_overlay.visible = engine.state.phase == EKGameState.PHASE_GAME_OVER
	if _result_overlay.visible and rebuild:
		_build_result()


func _show_pass_cover(pid: int) -> void:
	_cover_mode = "pass"
	_cover_for = pid
	viewer_id = -1
	selected_ids.clear()


func _show_privacy_cover() -> void:
	_cover_mode = "privacy"
	_cover_for = -1
	_refresh()


func _build_cover() -> void:
	_clear_box(_cover_box)
	if _cover_mode == "privacy":
		_cover_box.add_child(_label("🔒", 72))
		_cover_box.add_child(_label("دست‌ها مخفی شدند", 34, true))
		_cover_box.add_child(_label(
			"بازی از صفحه خارج شد؛ برای ادامه لمس کن.", 22))
		var resume := _big_button("ادامه بده 👆", Color(0.16, 0.55, 0.30))
		resume.pressed.connect(func() -> void:
			_click()
			_cover_mode = ""
			_refresh()
			_drive())
		_cover_box.add_child(resume)
	else:
		_cover_box.add_child(_label("📱➡️🙋", 64))
		_cover_box.add_child(_label("گوشی را به %s بده" % player_label(_cover_for),
			34, true))
		_cover_box.add_child(_label(
			"دست بازیکن قبلی مخفی شده است. فقط %s دکمه را بزند!"
			% player_label(_cover_for), 22))
		var reveal := _big_button("من %s هستم — دستم را نشان بده 👆"
			% player_label(_cover_for), Color(0.16, 0.55, 0.30))
		reveal.custom_minimum_size = Vector2(0, 88)
		var pid := _cover_for
		reveal.pressed.connect(func() -> void:
			_click()
			_cover_mode = ""
			viewer_id = pid
			_refresh()
			_drive())
		_cover_box.add_child(reveal)


func _build_nope() -> void:
	_clear_box(_nope_box)
	var p: Dictionary = engine.state.pending
	var card := {"name": p["card_name"], "variant": p["variant"]}
	_nope_box.add_child(_label("🚫 پنجرهٔ «نه!»", 34, true))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var cv := EKCardView.new(card, false, Vector2(130, 182))
	cv.disabled = true
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(cv)
	_nope_box.add_child(row)
	var state_text := "فعلاً خنثی شده است؛ «نه»ی بعدی اثرش را برمی‌گرداند." \
		if bool(p["is_noped"]) else "اگر کسی «نه» نگوید، اثرش اجرا می‌شود."
	_nope_box.add_child(_label("%s «%s» بازی کرد.\n%s" % [
		player_label(int(p["played_by"])), EKCardCatalog.fa_name(card),
		state_text], 23))
	_nope_bar = ProgressBar.new()
	_nope_bar.custom_minimum_size = Vector2(0, 26)
	_nope_bar.show_percentage = false
	var total := maxi(1, int(p["expires_at_ms"]) - int(p["started_at_ms"]))
	_nope_bar.max_value = total
	_nope_bar.value = maxi(0, int(p["expires_at_ms"]) - engine.now_ms)
	_nope_box.add_child(_nope_bar)
	var humans := _eligible_humans()
	for pid in humans:
		var b := _big_button("🚫 نه! — %s" % player_label(pid),
			Color(0.75, 0.10, 0.35))
		var move: Dictionary = {}
		for m in engine.legal_moves(pid):
			if String(m.get("type", "")) == "play_nope":
				move = m
				break
		b.pressed.connect(func() -> void:
			apply_ui_action(move))
		_nope_box.add_child(b)
	if humans.is_empty():
		_nope_box.add_child(_label("هیچ انسانی الان «نه» ندارد؛ ربات‌ها شاید واکنش نشان بدهند…", 20))
	else:
		var skip := _big_button("⏩ کسی «نه» نمی‌گوید — ادامه بده",
			Color(0.25, 0.25, 0.38))
		skip.pressed.connect(func() -> void:
			_click()
			if engine != null and engine.pending_open():
				engine.advance_time(PENDING_WINDOW_MS + 1000)
				_drain_events_to_log()
				selected_ids.clear()
				_refresh()
				_drive())
		_nope_box.add_child(skip)


func _build_target(stage: String) -> void:
	_clear_box(_target_box)
	var acting := engine.acting_player_id()
	var title := "🎯 از چه کسی بدزدی؟" \
		if stage == EKGameState.STAGE_CHOOSE_STEAL_TARGET \
		else "🙏 از چه کسی «لطف» بخواهی؟"
	_target_box.add_child(_label(title, 32, true))
	for m in engine.legal_moves(acting):
		if String(m.get("type", "")) != "choose_target":
			continue
		var target := int(m["target_id"])
		var size: int = engine.state.player_by_id(target).hand_size()
		var b := _big_button("%s — %s کارت" % [player_label(target),
			fa_num(size)], Color(0.20, 0.40, 0.75))
		var move: Dictionary = m
		b.pressed.connect(func() -> void:
			apply_ui_action(move))
		_target_box.add_child(b)


func _build_future(view: Dictionary) -> void:
	_clear_box(_future_box)
	_future_box.add_child(_label("🔮 آیندهٔ دسته", 34, true))
	_future_box.add_child(_label(
		"این %s کارت روی دسته‌اند (از بالا به پایین)؛ فقط تو می‌بینی‌شان."
		% fa_num((view.get("future_cards", []) as Array).size()), 21))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	for card in view.get("future_cards", []):
		var cv := EKCardView.new(card, false, Vector2(140, 196))
		cv.disabled = true
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(cv)
	_future_box.add_child(row)
	var acting := engine.acting_player_id()
	var close := _big_button("فهمیدم — ببند 👆", Color(0.16, 0.55, 0.30))
	close.pressed.connect(func() -> void:
		apply_ui_action({"type": "close_future", "player_id": acting}))
	_future_box.add_child(close)


func _build_defuse(view: Dictionary) -> void:
	_clear_box(_defuse_box)
	var acting := engine.acting_player_id()
	var pile_size := int(view["draw_pile_size"])
	_defuse_box.add_child(_label("💥 گربهٔ انفجاری!", 36, true))
	_defuse_box.add_child(_label(
		"«خنثی» 🧯 استفاده شد. گربه را مخفیانه کجای دسته برگردانی؟\n(۰ = روی دسته، %s = ته دسته)"
		% fa_num(pile_size), 22))
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = pile_size
	slider.step = 1
	slider.value = pile_size / 2
	slider.custom_minimum_size = Vector2(0, 64)
	_defuse_box.add_child(slider)
	var pos_label := _label("", 24, true)
	_defuse_box.add_child(pos_label)
	var update_pos := func() -> void:
		var idx := int(slider.value)
		var where := "وسط دسته"
		if idx == 0:
			where = "روی دسته (نفر بعدی می‌کشد!)"
		elif idx == pile_size:
			where = "ته دسته"
		elif idx <= 2:
			where = "نزدیک روی دسته"
		elif idx >= pile_size - 2:
			where = "نزدیک ته دسته"
		pos_label.text = "جایگاه %s از %s — %s" % [fa_num(idx),
			fa_num(pile_size), where]
	slider.value_changed.connect(func(_v: float) -> void: update_pos.call())
	update_pos.call()
	var presets := HBoxContainer.new()
	presets.add_theme_constant_override("separation", 10)
	for preset in [["روی دسته", 0], ["وسط", pile_size / 2],
			["ته دسته", pile_size]]:
		var b := _big_button(String(preset[0]), Color(0.25, 0.25, 0.38))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var value := int(preset[1])
		b.pressed.connect(func() -> void:
			_click()
			slider.value = value)
		presets.add_child(b)
	_defuse_box.add_child(presets)
	var confirm := _big_button("🧯 خنثی کن و برگردان", Color(0.16, 0.62, 0.35))
	confirm.custom_minimum_size = Vector2(0, 84)
	confirm.pressed.connect(func() -> void:
		apply_ui_action({"type": "defuse", "player_id": acting,
			"insert_index": int(slider.value)}))
	_defuse_box.add_child(confirm)


func _build_result() -> void:
	_clear_box(_result_box)
	var winner := engine.state.winner_id
	_result_box.add_child(_label("🏆", 84))
	_result_box.add_child(_label("%s برنده شد!" % player_label(winner), 40, true))
	_result_box.add_child(_label("آخرین بازماندهٔ گربه‌های انفجاری 🐱", 22))
	var again := _big_button("🔁 دوباره بازی کن", Color(0.16, 0.55, 0.30))
	again.pressed.connect(func() -> void:
		_click()
		start_game(configs))
	_result_box.add_child(again)
	var menu := _big_button("🏠 برگشت به منو", Color(0.25, 0.25, 0.38))
	menu.pressed.connect(func() -> void:
		_click()
		_show_menu())
	_result_box.add_child(menu)


# -------------------------------------------------------------- interaction

func _on_card_tapped(card: Dictionary) -> void:
	_click()
	if engine == null or _cover_mode != "":
		return
	var cid := int(card["id"])
	var acting := engine.acting_player_id()
	var stage := engine.state.stage
	if viewer_id == acting and stage == EKGameState.STAGE_CHOOSE_CARD_TO_GIVE:
		selected_ids = [] if cid in selected_ids else [cid]
	elif viewer_id == acting and not engine.pending_open() \
			and String(card["name"]) == "cat_card":
		if cid in selected_ids:
			selected_ids.erase(cid)
		elif selected_ids.size() == 1:
			var first := _card_in_hand(int(selected_ids[0]))
			if String(first.get("name", "")) == "cat_card" \
					and int(first.get("variant", -1)) == int(card["variant"]):
				selected_ids.append(cid) # matching pair
			else:
				selected_ids = [cid]
		else:
			selected_ids = [cid]
	else:
		selected_ids = [] if cid in selected_ids else [cid]
	_refresh()


func _on_play_button() -> void:
	if engine == null or viewer_id < 0:
		return
	var stage := engine.state.stage
	if stage == EKGameState.STAGE_CHOOSE_CARD_TO_GIVE \
			and selected_ids.size() == 1:
		apply_ui_action({"type": "give_card", "player_id": viewer_id,
			"card_id": int(selected_ids[0])})
	elif selected_ids.size() == 2:
		var move := _selected_pair_move()
		if not move.is_empty():
			apply_ui_action(move)
	elif selected_ids.size() == 1:
		apply_ui_action({"type": "play_card", "player_id": viewer_id,
			"card_id": int(selected_ids[0])})


func _on_draw_button() -> void:
	if engine == null or viewer_id < 0:
		return
	apply_ui_action({"type": "draw_card", "player_id": viewer_id})


# ---------------------------------------------------------------- event log

## Public events only: anything with "visible_to" (drawn/stolen/given card,
## future view) never reaches the shared log.
func _drain_events_to_log() -> void:
	if engine == null:
		return
	for event in engine.drain_events():
		if event.has("visible_to"):
			continue
		var line := _event_line(event)
		if line != "":
			log_lines.append(line)
	while log_lines.size() > 40:
		log_lines.remove_at(0)


func _event_line(event: Dictionary) -> String:
	var pid := int(event.get("player_id", -1))
	match String(event.get("type", "")):
		"game_started":
			return "🎮 بازی شروع شد! %s بازیکن، دسته %s کارت." % [
				fa_num(int(event["player_count"])),
				fa_num(int(event["draw_pile_size"]))]
		"card_played":
			var card: Dictionary = event["card"]
			var extra := " (جفت گربه 🐱🐱)" \
				if not (event.get("extra_card_ids", []) as Array).is_empty() \
				else ""
			return "%s «%s» بازی کرد%s." % [player_label(pid),
				EKCardCatalog.fa_name(card), extra]
		"nope_played":
			return "🚫 %s «نه!» گفت! %s" % [player_label(pid),
				"اثر کارت خنثی شد." if bool(event["is_noped"])
				else "اثر کارت برگشت!"]
		"pending_cancelled":
			return "✖️ «%s»ی %s خنثی شد و در دورریز ماند." % [
				EKCardCatalog.fa_name({"name": event["card_name"],
					"variant": 0}), player_label(pid)]
		"attack":
			return "⚔️ %s حمله کرد؛ %s باید %s نوبت بازی کند!" % [
				player_label(pid), player_label(int(event["target_id"])),
				fa_num(int(event["owed_turns"]))]
		"skip":
			return "⏭️ %s نوبتش را رد کرد." % player_label(pid)
		"shuffled":
			return "🔀 %s دسته را بر زد." % player_label(pid)
		"favor_requested":
			return "🙏 %s از %s «لطف» خواست." % [player_label(pid),
				player_label(int(event["target_id"]))]
		"target_chosen":
			return "🎯 %s، %s را هدف گرفت." % [player_label(pid),
				player_label(int(event["target_id"]))]
		"effect_fizzled":
			return "💨 اثر کارت %s بی‌هدف ماند و از بین رفت." % player_label(pid)
		"kitten_drawn":
			return "💥 %s گربهٔ انفجاری کشید!!" % player_label(pid)
		"defused":
			return "🧯 %s گربه را خنثی کرد و مخفیانه برگرداند." % player_label(pid)
		"eliminated":
			return "💀 %s حذف شد!" % player_label(pid)
		"game_over":
			return "🏆 %s برندهٔ بازی شد!" % player_label(int(event["winner_id"]))
		_:
			return ""


# -------------------------------------------------------------------- smoke

## Headless smoke test: instantiate via the main scene, start a
## 1-human + 1-AI game, drive both sides programmatically through the UI
## action path for a bunch of steps. Prints PASS/FAIL, returns success.
func run_smoke() -> bool:
	fast_mode = true
	var failures: Array[String] = []
	if not _menu_panel.visible:
		failures.append("menu not visible at start")
	start_game([
		{"kind": "human", "difficulty": "", "name": "انسان"},
		{"kind": "ai", "difficulty": "medium", "name": "ربات"},
	], 424242, 400)
	await get_tree().process_frame
	await get_tree().process_frame
	if not _game_panel.visible:
		failures.append("game panel not visible after start")
	if _hand_box.get_child_count() == 0:
		failures.append("hand is empty after start")
	var actions := 0
	var saw_pending := false
	for step in 80:
		if engine.state.phase == EKGameState.PHASE_GAME_OVER:
			break
		if engine.pending_open():
			saw_pending = true
			engine.advance_time(10000)
			_drain_events_to_log()
			_refresh()
			_drive()
			actions += 1
		else:
			var acting := engine.acting_player_id()
			if acting >= 0 and is_human(acting):
				var action := _fallback_action(acting)
				if action.is_empty():
					failures.append("no fallback action for human")
					break
				var result := apply_ui_action(action)
				if not bool(result.get("ok", false)):
					failures.append("human action rejected: "
						+ String(result.get("error", "")))
					break
				actions += 1
			# AI turns run through _drive() with fast delays.
		await get_tree().create_timer(0.015).timeout
	if actions < 5:
		failures.append("too few actions simulated: %d" % actions)
	if log_lines.is_empty():
		failures.append("event log empty")
	if engine.state.total_cards_in_game() != 50:
		failures.append("card count drifted: %d"
			% engine.state.total_cards_in_game())
	var game_log_lines := log_lines.size()
	if game_log_lines < 3:
		failures.append("event log too short: %d" % game_log_lines)
	# Pass & play cover: 2 humans must hide the hand between turns.
	start_game([
		{"kind": "human", "difficulty": "", "name": "الف"},
		{"kind": "human", "difficulty": "", "name": "ب"},
	], 777, 400)
	await get_tree().process_frame
	if _cover_mode != "pass" or viewer_id != -1:
		failures.append("pass cover not shown for 2-human game")
	_show_privacy_cover()
	if _cover_mode != "privacy":
		failures.append("privacy cover not shown")
	if failures.is_empty():
		print("UI SMOKE PASS actions=%d saw_pending=%s log_lines=%d phase=%s"
			% [actions, str(saw_pending), game_log_lines,
			engine.state.phase])
		return true
	for f in failures:
		print("UI SMOKE FAIL: ", f)
	return false
