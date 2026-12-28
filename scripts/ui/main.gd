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

## Fixed reaction window: identical duration after every card play,
## regardless of who holds a Nope, and it never closes early — that is
## what stops the window itself leaking who has a Nope.
const PENDING_WINDOW_MS := 3000
## v1.5 touch intent (Hosein): NO hold timer. Pulling a card up this
## far picks it up instantly; then sideways drag reorders it.
## Sideways slides before pickup only browse/enlarge.
const PICKUP_PULL_PX := 24.0 # v1.24: was 30 (freeze makes 24 safe)
## v1.24 fan gesture tuning (fan-drag-sim REPORT.md): direction lock
## browse vs pickup, focus freeze once a vertical-dominant pull is
## 12px up, browse hysteresis 7px x / 10px y on the visible-strip
## boundary, reorder insert hysteresis 0.15 slot, anim rate 18/s.
const FAN_FREEZE_PULL_PX := 12.0
const FAN_HYST_X := 7.0
const FAN_HYST_Y := 10.0
const FAN_INSERT_HYST := 0.45 # slots
const FAN_ANIM_RATE := 18.0
const FAN_PICKED_SCALE := 1.18
## v1.4 draw-by-pulling: the deck card must be pulled at least this far
## toward the player's own seat/hand (down, in the private view) and
## released there to commit the draw; releasing earlier snaps it back.
const DRAW_PULL_THRESHOLD := 110.0
# v1.13 (Hosein): Pass & Play removed entirely — table mode only,
# with bots selectable per seat in the table setup.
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
var game_mode := "table" # v1.13: table mode is the only mode
var seat_order: Array = [] # table mode: player ids by seat (clockwise)
var table_public := true # table mode: phone on table vs picked up privately
var _picked_up_for := -1 # player currently holding the phone (table mode)
var _seat_selected := -1 # legacy tap-swap selection (unused, kept for smoke compat)
var _seat_positions: Dictionary = {} # pid -> Vector2 centre, fraction of screen
var _seat_drag: Dictionary = {} # active profile-card drag {pid, grab_offset, in_game}
var _edit_layout := false # table mode: profile cards draggable in-game
var sound_enabled := false # UI click; OFF by default, settings toggle (v1.3)
const SETTINGS_PATH := "user://settings.cfg"
var _settings_overlay: Control
var _avatar_picker_overlay: Control # v1.20 long-press avatar picker
var _avatar_picker_box: VBoxContainer
var _slot_avatar_views: Array = []
var _long_press: Dictionary = {}
const AVATAR_NAMES := EKCharacters.NAMES_FA # v1.31 five approved characters
var _settings_box: VBoxContainer
var _sound_toggle_btn: Button
var _seating_arrow: EKTurnArrow
var _table_arrow: EKTurnArrow
var _game_arrow: EKTurnArrow
var _seating_order_label: Label
var _fan_targets: Dictionary = {} # card_id -> {pos, rot, scale, z}
var _hand_order: Dictionary = {} # pid -> Array[int] display order (fan)
var _fan_offset := 0.0 # sideways browse shift, with inertia
var _fan_velocity := 0.0
var _drag: Dictionary = {} # active fan-card gesture state (browse/picked)
var _browse_id := -1 # card enlarged while browsing the fan (not attached)
# v1.12 atomic browse fix: hit-testing uses STABLE slot geometry
# (never the live animated card rects — enlarging a card used to move
# its own rect/centre, flip the selection to a neighbour, shrink it,
# flip back... the «پر پر» flicker). Focus is a continuous slot
# coordinate, smoothed in _process; enlarge/lift/parting are weights
# of distance from focus, so nothing jumps discretely.
var _fan_slots: Dictionary = {} # card_id -> {centre(local), row, col, spacing, idx}
var _browse_focus := -1.0 # legacy slot coordinate (pickup helper)
var _browse_focus_target := -1.0
# 2D spatial focus (hand-local): rows make a 1D index non-monotonic
# under a real finger, so enlarge weight is distance in slot space.
var _browse_point := Vector2.INF # smoothed visual focus point
var _browse_point_target := Vector2.INF # finger point (hand-local)
# v1.22: focus enlarge/lift ONLY during a horizontal scroll, never
# on a plain press/tap. Strength ramps smoothly once the finger has
# slid sideways past the threshold, so nothing pops or flickers.
var _browse_scroll_active := false
var _browse_strength := 0.0
var _fan_layout_count := 0 # smoke: motion must not rebuild the hand
# v1.24 perf: id -> card dict cache for the viewer's hand, rebuilt
# only when the hand fingerprint changes. The motion path never
# calls engine.view_for() (was: ~200 view rebuilds per motion event
# at 50 cards via _card_in_hand inside the hit-test loops).
var _hand_card_cache: Dictionary = {}
var _hand_cache_key := ""
var _fan_hit_count := 0 # smoke/perf: hit-tests performed
var _fan_perf_last_usec := 0 # last browse/picked motion script time
# v1.12 race guards: every async owner carries a token; a stale
# coroutine/tween/timer can never clear a newer owner's state.
var _peek_token := 0
var _ai_token := 0
var _suspense_token := 0
var _draw_reveal_token := 0
var _defuse_token := 0
var _play_zone: PanelContainer # centre drop zone, shown only if playable
var _play_zone_label: Label
var _pair_ghost: EKCardView # translucent ×2 partner while dragging a cat
var _deck_pull: Dictionary = {} # active draw-by-pulling gesture state
var _pull_card: EKCardView # separated top card following the finger
var _kitten_overlay: Control
var _kitten_box: VBoxContainer
var _kitten_reveal: Dictionary = {} # {player_id, card} public reveal
var _kitten_token := 0 # v1.14 auto-dismiss guard
var _kitten_deadline_msec := 0 # v1.16 guaranteed overlay clear
var _explosion_deadline_msec := 0
var _fx: EKFXLayer
var _overlay_layer: CanvasLayer
# v1.22 (Hosein): fan cards a bit larger (was 196x274) and the
# centre piles slightly larger still (was 196x274), with layered
# 3D stack depth. Original card images/shape unchanged.
const CARD_SIZE := Vector2(210, 294) # exact 5:7
const PILE_SIZE := Vector2(205, 287) # exact 5:7
const TABLE_PILE_SIZE := Vector2(170, 238) # v1.34: was 150x210
const SEATING_PILE_SIZE := Vector2(175, 245) # v1.34: was 162x227
const PROFILE_SIZE := Vector2(272, 296) # v1.38: larger profiles (Hosein)
const GUARD_HOLD_MS := 600 # v1.34 menu/settings accidental-touch guard
# v1.15 senior-design palette: deep felt, warm cream type, one gold
# accent, restrained red only for danger. Every surface uses these.
const C_FELT := Color(0.045, 0.23, 0.16)
const C_FELT_LIT := Color(0.08, 0.32, 0.22)
const C_SURFACE := Color(0.09, 0.06, 0.04, 0.96)
const C_SURFACE_2 := Color(0.16, 0.10, 0.06, 0.96)
const C_CREAM := Color(0.94, 0.89, 0.78)
const C_MUTED := Color(0.98, 0.95, 0.88, 0.68)
const C_GOLD := Color(0.78, 0.62, 0.32)
const C_RED := Color(0.55, 0.10, 0.10)
const C_TEAL := Color(0.10, 0.38, 0.30)
var _draw_anim_from := Vector2.INF # v1.11: where the pulled card was released
var _last_draw_anim := {} # {from, to} of the last drawn-card flight (smoke)
var _draw_reveal_active := false # v1.5: drawn card shown privately before pass cover
var _draw_reveal_for := -1
var _draw_insert_cid := -1 # fan view hidden while its card flies in
# --- v1.7: Peek anchor, Nope freeze, draw suspense, defuse timer,
# explosion summary, kitten-chance gauge.
const DEFUSE_TIMER_SEC := 7.0 # v1.39 Hosein: full 7s, after ready
const DEFUSE_READY_SEC := 0.55 # bomb visible + player ready beat
const EXPLOSION_SUMMARY_SEC := 5.0
const DRAW_SUSPENSE_SEC := 0.75
var _peek_open := false # hand visible only while edge anchor held
var _anchor_touch_index := -1
var _anchor_mouse := false
# --- v1.8: real multitouch everywhere. Godot emulates mouse events
# from the FIRST touch only, so while one finger is held (peek anchor,
# a button, a seat card...) every other finger used to be dead. The
# first touch keeps driving Controls through that emulation exactly as
# before; every additional touch is routed here by its touch index:
# peek anchor, fan browse/pickup/reorder/play, deck pull, buttons in
# every overlay/menu/table seat, the defuse slider, seat-card drags,
# menu scroll, option buttons and name fields. Gesture owners are
# touch indices; MOUSE_OWNER is the emulated-mouse/desktop pointer.
const MOUSE_OWNER := -2
const EMULATED_DEVICE := -2 # InputEvent device id for emulated events
var _active_touches: Dictionary = {} # touch index -> Vector2 position
var _emulated_touch_index := -1 # first touch: Godot's mouse source
var _touch_gestures: Dictionary = {} # index -> manual gesture dict
var _scroll_momentum: Array = [] # [{sc, vel}] v1.18 fling decay
var _peek_frame: PanelContainer # public coloured frame while hand open
var _peek_frame_label: Label
var _peek_prompt: PanelContainer
var _anchor_left: PanelContainer
var _anchor_right: PanelContainer
var _nope_countdown_label: Label
var _table_countdown_label: Label
var _draw_suspense_active := false
var _suspense_label: Label
var _defuse_phase := "" # "" | "ready" | "timing" | "position" | "bot"
var _defuse_player := -1
var _defuse_time_left := 0.0
var _defuse_ready_left := 0.0 # >0: entrance, clock held at 07
var _explosion_fx_done := false # bomb-centre blast already played
var _defuse_safe_until_msec := 0 # safe-exit beat before position UI
var _explosion_summary_at_msec := 0 # blast plays before summary
var _defuse_bar: ProgressBar
var _defuse_count_label: Label
var _defuse_hint_label: Label
var _defuse_target: PanelContainer # v1.35 slim instruction banner
var _defuse_layer: EKDefuseLayer # v1.35 layered bomb/timer (visual only)
var _defuse_layer_was_visible := false
var _explosion_overlay: Control
var _explosion_box: VBoxContainer
var _pending_explosion: Dictionary = {}
var _explosion_time_left := 0.0
# --- v1.9 table stage (Hosein): phone centre-table, no popup/guide
# text, only a draining bar. Pressing your own coloured circle stops
# the 3s reaction bar and starts a 4s claim timer to draw out and
# play your Nope (hand opens identically for a bluff, peek-anchor
# gated); expiry resolves the original action. Favor target
# (v1.27, Hosein): NO timer at all — the game waits, goes straight
# to the target's private view, and only the target chooses which
# card to give (thumb-gated hand, prompt banner always visible).
const NOPE_CLAIM_SEC := 4.0
var _claim_pid := -1 # player who pressed their circle (claim timer)
var _claim_time_left := 0.0
var _claim_used := {} # pending signature -> {pid:true}; one claim each
var _steal_pid := -1 # Favor target who must choose a card (no timer)
var _steal_opened := false # target is in their private give view
var _last_transfer: Dictionary = {} # v1.27 smoke: {from,to,face_down}
var _transfer_view: Control = null
var _transfer_until_msec := 0 # public-stage hold while card flies
var _stage_bar: ProgressBar # top draining bar (claim / steal)
# --- v1.10: per-player thumb zone + no blocking pass window. The
# dragged-out card stays visible after the thumb lifts while the
# rest of the hand hides; turn changes show a brief banner only.
var _turn_banner: PanelContainer
var _turn_banner_label: Label
var _turn_banner_time := 0.0
var _last_turn_banner_pid := -1

var _generation := 0 # invalidates stale AI coroutines on restart/menu
var _ai_busy := false
var _ai_deadline_msec := 0 # v1.25 watchdog: lost AI coroutine recovery
var _suspense_deadline_msec := 0
var _draw_reveal_deadline_msec := 0
var _watchdog_accum := 0.0
var _watchdog_recoveries := 0 # smoke: stale gates cleared
var _pending_ms_accum := 0.0
var _watchdog_table_since := 0
var _defuse_deadline_msec := 0
var _ai_token_gen := -1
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
var _slot_avatars: Array[int] = [0, 1, 2, 3, 4] # v1.31 Fuse/Luna/Miso/Bramble/Zora, tap to cycle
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
var _hand_box: Control # fan hand (absolute-positioned overlapping cards)
var _hand_spacer: Control # v1.34 keeps actions bottom-pinned, hand hidden
var _desc_label: Label
var _play_button: Button
var _draw_button: Button
var _give_banner: PanelContainer
var _draw_hint: Label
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
var _seating_panel: Control
var _table_panel: Control
var _table_center_label: Label
var _table_bar: ProgressBar
var _profile_widgets: Dictionary = {} # pid -> {root, info, nope, panel}
var _nope_pulse_count := 0 # identical press animation, real or bluff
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
	sound_enabled = _load_sound_setting()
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
		_enter_private_view(engine.acting_player_id())
		await get_tree().create_timer(0.6).timeout
		await _take_screenshot(_arg_value(args, "--screenshot-cover="))
	elif _arg_value(args, "--screenshot-seating=") != "":
		fast_mode = true
		_show_seating([
			{"kind": "human", "difficulty": "", "name": "حسین", "avatar": 0},
			{"kind": "human", "difficulty": "", "name": "سارا", "avatar": 1},
			{"kind": "human", "difficulty": "", "name": "علی", "avatar": 2},
			{"kind": "human", "difficulty": "", "name": "مریم", "avatar": 3},
		])
		await get_tree().create_timer(0.6).timeout
		await _take_screenshot(_arg_value(args, "--screenshot-seating="))
	elif _arg_value(args, "--screenshot-table=") != "":
		fast_mode = true
		start_game([
			{"kind": "ai", "difficulty": "medium", "name": "ربات", "avatar": 5},
			{"kind": "human", "difficulty": "", "name": "حسین", "avatar": 6},
			{"kind": "human", "difficulty": "", "name": "سارا", "avatar": 7},
		], 20261225, PENDING_WINDOW_MS, "table", [0, 1, 2])
		await get_tree().create_timer(0.6).timeout
		await _take_screenshot(_arg_value(args, "--screenshot-table="))
	elif _arg_value(args, "--screenshot-table2=") != "":
		fast_mode = true
		start_game([
			{"kind": "ai", "difficulty": "medium", "name": "ربات", "avatar": 8},
			{"kind": "human", "difficulty": "", "name": "حسین", "avatar": 9},
		], 20261225, PENDING_WINDOW_MS, "table", [0, 1])
		await get_tree().create_timer(0.6).timeout
		await _take_screenshot(_arg_value(args, "--screenshot-table2="))
	elif _arg_value(args, "--screenshot-table4=") != "":
		fast_mode = true
		start_game([
			{"kind": "ai", "difficulty": "medium", "name": "ربات", "avatar": 5},
			{"kind": "ai", "difficulty": "easy", "name": "حسین", "avatar": 6},
			{"kind": "ai", "difficulty": "hard", "name": "سارا", "avatar": 7},
			{"kind": "ai", "difficulty": "medium", "name": "علی", "avatar": 8},
		], 20261225, PENDING_WINDOW_MS, "table", [0, 1, 2, 3])
		await get_tree().create_timer(0.6).timeout
		await _take_screenshot(_arg_value(args, "--screenshot-table4="))
	elif _arg_value(args, "--screenshot-fan=") != "":
		fast_mode = true
		start_game(_table_demo_configs(), 20261225, PENDING_WINDOW_MS,
			"table", [0, 1, 2, 3])
		_pick_up_phone(engine.state.current_player_id())
		await get_tree().create_timer(0.6).timeout
		await _take_screenshot(_arg_value(args, "--screenshot-fan="))
	elif _arg_value(args, "--screenshot-settings=") != "":
		_open_settings()
		await get_tree().create_timer(0.4).timeout
		await _take_screenshot(_arg_value(args, "--screenshot-settings="))
	elif _arg_value(args, "--screenshot-state=") != "":
		# v1.4 touch states: browse|pickup|playzone|catpair|deckpull|kitten
		# usage: --screenshot-state=browse:/tmp/browse.png
		fast_mode = true
		var spec := _arg_value(args, "--screenshot-state=")
		var sep := spec.find(":")
		await _setup_screenshot_state(spec.substr(0, sep))
		await _take_screenshot(spec.substr(sep + 1))
	elif _arg_value(args, "--screenshot-game=") != "":
		fast_mode = true
		start_game([
			{"kind": "human", "difficulty": "", "name": "حسین"},
			{"kind": "ai", "difficulty": "medium", "name": "ربات ۱"},
			{"kind": "ai", "difficulty": "hard", "name": "ربات ۲"},
		], 20261225, PENDING_WINDOW_MS)
		_enter_private_view(0)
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


## Deterministic v1.4 touch-state screenshots: crafted hand (attack,
## skip, cat pair, favor, nope, defuse, shuffle), then drive the real
## gesture functions so the picture shows the actual interaction state.
func _setup_screenshot_state(state_name: String) -> void:
	if state_name in ["centercard", "tablepending"]:
		# v1.38: pending card lives only on the discard; the public
		# table shows piles + reaction bar, no duplicate centre card.
		fast_mode = false
		start_game([
			{"kind": "human", "difficulty": "", "name": "حسین", "avatar": 0},
			{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۲", "avatar": 1},
			{"kind": "ai", "difficulty": "hard", "name": "بازیکن ۳", "avatar": 2},
			{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۴", "avatar": 3},
		], 20261228, PENDING_WINDOW_MS, "table", [0, 1, 2, 3])
		engine.state.play_order = [0, 1, 2, 3]
		engine.state.current_pos = 0
		engine.state.player_by_id(0).hand = [
			EKCard.new(6101, EKCard.ATTACK, 0),
			EKCard.new(6102, EKCard.SKIP, 0)]
		_hand_order[0] = [6101, 6102]
		apply_ui_action({"type": "play_card", "player_id": 0,
			"card_id": 6101})
		table_public = true
		viewer_id = -1
		_game_panel.visible = false
		_table_panel.visible = true
		_rebuild_table()
		_refresh_table()
		await get_tree().create_timer(0.7).timeout
		return
	if state_name == "fan9":
		# v1.38: Hosein's exact fault — 5-player header, 9-card
		# two-row hand after defuse, peek thumb held.
		fast_mode = true
		start_game([
			{"kind": "human", "difficulty": "", "name": "بازیکن ۱", "avatar": 0},
			{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۲", "avatar": 1},
			{"kind": "ai", "difficulty": "easy", "name": "بازیکن ۳", "avatar": 2},
			{"kind": "ai", "difficulty": "hard", "name": "بازیکن ۴", "avatar": 3},
			{"kind": "human", "difficulty": "", "name": "بازیکن ۵", "avatar": 4},
		], 20261228, PENDING_WINDOW_MS, "table", [0, 1, 2, 3, 4])
		engine.state.play_order = [0, 1, 2, 3, 4]
		engine.state.current_pos = 4
		var types138 := [EKCard.ATTACK, EKCard.FAVOR, EKCard.FAVOR,
			EKCard.SEE_THE_FUTURE, EKCard.SEE_THE_FUTURE,
			EKCard.CAT_CARD, EKCard.NOPE, EKCard.DEFUSE, EKCard.ATTACK]
		var hand138: Array = []
		for i in types138.size():
			hand138.append(EKCard.new(8400 + i, String(types138[i]),
				3 if String(types138[i]) == EKCard.CAT_CARD else 0))
		engine.state.player_by_id(4).hand = hand138
		_hand_order[4] = []
		for c138 in hand138:
			_hand_order[4].append(c138.id)
		engine.state.discard_pile = [EKCard.new(8399, EKCard.DEFUSE, 0)]
		_cover_mode = ""
		_enter_private_view(4)
		_peek_anchor_down()
		_sig_hand = ""
		_sig_piles = ""
		_sig_players = ""
		_refresh()
		await get_tree().create_timer(2.2).timeout
		return
	if state_name.begins_with("piles"):
		# v1.29 Phase 2A count screenshots: piles45/30/15/5/2/1/0
		# show the honest deck height at that exact count, with a
		# fixed 8-card real discard beside it.
		fast_mode = true
		var want := int(state_name.trim_prefix("piles"))
		start_game([
			{"kind": "human", "difficulty": "", "name": "حسین", "avatar": 0},
			{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۲", "avatar": 1},
			{"kind": "ai", "difficulty": "hard", "name": "بازیکن ۳", "avatar": 2},
			{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۴", "avatar": 3},
		], 20261227, PENDING_WINDOW_MS, "table", [0, 1, 2, 3])
		engine.state.play_order = [0, 1, 2, 3]
		engine.state.current_pos = 0
		var deck129: Array = []
		for i in want:
			deck129.append(EKCard.new(5000 + i, EKCard.SKIP, 0))
		engine.state.draw_pile = deck129
		var disc129: Array = []
		var kinds129 := [EKCard.SKIP, EKCard.ATTACK, EKCard.SHUFFLE,
			EKCard.FAVOR, EKCard.NOPE, EKCard.CAT_CARD, EKCard.SKIP,
			EKCard.ATTACK]
		for i in kinds129.size():
			disc129.append(EKCard.new(5100 + i * 17,
				String(kinds129[i]), i % 3))
		engine.state.discard_pile = disc129
		_enter_private_view(0)
		_sig_piles = ""
		_refresh()
		await get_tree().create_timer(0.7).timeout
		return
	if state_name in ["polish", "polishtable"]:
		# v1.28 graphics polish: full discard stack + thick deck.
		fast_mode = true
		start_game([
			{"kind": "human", "difficulty": "", "name": "حسین", "avatar": 0},
			{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۲", "avatar": 1},
			{"kind": "ai", "difficulty": "hard", "name": "بازیکن ۳", "avatar": 2},
			{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۴", "avatar": 3},
		], 20261227, PENDING_WINDOW_MS, "table", [0, 1, 2, 3])
		engine.state.play_order = [0, 1, 2, 3]
		engine.state.current_pos = 0
		var dd128: Array = []
		var kinds128 := [EKCard.SKIP, EKCard.ATTACK, EKCard.SHUFFLE,
			EKCard.FAVOR, EKCard.NOPE, EKCard.CAT_CARD, EKCard.SKIP,
			EKCard.ATTACK, EKCard.FAVOR, EKCard.SHUFFLE, EKCard.NOPE,
			EKCard.ATTACK]
		for i in kinds128.size():
			dd128.append(EKCard.new(3900 + i * 17, String(kinds128[i]),
				i % 3))
		engine.state.discard_pile = dd128
		if state_name == "polish":
			_enter_private_view(0)
			_sig_piles = ""
			_refresh()
		else:
			table_public = true
			_table_panel.visible = true
			_game_panel.visible = false
			_rebuild_table()
			_refresh_table()
		await get_tree().create_timer(0.7).timeout
		return
	if state_name == "allbots":
		# v1.26 Hosein: all five seats AI exactly as selected —
		# spectator table, no hand open, bots playing by themselves.
		fast_mode = false
		start_game([
			{"kind": "ai", "difficulty": "easy", "name": "بازیکن ۱", "avatar": 0},
			{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۲", "avatar": 1},
			{"kind": "ai", "difficulty": "easy", "name": "بازیکن ۳", "avatar": 2},
			{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۴", "avatar": 3},
			{"kind": "ai", "difficulty": "hard", "name": "بازیکن ۵", "avatar": 4},
		], 20261227, PENDING_WINDOW_MS, "table", [0, 1, 2, 3, 4])
		await get_tree().create_timer(2.2).timeout
		return
	start_game([
		{"kind": "human", "difficulty": "", "name": "حسین"},
		{"kind": "ai", "difficulty": "medium", "name": "ربات ۱"},
		{"kind": "ai", "difficulty": "hard", "name": "ربات ۲"},
	], 20261226, PENDING_WINDOW_MS)
	engine.state.play_order = [0, 1, 2]
	engine.state.current_pos = 0
	_enter_private_view(0)
	var crafted: Array = []
	var specs := [[EKCard.ATTACK, 0], [EKCard.SKIP, 0], [EKCard.CAT_CARD, 1],
		[EKCard.CAT_CARD, 1], [EKCard.FAVOR, 0], [EKCard.NOPE, 0],
		[EKCard.DEFUSE, 0], [EKCard.SHUFFLE, 0]]
	for i in specs.size():
		crafted.append(EKCard.new(901 + i, String(specs[i][0]),
			int(specs[i][1])))
	engine.state.player_by_id(0).hand = crafted
	_hand_order[0] = [901, 902, 903, 904, 905, 906, 907, 908]
	_sig_hand = ""
	_sig_piles = ""
	_refresh()
	await get_tree().create_timer(0.5).timeout
	# Snap fan cards to targets so the gesture starts from rest.
	for cid in _fan_targets.keys():
		var cv = _hand_views.get(cid)
		if cv != null and is_instance_valid(cv):
			cv.position = _fan_targets[cid]["pos"]
			cv.rotation_degrees = float(_fan_targets[cid]["rot"])
	var hand_global := _hand_box.get_global_rect()
	match state_name:
		"botturn", "botdrew":
			# v1.25 Hosein stall screenshots, frozen for visual check.
			fast_mode = false
			start_game([
				{"kind": "human", "difficulty": "", "name": "بازیکن ۱", "avatar": 0},
				{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۲", "avatar": 1},
				{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۳", "avatar": 2},
			], 20261227, PENDING_WINDOW_MS, "table", [0, 1, 2])
			engine.state.play_order = [0, 1, 2]
			if state_name == "botturn":
				engine.state.current_pos = 1
				engine.state.turns_remaining = 3
				var hh: Array = []
				for i in 9:
					hh.append(EKCard.new(3600 + i, EKCard.SKIP, 0))
				engine.state.player_by_id(0).hand = hh
				engine.state.player_by_id(1).hand = [EKCard.new(3610, EKCard.NOPE, 0)]
				engine.state.player_by_id(2).hand = []
				engine.state.player_by_id(2).is_alive = false
				engine.state.dead_players = [2]
				var dd: Array = []
				for i in 40:
					dd.append(EKCard.new(3700 + i, EKCard.SKIP, 0))
				dd.append(EKCard.new(3740, EKCard.ATTACK, 0))
				engine.state.discard_pile = dd
				_ai_busy = true
				_ai_deadline_msec = Time.get_ticks_msec() + 60000
			else:
				engine.state.current_pos = 2
				engine.state.turns_remaining = 1
				engine.state.player_by_id(0).hand = []
				engine.state.player_by_id(0).is_alive = false
				engine.state.dead_players = [0]
				var h2: Array = []
				for i in 10:
					h2.append(EKCard.new(3800 + i, EKCard.SKIP, 0))
				engine.state.player_by_id(1).hand = h2
				engine.state.player_by_id(2).hand = [
					EKCard.new(3820, EKCard.EXPLODING_KITTEN, 0),
					EKCard.new(3821, EKCard.DEFUSE, 0),
					EKCard.new(3822, EKCard.NOPE, 0),
					EKCard.new(3823, EKCard.CAT_CARD, 1)]
				var dd2: Array = []
				for i in 36:
					dd2.append(EKCard.new(3900 + i, EKCard.SKIP, 0))
				dd2.append(EKCard.new(3936, EKCard.SHUFFLE, 0))
				engine.state.discard_pile = dd2
				engine.state.stage = EKGameState.STAGE_DEFUSE
				engine.state.stage_player_id = 2
				engine.state.stage_data = {"has_defuse": true}
				_defuse_phase = "bot"
				_defuse_player = 2
				_defuse_deadline_msec = Time.get_ticks_msec() + 60000
			engine.state.draw_pile = [EKCard.new(3999, EKCard.EXPLODING_KITTEN, 0)]
			table_public = true
			viewer_id = -1
			_game_panel.visible = false
			_table_panel.visible = true
			_rebuild_table()
			_refresh()
		"browse":
			var p := _card_strip_global(903)
			_fan_press(p, _card_in_hand(903))
			_fan_motion(_card_strip_global(905), Vector2(300, 0))
		"pickup":
			var p := _card_centre_global(902)
			_fan_press(p, _card_in_hand(902))
			_fan_motion(p + Vector2(0, -60), Vector2(0, -300)) # pull up = pickup
			_fan_motion(Vector2(hand_global.position.x
				+ hand_global.size.x * 0.72,
				hand_global.position.y + hand_global.size.y * 0.55),
				Vector2(200, 0))
		"playzone":
			var p := _card_centre_global(901)
			_fan_press(p, _card_in_hand(901))
			_fan_motion(p + Vector2(0, -60), Vector2(0, -300)) # pull up = pickup
			var zone := _play_zone_rect()
			_fan_motion(zone.get_center() + Vector2(0, 90), Vector2(0, -300))
		"catpair":
			var p := _card_centre_global(903)
			_fan_press(p, _card_in_hand(903))
			_fan_motion(p + Vector2(0, -60), Vector2(0, -300)) # pull up = pickup
			var zone := _play_zone_rect()
			_fan_motion(Vector2(zone.get_center().x,
				zone.position.y + zone.size.y + 150.0), Vector2(0, -300))
		"deckpull":
			var deck_rect := _deck_global_rect()
			_deck_press(deck_rect.get_center())
			_deck_motion(deck_rect.get_center() + Vector2(24, 84))
		"kitten":
			engine.state.draw_pile.push_front(
				EKCard.new(950, EKCard.EXPLODING_KITTEN, 0))
			apply_ui_action({"type": "draw_card", "player_id": 0})
		"drawreveal":
			fast_mode = false # real flip timing so the face is mid-reveal
			engine.state.draw_pile.push_front(
				EKCard.new(951, EKCard.SKIP, 0))
			apply_ui_action({"type": "draw_card", "player_id": 0})
		"peek", "peekopen":
			# v1.7 two-human Peek: hand closed until anchor held.
			start_game([
				{"kind": "human", "difficulty": "", "name": "حسین"},
				{"kind": "human", "difficulty": "", "name": "سارا"},
				{"kind": "ai", "difficulty": "medium", "name": "ربات"},
			], 20261226, PENDING_WINDOW_MS)
			_cover_mode = ""
			_enter_private_view(engine.acting_player_id())
			if state_name == "peekopen":
				_peek_anchor_down()
		"nopefreeze":
			apply_ui_action({"type": "play_card", "player_id": 0,
				"card_id": 901})
		"defuse5":
			# v1.36: 5-player HUD + large plain bomb, full-size
			# deck/discard/hand, no gauge/path/auto-forward.
			fast_mode = false
			start_game([
				{"kind": "human", "difficulty": "", "name": "حسین", "avatar": 0},
				{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۲", "avatar": 1},
				{"kind": "ai", "difficulty": "easy", "name": "بازیکن ۳", "avatar": 2},
				{"kind": "ai", "difficulty": "hard", "name": "بازیکن ۴", "avatar": 3},
				{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۵", "avatar": 4},
			], 20261228, PENDING_WINDOW_MS, "table", [0, 1, 2, 3, 4])
			engine.state.play_order = [0, 1, 2, 3, 4]
			engine.state.current_pos = 0
			var deck136: Array = []
			for i in 70:
				deck136.append(EKCard.new(8000 + i,
					EKCard.EXPLODING_KITTEN if i % 14 == 0 else EKCard.SKIP, 0))
			engine.state.draw_pile = deck136
			var disc136: Array = []
			for i in 17:
				disc136.append(EKCard.new(8200 + i, EKCard.SKIP, 0))
			disc136.append(EKCard.new(8299, EKCard.EXPLODING_KITTEN, 0))
			engine.state.discard_pile = disc136
			_cover_mode = ""
			_enter_private_view(0)
			engine.state.draw_pile.push_front(
				EKCard.new(8350, EKCard.EXPLODING_KITTEN, 0))
			apply_ui_action({"type": "draw_card", "player_id": 0})
			_kitten_token += 1
			_kitten_reveal = {}
			_kitten_overlay.visible = false
			_defuse_phase = ""
			_start_defuse_timer(0)
			_defuse_time_left = 5.2
			_sig_piles = ""
			_refresh()
		"defusetimer":
			fast_mode = false # real 7s countdown for the screenshot
			engine.state.draw_pile.push_front(
				EKCard.new(950, EKCard.EXPLODING_KITTEN, 0))
			apply_ui_action({"type": "draw_card", "player_id": 0})
			_kitten_token += 1
			_kitten_reveal = {}
			_kitten_overlay.visible = false
			_defuse_phase = ""
			_start_defuse_timer(0)
			_defuse_time_left = 5.2
		"nodefuse":
			# v1.21: kitten with NO defuse — timer still running.
			fast_mode = false
			engine.state.player_by_id(0).hand = [
				EKCard.new(960, EKCard.SKIP, 0),
				EKCard.new(961, EKCard.ATTACK, 0)]
			_hand_order[0] = [960, 961]
			engine.state.draw_pile.push_front(
				EKCard.new(962, EKCard.EXPLODING_KITTEN, 0))
			apply_ui_action({"type": "draw_card", "player_id": 0})
			await get_tree().create_timer(1.5).timeout
		"gaugehot", "gaugelow", "gaugemid", "gauge75":
			# v1.20 five players, top avatars + unified dynamite gauge.
			start_game([
				{"kind": "human", "difficulty": "", "name": "حسین", "avatar": 0},
				{"kind": "human", "difficulty": "", "name": "سامان", "avatar": 1},
				{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۳", "avatar": 2},
				{"kind": "ai", "difficulty": "easy", "name": "بازیکن ۴", "avatar": 3},
				{"kind": "ai", "difficulty": "hard", "name": "بازیکن ۵", "avatar": 4},
			], 20261226, PENDING_WINDOW_MS)
			engine.state.play_order = [0, 1, 2, 3, 4]
			engine.state.current_pos = 1
			# Risk-state rigs (visual only): exact percents from
			# kittens/draw pile — low 1/15=7%, medium 4/15=27%
			# (Hosein's screenshot), high 3/6=50%.
			var rig_kittens := 1
			var rig_deck := 15
			if state_name == "gaugehot":
				rig_kittens = 3
				rig_deck = 6
			elif state_name == "gauge75":
				rig_kittens = 3
				rig_deck = 4
			elif state_name == "gaugemid":
				rig_kittens = 4
			var rig: Array = []
			for i in rig_deck:
				rig.append(EKCard.new(970 + i,
					EKCard.EXPLODING_KITTEN if i < rig_kittens else EKCard.SKIP, 0))
			engine.state.draw_pile = rig
			_sig_piles = ""
			_sig_players = ""
			_enter_private_view(1)
			_refresh()
			await get_tree().create_timer(2.2).timeout
		"avatarpicker":
			_show_menu()
			_open_avatar_picker(0)
		"result":
			start_game([
				{"kind": "human", "difficulty": "", "name": "حسین", "avatar": 0},
				{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۲", "avatar": 1},
			], 20261231, PENDING_WINDOW_MS, "table", [0, 1])
			engine.state.phase = EKGameState.PHASE_GAME_OVER
			engine.state.winner_id = 0
			_refresh()
		"largehand":
			# v1.8: 14-card hand, peek anchor held, browsing middle.
			start_game([
				{"kind": "human", "difficulty": "", "name": "حسین"},
				{"kind": "human", "difficulty": "", "name": "سارا"},
				{"kind": "ai", "difficulty": "medium", "name": "ربات"},
			], 20261226, PENDING_WINDOW_MS)
			engine.state.play_order = [0, 1, 2]
			engine.state.current_pos = 0
			_cover_mode = ""
			_enter_private_view(0)
			var big: Array = []
			var types := [EKCard.ATTACK, EKCard.SKIP, EKCard.FAVOR,
				EKCard.NOPE, EKCard.SHUFFLE, EKCard.SEE_THE_FUTURE,
				EKCard.CAT_CARD, EKCard.CAT_CARD, EKCard.ATTACK,
				EKCard.SKIP, EKCard.FAVOR, EKCard.NOPE,
				EKCard.SHUFFLE, EKCard.DEFUSE]
			for i in types.size():
				big.append(EKCard.new(1001 + i, String(types[i]),
					1 if String(types[i]) == EKCard.CAT_CARD else 0))
			engine.state.player_by_id(0).hand = big
			_hand_order[0] = []
			for i in types.size():
				_hand_order[0].append(1001 + i)
			_sig_hand = ""
			_sig_piles = ""
			_turn_banner_time = 0.0
			if _turn_banner != null:
				_turn_banner.visible = false
			_peek_anchor_down()
			_refresh()
			await get_tree().create_timer(0.4).timeout
			for cid in _fan_targets.keys():
				var cvb = _hand_views.get(cid)
				if cvb != null and is_instance_valid(cvb):
					cvb.position = _fan_targets[cid]["pos"]
					cvb.rotation_degrees = float(_fan_targets[cid]["rot"])
			_fan_press(_card_strip_global(1001), _card_in_hand(1001))
			_fan_motion(_card_strip_global(1007), Vector2(300, 0))
		"tablepending", "claim", "steal", "transfer":
			# v1.9 table stage: bar + coloured circles, claim, steal.
			fast_mode = false
			start_game(_table_demo_configs(), 20261226,
				PENDING_WINDOW_MS, "table", [0, 1, 2, 3])
			engine.state.play_order = [0, 1, 2, 3]
			engine.state.current_pos = 0
			# Give player 1 a Nope and player 0 a Favor to play.
			engine.state.player_by_id(1).hand.append(
				EKCard.new(960, EKCard.NOPE, 0))
			engine.state.player_by_id(0).hand.append(
				EKCard.new(961, EKCard.FAVOR, 0))
			_sig_hand = ""
			apply_ui_action({"type": "play_card", "player_id": 0,
				"card_id": 961})
			if state_name == "claim":
				press_nope_button(1)
				_claim_time_left = 2.6
				_peek_anchor_down()
			elif state_name in ["steal", "transfer"]:
				# Resolve favor, choose victim 1: steal bar starts.
				engine.advance_time(100000)
				_drain_events_to_log()
				_refresh()
				_drive()
				var acting := engine.acting_player_id()
				apply_ui_action({"type": "choose_target",
					"player_id": acting, "target_id": 1})
				# v1.27: Favor goes to the target's private view,
				# prompt banner up, hand thumb-gated, no timer bar.
				_peek_anchor_down()
				_refresh()
				if state_name == "transfer":
					# Target gives a card: face-down transfer flies
					# seat 1 -> seat 0 across the public table.
					await get_tree().create_timer(0.3).timeout
					var give127: int = engine.state \
						.player_by_id(1).hand[0].id
					apply_ui_action({"type": "give_card",
						"player_id": 1, "card_id": give127})
					await get_tree().create_timer(0.18).timeout
					get_tree().paused = true # freeze mid-flight for capture
		"turnbanner", "heldcard":
			# v1.10: no pass window — banner + thumb zone; held card
			# stays out after the thumb lifts, rest of hand hidden.
			start_game([
				{"kind": "human", "difficulty": "", "name": "حسین"},
				{"kind": "human", "difficulty": "", "name": "سارا"},
				{"kind": "ai", "difficulty": "medium", "name": "ربات"},
			], 20261226, PENDING_WINDOW_MS)
			engine.state.play_order = [0, 1, 2]
			engine.state.current_pos = 0
			_last_turn_banner_pid = -1
			_enter_private_view(0)
			if state_name == "heldcard":
				engine.state.player_by_id(0).hand = [
					EKCard.new(1101, EKCard.ATTACK, 0),
					EKCard.new(1102, EKCard.DEFUSE, 0),
					EKCard.new(1103, EKCard.SKIP, 0),
					EKCard.new(1104, EKCard.NOPE, 0)]
				_hand_order[0] = [1101, 1102, 1103, 1104]
				_sig_hand = ""
				_refresh()
				await get_tree().create_timer(0.4).timeout
				for cid in _fan_targets.keys():
					var cvh = _hand_views.get(cid)
					if cvh != null and is_instance_valid(cvh):
						cvh.position = _fan_targets[cid]["pos"]
				_peek_anchor_down()
				_refresh()
				var hp := _card_centre_global(1101)
				_fan_press(hp, _card_in_hand(1101), 1)
				_fan_motion(hp + Vector2(0, -60), Vector2(0, -300))
				_fan_motion(Vector2(360, 760), Vector2(0, -300))
				_peek_anchor_up()
				_refresh()
		"largehand3":
			# v1.11: 20-card hand -> three fan rows.
			start_game([
				{"kind": "human", "difficulty": "", "name": "حسین"},
				{"kind": "human", "difficulty": "", "name": "سارا"},
				{"kind": "ai", "difficulty": "medium", "name": "ربات"},
			], 20261226, PENDING_WINDOW_MS)
			engine.state.play_order = [0, 1, 2]
			engine.state.current_pos = 0
			_cover_mode = ""
			_enter_private_view(0)
			var big3: Array = []
			var types3 := [EKCard.ATTACK, EKCard.SKIP, EKCard.FAVOR,
				EKCard.NOPE, EKCard.SHUFFLE, EKCard.SEE_THE_FUTURE,
				EKCard.CAT_CARD, EKCard.CAT_CARD, EKCard.ATTACK,
				EKCard.SKIP]
			for i in 20:
				var t3 := String(types3[i % types3.size()])
				big3.append(EKCard.new(1201 + i, t3,
					1 if t3 == EKCard.CAT_CARD else 0))
			engine.state.player_by_id(0).hand = big3
			_hand_order[0] = []
			for i in 20:
				_hand_order[0].append(1201 + i)
			_sig_hand = ""
			_sig_piles = ""
			_turn_banner_time = 0.0
			if _turn_banner != null:
				_turn_banner.visible = false
			_peek_anchor_down()
			_refresh()
		"targetsteal", "targetfavor", "futureprivate":
			# v1.22 public target windows (no thumb, hand hidden)
			# vs private See the Future (thumb-gated, hidden here).
			start_game([
				{"kind": "human", "difficulty": "", "name": "حسین"},
				{"kind": "human", "difficulty": "", "name": "سارا"},
				{"kind": "ai", "difficulty": "medium", "name": "ربات"},
			], 20261227, PENDING_WINDOW_MS)
			engine.state.play_order = [0, 1, 2]
			engine.state.current_pos = 0
			_cover_mode = ""
			_enter_private_view(0)
			if state_name == "targetsteal":
				engine.state.player_by_id(0).hand = [
					EKCard.new(1601, EKCard.CAT_CARD, 1),
					EKCard.new(1602, EKCard.CAT_CARD, 1),
					EKCard.new(1603, EKCard.DEFUSE, 0)]
				_hand_order[0] = [1601, 1602, 1603]
				apply_ui_action({"type": "play_cat_pair",
					"player_id": 0, "card_id": 1601,
					"second_card_id": 1602})
			elif state_name == "targetfavor":
				engine.state.player_by_id(0).hand = [
					EKCard.new(1611, EKCard.FAVOR, 0),
					EKCard.new(1612, EKCard.DEFUSE, 0),
					EKCard.new(1613, EKCard.SKIP, 0)]
				_hand_order[0] = [1611, 1612, 1613]
				apply_ui_action({"type": "play_card",
					"player_id": 0, "card_id": 1611})
			else:
				engine.state.player_by_id(0).hand = [
					EKCard.new(1621, EKCard.SEE_THE_FUTURE, 0),
					EKCard.new(1622, EKCard.DEFUSE, 0),
					EKCard.new(1623, EKCard.SKIP, 0)]
				_hand_order[0] = [1621, 1622, 1623]
				apply_ui_action({"type": "play_card",
					"player_id": 0, "card_id": 1621})
			engine.advance_time(100000) # Nope window resolves
			_drain_events_to_log()
			_refresh()
			_drive()
			_turn_banner_time = 0.0
			if _turn_banner != null:
				_turn_banner.visible = false
			_refresh()
		"largefocus":
			# v1.22: 20-card hand, horizontal-scroll focus mid-fan.
			start_game([
				{"kind": "human", "difficulty": "", "name": "حسین"},
				{"kind": "human", "difficulty": "", "name": "سارا"},
				{"kind": "ai", "difficulty": "medium", "name": "ربات"},
			], 20261227, PENDING_WINDOW_MS)
			engine.state.play_order = [0, 1, 2]
			engine.state.current_pos = 0
			_cover_mode = ""
			_enter_private_view(0)
			var bigf: Array = []
			var typesf := [EKCard.ATTACK, EKCard.SKIP, EKCard.FAVOR,
				EKCard.NOPE, EKCard.SHUFFLE, EKCard.SEE_THE_FUTURE,
				EKCard.CAT_CARD, EKCard.CAT_CARD, EKCard.ATTACK,
				EKCard.SKIP]
			for i in 20:
				var tf := String(typesf[i % typesf.size()])
				bigf.append(EKCard.new(1631 + i, tf,
					1 if tf == EKCard.CAT_CARD else 0))
			engine.state.player_by_id(0).hand = bigf
			_hand_order[0] = []
			for i in 20:
				_hand_order[0].append(1631 + i)
			_sig_hand = ""
			_sig_piles = ""
			_turn_banner_time = 0.0
			if _turn_banner != null:
				_turn_banner.visible = false
			_peek_anchor_down()
			_refresh()
			await get_tree().create_timer(0.4).timeout
			for cid in _fan_targets.keys():
				var cvf = _hand_views.get(cid)
				if cvf != null and is_instance_valid(cvf):
					cvf.position = _fan_targets[cid]["pos"]
					cvf.rotation_degrees = float(_fan_targets[cid]["rot"])
			_fan_press(_card_strip_global(1631), _card_in_hand(1631))
			_fan_motion(_card_strip_global(1640), Vector2(300, 0))
		"fan8", "fan20", "fan50":
			# v1.24: fan layout at 8/20/50 cards, browse focus on
			# a bottom-row card (visible-strip aim).
			var fan_n := int(state_name.trim_prefix("fan"))
			start_game([
				{"kind": "human", "difficulty": "", "name": "حسین"},
				{"kind": "human", "difficulty": "", "name": "سارا"},
				{"kind": "ai", "difficulty": "medium", "name": "ربات"},
			], 20261227, PENDING_WINDOW_MS)
			engine.state.play_order = [0, 1, 2]
			engine.state.current_pos = 0
			_cover_mode = ""
			_enter_private_view(0)
			var types124 := [EKCard.ATTACK, EKCard.SKIP, EKCard.FAVOR,
				EKCard.NOPE, EKCard.SHUFFLE, EKCard.SEE_THE_FUTURE,
				EKCard.CAT_CARD, EKCard.DEFUSE]
			var hand124: Array = []
			for i in fan_n:
				var t124 := String(types124[i % types124.size()])
				hand124.append(EKCard.new(2100 + i, t124,
					1 if t124 == EKCard.CAT_CARD else 0))
			engine.state.player_by_id(0).hand = hand124
			_hand_order[0] = []
			for i in fan_n:
				_hand_order[0].append(2100 + i)
			_sig_hand = ""
			_sig_piles = ""
			_turn_banner_time = 0.0
			if _turn_banner != null:
				_turn_banner.visible = false
			_peek_anchor_down()
			_refresh()
			await get_tree().create_timer(0.4).timeout
			for cid in _fan_targets.keys():
				var cv124 = _hand_views.get(cid)
				if cv124 != null and is_instance_valid(cv124):
					cv124.position = _fan_targets[cid]["pos"]
					cv124.rotation_degrees = float(
						_fan_targets[cid]["rot"])
					cv124.scale = Vector2.ONE
			var counts124 := _fan_row_counts(fan_n)
			var bottom_start124 := fan_n - int(counts124[-1])
			var focus124 := 2100 + bottom_start124 \
				+ int(counts124[-1]) / 2
			_fan_press(_card_strip_global(focus124 - 2),
				_card_in_hand(focus124 - 2))
			_fan_motion(_card_strip_global(focus124), Vector2(300, 0))
			_browse_point = _browse_point_target
			_browse_strength = 1.0
			_layout_fan()
			for cid in _fan_targets.keys():
				var cv124b = _hand_views.get(cid)
				if cv124b != null and is_instance_valid(cv124b):
					cv124b.position = _fan_targets[cid]["pos"]
					cv124b.rotation_degrees = float(
						_fan_targets[cid]["rot"])
					cv124b.scale = _fan_targets[cid]["scale"]
		"bombready", "bombfinal", "bombdefused", "bombexploded":
			# v1.39 large bomb states on the real 7s timer.
			fast_mode = false
			engine.state.draw_pile.push_front(
				EKCard.new(950, EKCard.EXPLODING_KITTEN, 0))
			apply_ui_action({"type": "draw_card", "player_id": 0})
			_kitten_token += 1
			_kitten_reveal = {}
			_kitten_overlay.visible = false
			_defuse_phase = ""
			if state_name == "bombready":
				_begin_defuse_flow(0) # entrance, clock held at 07
			else:
				_start_defuse_timer(0)
				_defuse_time_left = 1.2 if state_name == "bombfinal" else 4.6
				_refresh()
				_update_defuse_target()
				if state_name == "bombdefused":
					_defuse_card_played()
					# Freeze the safe-exit beat for the capture.
					_defuse_safe_until_msec = Time.get_ticks_msec() + 30000
				elif state_name == "bombexploded":
					_defuse_time_left = 0.0
					_defuse_expired(0)
					# Freeze summary delay for the capture.
					_explosion_summary_at_msec = \
						Time.get_ticks_msec() + 30000
				await get_tree().create_timer(0.05).timeout
		"explosion":
			engine.state.player_by_id(1).is_alive = false
			_pending_explosion = {"player_id": 1}
			_show_explosion_summary()
			_fx_at("explosion")
	await get_tree().create_timer(0.45).timeout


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


## Sound setting: absent config = OFF (fresh installs and Hosein's
## phone both start silent; the «دید دید» click is opt-in only).
func _load_sound_setting(path := SETTINGS_PATH) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	return bool(cfg.get_value("audio", "click_enabled", false))


func _save_sound_setting(value: bool, path := SETTINGS_PATH) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path) # keep any other keys; error is fine (new file)
	cfg.set_value("audio", "click_enabled", value)
	cfg.save(path)


func set_sound_enabled(value: bool, path := SETTINGS_PATH) -> void:
	sound_enabled = value
	_save_sound_setting(value, path)
	_refresh_sound_toggle()
	if value:
		_click() # immediate feedback that it is now on


func _refresh_sound_toggle() -> void:
	if _sound_toggle_btn != null and is_instance_valid(_sound_toggle_btn):
		_sound_toggle_btn.text = "🔊 صدای کلیک: روشن" if sound_enabled \
			else "🔇 صدای کلیک: خاموش"


## v1.34 (Hosein): in-game menu/settings need a deliberate
## long-press (600ms) so a child's accidental tap cannot leave
## the game or open settings. A short tap only shows a hint.
## Works for the emulated-mouse finger (button_down/pressed) and
## for extra fingers routed by the v1.8 touch router, which
## stamps the hold duration into the button's meta on release.
func _guard_button(btn: Button, fa_name: String, action: Callable) -> void:
	btn.set_meta("guard_name", fa_name)
	btn.tooltip_text = "برای %s نگه دار" % fa_name
	btn.button_down.connect(func() -> void:
		btn.set_meta("guard_down_msec", Time.get_ticks_msec()))
	btn.pressed.connect(func() -> void:
		var hold := int(btn.get_meta("guard_hold_ms", -1))
		btn.set_meta("guard_hold_ms", -1)
		if hold < 0:
			hold = Time.get_ticks_msec() \
				- int(btn.get_meta("guard_down_msec", 0))
		if _guard_allows(hold):
			action.call()
		else:
			_show_hint("✋ برای %s دکمه را نگه دار" % fa_name))


static func _guard_allows(hold_ms: int) -> bool:
	return hold_ms >= GUARD_HOLD_MS


## Brief non-blocking hint banner (reuses the turn banner slot).
func _show_hint(text: String) -> void:
	if _turn_banner == null:
		return
	_last_turn_banner_pid = -999
	var sb := _panel_style(C_SURFACE_2)
	sb.set_border_width_all(2)
	sb.border_color = C_GOLD
	_turn_banner.add_theme_stylebox_override("panel", sb)
	_turn_banner_label.text = text
	_turn_banner.visible = true
	_turn_banner_time = 1.8


func _open_settings() -> void:
	_click()
	_clear_box(_settings_box)
	# Phase 4 pilot dialog: design-system frame, same behaviour.
	var _dlg_panel := _settings_overlay.get_child(0).get_child(0) as PanelContainer
	_dlg_panel.add_theme_stylebox_override("panel", EKDesign.dialog())
	_settings_box.add_theme_constant_override("separation", EKDesign.SPACE_MD)
	var _dlg_title := _label("⚙️ تنظیمات", EKDesign.TYPE_TITLE, true)
	EKDesign.apply_label(_dlg_title, EKDesign.TYPE_TITLE, _font_bold)
	_settings_box.add_child(_dlg_title)
	_sound_toggle_btn = _big_button("", C_SURFACE_2)
	_sound_toggle_btn.custom_minimum_size = Vector2(0, 84)
	_sound_toggle_btn.pressed.connect(func() -> void:
		set_sound_enabled(not sound_enabled))
	EKDesign.apply_button(_sound_toggle_btn, EKDesign.ButtonKind.SECONDARY, _font_bold)
	_settings_box.add_child(_sound_toggle_btn)
	_refresh_sound_toggle()
	_settings_box.add_child(_label(
		"صدای «دید»ی دکمه‌ها پیش‌فرض خاموش است؛\nاینجا می‌توانی روشنش کنی و انتخابت ذخیره می‌شود.", 21))
	# v1.18 (Hosein): seating/layout lives inside settings, not as a
	# standalone button in the middle of the table.
	var layout_btn := _big_button(
		"✏️ چیدمان صندلی‌ها: روشن" if _edit_layout else "✏️ چیدمان صندلی‌ها: خاموش",
		Color(0.45, 0.35, 0.10) if _edit_layout else C_SURFACE_2)
	layout_btn.custom_minimum_size = Vector2(0, 84)
	layout_btn.disabled = engine == null
	layout_btn.pressed.connect(func() -> void:
		_click()
		_edit_layout = not _edit_layout
		_settings_overlay.visible = false
		if engine != null:
			_return_to_table() # edit mode holds the table stage
			_rebuild_table()
			_drive())
	EKDesign.apply_button(layout_btn, EKDesign.ButtonKind.GHOST, _font_bold)
	_settings_box.add_child(layout_btn)
	var close := _big_button("✅ بستن", C_TEAL)
	EKDesign.apply_button(close, EKDesign.ButtonKind.PRIMARY, _font_bold)
	close.pressed.connect(func() -> void:
		_settings_overlay.visible = false
		_click()
		_drive())
	_settings_box.add_child(close)
	_settings_overlay.visible = true


func _click() -> void:
	if sound_enabled and _click_player != null and not fast_mode:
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
		and String(configs[pid].get("kind", "")) == "human"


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
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE # v1.18 touch scroll passes through text
	# Autowrap only for long paragraphs: in an HBox a wrapping label
	# collapses to minimum width and stacks letters vertically.
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if text.length() > 60 \
		else TextServer.AUTOWRAP_OFF
	if l.autowrap_mode != TextServer.AUTOWRAP_OFF:
		# Zero-width autowrap labels report enormous min heights and
		# push panels/buttons off-screen (v1.16 root-cause fix).
		l.custom_minimum_size = Vector2(540, 0)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", C_CREAM)
	l.add_theme_color_override("font_shadow_color", Color(0.22, 0.09, 0.03, 0.85))
	l.add_theme_constant_override("shadow_offset_x", 2)
	l.add_theme_constant_override("shadow_offset_y", 2)
	if bold and _font_bold != null:
		l.add_theme_font_override("font", _font_bold)
	return l


func _big_button(text: String, color := C_RED) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE # v1.21: no focus rectangle
	b.text = text
	b.custom_minimum_size = Vector2(0, 72)
	b.add_theme_font_size_override("font_size", 28)
	if _font_bold != null:
		b.add_theme_font_override("font", _font_bold)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.anti_aliasing = true
		sb.bg_color = color if state != "disabled" else Color(0.3, 0.3, 0.35)
		if state == "hover":
			sb.bg_color = color.lightened(0.10)
		if state == "pressed":
			sb.bg_color = color.darkened(0.25)
		sb.set_corner_radius_all(16)
		# v1.28 physical button: brass rim, thick bottom edge,
		# deep soft shadow; pressed state sinks (shadow shrinks).
		sb.border_width_left = 2
		sb.border_width_right = 2
		sb.border_width_top = 2
		sb.border_width_bottom = 3 if state == "pressed" else 6
		sb.border_color = Color(0.85, 0.68, 0.38, 0.98) \
			if state != "pressed" else Color(0.55, 0.42, 0.22, 0.98)
		# v1.30 unified light: raised button, pressed sinks.
		EKShadow.apply(sb, 0.12 if state == "pressed" else 0.42, 1.25)
		sb.content_margin_top = 10
		sb.content_margin_bottom = 10
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_color_override("font_color", C_CREAM)
	b.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	b.add_theme_constant_override("shadow_offset_x", 1)
	b.add_theme_constant_override("shadow_offset_y", 2)
	b.add_theme_color_override("font_disabled_color", Color(0.75, 0.75, 0.8))
	return b


func _panel_style(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.anti_aliasing = true
	sb.bg_color = color
	sb.set_corner_radius_all(18)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 4
	sb.border_color = Color(0.80, 0.64, 0.34, 0.85)
	EKShadow.apply(sb, 0.75, 1.3) # v1.30 unified light
	sb.set_content_margin_all(18)
	return sb


## v1.28 brass nameplate behind a player name (table + game view).
func _nameplate(label: Label) -> PanelContainer:
	var plate := PanelContainer.new()
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var sb := StyleBoxFlat.new()
	sb.anti_aliasing = true
	sb.bg_color = Color(0.13, 0.075, 0.04, 0.92)
	sb.set_corner_radius_all(11)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 4
	sb.border_color = Color(0.82, 0.66, 0.36, 0.95)
	EKShadow.apply(sb, 0.30, 1.2) # v1.30 unified light
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 2
	sb.content_margin_bottom = 4
	plate.add_theme_stylebox_override("panel", sb)
	plate.add_child(label)
	return plate


# ---------------------------------------------------------------- build UI

func _build_ui() -> void:
	# v1.17 dark-wood classic leather/felt table.
	var bg := EKPartyBackground.new()
	bg.name = "party_background"
	_full_rect(bg)
	add_child(bg)
	# v1.35: defuse bomb/timer visual layer sits BELOW the game
	# panel (piles, labels, hand, buttons) and ignores touches,
	# so dragging DEFUSE to the discard is never blocked.
	_defuse_layer = EKDefuseLayer.new()
	_defuse_layer.name = "defuse_layer"
	_defuse_layer.font = _font_bold
	_defuse_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_full_rect(_defuse_layer)
	_defuse_layer.visible = false
	add_child(_defuse_layer)
	_build_menu()
	_build_game()
	_build_seating_panel()
	_build_table_panel()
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
	_settings_overlay = _make_overlay()
	_settings_box = _overlay_box(_settings_overlay)
	_avatar_picker_overlay = _make_overlay()
	_avatar_picker_box = _overlay_box(_avatar_picker_overlay)
	_avatar_picker_overlay.visible = false
	_game_arrow = EKTurnArrow.new()
	_game_arrow.z_index = 50 # above panels/piles, below fan cards (100+)
	_game_arrow.z_as_relative = false
	add_child(_game_arrow)
	# v1.4 centre play zone: never blocks touches; visible only while a
	# picked-up playable card is being dragged (see _update_play_zone).
	_play_zone = PanelContainer.new()
	_play_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play_zone.z_index = 60
	_play_zone.z_as_relative = false
	_play_zone.visible = false
	_play_zone_label = _label("", 24, true)
	_play_zone_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play_zone_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_play_zone.add_child(_play_zone_label)
	add_child(_play_zone)
	# Kitten reveal sits above every other overlay: it is public and
	# must be seen before the private defuse-position choice.
	_kitten_overlay = _make_overlay()
	_kitten_box = _overlay_box(_kitten_overlay)
	_kitten_overlay.visible = false
	# v1.7 explosion summary sits above kitten reveal, below nothing.
	_explosion_overlay = _make_overlay()
	_explosion_box = _overlay_box(_explosion_overlay)
	_explosion_overlay.visible = false
	_game_arrow.visible = false
	for o in [_cover_overlay, _nope_overlay, _target_overlay, _future_overlay,
			_defuse_overlay, _result_overlay, _settings_overlay,
			_avatar_picker_overlay, _kitten_overlay, _explosion_overlay]:
		o.visible = false
	_fx = EKFXLayer.new()
	_fx.name = "fx_layer"
	add_child(_fx)
	_build_v17_nodes()


## v1.7 floating nodes: Peek anchors/frame/prompt, draw-suspense label,
## defuse countdown + centre drop target. All mouse-transparent: touches
## are read centrally in _input so multitouch (anchor + card) works.
func _build_v17_nodes() -> void:
	_peek_frame = PanelContainer.new()
	_peek_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_peek_frame.z_index = 300
	_peek_frame.z_as_relative = false
	_full_rect(_peek_frame)
	_peek_frame_label = _label("", 24, true)
	_peek_frame_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_peek_frame_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_peek_frame_label.z_index = 301
	_peek_frame_label.z_as_relative = false
	_peek_frame_label.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_peek_frame_label.offset_top = -176
	_peek_frame_label.offset_bottom = -136
	_peek_frame.visible = false
	_peek_frame_label.visible = false
	add_child(_peek_frame)
	add_child(_peek_frame_label) # sibling: PanelContainer would stretch it
	_peek_prompt = PanelContainer.new()
	_peek_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_peek_prompt.z_index = 320
	_peek_prompt.z_as_relative = false
	_peek_prompt.set_anchors_preset(Control.PRESET_CENTER)
	# v1.13: shifted right, clear of the single left thumb zone.
	_peek_prompt.offset_left = -224
	_peek_prompt.offset_right = 336
	_peek_prompt.offset_top = -150
	_peek_prompt.offset_bottom = 150
	var prompt_label := _label("", 27, true)
	prompt_label.name = "prompt_label"
	prompt_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_peek_prompt.add_child(prompt_label)
	_peek_prompt.visible = false
	add_child(_peek_prompt)
	for side in ["left", "right"]:
		var anchor := PanelContainer.new()
		anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
		anchor.z_index = 330
		anchor.z_as_relative = false
		var sb := _panel_style(Color(1.0, 0.85, 0.25, 0.30))
		sb.set_border_width_all(3)
		sb.border_color = Color(1.0, 0.85, 0.25, 0.85)
		anchor.add_theme_stylebox_override("panel", sb)
		var eye := _label("👁\nنگه دار", 20, true)
		eye.mouse_filter = Control.MOUSE_FILTER_IGNORE
		anchor.add_child(eye)
		anchor.visible = false
		add_child(anchor)
		if side == "left":
			_anchor_left = anchor
		else:
			_anchor_right = anchor
	_suspense_label = _label("", 34, true)
	_suspense_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_suspense_label.z_index = 340
	_suspense_label.z_as_relative = false
	_suspense_label.set_anchors_preset(Control.PRESET_CENTER)
	_suspense_label.offset_left = -320
	_suspense_label.offset_right = 320
	_suspense_label.offset_top = -330
	_suspense_label.offset_bottom = -250
	_suspense_label.visible = false
	add_child(_suspense_label)
	_defuse_target = PanelContainer.new()
	_defuse_target.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_defuse_target.z_index = 310
	_defuse_target.z_as_relative = false
	# v1.15: no separate centre target — Defuse is dragged onto the
	# discard pile like every other card. This is only a slim
	# countdown strip; the discard itself highlights (see
	# _update_play_zone / _process pulse).
	var dsb := _panel_style(Color(0.16, 0.07, 0.06, 0.94))
	dsb.set_border_width_all(2)
	dsb.border_color = Color(0.96, 0.40, 0.22, 0.9)
	_defuse_target.add_theme_stylebox_override("panel", dsb)
	var dbox := VBoxContainer.new()
	dbox.add_theme_constant_override("separation", 6)
	_defuse_count_label = _label("", 30, true)
	_defuse_count_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dbox.add_child(_defuse_count_label)
	_defuse_hint_label = _label("🧯 «خنثی‌ساز» را روی دورریز بکش!", 26, true)
	var dlabel := _defuse_hint_label
	dlabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dbox.add_child(dlabel)
	_defuse_bar = ProgressBar.new()
	_defuse_bar.custom_minimum_size = Vector2(0, 14)
	_defuse_bar.show_percentage = false
	_defuse_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dbox.add_child(_defuse_bar)
	_defuse_target.add_child(dbox)
	_defuse_target.visible = false
	add_child(_defuse_target)
	# v1.9: the only timer UI in claim/steal private view: one
	# draining bar across the top, no popup, no guide text.
	_stage_bar = ProgressBar.new()
	_stage_bar.show_percentage = false
	_stage_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_bar.z_index = 350
	_stage_bar.z_as_relative = false
	_stage_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_stage_bar.offset_left = 18
	_stage_bar.offset_right = -18
	_stage_bar.offset_top = 10
	_stage_bar.offset_bottom = 38
	_stage_bar.visible = false
	_style_bar(_stage_bar)
	add_child(_stage_bar)
	# v1.10 turn banner: brief, non-blocking, never a window to tap.
	_turn_banner = PanelContainer.new()
	_turn_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_banner.z_index = 360
	_turn_banner.z_as_relative = false
	_turn_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_turn_banner.offset_left = -180
	_turn_banner.offset_right = 180
	_turn_banner.offset_top = 158
	_turn_banner.offset_bottom = 202
	_turn_banner_label = _label("", 32, true)
	_turn_banner_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_turn_banner.add_child(_turn_banner_label)
	_turn_banner.visible = false
	add_child(_turn_banner)


## Draining timer bar: bright fill on a dark track (v1.9: the bar
## is the whole timer UI, so it must read at a glance).
func _style_bar(bar: ProgressBar) -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.08, 0.10, 0.85)
	bg.set_corner_radius_all(10)
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.45, 0.15)
	fill.set_corner_radius_all(10)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)


func _full_rect(c: Control) -> void:
	# Anchors AND offsets must both be reset: set_anchors_preset() alone
	# keeps offsets, and on a tall phone (expand aspect, viewport taller
	# than 720x1280) stale offsets pushed the kitten panel off the
	# bottom of the screen with its button unreachable (v1.5 photo).
	c.anchor_left = 0.0
	c.anchor_top = 0.0
	c.anchor_right = 1.0
	c.anchor_bottom = 1.0
	c.offset_left = 0.0
	c.offset_top = 0.0
	c.offset_right = 0.0
	c.offset_bottom = 0.0


func _make_overlay() -> Control:
	var dim := ColorRect.new()
	# Fan cards use z_index up to 200; overlays must always draw above them,
	# otherwise a privacy/pass cover leaks the hand it is meant to hide.
	dim.z_index = 1000
	dim.z_as_relative = false
	dim.color = Color(0.16, 0.06, 0.02, 0.72)
	# v1.16: overlays live in a CanvasLayer anchored to the real
	# viewport, never to a root whose min-height can exceed it
	# (that centred panels below the screen on Hosein's phone).
	if _overlay_layer == null:
		_overlay_layer = CanvasLayer.new()
		_overlay_layer.layer = 20
		add_child(_overlay_layer)
	_overlay_layer.add_child(dim)
	_full_rect(dim)
	var center := CenterContainer.new()
	dim.add_child(center)
	_full_rect(center)
	# v1.16 safe area: result/explosion panel can never clip bottom.
	center.offset_left = 28
	center.offset_right = -28
	center.offset_top = 42
	center.offset_bottom = -72
	var panel := PanelContainer.new()
	var psb := _panel_style(C_SURFACE)
	psb.set_border_width_all(1)
	psb.border_color = Color(C_GOLD, 0.45)
	EKShadow.apply(psb, 0.9, 1.35) # v1.30 unified light
	panel.add_theme_stylebox_override("panel", psb)
	center.add_child(panel)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.custom_minimum_size = Vector2(520, 0)
	margin.add_child(box)
	return dim


func _ensure_overlay_panel(overlay: Control) -> void:
	# v1.16: stale offsets/layout can push a panel below a tall
	# viewport (Hosein photo). Re-anchor dim+centre every show and
	# force the panel back inside the safe area.
	if overlay == null or not is_instance_valid(overlay):
		return
	_full_rect(overlay)
	var center := overlay.get_child(0) as Control
	_full_rect(center)
	center.offset_left = 28
	center.offset_right = -28
	center.offset_top = 42
	center.offset_bottom = -72
	var panel := center.get_child(0) as Control
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	center.queue_sort()
	panel.queue_sort()

func _overlay_box(overlay: Control) -> VBoxContainer:
	return overlay.get_child(0).get_child(0).get_child(0).get_child(0)


func _clear_box(box: Container) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()


func _build_menu() -> void:
	_menu_panel = ScrollContainer.new()
	_menu_panel.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_menu_panel.scroll_deadzone = 8
	_full_rect(_menu_panel)
	add_child(_menu_panel)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	_menu_panel.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", EKDesign.SPACE_MD)
	margin.add_child(box)

	box.add_child(_label("🐱💥", 72))
	var _brand := _label("Exploding Cats", EKDesign.TYPE_DISPLAY, true)
	EKDesign.apply_label(_brand, EKDesign.TYPE_DISPLAY, _font_bold)
	box.add_child(_brand)
	var _subtitle := _label("گربه‌های انفجاری — بازی کارتی آفلاین", EKDesign.TYPE_HEADING, true)
	EKDesign.apply_label(_subtitle, EKDesign.TYPE_HEADING, _font_bold)
	box.add_child(_subtitle)
	var _intro := _label("🪑 حالت میز: گوشی وسط میز می‌ماند و هرکس دکمهٔ «نه!»ی خودش را دارد. برای هر صندلی انسان یا ربات (با سختی دلخواه) انتخاب کن.", EKDesign.TYPE_BODY)
	EKDesign.apply_label(_intro, EKDesign.TYPE_BODY, null, true)
	box.add_child(_intro)

	var count_row := HBoxContainer.new()
	count_row.add_theme_constant_override("separation", 14)
	count_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var count_label := _label("تعداد بازیکن:", 26, true)
	count_row.add_child(count_label)
	_count_option = OptionButton.new()
	_count_option.custom_minimum_size = Vector2(150, EKDesign.TOUCH_MIN)
	EKDesign.apply_selector(_count_option, _font_bold, EKDesign.TYPE_HEADING)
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

	var start := _big_button("🎮 شروع بازی", C_RED)
	start.custom_minimum_size = Vector2(0, EKDesign.TOUCH_PRIMARY)
	EKDesign.apply_button(start, EKDesign.ButtonKind.PRIMARY, _font_bold, 32)
	start.pressed.connect(func() -> void:
		_click()
		_start_from_menu())
	box.add_child(start)

	var settings_btn := _big_button("⚙️ تنظیمات", C_SURFACE_2)
	settings_btn.custom_minimum_size = Vector2(0, 72)
	EKDesign.apply_button(settings_btn, EKDesign.ButtonKind.SECONDARY, _font_bold)
	settings_btn.pressed.connect(_open_settings)
	box.add_child(settings_btn)

	var how := PanelContainer.new()
	how.mouse_filter = Control.MOUSE_FILTER_IGNORE # drag scrolls help
	how.add_theme_stylebox_override("panel", EKDesign.panel())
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

هیچ پنجرهٔ «من بازیکن فلان هستم»ی نیست؛ فقط بنر کوتاه «نوبت …» می‌آید و دست هرکس تا وقتی شست خودش روی نوار سمت چپ وسط صفحه نباشد مخفی می‌ماند. کشیدن کارت از دستهٔ وسط به شست نیاز ندارد.
🪑 حالت میز: گوشی وسط میز می‌ماند؛ اول کارت پروفایل هرکس را بکشید و هرجای میز که نشسته بگذارید — ترتیب نوبت از روی جای کارت‌ها دور میز حساب می‌شود و مسیر مینیمال دور میز همه را وصل می‌کند و بخش روشن، رسیدن نوبت را نشان می‌دهد. هرکس دکمهٔ «نه!»ی خودش را روی کارت پروفایلش دارد و دکمه‌ها همیشه فعال به نظر می‌رسند تا معلوم نشود چه کسی «نه» دارد؛ پنجرهٔ واکنش بعد از هر کارت با زمان ثابت می‌آید و زود بسته نمی‌شود. برای دیدن دست یا انتخاب خصوصی، بازیکن گوشی را برمی‌دارد؛ هیچ مرحلهٔ «بذار وسط»ی در کار نیست و گربهٔ انفجاری همان‌جا روی صفحه نشان داده و خنثی می‌شود، فقط جای برگرداندنش مخفی می‌ماند.
🃏 دست بادبزنی: انگشتت را روی کارت‌ها بلغزان تا هرکدام بزرگ شود (فقط نگاه می‌کنی، چیزی نمی‌چسبد)؛ روی یک کارت نگه دار تا برداشته شود، بعد بکشش روی دورریز تا بازی شود یا در دست جابه‌جایش کن و همان‌جا رها کن تا سر جایش بماند. برای کشیدن، کارت روی دسته را به سمت دستت بکش و رها کن؛ اگر کم بکشی برمی‌گردد سر جایش و کارت کشیده نمی‌شود (ضربهٔ کوتاه روی دسته هم می‌کشد).
👁 Peek: در بازی چندانسانی دست فقط وقتی باز است که یک شستت نوار رنگی سمت چپ وسط صفحه را نگه داشته باشد؛ با دست دیگر کارت‌ها را ببین و بازی کن. اگر کارتی را بیرون کشیده باشی و شست را رها کنی، فقط همان کارت دیده می‌ماند و بقیهٔ دست مخفی می‌شود؛ کارت را برگردانی آن هم مخفی می‌شود.
💣 وقتی گربهٔ انفجاری بکشی، بمب بزرگ می‌آید و بعد از آماده‌شدنت فقط ۷ ثانیه فرصت داری کارت «خنثی‌ساز» را خودت بکشی روی دورریز؛ دیر برسی با همان خنثی در دست منفجر می‌شوی! ربات‌ها هم تأخیر واکنش دارند و گاهی نمی‌رسند.
🎲 کنار دسته «شانس گربه» همیشه معلوم است و بعد از هر انفجار خلاصهٔ آنچه مانده ۵ ثانیه نشان داده می‌شود.
🔇 صدای کلیک پیش‌فرض خاموش است؛ از ⚙️ تنظیمات می‌توانی روشنش کنی."""


func _rebuild_slots() -> void:
	_clear_box(_slots_box)
	_slot_avatar_views.clear()
	var count: int = _count_option.get_selected_id()
	for i in count:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		# v1.31: tap avatar to cycle five characters (duplicates allowed).
		var av_btn := Button.new()
		av_btn.custom_minimum_size = Vector2(92, 92)
		EKDesign.apply_button(av_btn, EKDesign.ButtonKind.GHOST, _font_bold)
		av_btn.tooltip_text = "انتخاب آواتار — نگه دار"
		var av := EKCatAvatar.new(_slot_avatars[i] % EKCatAvatar.AVATAR_COUNT, Vector2(84, 84))
		av.position = Vector2(4, 4)
		av.mouse_filter = Control.MOUSE_FILTER_IGNORE
		av_btn.add_child(av)
		_slot_avatar_views.append(av)
		var av_idx := i
		# v1.20: tap cycles, LONG-PRESS opens the character picker.
		av_btn.gui_input.connect(_on_slot_avatar_input.bind(av_idx))
		row.add_child(av_btn)
		var name_edit := LineEdit.new()
		name_edit.text = _slot_names[i]
		name_edit.custom_minimum_size = Vector2(170, EKDesign.TOUCH_MIN)
		EKDesign.apply_selector(name_edit, _font_bold, 24)
		name_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
		var idx := i
		name_edit.text_changed.connect(func(t: String) -> void:
			_slot_names[idx] = t)
		row.add_child(name_edit)
		# v1.13: every seat freely human or bot (difficulty) —
		# table mode is the only mode, bots included.
		var kind := OptionButton.new()
		kind.custom_minimum_size = Vector2(260, EKDesign.TOUCH_MIN)
		kind.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		EKDesign.apply_selector(kind, _font_bold, 23)
		for k in KIND_LABELS.size():
			kind.add_item(KIND_LABELS[k], k)
		kind.selected = _slot_kinds[i]
		kind.item_selected.connect(func(sel: int) -> void:
			_slot_kinds[idx] = kind.get_item_id(sel))
		row.add_child(kind)
		_slots_box.add_child(row)


func _on_slot_avatar_input(event: InputEvent, idx: int) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			_long_press = {"idx": idx, "pos": mb.position, "fired": false,
				"msec": Time.get_ticks_msec()}
			var token := Time.get_ticks_msec()
			_long_press["token"] = token
			get_tree().create_timer(0.45).timeout.connect(func() -> void:
				if int(_long_press.get("token", -1)) == token \
						and not bool(_long_press.get("fired", true)):
					_long_press["fired"] = true
					_open_avatar_picker(idx))
		else:
			if not _long_press.is_empty() and int(_long_press.get("idx", -1)) == idx:
				var was_long := bool(_long_press.get("fired", false))
				_long_press = {}
				if not was_long:
					_click()
					_pick_avatar(idx, (_slot_avatars[idx] + 1) % EKCatAvatar.AVATAR_COUNT, false)
	elif event is InputEventMouseMotion and not _long_press.is_empty():
		if (event as InputEventMouseMotion).position.distance_to(
				_long_press.get("pos", Vector2.ZERO)) > 16.0:
			_long_press = {} # scrolling the menu, not a long-press


func _pick_avatar(idx: int, avatar: int, close_picker := true) -> void:
	_slot_avatars[idx] = EKCharacters.migrate(avatar) # v1.31 old 5..9 fold in
	if idx >= 0 and idx < _slot_avatar_views.size() \
			and is_instance_valid(_slot_avatar_views[idx]):
		(_slot_avatar_views[idx] as EKCatAvatar).set_state(
			_slot_avatars[idx], EKTableLayout.color_for(idx), false)
	if close_picker and _avatar_picker_overlay != null:
		_avatar_picker_overlay.visible = false
		_drive()


func _open_avatar_picker(idx: int) -> void:
	_click()
	_clear_box(_avatar_picker_box)
	_avatar_picker_box.add_theme_constant_override("separation", 14)
	_avatar_picker_box.add_child(_label(
		"آواتار %s" % _slot_names[idx], 30, true))
	# v1.31: five approved characters, full portrait each, one row.
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	for ci in EKCharacters.COUNT:
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 2)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(116, 156)
		btn.focus_mode = Control.FOCUS_NONE
		var selected := ci == EKCharacters.migrate(_slot_avatars[idx])
		for state_name in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.anti_aliasing = true
			sb.bg_color = Color(EKCharacters.disc_color(ci), 0.92)
			sb.set_corner_radius_all(16)
			sb.set_border_width_all(4 if selected else 2)
			sb.border_color = C_GOLD if selected else Color(0.55, 0.42, 0.22, 0.9)
			EKShadow.apply(sb, 0.35, 1.1)
			btn.add_theme_stylebox_override(state_name, sb)
		var portrait := TextureRect.new()
		portrait.texture = EKCharacters.portrait_texture(ci)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		portrait.set_anchors_preset(Control.PRESET_FULL_RECT)
		portrait.offset_left = 4
		portrait.offset_top = 4
		portrait.offset_right = -4
		portrait.offset_bottom = -4
		portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(portrait)
		var pick := ci
		btn.pressed.connect(func() -> void:
			_click()
			_pick_avatar(idx, pick))
		cell.add_child(btn)
		cell.add_child(_label(AVATAR_NAMES[ci], 19, true))
		row.add_child(cell)
	_avatar_picker_box.add_child(row)
	var cancel := _big_button("بستن", C_SURFACE_2)
	cancel.pressed.connect(func() -> void:
		_avatar_picker_overlay.visible = false
		_drive())
	_avatar_picker_box.add_child(cancel)
	_avatar_picker_overlay.visible = true


func _avatar_for(pid: int) -> int:
	if pid >= 0 and pid < configs.size():
		return EKCharacters.migrate(int(configs[pid].get("avatar", pid)))
	return EKCharacters.migrate(pid)


func _menu_configs() -> Array:
	var count: int = _count_option.get_selected_id()
	var out: Array = []
	for i in count:
		var kv: Dictionary = KIND_VALUES[_slot_kinds[i]]
		var nm := _slot_names[i].strip_edges()
		if nm == "":
			nm = "بازیکن " + fa_num(i + 1)
		out.append({"kind": kv["kind"], "difficulty": kv["difficulty"],
			"name": nm, "avatar": EKCharacters.migrate(_slot_avatars[i])})
	return out


func _start_from_menu() -> void:
	# v1.26 (Hosein): every seat selection is respected EXACTLY.
	# All-AI is a valid spectator game; seat 1 is never forced
	# human (that opened its hand and stalled the bots' game).
	_show_seating(_menu_configs())


func _table_demo_configs() -> Array:
	return [
		{"kind": "human", "difficulty": "", "name": "حسین"},
		{"kind": "human", "difficulty": "", "name": "سارا"},
		{"kind": "human", "difficulty": "", "name": "علی"},
		{"kind": "human", "difficulty": "", "name": "مریم"},
	]


func _build_game() -> void:
	_game_panel = MarginContainer.new()
	_full_rect(_game_panel)
	for side in ["left", "right"]:
		_game_panel.add_theme_constant_override("margin_" + side, 18)
	_game_panel.add_theme_constant_override("margin_top", 24) # v1.35 safe area
	# v1.7: action buttons clear of the bottom edge (grip safety).
	# v1.22: slightly tighter margins/separation so the larger
	# fan cards and centre piles fit without overlapping the log.
	_game_panel.add_theme_constant_override("margin_bottom", 42)
	add_child(_game_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1) # v1.35 room for hand
	_game_panel.add_child(box)

	var top := HBoxContainer.new()
	var menu_btn := _big_button("🏠 منو", C_SURFACE_2)
	menu_btn.custom_minimum_size = Vector2(140, 50)
	menu_btn.name = "guarded_menu"
	_guard_button(menu_btn, "منو", func() -> void:
		_click()
		_show_menu())
	top.add_child(menu_btn)
	var title := _label("🐱 Exploding Cats", 28, true)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var gear := _big_button("⚙️", C_SURFACE_2)
	gear.custom_minimum_size = Vector2(72, 50)
	gear.name = "guarded_settings"
	_guard_button(gear, "تنظیمات", _open_settings)
	top.add_child(gear)
	box.add_child(top)

	_players_row = HBoxContainer.new()
	_players_row.add_theme_constant_override("separation", 8)
	_players_row.alignment = BoxContainer.ALIGNMENT_CENTER
	# Phase 3: header avatar removed; reserve its height so the
	# gauge below never covers nameplates/count ribbons.
	_players_row.custom_minimum_size = Vector2(0, 144) # v1.38 larger profiles
	box.add_child(_players_row)

	_status_label = _label("", 23, true)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_status_label)

	# v1.34 tall screens: extra height is shared between the
	# piles block and the hand instead of one empty void.
	var tall_spacer_a := Control.new()
	tall_spacer_a.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tall_spacer_a.size_flags_stretch_ratio = 0.25
	tall_spacer_a.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(tall_spacer_a)
	_piles_row = HBoxContainer.new()
	_piles_row.add_theme_constant_override("separation", 18) # v1.11 small gap
	_piles_row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_piles_row)

	# One-line last-event strip (was a big log box eating the table).
	_log_label = _label("", 19, false, HORIZONTAL_ALIGNMENT_CENTER)
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_label.custom_minimum_size = Vector2(0, 0)
	box.add_child(_log_label)

	var tall_spacer_b := Control.new()
	tall_spacer_b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tall_spacer_b.size_flags_stretch_ratio = 0.25
	tall_spacer_b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(tall_spacer_b)
	_hand_title = _label("", 22, true)
	box.add_child(_hand_title)
	_hand_box = Control.new()
	_hand_box.custom_minimum_size = Vector2(0, 200)
	_hand_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hand_box.size_flags_stretch_ratio = 3.0
	_hand_box.clip_contents = false
	_hand_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand_box.resized.connect(_layout_fan)
	box.add_child(_hand_box)

	_desc_label = _label("", 20, false, HORIZONTAL_ALIGNMENT_RIGHT)
	_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_label.custom_minimum_size = Vector2(0, 0)
	box.add_child(_desc_label)
	# v1.34 (Hosein screenshot): when the hand hides (peek closed /
	# cover / Nope), the expanding hand box vanished and the play
	# button floated mid-screen over the thumb zone. This spacer
	# takes the hand's expanding slot exactly when it is hidden,
	# so the actions row always stays pinned to the bottom.
	_hand_spacer = Control.new()
	_hand_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hand_spacer.size_flags_stretch_ratio = 3.0
	_hand_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hand_spacer.visible = false
	box.add_child(_hand_spacer)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	_play_button = _big_button("بازی کن", C_TEAL)
	_play_button.custom_minimum_size = Vector2(0, 78) # v1.34 larger target
	_play_button.add_theme_font_size_override("font_size", 30)
	_play_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_play_button.pressed.connect(_on_play_button)
	actions.add_child(_play_button)
	# v1.4: no big «کارت بکش» button — drawing is pulling the top card
	# off the deck toward your own hand (short tap on the deck works too).
	_draw_button = null
	_draw_hint = _label("🃏 برای کشیدن، کارت روی دسته را\nبه سمت دستت بکش 👇", 19, true)
	_draw_hint.custom_minimum_size = Vector2(300, 0)
	actions.add_child(_draw_hint)
	box.add_child(actions)

	# Favor give-card banner: sits above the hand, does not block card taps.
	_give_banner = PanelContainer.new()
	_give_banner.add_theme_stylebox_override("panel",
		_panel_style(Color(0.20, 0.13, 0.07, 0.96)))
	_give_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_give_banner.offset_left = -320
	_give_banner.offset_right = 320
	_give_banner.offset_top = 300
	_give_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_give_banner.z_index = 300
	_give_banner.z_as_relative = false
	_give_label = _label("", 24, true)
	_give_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_give_banner.add_child(_give_label)
	_give_banner.visible = false
	add_child(_give_banner)


# ------------------------------------------------- seating + table mode

## v1.15 centre-table still life: deck (left) + discard (right)
## ALWAYS visible at the table centre — seating, table stage and
## game — with the ring kitten gauge floating in the gap above
## them. `live` values come from the engine when a game exists;
## before that it shows the fresh-game state (full deck, empty
## discard, starting chance) so the seating screen is never empty.
var _seating_piles: Control
var _table_piles: Control

func _make_center_piles(pile_size: Vector2) -> Control:
	# v1.29 Phase 2A: both centre piles are EKPileView — honest
	# count-true height, squared deck, real discard previous
	# cards, one shadow, same perspective on every screen
	# (no per-screen pile rotation any more).
	var probe := EKPileView.new(EKPileView.Kind.DECK, pile_size)
	var fp := probe.footprint_size()
	probe.free()
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.custom_minimum_size = Vector2(fp.x * 2.0 + 18.0, fp.y + 48.0)
	root.size = root.custom_minimum_size
	root.set_meta("pile_size", pile_size)
	var deck := EKPileView.new(EKPileView.Kind.DECK, pile_size)
	deck.name = "deck"
	deck.position = Vector2(0, 14)
	root.add_child(deck)
	var discard := EKPileView.new(EKPileView.Kind.DISCARD, pile_size)
	discard.name = "discard"
	discard.position = Vector2(fp.x + 18.0, 14)
	root.add_child(discard)
	# v1.38: small modern bomb above the gap, clear of both cards;
	# no dotted connector (Hosein).
	var gauge := EKKittenGauge.new(Vector2(124, 190)) # v1.39 mechanical bomb
	gauge.name = "gauge"
	gauge.show_caption = false
	gauge.position = Vector2(fp.x + 9.0 - 62.0, -171)
	gauge.z_index = 5
	root.add_child(gauge)
	var deck_cap := _label("", 20, true)
	deck_cap.name = "deck_cap"
	deck_cap.position = Vector2(0, fp.y + 18.0)
	deck_cap.size = Vector2(fp.x, 26)
	deck_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(deck_cap)
	var disc_cap := _label("", 20, true)
	disc_cap.name = "disc_cap"
	disc_cap.position = Vector2(fp.x + 18.0, fp.y + 18.0)
	disc_cap.size = Vector2(fp.x, 26)
	disc_cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(disc_cap)
	_refresh_center_piles(root)
	return root


## v1.29 Phase 2A: the discard's previous cards are the REAL
## cards below the top (oldest first, at most four), taken
## straight from the pile. The deck needs no identities at all:
## EKPileView renders its squared stock from the count alone.
func _discard_previous_dicts(discard: Array) -> Array:
	var prev: Array = []
	var from := maxi(0, discard.size() - 1 - EKPileView.MAX_PREVIOUS)
	for i in range(from, discard.size() - 1):
		prev.append(discard[i])
	return prev


func _refresh_center_piles(root: Control) -> void:
	if root == null or not is_instance_valid(root):
		return
	var deck_n := 0
	var disc_n := 0
	var top := {}
	var pct := 0
	if engine != null:
		deck_n = engine.state.draw_pile.size()
		disc_n = engine.state.discard_pile.size()
		if disc_n > 0:
			var c = engine.state.discard_pile[disc_n - 1]
			top = {"id": c.id, "name": c.card_name, "variant": c.variant}
		pct = int(_kitten_chance()["percent"])
	else:
		# Fresh game preview for the seating screen.
		var n := maxi(2, configs.size())
		deck_n = 45 - 8 * n + (n - 1) + mini(6 - n, 2)
		pct = int(round(100.0 * float(n - 1) / float(maxi(1, deck_n))))
	var deck := root.get_node_or_null("deck") as EKPileView
	if deck != null:
		deck.set_pile(deck_n)
	var discard := root.get_node_or_null("discard") as EKPileView
	if discard != null:
		var prev: Array = []
		if engine != null and disc_n > 1:
			var from := maxi(0, disc_n - 1 - EKPileView.MAX_PREVIOUS)
			for i in range(from, disc_n - 1):
				var pc = engine.state.discard_pile[i]
				prev.append({"id": pc.id, "name": pc.card_name,
					"variant": pc.variant})
		discard.set_pile(disc_n, top, prev)
	var gauge := root.get_node_or_null("gauge") as EKKittenGauge
	if gauge != null:
		gauge.set_percent(pct, "%d%%" % pct)
	var deck_cap := root.get_node_or_null("deck_cap") as Label
	if deck_cap != null:
		deck_cap.text = "دسته · %s" % fa_num(deck_n)
	var disc_cap := root.get_node_or_null("disc_cap") as Label
	if disc_cap != null:
		disc_cap.text = "دورریز" if disc_n == 0 \
			else "دورریز · %s" % fa_num(disc_n)



func _build_seating_panel() -> void:
	_seating_panel = Control.new()
	_full_rect(_seating_panel)
	add_child(_seating_panel)
	_seating_panel.visible = false


func _build_table_panel() -> void:
	_table_panel = Control.new()
	_full_rect(_table_panel)
	add_child(_table_panel)
	_table_panel.visible = false


## Pre-game seating (v1.3): profile cards are freely draggable to any
## spot around the table; turn order follows the clockwise angle of the
## cards around the table centre, with a live arrow preview while
## dragging. Confirm starts the game in that order.
func _default_seat_positions(count: int) -> Dictionary:
	var out := {}
	var seats := EKTableLayout.seats(count)
	for i in seats.size():
		out[i] = seats[i]["anchor"]
	return out


func _show_seating(cfgs: Array) -> void:
	configs = cfgs.duplicate(true)
	game_mode = "table"
	_seat_positions = _default_seat_positions(configs.size())
	seat_order = EKTableLayout.order_from_positions(_seat_positions)
	_seat_selected = -1
	_edit_layout = false
	_menu_panel.visible = false
	_game_panel.visible = false
	_table_panel.visible = false
	_seating_panel.visible = true
	_rebuild_seating()


## Move a seat card to a normalized centre position; recomputes the
## clockwise turn order live. Used by dragging and by the smoke test.
func _move_seat_to(pid: int, pos: Vector2) -> void:
	_seat_positions[pid] = Vector2(clampf(pos.x, 0.10, 0.90),
		clampf(pos.y, 0.07, 0.93))
	seat_order = EKTableLayout.order_from_positions(_seat_positions)


func _rebuild_seating() -> void:
	for child in _seating_panel.get_children():
		_seating_panel.remove_child(child)
		child.queue_free()
	# v1.16: party wood background shows through.
	pass
	_seating_arrow = EKTurnArrow.new()
	_seating_panel.add_child(_seating_arrow)
	# v1.15 minimal: no title/hint block fighting the top seat;
	# the path, piles and order line explain the screen.
	_seating_order_label = _label("", 21, true)
	_seating_order_label.set_anchors_preset(Control.PRESET_CENTER)
	_seating_order_label.offset_left = -330
	_seating_order_label.offset_right = 330
	_seating_order_label.offset_top = 172
	_seating_order_label.offset_bottom = 212
	_seating_panel.add_child(_seating_order_label)
	var confirm := _big_button("✅ همین‌طور شروع کن", C_TEAL)
	confirm.set_anchors_preset(Control.PRESET_CENTER)
	confirm.offset_left = -190
	confirm.offset_right = 190
	confirm.offset_top = 204
	confirm.offset_bottom = 280
	confirm.pressed.connect(func() -> void:
		_click()
		_seating_panel.visible = false
		start_game(configs, 0, PENDING_WINDOW_MS, "table", seat_order))
	_seating_panel.add_child(confirm)
	var back := _big_button("🏠 برگشت", C_SURFACE_2)
	back.set_anchors_preset(Control.PRESET_CENTER)
	back.offset_left = -120
	back.offset_right = 120
	back.offset_top = 290
	back.offset_bottom = 348
	back.pressed.connect(func() -> void:
		_click()
		_show_menu())
	_seating_panel.add_child(back)
	# v1.15: centre piles + ring gauge always on the table, even
	# while seating (the screen used to be an empty void).
	_seating_piles = _make_center_piles(SEATING_PILE_SIZE)
	_seating_piles.set_anchors_preset(Control.PRESET_CENTER)
	_seating_piles.offset_left = -196
	_seating_piles.offset_right = 196
	_seating_piles.offset_top = -166
	_seating_piles.offset_bottom = 181
	_seating_panel.add_child(_seating_piles)
	var view_size := get_viewport_rect().size
	if view_size.x < 100.0:
		view_size = Vector2(720, 1280)
	for pid in configs.size():
		var card := _make_profile_card(pid, EKTableLayout.seat_of(seat_order, pid), false)
		_place_seat_card(card, pid, view_size, PROFILE_SIZE)
		card.gui_input.connect(_on_seat_card_input.bind(pid, card, false))
		_seating_panel.add_child(card)
	_update_seating_preview()


## Live preview while dragging seats: arrow from the first player in
## the current clockwise order to the next, plus the order as names.
func _update_seating_preview() -> void:
	if _seating_arrow == null or not is_instance_valid(_seating_arrow):
		return
	var view_size := get_viewport_rect().size
	if view_size.x < 100.0:
		view_size = Vector2(720, 1280)
	if seat_order.size() >= 2:
		# v1.15: minimal closed path through every seat; lit
		# segment = first -> second in the current order.
		var pts: Array = []
		for pid in seat_order:
			var a: Vector2 = _seat_positions[int(pid)]
			pts.append(Vector2(a.x * view_size.x, a.y * view_size.y))
		_seating_arrow.set_path(pts, 0, 1)
		_seating_arrow.visible = true
	_refresh_center_piles(_seating_piles)
	if _seating_order_label != null and is_instance_valid(_seating_order_label):
		var names: Array[String] = []
		for pid in seat_order:
			names.append(String(configs[int(pid)].get("name", "بازیکن")))
		_seating_order_label.text = "ترتیب نوبت: " + " ← ".join(names)


## Dragging a profile card (seating screen, or table edit-layout mode).
## The card follows the finger; order/arrow update live; on release it
## settles with a soft scale tween. In-game edit only moves the visual
## card — the engine's play order was fixed at game start.
func _on_seat_card_input(event: InputEvent, pid: int, card: Control,
		in_game: bool) -> void:
	# Emulated-mouse finger only; other fingers arrive via the v1.8
	# touch router and must not be hijacked by this pointer.
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_seat_press(mb.global_position, pid, card, in_game, MOUSE_OWNER)
		else:
			_seat_release(pid, card, in_game, MOUSE_OWNER)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_seat_motion(mm.global_position, pid, card, in_game, MOUSE_OWNER)


func _seat_press(pos: Vector2, pid: int, card: Control, in_game: bool,
		owner: int) -> void:
	if in_game and not _edit_layout:
		return
	if not _seat_drag.is_empty():
		return # one seat card at a time; extra fingers cannot hijack
	_seat_drag = {"pid": pid, "in_game": in_game, "owner": owner,
		"grab": pos - (card.position + card.size * 0.5)}
	card.z_index = 300
	card.scale = Vector2(1.07, 1.07)


func _seat_motion(pos: Vector2, pid: int, card: Control, in_game: bool,
		owner: int) -> void:
	if _seat_drag.is_empty() or int(_seat_drag["pid"]) != pid \
			or int(_seat_drag.get("owner", MOUSE_OWNER)) != owner:
		return
	var view_size := get_viewport_rect().size
	if view_size.x < 100.0:
		view_size = Vector2(720, 1280)
	var centre_px: Vector2 = pos - _seat_drag["grab"]
	var norm := Vector2(centre_px.x / view_size.x,
		centre_px.y / view_size.y)
	_move_seat_to(pid, norm)
	_place_seat_card(card, pid, view_size, card.size)
	if in_game:
		_update_table_arrow()
	else:
		_update_seating_preview()


func _seat_release(pid: int, card: Control, in_game: bool,
		owner: int) -> void:
	if _seat_drag.is_empty() or int(_seat_drag["pid"]) != pid \
			or int(_seat_drag.get("owner", MOUSE_OWNER)) != owner:
		return
	_seat_drag = {}
	if card != null and is_instance_valid(card):
		card.z_index = 0
		var tween := create_tween().bind_node(card)
		tween.tween_property(card, "scale", Vector2.ONE, 0.18) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_click()
	if not in_game:
		_rebuild_seating() # refresh order badges/rotation


func _on_seat_tapped(seat_idx: int) -> void:
	# Legacy tap-to-swap kept for compatibility; seating is drag-based.
	_click()
	if _seat_selected < 0:
		_seat_selected = seat_idx
	elif _seat_selected == seat_idx:
		_seat_selected = -1
	else:
		seat_order = EKTableLayout.swap_seats(seat_order,
			_seat_selected, seat_idx)
		_seat_selected = -1
	_rebuild_seating()


## Profile card: colour/avatar identity, name, and (in game) hand count,
## owed turns and the player's own Nope button. Current player is shown
## by highlight + the turn arrow, never by repeated text.
## Returns a Control of the given size, centred on its position, rotated
## toward the seat. Meta: "panel", "info" (Label), "nope" (Button).
func _make_profile_card(pid: int, seat_idx: int, in_game: bool) -> Control:
	# v1.16 official style: name above a large funny circular cat
	# avatar, red card-count ribbon below, red NOPE pill.
	var root := Control.new()
	root.custom_minimum_size = PROFILE_SIZE
	root.size = PROFILE_SIZE
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	_full_rect(panel)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0, 0, 0, 0)
	psb.set_corner_radius_all(28)
	panel.add_theme_stylebox_override("panel", psb)
	root.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(box)
	var is_bot := String(configs[pid].get("kind", "")) != "human"
	var name_label := _label("%s%s" % [String(configs[pid].get("name", "بازیکن")), " 🤖" if is_bot else ""], 30, true)
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_nameplate(name_label))
	var avatar := EKCatAvatar.new(_avatar_for(pid), Vector2(142, 142)) # v1.38 larger
	avatar.name = "avatar"
	avatar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	avatar.set_state(_avatar_for(pid), EKTableLayout.color_for(pid), false)
	box.add_child(avatar)
	var info := _label("", 23, true)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Red ribbon look via label background is not available; the
	# ribbon is drawn by a PanelContainer behind the count text.
	var ribbon := PanelContainer.new()
	ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ribbon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var rsb := StyleBoxFlat.new()
	rsb.anti_aliasing = true
	rsb.bg_color = Color(0.44, 0.095, 0.095)
	rsb.set_corner_radius_all(10)
	rsb.border_width_left = 2
	rsb.border_width_right = 2
	rsb.border_width_top = 2
	rsb.border_width_bottom = 4
	rsb.border_color = Color(0.85, 0.68, 0.38, 0.95)
	EKShadow.apply(rsb, 0.28, 1.15) # v1.30 unified light
	rsb.content_margin_left = 18
	rsb.content_margin_right = 18
	rsb.content_margin_top = 2
	rsb.content_margin_bottom = 2
	ribbon.add_theme_stylebox_override("panel", rsb)
	ribbon.add_child(info)
	box.add_child(ribbon)
	if in_game:
		var nope := _big_button("🚫 نه!", Color(0.55, 0.10, 0.10))
		nope.custom_minimum_size = Vector2(156, 62)
		nope.add_theme_font_size_override("font_size", 28)
		for state_name in ["normal", "hover", "pressed", "disabled"]:
			var nsb := nope.get_theme_stylebox(state_name).duplicate() as StyleBoxFlat
			nsb.set_corner_radius_all(32)
			nope.add_theme_stylebox_override(state_name, nsb)
		nope.mouse_filter = Control.MOUSE_FILTER_IGNORE if _edit_layout else Control.MOUSE_FILTER_STOP
		nope.pressed.connect(func() -> void: press_nope_button(pid))
		var centre_row := CenterContainer.new()
		centre_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		centre_row.add_child(nope)
		box.add_child(centre_row)
		root.set_meta("nope", nope)
	else:
		info.text = "✋ بکش"
	root.set_meta("panel", panel)
	root.set_meta("info", info)
	root.set_meta("name_label", name_label)
	root.set_meta("avatar", avatar)
	root.set_meta("seat_pid", pid)
	root.set_meta("seat_in_game", in_game)
	return root

func _place_seat_card(card: Control, pid: int,
		view_size: Vector2, card_size: Vector2) -> void:
	card.size = card_size
	card.pivot_offset = card_size * 0.5
	var pos: Vector2 = _seat_positions.get(pid, Vector2(0.5, 0.5))
	card.position = Vector2(pos.x * view_size.x, pos.y * view_size.y) \
		- card_size * 0.5
	# v1.34: never let a profile slide off-screen (bottom seat was cut).
	card.position.x = clampf(card.position.x, 4.0,
		maxf(4.0, view_size.x - card_size.x - 4.0))
	card.position.y = clampf(card.position.y, 4.0,
		maxf(4.0, view_size.y - card_size.y - 4.0))
	card.rotation_degrees = 0.0 # v1.18: labels upright/readable at every seat


func _place_at_seat(card: Control, seat: Dictionary,
		view_size: Vector2, card_size: Vector2) -> void:
	card.size = card_size
	card.pivot_offset = card_size * 0.5
	var anchor: Vector2 = seat["anchor"]
	card.position = Vector2(anchor.x * view_size.x, anchor.y * view_size.y) \
		- card_size * 0.5
	card.rotation_degrees = 0.0 # v1.18: upright labels


## Rebuild the public table view: profile cards at seats, centre status,
## direction arrow + next player, reaction bar while a card is pending.
func _rebuild_table() -> void:
	if engine == null:
		return
	for child in _table_panel.get_children():
		_table_panel.remove_child(child)
		child.queue_free()
	_profile_widgets.clear()
	# v1.16: party wood background shows through.
	pass
	_table_arrow = EKTurnArrow.new()
	_table_panel.add_child(_table_arrow)
	var view_size := get_viewport_rect().size
	if view_size.x < 100.0:
		view_size = Vector2(720, 1280)
	var centre := VBoxContainer.new()
	centre.set_anchors_preset(Control.PRESET_CENTER)
	centre.offset_left = -212
	centre.offset_right = 212
	# v1.38: with the duplicate centre card gone, 2-3 player
	# tables centre the piles+bar in the free space; 4-5 player
	# tables keep piles at their old height so they do not sink
	# into the side-seat profiles.
	if configs.size() >= 4:
		centre.offset_top = -253
		centre.offset_bottom = 119
		centre.alignment = BoxContainer.ALIGNMENT_BEGIN
	else:
		centre.offset_top = -300
		centre.offset_bottom = 372
		centre.alignment = BoxContainer.ALIGNMENT_CENTER
	centre.add_theme_constant_override("separation", 10)
	_table_panel.add_child(centre)
	# v1.15: deck + discard + ring gauge always at table centre.
	_table_piles = _make_center_piles(TABLE_PILE_SIZE)
	var piles_centre := CenterContainer.new()
	piles_centre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	piles_centre.add_child(_table_piles)
	centre.add_child(piles_centre)
	# v1.38: no duplicate pending centre card and no reserved
	# slot for it — the played card is already on the discard.
	_table_center_label = _label("", 25, true)
	_table_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	centre.add_child(_table_center_label)
	_table_bar = ProgressBar.new()
	_table_bar.custom_minimum_size = Vector2(0, 28)
	_table_bar.show_percentage = false
	_table_bar.z_index = 60 # v1.38 reaction bar never hides behind seats
	_table_bar.z_as_relative = false
	_style_bar(_table_bar)
	centre.add_child(_table_bar)
	_table_countdown_label = _label("", 38, true)
	centre.add_child(_table_countdown_label)
	# v1.18 (Hosein): home/settings sit in the screen corners,
	# OUTSIDE the oval table, small and unobtrusive. Layout moved
	# into settings — no standalone button on the table.
	var menu_btn := _big_button("🏠", C_SURFACE_2)
	menu_btn.set_anchors_preset(Control.PRESET_TOP_LEFT)
	menu_btn.offset_left = 14
	menu_btn.offset_right = 86
	menu_btn.offset_top = 14
	menu_btn.offset_bottom = 86
	menu_btn.modulate = Color(1, 1, 1, 0.88)
	menu_btn.name = "guarded_menu"
	_guard_button(menu_btn, "منو", func() -> void:
		_click()
		_show_menu())
	_table_panel.add_child(menu_btn)
	var gear := _big_button("⚙️", C_SURFACE_2)
	gear.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	gear.offset_left = -86
	gear.offset_right = -14
	gear.offset_top = 14
	gear.offset_bottom = 86
	gear.modulate = Color(1, 1, 1, 0.88)
	gear.name = "guarded_settings"
	_guard_button(gear, "تنظیمات", _open_settings)
	_table_panel.add_child(gear)
	if _edit_layout:
		var edit_hint := _label("کارت‌ها را بکش و جابه‌جا کن ✋", 22, true)
		edit_hint.set_anchors_preset(Control.PRESET_CENTER)
		edit_hint.offset_left = -260
		edit_hint.offset_right = 260
		edit_hint.offset_top = 96
		edit_hint.offset_bottom = 136
		_table_panel.add_child(edit_hint)
	if _seat_positions.size() != configs.size():
		_seat_positions = _default_seat_positions(configs.size())
	for pid in configs.size():
		var card := _make_profile_card(pid,
			EKTableLayout.seat_of(seat_order, pid), true)
		_place_seat_card(card, pid, view_size, PROFILE_SIZE)
		card.gui_input.connect(_on_seat_card_input.bind(pid, card, true))
		_table_panel.add_child(card)
		_profile_widgets[pid] = {"root": card,
			"panel": card.get_meta("panel"), "info": card.get_meta("info"),
			"nope": card.get_meta("nope"),
			"name_label": card.get_meta("name_label"),
			"avatar": card.get_meta("avatar")}
	_refresh_table()


func _refresh_table() -> void:
	if engine == null or not _table_panel.visible:
		return
	var st := engine.state
	var current := st.current_player_id()
	var nxt := st.next_player_id()
	for pid in _profile_widgets.keys():
		var w: Dictionary = _profile_widgets[pid]
		var player := st.player_by_id(pid)
		var lines: Array[String] = []
		lines.append("🃏 %s" % fa_num(player.hand_size()))
		if not player.is_alive:
			lines.append("💀 حذف شده")
		elif pid == current and st.phase == EKGameState.PHASE_PLAY \
				and engine.owed_turns() > 1:
			lines.append("⚔️×%s" % fa_num(engine.owed_turns()))
		(w["info"] as Label).text = " · ".join(lines)
		var color := C_SURFACE
		if not player.is_alive:
			color = Color(0.10, 0.10, 0.11, 0.96)
			(w["root"] as Control).modulate = Color(0.55, 0.55, 0.58)
		else:
			(w["root"] as Control).modulate = Color.WHITE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0, 0, 0, 0)
		sb.set_corner_radius_all(28)
		sb.set_border_width_all(0)
		if w.has("avatar") and is_instance_valid(w["avatar"]):
			(w["avatar"] as EKCatAvatar).set_state(_avatar_for(pid), C_GOLD if pid == current and player.is_alive else EKTableLayout.color_for(pid), pid == current and player.is_alive and st.phase == EKGameState.PHASE_PLAY, not player.is_alive, pid != current and player.is_alive)
		# v1.21 (Hosein): NO seat rectangle in any state/colour —
		# blue next-player and red steal-victim frames removed.
		# Turn = avatar gold halo; steal = draining bar only.
		sb.set_border_width_all(0)
		sb.shadow_size = 0
		(w["panel"] as PanelContainer).add_theme_stylebox_override("panel", sb)
		# Nope buttons always look identical/active — no possession leak.
		var nope: Button = w["nope"]
		nope.disabled = false
		nope.modulate = Color.WHITE
	if _table_center_label == null or not is_instance_valid(_table_center_label):
		return
	_refresh_center_piles(_table_piles)
	_update_table_arrow()
	if st.phase == EKGameState.PHASE_GAME_OVER:
		_table_center_label.text = "🏆 %s برنده شد!" % player_label(st.winner_id)
		_table_bar.visible = false
		_table_countdown_label.visible = false
	elif engine.pending_open():
		var p: Dictionary = st.pending
		# v1.38: pending card shown once, on the discard pile;
		# only the reaction bar remains in the centre.
		_table_center_label.text = "" # v1.9: bar only, no guide text
		_table_bar.visible = true
		_table_countdown_label.visible = false
		_table_bar.max_value = maxi(1, int(p["expires_at_ms"]) - int(p["started_at_ms"]))
		_table_bar.value = maxi(0, int(p["expires_at_ms"]) - engine.now_ms)
	else:
		_table_countdown_label.visible = false
		var acting := engine.acting_player_id()
		# v1.9: no guide text on the table stage. Steal victim is
		# shown by their highlighted profile + draining bar only.
		_table_center_label.text = ""
		_table_bar.visible = false # v1.27: Favor choice has no timer
		# v1.18 (Hosein): no «من X هستم» button/dialog at all — the
		# acting human's private view opens automatically (_drive_table);
		# banner + thumb zone identify them, hand stays thumb-gated.


## Animated chevrons from current to next player around the table
## centre (table mode). Direction follows the engine direction.
func _update_table_arrow() -> void:
	if _table_arrow == null or not is_instance_valid(_table_arrow) \
			or engine == null:
		return
	var view_size := get_viewport_rect().size
	if view_size.x < 100.0:
		view_size = Vector2(720, 1280)
	var centre := view_size * 0.5
	var current := engine.state.current_player_id()
	# v1.12 (Hosein): arrow starts at the PREVIOUS player and its
	# tip points at the player whose turn it is now («نوبت رسید به این»).
	var prev := engine.state.previous_player_id()
	if current < 0 or prev < 0 or current == prev \
			or engine.state.phase == EKGameState.PHASE_GAME_OVER:
		_table_arrow.visible = false
		return
	# v1.15: minimal closed path connecting ALL players; only the
	# prev -> current segment is lit («نوبت رسید به این»).
	var pts: Array = []
	var hi_from := -1
	var hi_to := -1
	for i in seat_order.size():
		var pid := int(seat_order[i])
		var a: Vector2 = _seat_positions.get(pid, Vector2(0.5, 0.5))
		pts.append(Vector2(a.x * view_size.x, a.y * view_size.y))
		if pid == prev:
			hi_from = i
		if pid == current:
			hi_to = i
	if pts.size() < 2:
		_table_arrow.visible = false
		return
	_table_arrow.set_path(pts, hi_from, hi_to)
	_table_arrow.visible = _table_panel.visible


## Same chevrons on the solo/pass screen: arc over the player panels
## from the current player's panel to the next player's panel.
func _update_game_arrow() -> void:
	# v1.20 (Hosein): no turn arrows in the game view — the gold
	# halo on the current player's top avatar says it all.
	if _game_arrow != null:
		_game_arrow.visible = false


## Private view of one player (table mode pickup): hand behind
## their thumb zone, brief turn banner, no blocking window.
func _enter_private_view(pid: int) -> void:
	if pid < 0 or not is_human(pid):
		return # v1.26: a bot hand is never opened on screen
	table_public = false
	_picked_up_for = pid
	viewer_id = pid
	_table_panel.visible = false
	if _table_bar != null:
		_table_bar.visible = false # no stale Nope bar in private view
	_game_panel.visible = true
	if human_count() > 1:
		_show_turn_banner(pid)
	_refresh()


## Private pickup: only the acting player sees their hand / private stage.
func _pick_up_phone(pid: int) -> void:
	_click()
	_enter_private_view(pid)
	_drive()


func _return_to_table() -> void:
	# v1.25 audit: no peek/drag/deck-pull may survive onto the
	# public table (stale peek is one missed guard from a leak).
	_close_peek()
	_drag = {}
	_browse_id = -1
	_deck_pull = {}
	_clear_pair_ghost()
	_clear_pull_card()
	table_public = true
	_picked_up_for = -1
	viewer_id = -1
	selected_ids.clear()
	_game_panel.visible = false
	if _game_arrow != null:
		_game_arrow.visible = false # v1.14: no duplicate arrow
	_table_panel.visible = true
	_rebuild_table()


## Per-player Nope press (table profiles + reaction overlay). The press
## animation is identical whether or not the player really holds a Nope;
## the legality check is secret and a bluff tap changes nothing.
## Returns true only if a real Nope was played (internal/tests).
func press_nope_button(pid: int) -> bool:
	# v1.26: only a human seat's own circle answers a tap. In an
	# all-bot spectator game taps on bot circles do nothing —
	# bots Nope through _schedule_bot_nopes, never via the screen.
	if pid < 0 or pid >= configs.size() or not is_human(pid):
		return false
	_nope_pulse_count += 1
	_click()
	var btn: Button = null
	if _profile_widgets.has(pid):
		btn = _profile_widgets[pid]["nope"]
	if btn != null and is_instance_valid(btn):
		btn.pivot_offset = btn.size * 0.5
		var tween := create_tween().bind_node(btn)
		tween.tween_property(btn, "scale", Vector2(1.14, 1.14), 0.09)
		tween.tween_property(btn, "scale", Vector2.ONE, 0.13)
	# Favor target pressing their own circle opens their hand
	# privately (peek-anchor gated). v1.27: no timer runs.
	if game_mode == "table" and _steal_pid == pid and not _steal_opened:
		_close_peek() # hand hidden until the anchor finger is placed
		_steal_opened = true
		table_public = false
		_picked_up_for = pid
		viewer_id = pid
		_table_panel.visible = false
		_game_panel.visible = true
		_sig_overlays = ""
		_refresh()
		return true
	if engine == null or not engine.pending_open():
		return false
	# v1.9 claim: first circle press stops the reaction bar and
	# starts that player's 4s timer to play their Nope. Identical
	# for a bluff (hand opens the same; expiry resumes the window).
	if game_mode == "table" and is_human(pid) \
			and engine.state.player_by_id(pid).is_alive:
		if _claim_pid >= 0:
			return false # someone already claimed this window
		var claim_key := _pending_signature()
		var used: Dictionary = _claim_used.get(claim_key, {})
		if bool(used.get(pid, false)):
			return false # already used their claim on this window
		used[pid] = true
		_claim_used = {claim_key: used}
		_close_peek()
		_claim_pid = pid
		_claim_time_left = NOPE_CLAIM_SEC
		table_public = false
		_picked_up_for = pid
		viewer_id = pid
		_table_panel.visible = false
		_game_panel.visible = true
		_sig_overlays = ""
		_refresh()
		return _can_nope(pid)
	for m in engine.legal_moves(pid):
		if String(m.get("type", "")) == "play_nope":
			var result := engine.apply_action(m)
			if bool(result.get("ok", false)):
				_drain_events_to_log()
				selected_ids.clear()
				if game_mode == "table":
					_rebuild_table()
				_refresh()
				_drive()
				return true
			return false
	return false


# --------------------------------------------------------------- game flow

## v1.25 audit: claim expiry must NOT force-resolve. A bluff /
## ineligible (owner, last-Nope) claim otherwise shields the card
## and locks out every real Nope. The remaining reaction window
## resumes (with a minimum so others/bots can still react), and
## each player may claim a given window only once.
func _claim_expired() -> void:
	if _claim_pid < 0:
		return # idempotent: a resolved claim cannot expire twice
	_claim_pid = -1
	_claim_time_left = 0.0
	_close_peek()
	if engine != null and engine.pending_open():
		engine.extend_pending_window(1500)
		_nope_handled_signature = "" # bots re-evaluate on resume
	selected_ids.clear()
	if game_mode == "table":
		_return_to_table()
	_refresh()
	_drive()



## v1.27 (Hosein): Favor choice has NO timer and is never automatic
## for a human. The game waits and goes straight to the target
## player's private view; the prompt banner tells them to choose a
## card, their hand stays thumb-gated, and nothing moves until they
## give one. A bot target chooses through the normal AI drive.
func _maybe_start_steal() -> void:
	if game_mode != "table" or engine == null or _steal_pid >= 0:
		return
	if engine.state.stage != EKGameState.STAGE_CHOOSE_CARD_TO_GIVE:
		return
	var acting := engine.acting_player_id()
	if acting < 0 or not is_human(acting):
		return
	_steal_pid = acting
	_steal_opened = true
	_close_peek() # hand hidden until the target holds their thumb
	selected_ids.clear()
	_enter_private_view(acting)
	_sig_overlays = ""
	_refresh()


func _show_menu() -> void:
	_generation += 1
	_ai_busy = false
	_ai_deadline_msec = 0
	_draw_suspense_active = false
	_suspense_deadline_msec = 0
	_draw_reveal_active = false
	_draw_reveal_deadline_msec = 0
	_defuse_phase = ""
	_defuse_player = -1
	_kitten_reveal = {}
	_pending_explosion = {}
	_claim_pid = -1
	_claim_time_left = 0.0
	_claim_used.clear()
	_steal_pid = -1
	_steal_opened = false
	_transfer_until_msec = 0
	_edit_layout = false
	viewer_id = -1
	_close_peek()
	_drag = {}
	_browse_id = -1
	_deck_pull = {}
	_active_touches.clear()
	_touch_gestures.clear()
	_seat_drag = {}
	_clear_pair_ghost()
	_clear_pull_card()
	if _stage_bar != null:
		_stage_bar.visible = false
	engine = null
	_cover_mode = ""
	_menu_panel.visible = true
	_game_panel.visible = false
	if _seating_panel != null:
		_seating_panel.visible = false
	if _table_panel != null:
		_table_panel.visible = false
	_give_banner.visible = false
	if _game_arrow != null:
		_game_arrow.visible = false
	for o in [_cover_overlay, _nope_overlay, _target_overlay, _future_overlay,
			_defuse_overlay, _result_overlay, _settings_overlay]:
		if o != null:
			o.visible = false


func start_game(p_configs: Array, seed_value := 0,
		pending_ms := PENDING_WINDOW_MS, mode := "table",
		p_seat_order: Array = []) -> void:
	_generation += 1
	configs = p_configs.duplicate(true)
	game_mode = "table" # v1.13: only mode; legacy arg ignored
	seat_order = p_seat_order.duplicate()
	if game_mode == "table" and seat_order.size() != configs.size():
		seat_order = []
		for i in configs.size():
			seat_order.append(i)
	if game_mode == "table" and _seat_positions.size() != configs.size():
		_seat_positions = _default_seat_positions(configs.size())
	_edit_layout = false
	table_public = game_mode == "table"
	_picked_up_for = -1
	_hand_order.clear()
	_fan_offset = 0.0
	_fan_velocity = 0.0
	engine = EKGameEngine.new()
	var names: Array = []
	for c in configs:
		names.append(String(c.get("name", "")))
	var setup_config := {"pending_window_ms": pending_ms}
	if game_mode == "table":
		setup_config["seat_order"] = seat_order.duplicate()
	var result := engine.setup(configs.size(), seed_value, names,
		setup_config)
	if not bool(result.get("ok", false)):
		push_error("setup failed: " + str(result))
		return
	viewer_id = -1 if game_mode == "table" else sole_human_id()
	selected_ids.clear()
	_defuse_phase = ""
	_defuse_player = -1
	if _defuse_layer != null:
		_defuse_layer.visible = false
	_apply_defuse_compact_layout(false)
	log_lines.clear()
	_nope_handled_signature = ""
	_cover_mode = ""
	_cover_for = -1
	_ai_busy = false
	_ai_deadline_msec = 0
	_suspense_deadline_msec = 0
	_draw_reveal_deadline_msec = 0
	_claim_pid = -1
	_claim_time_left = 0.0
	_claim_used.clear()
	_steal_pid = -1
	_steal_opened = false
	_pending_ms_accum = 0.0
	_drag = {}
	_browse_id = -1
	_deck_pull = {}
	_kitten_reveal = {}
	_draw_reveal_active = false
	_draw_reveal_for = -1
	_draw_insert_cid = -1
	_peek_open = false
	_anchor_touch_index = -1
	_anchor_mouse = false
	_active_touches.clear()
	_emulated_touch_index = -1
	_touch_gestures.clear()
	_seat_drag = {}
	_draw_suspense_active = false
	_defuse_phase = ""
	_defuse_player = -1
	_pending_explosion = {}
	_explosion_time_left = 0.0
	_kitten_deadline_msec = 0
	_explosion_deadline_msec = 0
	if _settings_overlay != null:
		_settings_overlay.visible = false
	if _avatar_picker_overlay != null:
		_avatar_picker_overlay.visible = false
	_turn_banner_time = 0.0
	_last_turn_banner_pid = -1
	if _turn_banner != null:
		_turn_banner.visible = false
	if _explosion_overlay != null:
		_explosion_overlay.visible = false
	_clear_pair_ghost()
	_clear_pull_card()
	if _kitten_overlay != null:
		_kitten_overlay.visible = false
	if _play_zone != null:
		_play_zone.visible = false
	_menu_panel.visible = false
	_seating_panel.visible = false
	_game_panel.visible = game_mode != "table"
	_table_panel.visible = game_mode == "table"
	_result_overlay.visible = false
	_drain_events_to_log()
	if game_mode == "table":
		_rebuild_table()
	_refresh()
	_drive()


# ------------------------------------------------------------- v1.7 logic

## Peek: in multi-human games the acting player's hand is only visible
## while a thumb holds an edge anchor (lower third, clear of the bottom
## edge so the grip stays safe). Releasing hides the hand instantly and
## cancels any in-progress drag — cheating becomes visible, not silent.
## v1.22 (Hosein): cat-pair steal / Favor target choice is PUBLIC —
## «از چه کسی بدزدی؟» / «از چه کسی لطف بخواهی؟» shows without holding
## the thumb and the hand stays hidden while it is open. See the
## Future and the private give-card choice keep thumb behaviour.
func _is_target_stage(stage: String) -> bool:
	return stage in [EKGameState.STAGE_CHOOSE_STEAL_TARGET,
		EKGameState.STAGE_CHOOSE_FAVOR_TARGET]


func _peek_required() -> bool:
	return engine != null and human_count() > 1 and viewer_id >= 0 \
		and is_human(viewer_id) and _game_panel.visible \
		and _cover_mode == "" and _kitten_reveal.is_empty() \
		and (not engine.pending_open() or _claim_pid == viewer_id) \
		and _pending_explosion.is_empty() \
		and not _is_target_stage(engine.state.stage) \
		and engine.state.phase == EKGameState.PHASE_PLAY


func _anchor_rects() -> Array:
	# v1.13 (Hosein): ONE thumb zone only, middle of the LEFT edge
	# («وسط گوشه سمت چپ، یدونه هم کافیه»), higher than the old
	# lower-third strips and vertically centred for a natural grip.
	var vp := get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(720, 1280)
	var w := 76.0
	var h := vp.y * 0.24
	var top := (vp.y - h) * 0.5 # centred: 38%..62% of height
	return [Rect2(Vector2(0, top), Vector2(w, h))]


func _in_anchor_zone(pos: Vector2) -> bool:
	for r in _anchor_rects():
		if (r as Rect2).has_point(pos):
			return true
	return false


func _peek_anchor_down() -> void:
	if not _peek_required():
		return
	_peek_open = true
	_peek_token += 1
	var token := _peek_token
	var viewer := viewer_id
	_sig_overlays = ""
	_refresh()
	await get_tree().process_frame
	if token != _peek_token or not _peek_open or viewer_id != viewer:
		return # thumb lifted / turn changed during the frame: no snap
	_layout_fan()
	# Fan animation pauses while hidden; snap to targets on open so
	# the hand is immediately readable, not sliding in from a stack.
	for cid in _fan_targets.keys():
		var cv = _hand_views.get(cid)
		if cv != null and is_instance_valid(cv):
			cv.position = _fan_targets[cid]["pos"]
			cv.rotation_degrees = float(_fan_targets[cid]["rot"])
			cv.scale = _fan_targets[cid]["scale"]
	_adopt_held_finger()


## v1.8: if the card finger landed BEFORE the anchor thumb (its press
## was swallowed while the hand was closed), adopt it now that the
## hand is open instead of forcing a lift-and-retouch.
func _adopt_held_finger() -> void:
	if not _peek_open or not _drag.is_empty() or not _deck_pull.is_empty():
		return
	if _cover_mode != "" or _any_overlay_visible():
		return
	for idx in _active_touches.keys():
		var i := int(idx)
		if i == _anchor_touch_index or _touch_gestures.has(i):
			continue
		var pos: Vector2 = _active_touches[idx]
		if _in_anchor_zone(pos):
			continue
		var owner := MOUSE_OWNER if i == _emulated_touch_index else i
		if _can_draw() and _deck_global_rect().grow(14.0).has_point(pos):
			_deck_press(pos, owner)
			return
		if viewer_id >= 0 and _hand_box.visible:
			var card := _card_under_finger(pos)
			if not card.is_empty():
				_fan_press(pos, card, owner)
				return


## Cancel every in-progress finger gesture without firing it: fan
## drag, deck pull and pending second-finger taps/slider/seat drags.
## Used when the peek anchor is released mid-gesture, the hand closes
## after a play/draw, or a touch is cancelled by the system — nothing
## may stick, play blind, or leak the hand.
func _cancel_card_gestures() -> void:
	_drag = {}
	_browse_id = -1
	_browse_focus = -1.0
	_browse_focus_target = -1.0
	_browse_point = Vector2.INF
	_browse_point_target = Vector2.INF
	_browse_scroll_active = false
	_browse_strength = 0.0
	_clear_pair_ghost()
	if not _deck_pull.is_empty():
		_deck_pull = {}
		_clear_pull_card()
		if _pile_widgets.has("draw_view"):
			var dv = _pile_widgets["draw_view"]
			if dv != null and is_instance_valid(dv):
				(dv as Control).modulate = Color.WHITE
	for idx in _touch_gestures.keys():
		_cancel_touch_gesture(int(idx))
	_touch_gestures.clear()


## v1.10: card dragged out of the hand. While the thumb is lifted
## this one card stays visible (it is already public by the act of
## dragging it out); every other card hides until the thumb returns.
func _held_drag_card_id() -> int:
	if _peek_open or _drag.is_empty() \
			or String(_drag.get("state", "")) != "picked":
		return -1
	return int(_drag.get("card_id", -1))


func _peek_anchor_up() -> void:
	if not _peek_open:
		return
	_peek_open = false
	_peek_token += 1
	if String(_drag.get("state", "")) == "picked":
		# Keep the dragged card out; cancel everything else. The
		# defuse/claim/steal timers keep running either way.
		_browse_id = -1
		for idx in _touch_gestures.keys():
			_cancel_touch_gesture(int(idx))
		_touch_gestures.clear()
	elif not _deck_pull.is_empty():
		# v1.13: a deck pull in progress survives thumb release —
		# drawing never required the thumb in the first place.
		_browse_id = -1
		for idx in _touch_gestures.keys():
			_cancel_touch_gesture(int(idx))
		_touch_gestures.clear()
	else:
		_cancel_card_gestures()
	_sig_overlays = ""
	_refresh()


func _close_peek() -> void:
	_peek_open = false
	_peek_token += 1
	_anchor_touch_index = -1
	_anchor_mouse = false
	_cancel_card_gestures()


func _update_peek_nodes() -> void:
	if _peek_frame == null:
		return
	var required := _peek_required()
	var rects := _anchor_rects()
	if _anchor_right != null:
		_anchor_right.visible = false # v1.13: single left zone only
	for i in rects.size():
		var anchor: PanelContainer = _anchor_left
		anchor.visible = required
		if required:
			anchor.position = (rects[i] as Rect2).position
			anchor.size = (rects[i] as Rect2).size
			var sb := anchor.get_theme_stylebox("panel") as StyleBoxFlat
			if sb != null:
				var zone := EKTableLayout.color_for(viewer_id)
				sb.bg_color = Color(zone.r, zone.g, zone.b, \
					0.34 if _peek_open else 0.20)
				sb.border_color = zone
			var eye := anchor.get_child(0) as Label
			if eye != null:
				eye.text = "👁\n%s\nنگه دار" % player_label(viewer_id)
	var held_id := _held_drag_card_id()
	_peek_prompt.visible = false # v1.14: no big guide panel
	if false and _peek_prompt.visible:
		var sb2 := _panel_style(EKTableLayout.color_for(viewer_id)
			.darkened(0.45))
		sb2.set_border_width_all(5)
		sb2.border_color = Color(1.0, 0.85, 0.25)
		_peek_prompt.add_theme_stylebox_override("panel", sb2)
		(_peek_prompt.get_node("prompt_label") as Label).text = \
			"👁 دست %s\n\nشستت را روی نوار رنگی سمت چپ وسط صفحه\nنگه دار تا دستت باز شود؛\nبا دست دیگر بازی کن.\nرها کنی بقیهٔ دست مخفی می‌شود؛\nفقط کارت بیرون‌کشیده دیده می‌ماند.\nکشیدن کارت از دسته به شست نیاز ندارد." \
			% player_label(viewer_id)
	_peek_frame.visible = required and (_peek_open or held_id >= 0)
	_peek_frame_label.visible = _peek_frame.visible
	if _peek_frame.visible:
		var fsb := StyleBoxFlat.new()
		fsb.bg_color = Color(0, 0, 0, 0)
		fsb.set_border_width_all(10)
		fsb.border_color = EKTableLayout.color_for(viewer_id)
		_peek_frame.add_theme_stylebox_override("panel", fsb)
		_peek_frame_label.text = "👁 دست %s باز است" % player_label(viewer_id) \
			if _peek_open else \
			"🃏 کارت %s بیرون است؛ بقیهٔ دست مخفی است" % player_label(viewer_id)


## Public kitten-chance: kittens left in deck / deck size (gauge).
func _fx_at(kind: String, pos := Vector2.INF) -> void:
	if _fx == null:
		return
	var at := pos
	if at == Vector2.INF:
		at = get_viewport_rect().size * Vector2(0.5, 0.42)
	_fx.burst(at, kind)

func _kitten_chance() -> Dictionary:
	if engine == null:
		return {"kittens": 0, "deck": 0, "percent": 0}
	var kittens := 0
	for c in engine.state.draw_pile:
		if c.card_name == EKCard.EXPLODING_KITTEN:
			kittens += 1
	var deck: int = engine.state.draw_pile.size()
	var percent := 0
	if deck > 0:
		percent = int(round(100.0 * float(kittens) / float(deck)))
	return {"kittens": kittens, "deck": deck, "percent": percent}


## Draw suspense: brief public beat (deck shake + gauge pulse) before
## the draw commits, so everyone watches the pull.
func _commit_draw_with_suspense(pid: int) -> void:
	if _draw_suspense_active or engine == null:
		return
	_draw_suspense_active = true
	_suspense_deadline_msec = Time.get_ticks_msec() + (2000 if fast_mode else 1800)
	_suspense_token += 1
	var token := _suspense_token
	# v1.13: peek stays as the thumb left it — the hand must not
	# suddenly disappear while the card is being drawn.
	# v1.14: no repetitive «می‌کشد… شانس گربه» text; the gauge
	# indicator already shows the chance. Deck shake only.
	_suspense_label.text = ""
	_suspense_label.visible = false
	if _pile_widgets.has("draw_view"):
		var dv: Control = _pile_widgets["draw_view"]
		var origin := dv.position
		var tw := create_tween().bind_node(dv)
		for i in 6:
			tw.tween_property(dv, "position",
				origin + Vector2(randf_range(-7, 7), randf_range(-4, 4)),
				0.06)
		tw.tween_property(dv, "position", origin, 0.06)
	var gen := _generation
	await _delay(DRAW_SUSPENSE_SEC)
	if token != _suspense_token:
		return # a newer draw/restart owns the suspense state now
	_draw_suspense_active = false
	_suspense_deadline_msec = 0
	_suspense_label.visible = false
	if _game_paused():
		_clear_pull_card()
		_draw_anim_from = Vector2.INF
		return # resume/settings-close drives again; no draw behind cover
	if gen != _generation or engine == null:
		_clear_pull_card()
		_draw_anim_from = Vector2.INF
		return
	if engine.acting_player_id() != pid or engine.pending_open() \
			or engine.state.stage != EKGameState.STAGE_NONE:
		_clear_pull_card()
		_draw_anim_from = Vector2.INF
		_drive()
		return
	apply_ui_action({"type": "draw_card", "player_id": pid})


## Defuse self-play: after the public kitten reveal the threatened
## player must drag their Defuse to the discard within 7s, else they
## explode holding it (core defuse_timeout). v1.14: timer starts
## immediately on the draw. Bots get a reaction delay and can miss.
func _begin_defuse_flow(pid: int) -> void:
	if engine == null or engine.state.stage != EKGameState.STAGE_DEFUSE \
			or engine.acting_player_id() != pid:
		return # v1.25 auto-defuse (empty pile) has no timer stage
	if _defuse_player == pid and _defuse_phase in ["ready", "timing", "bot"]:
		return # duplicate begin (double dismiss) must not restart it
	_defuse_token += 1
	_defuse_player = pid
	_defuse_deadline_msec = Time.get_ticks_msec() + (2000 if fast_mode else 11000)
	_defuse_ready_left = 0.03 if fast_mode else DEFUSE_READY_SEC
	_defuse_time_left = DEFUSE_TIMER_SEC
	if is_human(pid):
		# v1.14 (Hosein): no «فهمیدم»/ready step — the timer
		# starts immediately on the draw.
		if game_mode == "table":
			table_public = false
			_picked_up_for = pid
			_table_panel.visible = false
			_game_panel.visible = true
		viewer_id = pid
		# v1.39: bomb/screen visible first, clock held at 07 for
		# the ready beat; the full 7s starts in _process after it.
		# Dragging DEFUSE during the beat already counts as ready.
		_defuse_phase = "ready"
		selected_ids = []
		_sig_hand = ""
		_sig_overlays = ""
		_refresh()
	else:
		_defuse_phase = "bot"
		_bot_defuse_sequence(pid)


func _start_defuse_timer(pid: int) -> void:
	_defuse_deadline_msec = Time.get_ticks_msec() + (2000 if fast_mode else 11000)
	_defuse_ready_left = 0.0
	_defuse_phase = "timing"
	_defuse_player = pid
	_defuse_time_left = DEFUSE_TIMER_SEC
	viewer_id = pid
	# v1.36: no auto-forward — the player finds DEFUSE in
	# their own hand; nothing is pre-selected or pulled out.
	selected_ids = []
	_sig_hand = ""
	_sig_overlays = ""
	_refresh()


func _bot_defuse_sequence(pid: int) -> void:
	var gen := _generation
	var token := _defuse_token
	var difficulty := String(configs[pid].get("difficulty", "medium"))
	var reaction := randf_range(2.4, 10.0) # easy can miss the 7s window
	if difficulty == "medium":
		reaction = randf_range(1.2, 6.0)
	elif difficulty == "hard":
		reaction = randf_range(0.8, 3.2)
	_defuse_time_left = DEFUSE_TIMER_SEC
	_refresh()
	await _delay(DEFUSE_READY_SEC) # screen visible before clock
	if gen != _generation or token != _defuse_token or engine == null \
			or engine.state.stage != EKGameState.STAGE_DEFUSE \
			or _defuse_player != pid:
		return
	if not engine.state.player_by_id(pid).has_card(EKCard.DEFUSE):
		# v1.21: no Defuse — full dynamite countdown, then explode.
		await _delay(DEFUSE_TIMER_SEC)
		if gen != _generation or token != _defuse_token or engine == null \
				or engine.state.stage != EKGameState.STAGE_DEFUSE \
				or _defuse_player != pid:
			if gen == _generation and token == _defuse_token:
				_defuse_phase = ""
				_defuse_player = -1
				_drive()
			return
		if _game_paused():
			_defuse_phase = ""
			_defuse_player = -1
			return # watchdog restarts countdown after resume
		_defuse_expired(pid)
		return
	await _delay(minf(reaction, DEFUSE_TIMER_SEC))
	if gen != _generation or token != _defuse_token or engine == null \
			or engine.state.stage != EKGameState.STAGE_DEFUSE \
			or _defuse_player != pid:
		if gen == _generation and token == _defuse_token:
			_defuse_phase = ""
			_defuse_player = -1
			_drive()
		return
	if _game_paused():
		_defuse_phase = ""
		_defuse_player = -1
		return # watchdog/resume restarts the bot reaction, paused
	if reaction >= DEFUSE_TIMER_SEC:
		_defuse_expired(pid)
		return
	_defuse_phase = "position"
	_defuse_deadline_msec = 0
	var action := _choose_ai_action(pid)
	if action.is_empty() or String(action.get("type", "")) != "defuse" \
			or not _is_legal_action(pid, action):
		action = _fallback_action(pid)
	if not _is_legal_action(pid, action):
		for m in engine.legal_moves(pid):
			if String(m.get("type", "")) == "defuse":
				action = m
				break
	_defuse_phase = ""
	_defuse_player = -1
	apply_ui_action(action)


func _defuse_expired(pid: int) -> void:
	_defuse_deadline_msec = 0
	if _defuse_player != pid or _defuse_phase not in ["timing", "bot"] \
			or engine == null \
			or engine.state.stage != EKGameState.STAGE_DEFUSE:
		return # idempotent: already defused / stage moved on
	_defuse_phase = ""
	_defuse_player = -1
	_defuse_token += 1
	_close_peek()
	# v1.39: blast at the bomb centre in sync with the clock
	# hitting 00; the eliminated event must not replay it.
	if _defuse_layer != null and _defuse_layer.visible:
		_defuse_layer.play_exploded()
		_fx_at("explosion", _defuse_layer.center)
		_explosion_fx_done = true
	apply_ui_action({"type": "defuse_timeout", "player_id": pid})


## Human dragged the Defuse to the centre in time: timer stops, the
## secret reinsert-position choice follows.
func _defuse_card_played() -> void:
	if _defuse_phase not in ["ready", "timing"]:
		return
	_defuse_phase = "position"
	_defuse_ready_left = 0.0
	if _defuse_layer != null and _defuse_layer.visible:
		_defuse_layer.play_defused() # stop, extinguish, safe exit
		_defuse_safe_until_msec = Time.get_ticks_msec() \
			+ (80 if fast_mode else 850)
	_defuse_deadline_msec = 0
	_click()
	_sig_overlays = ""
	_refresh()


## v1.35 layered defuse stage: slim instruction banner above the
## piles + large bomb/timer in the visual layer below the game
## panel. Deck left / discard right never move; labels stay above
## the glow; hand and discard stay fully draggable.
func _defuse_layout_active() -> bool:
	return _defuse_phase in ["ready", "timing"] and engine != null \
		and engine.state.stage == EKGameState.STAGE_DEFUSE


## v1.38: header profile avatar grows with the room a phone
## actually has: fewer players / taller aspect = larger avatar,
## 5 players on a short 16:9 phone still gets 68px (was 58).
func _header_avatar_size(player_count: int) -> float:
	var base := 92.0
	match clampi(player_count, 2, 5):
		3:
			base = 88.0
		4:
			base = 82.0
		5:
			base = 76.0
	var vp_h := get_viewport_rect().size.y
	if vp_h > 100.0 and vp_h < 1400.0:
		base -= 8.0
	return base


func _players_row_height(player_count: int) -> float:
	# nameplate + avatar + count ribbon, no clipping.
	return _header_avatar_size(player_count) + 68.0


func _apply_defuse_compact_layout(active: bool) -> void:
	# v1.36 strict: the large bomb is a pure background layer.
	# It NEVER shrinks or moves the HUD, deck, discard or hand:
	# piles stay PILE_SIZE, fan keeps its normal full size, the
	# players row keeps its normal height in both states. Only
	# the small gauge hides (hero bomb replaces it; its holder
	# keeps its height) and the log line fades (height kept).
	var header_av := _header_avatar_size(maxi(configs.size(), 2))
	if _players_row != null:
		_players_row.custom_minimum_size = Vector2(0,
			_players_row_height(maxi(configs.size(), 2)))
	for w136 in _player_widgets:
		var av136 = w136.get("avatar") as Control
		if av136 != null:
			av136.custom_minimum_size = Vector2(header_av, header_av)
			av136.size = Vector2(header_av, header_av)
	if _pile_widgets.has("draw_view"):
		(_pile_widgets["draw_view"] as EKPileView).set_card_size(PILE_SIZE)
		(_pile_widgets["discard_view"] as EKPileView).set_card_size(PILE_SIZE)
		(_pile_widgets["info"] as Label).custom_minimum_size = \
			Vector2(PILE_SIZE.x, 36)
		var gauge := _pile_widgets["gauge"] as EKKittenGauge
		gauge.visible = not active # hero bomb replaces small gauge
		var holder := gauge.get_parent() as Control
		if holder != null:
			holder.custom_minimum_size = Vector2(PILE_SIZE.x, 36)
	if _status_label != null:
		# Same reserved height in both states: no layout shift.
		_status_label.visible = true
		_status_label.custom_minimum_size = Vector2(0, 36)
		if active:
			_status_label.text = ""
	if _log_label != null:
		_log_label.visible = true
		_log_label.modulate.a = 0.0 if active else 1.0
	if _desc_label != null:
		_desc_label.visible = true
		_desc_label.modulate.a = 1.0
	if _hand_title != null:
		_hand_title.horizontal_alignment = \
			HORIZONTAL_ALIGNMENT_LEFT if active \
			else HORIZONTAL_ALIGNMENT_CENTER


func _update_defuse_target() -> void:
	if _defuse_target == null:
		return
	# Bot defuse is public suspense on the table; the layered
	# stage and instruction are only for the human who must drag.
	var show := _defuse_layout_active() and _game_panel.visible
	_apply_defuse_compact_layout(show)
	_defuse_target.visible = show
	if _defuse_layer != null:
		# Safe-exit / explosion aftermath keeps playing below the
		# cards after the countdown stage itself has ended.
		_defuse_layer.visible = show or _defuse_layer.is_animating_exit()
		if show and not _defuse_layer_was_visible:
			_defuse_layer.restart_entrance()
		_defuse_layer_was_visible = show
	if not show:
		return
	var vp := get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(720, 1280)
	# Slim red instruction banner below the profiles, above piles.
	var piles_rect := _piles_row.get_global_rect() \
		if _piles_row != null else Rect2(0, vp.y * 0.30, vp.x, 300)
	var w := minf(624.0, vp.x - 72.0)
	var banner_h := 58.0
	var banner_y := maxf(196.0, piles_rect.position.y - banner_h - 10.0)
	_defuse_target.position = Vector2((vp.x - w) * 0.5, banner_y)
	_defuse_target.size = Vector2(w, banner_h)
	_defuse_bar.visible = false # arc timer on the bomb instead
	_defuse_count_label.visible = false # numerals on the bomb
	var secs := int(ceil(maxf(0.0, _defuse_time_left)))
	var has_d := bool(engine.state.stage_data.get("has_defuse", true))
	if _defuse_hint_label != null:
		_defuse_hint_label.text = "🧯 «خنثی‌ساز» را روی دورریز بکش!" \
			if has_d else "💣 خنثی‌ساز نداری! بمب داره منفجر می‌شه…"
	# v1.39: bomb absolutely centred (x = screen centre), purely
	# behind the cards.  The dial centre sits in the free band
	# below the pile captions so the central 07..00 clock and its
	# perfect-circle ring stay readable above the hand; body and
	# fuse pass behind piles/hand.  Radius is fixed by screen
	# height class and never feeds back into layout, so piles and
	# hand keep full size in every state.
	var captions_bottom := piles_rect.end.y + 4.0
	var radius := 172.0 if vp.y > 1400.0 else 136.0
	radius = minf(radius, vp.x * 0.26)
	var center := Vector2(vp.x * 0.5, captions_bottom
		+ (90.0 if vp.y > 1400.0 else 52.0))
	var discard_rect := _discard_global_rect()
	if _defuse_layer != null:
		_defuse_layer.font = _font_bold
		_defuse_layer.set_state(center, radius,
			clampf(_defuse_time_left / DEFUSE_TIMER_SEC, 0.0, 1.0),
			"%02d" % secs, discard_rect)


## Post-explosion summary (5s, tap to skip): who exploded and what
## remains — players, deck cards, kittens, kitten chance.
func _show_explosion_summary() -> void:
	if _pending_explosion.is_empty():
		return
	var pid := int(_pending_explosion["player_id"])
	var chance := _kitten_chance()
	_clear_box(_explosion_box)
	_explosion_box.add_child(_label("💥💥💥", 64))
	_explosion_box.add_child(_label("%s منفجر شد!" % player_label(pid),
		42, true))
	var summary_label := _label(
		"آنچه مانده:\n🙋 %s بازیکن   🃏 %s کارت در دسته\n🐱💥 %s گربهٔ انفجاری   🎲 شانس گربه ٪%s"
		% [fa_num(engine.state.alive_count()), fa_num(int(chance["deck"])),
			fa_num(int(chance["kittens"])), fa_num(int(chance["percent"]))],
		26, true)
	# v1.16 root cause: autowrap at zero width gave this label a
	# multi-thousand-pixel min height, pushing the panel off-screen.
	summary_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	summary_label.custom_minimum_size = Vector2(520, 0)
	_explosion_box.add_child(summary_label)
	var cont := _big_button("ادامه 👆", C_RED)
	cont.custom_minimum_size = Vector2(0, 84)
	cont.pressed.connect(func() -> void: _finish_explosion_summary())
	_explosion_box.add_child(cont)
	_explosion_time_left = EXPLOSION_SUMMARY_SEC
	_explosion_deadline_msec = Time.get_ticks_msec() + int((EXPLOSION_SUMMARY_SEC + 0.8) * 1000.0)
	_ensure_overlay_panel(_explosion_overlay)
	_explosion_overlay.visible = true
	_refresh()


func _finish_explosion_summary() -> void:
	_pending_explosion = {}
	_explosion_time_left = 0.0
	_explosion_deadline_msec = 0
	_explosion_overlay.visible = false
	_sig_overlays = ""
	_refresh()
	_drive()


func _show_turn_banner(pid: int) -> void:
	if pid < 0 or pid == _last_turn_banner_pid or _turn_banner == null:
		return
	_last_turn_banner_pid = pid
	var sb := _panel_style(C_SURFACE_2)
	sb.set_border_width_all(2)
	sb.border_color = EKTableLayout.color_for(pid)
	_turn_banner.add_theme_stylebox_override("panel", sb)
	_turn_banner_label.text = "🎯 نوبت %s" % player_label(pid)
	_turn_banner.visible = true
	_turn_banner_time = 1.8


## v1.25 progress watchdog. Hosein screenshot: bot owed 2, hand 1,
## deck 1 (100% kitten), discard 41, eliminated seat — table clean
## but bot never acted. Every async gate (ai busy, suspense, defuse,
## claim, steal, kitten/explosion, draw reveal) was a single point
## of permanent stall if its coroutine was lost or early-returned.
## This reconciles stale gates against engine truth and re-drives
## periodically, so a bot turn can never stall silently.
func _game_paused() -> bool:
	# v1.25 audit: edit-layout is a pause too — timers must not
	# expire while seats are being dragged with input disabled.
	return _edit_layout or _cover_mode != "" \
		or (_settings_overlay != null and _settings_overlay.visible) \
		or (_avatar_picker_overlay != null \
		and _avatar_picker_overlay.visible)


func _progress_watchdog(delta: float) -> void:
	if engine == null or _game_paused():
		return
	if not (_game_panel.visible or _table_panel.visible):
		return
	var now := Time.get_ticks_msec()
	var recovered := false
	if _claim_pid >= 0 and not engine.pending_open():
		_claim_pid = -1
		_claim_time_left = 0.0
		recovered = true
	if _steal_pid >= 0 and engine.state.stage \
			!= EKGameState.STAGE_CHOOSE_CARD_TO_GIVE:
		_steal_pid = -1
		_steal_opened = false
		recovered = true
	if _defuse_phase != "" and engine.state.stage \
			!= EKGameState.STAGE_DEFUSE:
		_defuse_phase = ""
		_defuse_player = -1
		_defuse_token += 1
		recovered = true
	if not _kitten_reveal.is_empty() and (_kitten_overlay == null \
			or not _kitten_overlay.visible \
			or (_kitten_deadline_msec > 0 and now > _kitten_deadline_msec)):
		_kitten_token += 1
		_kitten_reveal = {}
		if _kitten_overlay != null:
			_kitten_overlay.visible = false
		_kitten_deadline_msec = 0
		_sig_overlays = ""
		recovered = true
	if _draw_suspense_active and _suspense_deadline_msec > 0 \
			and now > _suspense_deadline_msec:
		_suspense_token += 1
		_draw_suspense_active = false
		_suspense_deadline_msec = 0
		_clear_pull_card()
		_draw_anim_from = Vector2.INF
		recovered = true
	if _draw_reveal_active and _draw_reveal_deadline_msec > 0 \
			and now > _draw_reveal_deadline_msec:
		_draw_reveal_token += 1
		_draw_reveal_active = false
		_draw_reveal_for = -1
		_draw_reveal_deadline_msec = 0
		recovered = true
	if _ai_busy and _ai_deadline_msec > 0 and now > _ai_deadline_msec:
		_ai_token += 1 # invalidate the lost coroutine
		_ai_busy = false
		_ai_deadline_msec = 0
		recovered = true
	if recovered:
		_watchdog_recoveries += 1
		_refresh()
		_drive()
		return
	# Second Hosein screenshot: bot drew, then table froze with
	# deck 1 at 100%. A lost bot-defuse coroutine leaves phase
	# "bot" as a legitimate-looking gate forever; deadline it.
	if _defuse_phase in ["ready", "timing", "bot"] \
			and engine.state.stage == EKGameState.STAGE_DEFUSE \
			and _defuse_deadline_msec > 0 and now > _defuse_deadline_msec:
		_watchdog_recoveries += 1
		_defuse_deadline_msec = 0
		_defuse_expired(_defuse_player)
		return
	# Lost defuse flow: stage waits but no timer owner exists.
	if engine.state.stage == EKGameState.STAGE_DEFUSE \
			and _defuse_phase == "" and _kitten_reveal.is_empty() \
			and _pending_explosion.is_empty():
		_begin_defuse_flow(engine.acting_player_id())
		return
	# Human acting but phone still on public table: normally a
	# one-frame transition; only recover if it persists >1s
	# (layout-toggle stall), never fight intentional table views.
	var acting_now := engine.acting_player_id()
	if acting_now >= 0 and is_human(acting_now) and table_public \
			and not _edit_layout and not engine.pending_open() \
			and _claim_pid < 0 and _steal_pid < 0:
		if _watchdog_table_since == 0:
			_watchdog_table_since = now
	else:
		_watchdog_table_since = 0
	_watchdog_accum += delta
	if _watchdog_accum < 0.35:
		return
	_watchdog_accum = 0.0
	# Periodic re-drive: missed drive calls (layout toggle, stale
	# gate cleared above, lost coroutine) recover within 0.35s.
	# _drive is idempotent: bot scheduling is busy-guarded, pending
	# bot-Nope scheduling is signature-guarded, human private entry
	# only fires from the table.
	if engine.state.phase == EKGameState.PHASE_PLAY \
			and _pending_explosion.is_empty() \
			and not _draw_suspense_active and not _draw_reveal_active \
			and _kitten_reveal.is_empty() and _claim_pid < 0 \
			and _steal_pid < 0 \
			and _defuse_phase not in ["ready", "timing", "bot"]:
		if acting_now >= 0 and is_human(acting_now) and table_public \
				and now - _watchdog_table_since < 1000:
			return
		_drive()


func _process(delta: float) -> void:
	_progress_watchdog(delta)
	if _transfer_until_msec > 0 and engine != null \
			and Time.get_ticks_msec() >= _transfer_until_msec:
		_transfer_until_msec = 0
		_drive() # transfer landed: turn flows on
	# v1.18 scroll momentum (fling) with exponential decay.
	for i in range(_scroll_momentum.size() - 1, -1, -1):
		var m: Dictionary = _scroll_momentum[i]
		var scm: ScrollContainer = m.get("sc")
		if scm == null or not is_instance_valid(scm) or not scm.visible:
			_scroll_momentum.remove_at(i)
			continue
		scm.scroll_vertical = maxi(0, scm.scroll_vertical
			+ int(float(m["vel"]) * delta))
		m["vel"] = float(m["vel"]) * exp(-3.2 * delta)
		if absf(float(m["vel"])) < 30.0:
			_scroll_momentum.remove_at(i)
		else:
			_scroll_momentum[i] = m
	if _game_paused():
		# Deadlines are wall-clock; push them out while paused so a
		# cover/settings visit cannot silently expire a reveal.
		if _kitten_deadline_msec > 0:
			_kitten_deadline_msec += int(delta * 1000.0) + 1
		if _explosion_deadline_msec > 0:
			_explosion_deadline_msec += int(delta * 1000.0) + 1
		if _defuse_deadline_msec > 0:
			_defuse_deadline_msec += int(delta * 1000.0) + 1
		if _draw_reveal_deadline_msec > 0:
			_draw_reveal_deadline_msec += int(delta * 1000.0) + 1
	# v1.16 watchdog: dim overlays can NEVER stick (Hosein photo:
	# dimmed table + clipped panel after kitten). Guaranteed clear.
	if _kitten_overlay != null and _kitten_overlay.visible and _kitten_deadline_msec > 0 and Time.get_ticks_msec() > _kitten_deadline_msec:
		_kitten_token += 1
		_kitten_reveal = {}
		_kitten_overlay.visible = false
		_kitten_deadline_msec = 0
		_sig_overlays = ""
		_refresh()
		_drive()
	if _explosion_overlay != null and _explosion_overlay.visible and _explosion_deadline_msec > 0 and Time.get_ticks_msec() > _explosion_deadline_msec:
		_finish_explosion_summary()
	# v1.16 screen shake (explosion/kitten), restored as it decays.
	var shake := Vector2.ZERO
	if _fx != null and _fx.shake_amount > 0.1:
		shake = Vector2(randf_range(-_fx.shake_amount, _fx.shake_amount), randf_range(-_fx.shake_amount, _fx.shake_amount) * 0.7)
	var vp_size := get_viewport_rect().size
	for panel in [_game_panel, _table_panel, _seating_panel, _menu_panel]:
		if panel != null and is_instance_valid(panel):
			panel.position = shake if panel != _menu_panel else Vector2.ZERO
			panel.size = vp_size
	# v1.14: the game arrow is a root child; never let it linger
	# over the table stage as a duplicate arrow.
	if _game_arrow != null and not _game_panel.visible:
		_game_arrow.visible = false
	if _turn_banner_time > 0.0:
		_turn_banner_time -= delta
		if _turn_banner_time <= 0.0 and _turn_banner != null:
			_turn_banner.visible = false
	# v1.12: smooth the continuous browse focus toward the finger;
	# relayout only while it actually moves (no per-event rebuild).
	# v1.22: focus strength ramps only while horizontally scrolling.
	if not _drag.is_empty() and String(_drag.get("state", "")) == "browse" \
			and _browse_point != Vector2.INF \
			and _browse_point_target != Vector2.INF:
		var fk := 1.0 - exp(-18.0 * delta)
		var new_point := _browse_point.lerp(_browse_point_target, fk)
		var strength_goal := 1.0 if _browse_scroll_active else 0.0
		var new_strength := lerpf(_browse_strength, strength_goal,
			1.0 - exp(-12.0 * delta))
		if new_point.distance_to(_browse_point) > 0.05 \
				or absf(new_strength - _browse_strength) > 0.002:
			_browse_point = new_point
			_browse_strength = new_strength
			_layout_fan()
	_animate_fan(delta)
	_update_play_zone()
	_update_peek_nodes()
	_update_defuse_target()
	if _defuse_safe_until_msec > 0 \
			and Time.get_ticks_msec() >= _defuse_safe_until_msec:
		_defuse_safe_until_msec = 0
		_sig_overlays = ""
		_refresh()
	if not _pending_explosion.is_empty() \
			and _explosion_overlay != null \
			and not _explosion_overlay.visible \
			and Time.get_ticks_msec() >= _explosion_summary_at_msec:
		_drive()
	# v1.39 ready beat: bomb/screen visible, clock held at 07,
	# then the full 7s countdown starts (fuse/effects in sync).
	if _defuse_phase == "ready" and engine != null \
			and not _game_paused() \
			and engine.state.stage == EKGameState.STAGE_DEFUSE:
		_defuse_ready_left -= delta
		if _defuse_ready_left <= 0.0:
			_start_defuse_timer(_defuse_player)
	elif _defuse_phase == "bot" and _defuse_ready_left > 0.0 \
			and not _game_paused():
		_defuse_ready_left -= delta
	# v1.7 defuse countdown (human timing + bot reaction share it).
	if _defuse_phase in ["timing", "bot"] and engine != null \
			and _defuse_ready_left <= 0.0 \
			and not _game_paused() \
			and engine.state.stage == EKGameState.STAGE_DEFUSE:
		_defuse_time_left -= delta * (20.0 if fast_mode else 1.0)
		if _defuse_time_left <= 0.0 and _defuse_phase == "timing":
			_defuse_expired(_defuse_player)
			return # state changed under us; other timers next frame
		elif _defuse_phase == "timing" and _play_button != null:
			var has_d := bool(engine.state.stage_data.get("has_defuse", true))
			_play_button.text = ("🧯 خنثی‌ساز را بازی کن! (%s)" if has_d \
				else "💣 بمب داره می‌ترکه! (%s)") \
				% fa_num(int(ceil(maxf(0.0, _defuse_time_left))))
	# v1.7 explosion summary auto-dismiss.
	if _explosion_overlay != null and _explosion_overlay.visible \
			and not _game_paused():
		_explosion_time_left -= delta * (4.0 if fast_mode else 1.0)
		if _explosion_time_left <= 0.0:
			_finish_explosion_summary()
	# v1.9 claim draining bar (bar only, no text). Favor: no bar.
	if _stage_bar != null:
		if _claim_pid >= 0:
			_stage_bar.visible = true
			_stage_bar.max_value = NOPE_CLAIM_SEC
			_stage_bar.value = maxf(0.0, _claim_time_left)
		else:
			_stage_bar.visible = false
	if _claim_pid >= 0 and engine != null and engine.pending_open() \
			and not _game_paused():
		_claim_time_left -= delta * (20.0 if fast_mode else 1.0)
		if _claim_time_left <= 0.0:
			_claim_expired()
			return
	# v1.7 Nope freeze countdown numbers (overlay + table centre).
	if engine != null and engine.pending_open():
		var left_ms := maxi(0, int(engine.state.pending.get(
			"expires_at_ms", 0)) - engine.now_ms)
		var secs_text := "❄️ همه یخ بزنن!  %s" % fa_num(
			int(ceil(float(left_ms) / 1000.0)))
		if _nope_countdown_label != null \
				and is_instance_valid(_nope_countdown_label):
			_nope_countdown_label.text = secs_text
		if _table_countdown_label != null \
				and is_instance_valid(_table_countdown_label):
			_table_countdown_label.text = secs_text
	# Fan browse inertia.
	if absf(_fan_velocity) > 1.0 and _drag.is_empty():
		_fan_offset = clampf(_fan_offset + _fan_velocity * delta, -120.0, 120.0)
		_fan_velocity *= pow(0.02, delta) # fast decay
		_layout_fan()
	if engine == null or not (_game_panel.visible or _table_panel.visible):
		return
	if engine.pending_open() and not _game_paused() and _claim_pid < 0:
		# v1.9: a claim stops the reaction bar; only the 4s claim
		# timer runs, then the original action resolves.
		# v1.25: accumulate fractional ms (int truncation at high
		# refresh rates could starve the pending clock).
		var was_open := true
		_pending_ms_accum += delta * 1000.0
		var advance_ms := int(_pending_ms_accum)
		_pending_ms_accum -= float(advance_ms)
		engine.advance_time(advance_ms)
		if was_open and not engine.pending_open():
			_drain_events_to_log()
			selected_ids.clear()
			_refresh()
			_drive()
		elif _table_bar != null and is_instance_valid(_table_bar) \
				and _table_panel.visible:
			var tp: Dictionary = engine.state.pending
			_table_bar.max_value = maxi(1, int(tp.get("expires_at_ms", 0))
				- int(tp.get("started_at_ms", 0)))
			_table_bar.value = maxi(0, int(tp.get("expires_at_ms", 0))
				- engine.now_ms)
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
	# v1.7: explosion summary holds the stage before anything else.
	if not _pending_explosion.is_empty() and _kitten_reveal.is_empty():
		if not _explosion_overlay.visible \
				and Time.get_ticks_msec() >= _explosion_summary_at_msec:
			_show_explosion_summary()
		return
	if _draw_suspense_active:
		return
	# v1.7: defuse flow (ready/timing/bot) drives itself; only the
	# secret position choice uses the normal overlay path.
	if _defuse_phase in ["ready", "timing", "bot"]:
		_refresh()
		return
	# v1.5: the drawer sees their drawn card privately first; the
	# pass cover / table return waits until the reveal finishes.
	if _draw_reveal_active:
		_refresh()
		return
	# Kitten reveal is public and stays until dismissed; bots wait.
	if not _kitten_reveal.is_empty() \
			and engine.state.phase != EKGameState.PHASE_GAME_OVER:
		_refresh()
		if game_mode == "table" and table_public:
			_refresh_table()
		return
	if engine.state.phase == EKGameState.PHASE_GAME_OVER:
		viewer_id = -1
		_refresh()
		return
	if game_mode == "table":
		_drive_table()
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
		# v1.10: no blocking «من بازیکن فلان هستم» window. The new
		# player's hand stays hidden behind their own thumb zone;
		# a brief banner + highlighted seat/anchor say whose turn.
		if viewer_id != acting:
			_close_peek()
			selected_ids.clear()
			viewer_id = acting
			if human_count() > 1:
				_show_turn_banner(acting)
		_refresh()
		return
	# AI turn: show the sole human's hand (planning), else nobody's.
	_last_turn_banner_pid = -1
	viewer_id = sole_human_id()
	_refresh()
	if engine.state.stage == EKGameState.STAGE_DEFUSE:
		return # v1.7 bot defuse reaction timer owns this stage
	_schedule_ai_move(acting)


## Table mode flow: phone rests in the middle (public profiles + Nope
## buttons); the acting player picks it up for private actions only.
## A pending card always returns the phone to the table for the fixed
## reaction window; Favor's target then picks up privately, a cat-pair
## target never does.
func _drive_table() -> void:
	# Claim private view drives itself (its timer runs in _process).
	# v1.27 Favor: the target's private give view drives itself and
	# the game simply waits — no timer, no random card, ever.
	if _claim_pid >= 0 or (_steal_pid >= 0 and _steal_opened):
		_refresh()
		return
	_maybe_start_steal()
	if _steal_pid >= 0:
		_refresh()
		return
	# v1.27: hold the public table while a transferred card flies
	# seat -> seat; then the turn flows on (private view / bot).
	if _transfer_until_msec > 0 \
			and Time.get_ticks_msec() < _transfer_until_msec \
			and not engine.pending_open():
		if not table_public:
			_return_to_table()
		else:
			_refresh_table()
		return
	if engine.state.phase == EKGameState.PHASE_GAME_OVER:
		viewer_id = -1
		if not table_public:
			_return_to_table()
		else:
			_refresh_table()
		_refresh()
		return
	if engine.pending_open():
		if not table_public:
			_return_to_table()
		else:
			_refresh_table()
		_schedule_bot_nopes()
		return
	var acting := engine.acting_player_id()
	if acting < 0:
		_refresh_table()
		return
	if not is_human(acting):
		viewer_id = -1
		if not table_public:
			_return_to_table()
		_refresh_table()
		if engine.state.stage != EKGameState.STAGE_DEFUSE:
			_schedule_ai_move(acting)
		return
	if _edit_layout:
		if not table_public:
			_return_to_table()
		else:
			_refresh_table()
		return
	if table_public or _picked_up_for != acting:
		# v1.18: turn flows automatically into the acting human's
		# private view — no pick-up tap. Privacy unchanged: hand
		# only while their thumb holds the left-middle zone.
		_close_peek()
		selected_ids.clear()
		_enter_private_view(acting)
		return
	viewer_id = acting
	_refresh()


func _delay(seconds: float) -> void:
	await get_tree().create_timer(0.02 if fast_mode else seconds).timeout


## v1.25: an AI/fallback action must be in legal_moves, otherwise a
## repeated illegal choice would retry forever and look like a stall.
func _is_legal_action(pid: int, action: Dictionary) -> bool:
	if engine == null or action.is_empty():
		return false
	for m in engine.legal_moves(pid):
		if String(m.get("type", "")) != String(action.get("type", "")):
			continue
		var same := true
		for key in ["card_id", "second_card_id", "target_id", "insert_index"]:
			if m.has(key) and int(m[key]) != int(action.get(key, -999999)):
				same = false
		if same:
			return true
	return false


func _schedule_ai_move(pid: int) -> void:
	if _ai_busy and _ai_token_gen == _generation:
		return
	# A busy flag left by a previous game must not stall this one:
	# take ownership with a fresh token; the stale coroutine wakes,
	# sees the token mismatch and neither acts nor clears busy.
	_ai_busy = true
	_ai_deadline_msec = Time.get_ticks_msec() + (2000 if fast_mode else 2500)
	_ai_token += 1
	_ai_token_gen = _generation
	var token := _ai_token
	var gen := _generation
	await _delay(0.85)
	if token != _ai_token:
		return
	_ai_busy = false
	_ai_deadline_msec = 0
	if _game_paused():
		return # resume/settings-close drives again
	if gen != _generation or engine == null:
		_drive() # reschedule for the current game instead of stalling
		return
	if engine.pending_open() or engine.acting_player_id() != pid:
		_drive()
		return
	var action := _choose_ai_action(pid)
	if action.is_empty() or not _is_legal_action(pid, action):
		action = _fallback_action(pid)
	if action.is_empty() or not _is_legal_action(pid, action):
		for m in engine.legal_moves(pid):
			if String(m.get("type", "")) != "defuse_timeout":
				action = m
				break
	if String(action.get("type", "")) == "draw_card" \
			and engine.state.stage == EKGameState.STAGE_NONE:
		_commit_draw_with_suspense(pid) # bots draw with suspense too
		return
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
	# v1.25: every bot must be evaluated inside the fixed window.
	# Old 0.8 + 0.45/bot + 0.7 pulse could pass 3s with 4 bots.
	await _delay(0.35)
	if _game_paused():
		_nope_handled_signature = ""
		return # settings-close/resume reschedules; clock is paused
	for pid in configs.size():
		if _game_paused():
			_nope_handled_signature = ""
			return # resume reschedules; pending clock is paused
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
			if game_mode == "table":
				# Bot presses its own circle first (pulse), then
				# draws out the Nope inside the claim window. A
				# human claim in between wins the window.
				if _claim_pid >= 0:
					return
				_nope_pulse_count += 1
				if _profile_widgets.has(pid):
					var bbtn: Button = _profile_widgets[pid]["nope"]
					if bbtn != null and is_instance_valid(bbtn):
						bbtn.pivot_offset = bbtn.size * 0.5
						var tw := create_tween().bind_node(bbtn)
						tw.tween_property(bbtn, "scale",
							Vector2(1.25, 1.25), 0.12)
						tw.tween_property(bbtn, "scale", Vector2.ONE, 0.18)
				await _delay(0.45)
				if gen != _generation or engine == null \
						or not engine.pending_open() \
						or _pending_signature() != sig \
						or _claim_pid >= 0:
					return
			if _game_paused():
				_nope_handled_signature = ""
				return
			apply_ui_action(action)
			return
		await _delay(0.22)
	# Nobody noped: the window still runs its full fixed duration.
	# Closing early (or only when nobody can Nope) would leak hands.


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
	var actor := int(action.get("player_id", -1))
	var result := engine.apply_action(action)
	if bool(result.get("ok", false)):
		# Any committed action (bot/timer/other finger) invalidates a
		# gesture started against the old state: cancel it atomically
		# so a stale drag can never play/reorder into the new turn.
		# (The acting finger already cleared its own drag on release.)
		_cancel_card_gestures()
		_browse_focus = -1.0
		_browse_focus_target = -1.0
		_click()
		selected_ids.clear()
		if String(action.get("type", "")) == "play_nope":
			_claim_pid = -1
			_claim_time_left = 0.0
		if String(action.get("type", "")) == "give_card":
			_steal_pid = -1
			_steal_opened = false
		# v1.7 Peek: after playing the hand closes and the phone
		# becomes the public stage again (Nope window etc.).
		# v1.13: drawing does NOT close it — the card slides into
		# the still-visible hand (or face-down if thumb is up).
		if String(action.get("type", "")) in ["play_card",
				"play_cat_pair", "give_card", "choose_target"]:
			# v1.22: target choice is public/thumb-free; closing any
			# stale peek here stops the next hand leaking open.
			_close_peek()
		if String(action.get("type", "")) == "defuse":
			_defuse_phase = ""
			_defuse_player = -1
		_drain_events_to_log()
		# Bots visibly pull the drawn card back to their seat; the face
		# is never shown (only their hand count grows).
		if String(action.get("type", "")) == "draw_card" \
				and actor >= 0 and not is_human(actor):
			_animate_bot_draw(actor)
		if game_mode == "table" and not table_public \
				and not _draw_reveal_active:
			# v1.4: no «put the phone in the middle» lock. If the same
			# player must continue privately (kitten defuse position,
			# future peek, target choice) the phone stays with them —
			# the kitten reveal is public on this screen, only the
			# reinsert position is secret. Otherwise the public table
			# (everyone's Nope buttons) comes back immediately.
			var acting_now := engine.acting_player_id()
			if engine.state.stage != EKGameState.STAGE_NONE \
					and acting_now == actor and is_human(actor) \
					and not engine.pending_open():
				viewer_id = actor
				_picked_up_for = actor
			else:
				table_public = true
				_picked_up_for = -1
				viewer_id = -1
				_game_panel.visible = false
				_table_panel.visible = true
				_rebuild_table()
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
	_update_defuse_target()
	_update_peek_nodes()
	var log_sig := "%d|%s" % [log_lines.size(),
		log_lines[log_lines.size() - 1] if not log_lines.is_empty() else ""]
	if log_sig != _sig_log:
		_sig_log = log_sig
		_log_label.text = log_lines[log_lines.size() - 1] \
			if not log_lines.is_empty() else ""


func _refresh_players(view: Dictionary) -> void:
	if _players_row != null:
		_players_row.custom_minimum_size = Vector2(0,
			_players_row_height(view["players"].size()))
	var sig := "%s|%d|%d|%d|%d" % [engine.state.phase, engine.owed_turns(),
		engine.state.current_player_id(), engine.state.next_player_id(),
		engine.state.direction]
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
			var vb := VBoxContainer.new()
			vb.add_theme_constant_override("separation", 0)
			vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var name_l := _label("", 21 if view["players"].size() >= 5 else 23 if view["players"].size() == 4 else 25, true)
			name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(_nameplate(name_l))
			# v1.38: larger responsive header profile avatar;
			# gold halo marks the turn.
			var hav := _header_avatar_size(view["players"].size())
			var avatar := EKCatAvatar.new(
				_avatar_for(int(pv["id"])), Vector2(hav, hav))
			avatar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			vb.add_child(avatar)
			var label := _label("", 21, true)
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ribbon := PanelContainer.new()
			ribbon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			ribbon.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var rsb := StyleBoxFlat.new()
			rsb.anti_aliasing = true
			rsb.bg_color = Color(0.44, 0.095, 0.095)
			rsb.set_corner_radius_all(9)
			rsb.border_width_left = 2
			rsb.border_width_right = 2
			rsb.border_width_top = 2
			rsb.border_width_bottom = 4
			rsb.border_color = Color(0.85, 0.68, 0.38, 0.95)
			EKShadow.apply(rsb, 0.28, 1.15) # v1.30 unified light
			rsb.content_margin_left = 14
			rsb.content_margin_right = 14
			ribbon.add_theme_stylebox_override("panel", rsb)
			ribbon.add_child(label)
			vb.add_child(ribbon)
			panel.add_child(vb)
			_players_row.add_child(panel)
			_player_widgets.append({"panel": panel, "label": label,
				"name_label": name_l, "avatar": avatar,
				"text": "", "color": Color.TRANSPARENT})
	for i in view["players"].size():
		var pv: Dictionary = view["players"][i]
		var pid := int(pv["id"])
		var is_current := bool(pv["is_current"]) \
			and engine.state.phase == EKGameState.PHASE_PLAY
		var color := C_SURFACE_2 if is_current else C_SURFACE
		if not bool(pv["is_alive"]):
			color = Color(0.10, 0.10, 0.11, 0.96)
		var text := "🃏 %s" % fa_num(int(pv["hand_size"]))
		if is_current and engine.owed_turns() > 1:
			text += "  ⚔️×%s" % fa_num(engine.owed_turns())
		if not bool(pv["is_alive"]):
			text += "\n💀 حذف شده"
		var w: Dictionary = _player_widgets[i]
		if w["text"] != text:
			w["text"] = text
			(w["label"] as Label).text = text
		# v1.20: gold halo on current, others muted, bold gold name.
		(w["name_label"] as Label).text = player_label(pid)
		(w["name_label"] as Label).add_theme_color_override("font_color",
			Color(1.0, 0.82, 0.30) if is_current else Color(C_CREAM, 0.75))
		if w.has("avatar") and is_instance_valid(w["avatar"]):
			var hav2 := _header_avatar_size(view["players"].size())
			var avc := w["avatar"] as Control
			if avc.custom_minimum_size.x != hav2:
				avc.custom_minimum_size = Vector2(hav2, hav2)
				avc.size = Vector2(hav2, hav2)
			(w["avatar"] as EKCatAvatar).set_state(_avatar_for(pid),
				C_GOLD if is_current else EKTableLayout.color_for(pid),
				is_current, not bool(pv["is_alive"]),
				not is_current and bool(pv["is_alive"]))
		if w["color"] != color:
			w["color"] = color
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0, 0, 0, 0)
			sb.set_corner_radius_all(24)
			sb.set_border_width_all(0)
			# Gold avatar ring marks current; no yellow box/shadow.
			(w["panel"] as PanelContainer).add_theme_stylebox_override(
				"panel", sb)
	_update_game_arrow()



func _refresh_status(view: Dictionary) -> void:
	if _claim_pid >= 0:
		_status_label.text = "" # v1.9: bar only, no guide text
		return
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
			_status_label.text = "" # v1.14: reveal + target say it
		_:
			# Whose turn it is: shown by the arrow + highlight, not text.
			if is_human(acting):
				_status_label.text = ("⚔️ بدهی نوبت: %s" \
					% fa_num(engine.owed_turns())) if engine.owed_turns() > 1 else ""
			else:
				_status_label.text = "🤖 %s فکر می‌کند…%s" % [player_label(acting), owed]


func _refresh_piles(view: Dictionary) -> void:
	var discard: Array = view["discard_pile"]
	var top_id := -1
	if not discard.is_empty():
		top_id = int(discard[discard.size() - 1]["id"])
	var chance := _kitten_chance()
	var prev_sig := ""
	for pc in _discard_previous_dicts(discard):
		prev_sig += "%d," % int(pc["id"])
	var sig := "%d|%d|%d|%s|%d|%d|%d" % [int(view["draw_pile_size"]),
		discard.size(), top_id, prev_sig, int(view["turn_number"]),
		engine.owed_turns(), int(chance["kittens"])]
	if sig == _sig_piles and not _pile_widgets.is_empty():
		return
	_sig_piles = sig
	if _pile_widgets.is_empty():
		# v1.11/v1.14 (Hosein): piles exactly at the table centre —
		# deck left, discard right, small gap, nothing else in the row (the
		# old info column pushed the pair off-centre). Kitten gauge
		# sits above the deck; an equal-height info block above the
		# discard keeps both cards level. Both piles are CARD_SIZE,
		# the same as a fan card.
		_clear_box(_piles_row)
		# v1.29 Phase 2A: honest EKPileView piles, upright and in
		# one shared perspective (old +2/-4deg tilts removed).
		var discard_view := EKPileView.new(
			EKPileView.Kind.DISCARD, PILE_SIZE)
		var discard_col := VBoxContainer.new()
		discard_col.add_theme_constant_override("separation", 4)
		var info_label := _label("", 21, true)
		info_label.custom_minimum_size = Vector2(PILE_SIZE.x, 84)
		info_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		discard_col.add_child(info_label)
		discard_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		discard_view.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		discard_col.add_child(discard_view)
		var discard_caption := _label("", 21, true)
		discard_col.add_child(discard_caption)
		_piles_row.add_child(discard_col)
		var draw_view := EKPileView.new(EKPileView.Kind.DECK, PILE_SIZE)
		var draw_col := VBoxContainer.new()
		draw_col.add_theme_constant_override("separation", 4)
		# v1.15: slim ring gauge floating in the gap above the
		# piles (centred on the pair via a negative-offset holder
		# in the deck column); no bar, no sentence.
		# v1.38: small modern bomb separate from cards; holder
		# reserves its space above the piles. No dotted connector.
		var gauge_holder := Control.new()
		gauge_holder.custom_minimum_size = Vector2(PILE_SIZE.x, 36)
		gauge_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var gauge := EKKittenGauge.new(Vector2(124, 190)) # v1.39 mechanical bomb
		gauge.position = Vector2(PILE_SIZE.x + 9.0 - 62.0, -154)
		gauge.show_caption = false # top ribbons sit right above
		gauge.z_index = 5
		gauge_holder.add_child(gauge)
		draw_col.add_child(gauge_holder)
		# v1.4: the deck itself is the draw control (pull toward
		# hand); input ownership stays in main.gd _input/_deck_*.
		draw_view.mouse_filter = Control.MOUSE_FILTER_STOP
		draw_view.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		draw_col.add_child(draw_view)
		var draw_caption := _label("", 21, true)
		draw_col.add_child(draw_caption)
		_piles_row.add_child(draw_col)
		# v1.14 (Hosein): swap piles — deck left, discard right,
		# easier to play a card onto the discard.
		_piles_row.move_child(draw_col, 0)
		_pile_widgets = {
			"draw_view": draw_view,
			"draw_caption": draw_caption,
			"discard_view": discard_view,
			"discard_caption": discard_caption,
			"info": info_label, "gauge": gauge, "texts": {},
		}
	var texts: Dictionary = _pile_widgets["texts"]
	var draw_caption := "دسته · %s" % fa_num(int(view["draw_pile_size"]))
	if texts.get("draw") != draw_caption:
		texts["draw"] = draw_caption
		(_pile_widgets["draw_caption"] as Label).text = draw_caption
	var deck_n129 := int(view["draw_pile_size"])
	(_pile_widgets["draw_view"] as EKPileView).set_pile(deck_n129)
	var discard_view: EKPileView = _pile_widgets["discard_view"]
	if discard.is_empty():
		discard_view.set_pile(0) # flat empty slot, no height
	else:
		discard_view.set_pile(discard.size(),
			discard[discard.size() - 1],
			_discard_previous_dicts(discard))
	var discard_caption := "دورریز" if discard.is_empty() \
		else "دورریز · %s" % fa_num(discard.size())
	if texts.get("discard") != discard_caption:
		texts["discard"] = discard_caption
		(_pile_widgets["discard_caption"] as Label).text = discard_caption
	var info := ""
	if engine.owed_turns() > 1:
		info = "⚔️ بدهی\nنوبت: %s" % fa_num(engine.owed_turns())
	if texts.get("info") != info:
		texts["info"] = info
		(_pile_widgets["info"] as Label).text = info
	var gauge_pct := int(chance["percent"])
	if texts.get("gauge") != gauge_pct:
		texts["gauge"] = gauge_pct
		(_pile_widgets["gauge"] as EKKittenGauge).set_percent(
			gauge_pct, "%d%%" % gauge_pct)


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


## Fan hand: larger overlapping cards in an arc (no scroll list).
## Tap raises/enlarges; drag up plays; drag sideways reorders/browses
## with inertia (see _on_fan_gui_input / _layout_fan).
func _ordered_hand(pid: int, hand: Array) -> Array:
	var order: Array = _hand_order.get(pid, [])
	var by_id := {}
	for card in hand:
		by_id[int(card["id"])] = card
	var out: Array = []
	for cid in order:
		if by_id.has(int(cid)):
			out.append(by_id[int(cid)])
			by_id.erase(int(cid))
	for card in hand:
		if by_id.has(int(card["id"])):
			out.append(card)
	var ids: Array = []
	for card in out:
		ids.append(int(card["id"]))
	_hand_order[pid] = ids
	return out


func _refresh_hand(view: Dictionary) -> void:
	if not _drag.is_empty():
		var drag_viewer := int(_drag.get("viewer", viewer_id))
		if drag_viewer != viewer_id or viewer_id < 0 \
				or _card_in_hand(int(_drag.get("card_id", -1))).is_empty():
			_cancel_card_gestures() # card/viewer gone under the finger
			_browse_focus = -1.0
			_browse_focus_target = -1.0
	var hand_sig := ""
	if viewer_id >= 0:
		for card in view["players"][viewer_id].get("hand", []):
			hand_sig += "%d," % int(card["id"])
	var sig := "%d|%d|%s|%s|%s|%s|%s" % [viewer_id,
		engine.acting_player_id(), String(view["stage"]),
		str(engine.pending_open()), str(selected_ids), hand_sig,
		str(_hand_order.get(viewer_id, []))]
	if sig == _sig_hand:
		_layout_fan()
		return
	_sig_hand = sig
	if _drag.is_empty():
		_fan_offset = 0.0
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
		var hidden := _label("نوبت ربات است؛ دست هیچ‌کس نشان داده نمی‌شود.", 22)
		hidden.set_anchors_preset(Control.PRESET_CENTER)
		hidden.offset_left = -320
		hidden.offset_right = 320
		_hand_box.add_child(hidden)
		_desc_label.text = ""
		return
	_hand_title.text = "🃏 دست %s (%s کارت)" % [
		player_label(viewer_id),
		fa_num(int(view["players"][viewer_id]["hand_size"]))]
	var legal := _legal_card_ids(viewer_id)
	var acting := engine.acting_player_id()
	var stage := String(view["stage"])
	var hand: Array = _ordered_hand(viewer_id,
		view["players"][viewer_id].get("hand", []))
	var seen := {}
	for i in hand.size():
		var card: Dictionary = hand[i]
		var cid := int(card["id"])
		seen[cid] = true
		var cv = _hand_views.get(cid)
		if cv == null or not is_instance_valid(cv):
			cv = EKCardView.new(card, false, _fan_card_size())
			# Gestures are handled centrally in _input (browse slide must
			# track the finger across cards, not stick to the first one).
			cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_hand_views[cid] = cv
		cv.set_card(card, false)
		if cv.get_parent() != _hand_box:
			if cv.get_parent() != null:
				cv.get_parent().remove_child(cv)
			_hand_box.add_child(cv)
		if cv.get_index() != i:
			_hand_box.move_child(cv, i)
		var playable := false
		if stage == EKGameState.STAGE_DEFUSE and _defuse_phase in ["ready", "timing"] \
				and viewer_id == acting \
				and String(card["name"]) == "defuse":
			playable = true # v1.7: drag the Defuse to the centre, fast!
		elif stage == EKGameState.STAGE_CHOOSE_CARD_TO_GIVE \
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
	_layout_fan()
	_update_desc(hand)


## Positions the fan: large centred overlapping arc filling the bottom
## of the screen. Computes target transforms; _process lerps cards to
## them, so neighbours part smoothly around a dragged card's live
## reorder slot and everything settles softly on release.
## v1.11 (Hosein): large hands go multi-row instead of shrinking
## into one unreadable strip. v1.24 (fan-drag-sim): up to five rows
## so a 50-card hand fits inside the thumb insets with a readable
## ~46px visible strip instead of overflowing 87px per side.
## <=8: 1 row, 9-16: 2, 17-27: 3, 28-40: 4, 41+: 5.
func _fan_rows(n: int) -> int:
	if n <= 8:
		return 1
	if n <= 16:
		return 2
	if n <= 27:
		return 3
	if n <= 40:
		return 4
	return 5


## Cards per row, balanced; earlier rows (top) fill first.
func _fan_row_counts(n: int) -> Array:
	var rows := _fan_rows(n)
	var counts: Array = []
	var left := n
	for r in rows:
		var c := int(ceil(float(left) / float(rows - r)))
		counts.append(c)
		left -= c
	return counts


## v1.38 responsive fan metrics — the root fix for Hosein's
## screenshot. The old multi-row cap forced spacing = 0.62 card
## widths, so a 9-card hand was width-capped at ~148x208 no
## matter how tall the phone was, and the extra vertical room
## stayed empty. Now card size is solved from the ACTUAL hand
## box (which grows with aspect ratio via stretch=expand) and a
## minimum visible/touchable strip per covered card: taller
## phones get genuinely larger cards with more overlap, shorter
## phones shrink proportionally, and the strip a finger aims at
## never drops below ~42px even at 50 cards. Pure function of
## (n, box, peek) so smoke can verify many aspects without a
## device. Returns card_size, spacing (strip pitch), row_step.
func _fan_metrics(n: int, box_size: Vector2, peek: bool,
		viewport_h := 1280.0) -> Dictionary:
	var rows := _fan_rows(maxi(n, 1))
	var counts := _fan_row_counts(maxi(n, 1))
	var max_row := 0
	for cc in counts:
		max_row = maxi(max_row, int(cc))
	var inset := 84.0 if peek else 24.0
	var avail_w := maxf(240.0, box_size.x - inset * 2.0 - 8.0)
	var avail_h := maxf(120.0, box_size.y - 28.0)
	# Row step stays 52% of card height: an upper card's centre
	# must remain in its own visible band, or hit-testing would
	# hand it to the row below (browse oscillation). The size
	# win comes from horizontal overlap, not row compression.
	var step_frac := 0.52
	var h_by_height := avail_h / (1.0 + step_frac * float(rows - 1))
	var h_cap := (372.0 if viewport_h > 1400.0 else CARD_SIZE.y) \
		if rows == 1 else 305.0
	var h := minf(h_by_height, h_cap)
	var min_strip := 64.0
	if rows == 1:
		# Preserve the approved large single-row fan; only the
		# box height (aspect) drives it, capped as before.
		h = clampf(avail_h * 0.96, 150.0, h_cap)
	else:
		# Minimum visible strip by row crowding: roomy rows keep
		# a wide readable strip, crowded rows trade strip for
		# card size but never below a precise touch target.
		if max_row >= 10:
			min_strip = 42.0
		elif max_row == 9:
			min_strip = 44.0
		elif max_row == 8:
			min_strip = 46.0
		elif max_row == 7:
			min_strip = 52.0
		elif max_row == 6:
			min_strip = 58.0
		if max_row > 1:
			var w_by_strip := avail_w - min_strip * float(max_row - 1)
			h = minf(h, w_by_strip / EKCardView.CARD_ASPECT)
		h = clampf(h, 72.0, h_cap)
	var card_size := Vector2(h * EKCardView.CARD_ASPECT, h)
	var spacing := card_size.x * 0.62
	if max_row > 1:
		# Use the width that exists: a small crowded card must
		# not keep a 0.62-width strip when the row can spread to
		# a precise >=42px touch strip (50-card short phones).
		spacing = clampf((avail_w - card_size.x)
			/ float(max_row - 1), 30.0,
			maxf(card_size.x * 0.62, min_strip))
	var row_step := card_size.y * step_frac
	if rows > 1:
		row_step = minf(row_step, maxf(24.0,
			(avail_h - card_size.y) / float(rows - 1)))
	return {"card_size": card_size, "spacing": spacing,
		"row_step": row_step, "rows": rows, "counts": counts,
		"max_row": max_row, "inset": inset, "avail_w": avail_w}


func _current_fan_metrics(n: int) -> Dictionary:
	var box_size := Vector2(684, 380)
	if _hand_box != null and _hand_box.size.x > 100.0 \
			and _hand_box.size.y > 100.0:
		box_size = _hand_box.size
	return _fan_metrics(n, box_size, _peek_required(),
		get_viewport_rect().size.y)


func _fan_card_size() -> Vector2:
	var n := 0
	if engine != null and viewer_id >= 0:
		n = engine.state.player_by_id(viewer_id).hand.size()
	return _current_fan_metrics(maxi(n, 1))["card_size"]

func _layout_fan() -> void:
	if _hand_box == null or viewer_id < 0:
		return
	_fan_layout_count += 1
	# Only the current hand's views: stale views queue_freed during a
	# refresh are still children this frame and must not inflate the
	# row count (v1.11 two-row layout exposed this).
	var cards: Array = []
	for cid in _hand_order.get(viewer_id, []):
		var cv0 = _hand_views.get(int(cid))
		if cv0 != null and is_instance_valid(cv0) \
				and cv0.get_parent() == _hand_box:
			cards.append(cv0)
	var n := cards.size()
	if n == 0:
		_fan_targets.clear()
		return
	# Prune stale targets from previous hands (v1.35: an auto-selected
	# DEFUSE target otherwise lingered enlarged into the next hand).
	var live_ids := {}
	for cv1 in cards:
		live_ids[int(cv1.card.get("id", -1))] = true
	for tid in _fan_targets.keys():
		if not live_ids.has(int(tid)):
			_fan_targets.erase(tid)
	var box_size := _hand_box.size
	if box_size.x < 100.0 or box_size.y < 100.0:
		box_size = Vector2(684, 380)
	# v1.38: one responsive metrics solve for size/spacing/step.
	var metrics := _fan_metrics(n, box_size, _peek_required(),
		get_viewport_rect().size.y)
	var inset := float(metrics["inset"])
	var width := box_size.x - inset * 2.0
	var box_h := box_size.y
	var card_size: Vector2 = metrics["card_size"]
	var counts: Array = metrics["counts"]
	var rows := counts.size()
	var max_row := int(metrics["max_row"])
	var spacing := float(metrics["spacing"])
	var row_step := float(metrics["row_step"])
	var bottom_y := box_h - card_size.y - 28.0
	# Browse offset can never push the widest row off-screen.
	var widest := card_size.x + spacing * float(maxi(max_row - 1, 0))
	var max_offset := maxf(0.0, (width - widest) * 0.5)
	_fan_offset = clampf(_fan_offset, -max_offset, max_offset)
	var picked := not _drag.is_empty() \
		and String(_drag.get("state", "")) == "picked"
	var drag_cid := int(_drag.get("card_id", -1)) if picked else -1
	var orig_idx := int(_drag.get("orig_idx", -1)) if picked else -1
	var insert_idx := int(_drag.get("insert_idx", -1)) if picked else -1
	var partner_id := int(_drag.get("partner_id", -1)) if picked else -1
	# Slot -> (row, col) lookup for the current row counts.
	var slot_row: Array = []
	var slot_col: Array = []
	for r in rows:
		for c in int(counts[r]):
			slot_row.append(r)
			slot_col.append(c)
	var focus_row := -1
	var focus_col := -1
	if _browse_id >= 0 and _fan_slots.has(_browse_id):
		focus_row = int(_fan_slots[_browse_id].get("row", -1))
		focus_col = int(_fan_slots[_browse_id].get("col", -1))
	for i in n:
		var cv: EKCardView = cards[i]
		var cid := int(cv.card.get("id", -1))
		if cid == drag_cid:
			continue # picked-up card follows the finger (see _process)
		var slot := i
		if insert_idx >= 0 and orig_idx >= 0:
			slot = i - (1 if i > orig_idx else 0)
			if slot >= insert_idx:
				slot += 1 # gap opens at the preview slot
		slot = clampi(slot, 0, n - 1)
		var row := int(slot_row[slot])
		var col := int(slot_col[slot])
		var row_n := int(counts[row])
		var row_total := card_size.x + spacing * float(maxi(row_n - 1, 0))
		var start_x := inset + (width - row_total) * 0.5 + _fan_offset
		var x := start_x + spacing * float(col)
		var mid := float(row_n - 1) * 0.5
		var t := (float(col) - mid) / maxf(1.0, mid)
		var y := bottom_y - row_step * float(rows - 1 - row)
		var selected := cid in selected_ids
		var partner := cid == partner_id
		var base_pos := Vector2(x, y + absf(t) * 6.0)
		# Stable slot geometry for hit-testing (pre-lift/pre-scale).
		# v1.24: reuse the slot dict in place (no per-frame dict
		# allocation in the layout/motion path) and record the
		# visible-strip geometry: a covered card shows only its
		# left `spacing` px; the last card of a row shows fully.
		var strip_w := card_size.x if col >= row_n - 1 else spacing
		var slot_d: Dictionary = _fan_slots.get(cid, {})
		slot_d["centre"] = base_pos + card_size * 0.5
		slot_d["left"] = base_pos.x
		slot_d["top"] = base_pos.y
		slot_d["row"] = row
		slot_d["col"] = col
		slot_d["row_n"] = row_n
		slot_d["spacing"] = spacing
		slot_d["row_step"] = row_step
		slot_d["strip_w"] = strip_w
		slot_d["idx"] = i
		slot_d["card_size"] = card_size
		slot_d["z"] = row * 40 + col
		_fan_slots[cid] = slot_d
		# v1.23 SINGLE focus: cards overlap in layers, so a shared
		# area belongs to exactly one (topmost) card. Only
		# _browse_id ever lifts/enlarges; neighbours (same row or
		# other rows) only part sideways, never co-focus. The old
		# 1.55-slot falloff lifted overlapping neighbours together.
		var browse_w := 0.0
		var part_w := 0.0
		var browse_dx := 0.0
		if not picked and _browse_point != Vector2.INF \
				and not _drag.is_empty() \
				and String(_drag.get("state", "")) == "browse":
			var centre0 := base_pos + card_size * 0.5
			# Parting distance in SLOT units from the focused
			# card (v1.24: finger sits on the visible strip, far
			# from covered centres, so pixel distance to the
			# finger would under-part neighbours).
			var dx := float(col - focus_col) if focus_col >= 0 else \
				(centre0.x - _browse_point.x) / maxf(spacing, 28.0)
			browse_dx = dx if dx != 0.0 else \
				signf(centre0.x - _browse_point.x)
			var dy := float(row - focus_row) if focus_row >= 0 else \
				(centre0.y - _browse_point.y) \
				/ maxf(row_step, 40.0)
			if cid == _browse_id:
				# Full focus weight (strength ramps on scroll start;
				# _animate_fan lerps the visuals, so switching focus
				# settles/rises smoothly with no flicker).
				browse_w = _browse_strength
			else:
				part_w = clampf(1.0 - sqrt(dx * dx + dy * dy) / 1.35,
					0.0, 1.0)
				part_w = part_w * part_w * (3.0 - 2.0 * part_w)
				part_w *= _browse_strength
		var lift := 0.0
		var scale_v := Vector2.ONE
		# Lower rows draw above upper rows; browse/pickup above all.
		var z := row * 40 + col
		if browse_w > 0.001:
			# v1.38: focus enlarges to an absolute readable
			# height (~345px) — already-large responsive cards
			# need only a modest scale/lift, small 4-5 row cards
			# still grow a lot. Never a fixed 1.46x on a 340px card.
			var lift_full := 154.0 if rows == 1 else \
				clampf(372.0 - card_size.y, 54.0, 126.0)
			lift = lift_full * browse_w
			var bs_full := clampf(345.0 / card_size.y, 1.12, 2.2)
			var bs := 1.0 + (bs_full - 1.0) * browse_w
			scale_v = Vector2(bs, bs)
			if cid == _browse_id:
				z = 150
		elif partner:
			lift = 34.0
			scale_v = Vector2(1.12, 1.12)
			z = 140
		elif selected:
			lift = 40.0
			scale_v = Vector2(1.14, 1.14)
			z = 100
		var pos := base_pos - Vector2(0, lift)
		if part_w > 0.001:
			# Neighbours only part sideways; no lift, no enlarge.
			pos.x += signf(browse_dx) * 46.0 * part_w
		if browse_w > 0.001 and cid == _browse_id:
			# v1.24 hit/visual agreement: the finger grabs the
			# visible left strip, so centre the enlarged card on
			# that strip (not on the covered card centre, which
			# sat 37-83px right of the finger). Last-in-row cards
			# show fully and need no shift.
			pos.x -= (card_size.x - strip_w) * 0.5 * browse_w
		if browse_w > 0.5:
			# Keep the enlarged card's visual rect on screen
			# (pivot is bottom-centre, so visual left = pos.x +
			# card_size.x * (1 - scale) / 2).
			var bw := card_size.x * scale_v.x
			var vis_left := pos.x + (card_size.x - bw) * 0.5
			var clamped := clampf(vis_left, inset - 56.0,
				inset + width - bw + 56.0)
			pos.x += clamped - vis_left
		# v1.24 visible-only view writes: hidden views keep their
		# slot/target geometry (privacy + reopen snap) but get no
		# Control property writes in the per-frame layout path.
		var view_visible := cv.visible and _hand_box.visible
		if view_visible:
			if cv.size != card_size:
				cv.set_card_size(card_size)
			var pivot := Vector2(card_size.x * 0.5, card_size.y)
			if cv.pivot_offset != pivot:
				cv.pivot_offset = pivot
		var target_d: Dictionary = _fan_targets.get(cid, {})
		target_d["pos"] = pos
		target_d["rot"] = t * clampf(1500.0 / card_size.y, 3.5, 8.0) * (1.0 - browse_w)
		target_d["scale"] = scale_v
		target_d["z"] = z
		target_d["row"] = row
		target_d["focus_w"] = browse_w
		target_d["elev"] = clampf(browse_w * 0.55 + (0.45 if selected or partner else 0.0), 0.0, 1.0) # v1.30
		_fan_targets[cid] = target_d
		if view_visible:
			if cv.position == Vector2.ZERO:
				cv.position = pos
				cv.rotation_degrees = t * clampf(1500.0 / card_size.y, 3.5, 8.0)
			if cv.z_index != z:
				cv.z_index = z


## Smooth motion: dragged card eases after the finger with a tilt;
## every other card eases to its fan target (parting / settling).
func _animate_fan(delta: float) -> void:
	if _hand_box == null or not _hand_box.visible:
		return
	var k := 1.0 - exp(-FAN_ANIM_RATE * delta) # v1.24: 14 -> 18/s
	var picked := not _drag.is_empty() \
		and String(_drag.get("state", "")) == "picked"
	var drag_cid := int(_drag.get("card_id", -1)) if picked else -1
	for child in _hand_box.get_children():
		if not (child is EKCardView):
			continue
		var cv: EKCardView = child
		if not cv.visible:
			continue # v1.24 visible-only animation
		var cid := int(cv.card.get("id", -1))
		if cid == drag_cid and _drag.has("target_pos"):
			cv.position = cv.position.lerp(_drag["target_pos"],
				1.0 - exp(-22.0 * delta))
			var tilt := clampf(float(_drag.get("tilt", 0.0)), -18.0, 18.0)
			cv.rotation_degrees = lerpf(cv.rotation_degrees, tilt, k)
			cv.scale = cv.scale.lerp(
				Vector2(FAN_PICKED_SCALE, FAN_PICKED_SCALE), k)
			cv.z_index = 200
			cv.set_elevation(0.9) # v1.30 dragged: lifted shadow
			# Cat-pair ×2 ghost rides attached behind the picked card.
			if _pair_ghost != null and is_instance_valid(_pair_ghost):
				var hand_global := _hand_box.get_global_rect().position
				_pair_ghost.position = hand_global + cv.position \
					+ Vector2(34, -26)
				_pair_ghost.rotation_degrees = cv.rotation_degrees + 7.0
				_pair_ghost.scale = cv.scale
		elif _fan_targets.has(cid):
			var target: Dictionary = _fan_targets[cid]
			var tpos: Vector2 = target["pos"]
			var trot := float(target["rot"])
			var tscale: Vector2 = target["scale"]
			cv.set_elevation(float(target.get("elev", 0.0))) # v1.30 quantised, cheap
			# Settled cards cost nothing per frame.
			if cv.position.distance_squared_to(tpos) < 0.04 \
					and absf(cv.rotation_degrees - trot) < 0.05 \
					and cv.scale.distance_squared_to(tscale) < 0.000004:
				continue
			cv.position = cv.position.lerp(tpos, k)
			cv.rotation_degrees = lerpf(cv.rotation_degrees, trot, k)
			cv.scale = cv.scale.lerp(tscale, k)


func _on_fan_gui_input(event: InputEvent, card: Dictionary) -> void:
	if engine == null or _cover_mode != "":
		return
	var cid := int(card["id"])
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			var cv0 = _hand_views.get(cid)
			var start_pos := Vector2.ZERO
			if cv0 != null and is_instance_valid(cv0):
				start_pos = (cv0 as Control).position
			var order: Array = _hand_order.get(viewer_id, [])
			_drag = {"card_id": cid, "card": card, "start": mb.global_position,
				"last": mb.global_position, "moved": false,
				"velocity_x": 0.0, "start_pos": start_pos,
				"target_pos": start_pos, "tilt": 0.0,
				"insert_idx": order.find(cid)}
			_fan_velocity = 0.0
			_fan_offset = 0.0
		elif not _drag.is_empty() and int(_drag["card_id"]) == cid:
			var delta: Vector2 = mb.global_position - _drag["start"]
			var was_moved: bool = _drag["moved"]
			_drag = {}
			if delta.y < -78.0 and absf(delta.y) > absf(delta.x):
				_drag_up_play(card)
			elif not was_moved:
				_on_card_tapped(card)
			else:
				# Soft settle back into the (possibly new) slot.
				_layout_fan()
	elif event is InputEventMouseMotion and not _drag.is_empty() \
			and int(_drag["card_id"]) == cid:
		var mm := event as InputEventMouseMotion
		var delta: Vector2 = mm.global_position - _drag["start"]
		if delta.length() > 10.0:
			_drag["moved"] = true
		_drag["velocity_x"] = mm.velocity.x
		_drag["last"] = mm.global_position
		_drag["target_pos"] = (_drag["start_pos"] as Vector2) + delta
		_drag["tilt"] = clampf(mm.velocity.x * 0.012 + delta.x * 0.03,
			-18.0, 18.0)
		# Live reorder: the slot under the dragged card's centre is
		# where it will land; neighbours part around it immediately.
		if bool(_drag["moved"]) and absf(delta.y) < 110.0:
			var order: Array = _hand_order.get(viewer_id, []).duplicate()
			var cur := order.find(cid)
			if cur >= 0 and order.size() > 1:
				var cv = _hand_views.get(cid)
				var centre_x := 0.0
				if cv != null and is_instance_valid(cv):
					centre_x = (cv as Control).position.x \
						+ (cv as Control).size.x * 0.5
				var width := _hand_box.size.x
				if width < 100.0:
					width = 684.0
				var card_size := _fan_card_size()
				var spacing := minf(card_size.x * 0.62,
					(width - card_size.x - 8.0) / float(order.size() - 1))
				spacing = maxf(spacing, 30.0)
				var total := card_size.x + spacing * float(order.size() - 1)
				var start_x := (width - total) * 0.5
				var slot := int(round((centre_x - start_x
					- card_size.x * 0.5) / spacing))
				slot = clampi(slot, 0, order.size() - 1)
				if slot != cur:
					order.remove_at(cur)
					order.insert(slot, cid)
					_hand_order[viewer_id] = order
					# Keep view child order matching the new slot order
					# without rebuilding the hand mid-drag.
					var views: Array = []
					for id in order:
						if _hand_views.has(int(id)):
							views.append(_hand_views[int(id)])
					for vi in views.size():
						_hand_box.move_child(views[vi], vi)
				_drag["insert_idx"] = slot
		_layout_fan()


func _reorder_hand_card(cid: int, step: int) -> void:
	if viewer_id < 0:
		return
	var order: Array = _hand_order.get(viewer_id, []).duplicate()
	var idx := order.find(cid)
	if idx < 0:
		return
	var target := clampi(idx + step, 0, order.size() - 1)
	if target == idx:
		return
	order.remove_at(idx)
	order.insert(target, cid)
	_hand_order[viewer_id] = order
	_click()


## Drag-up = play this card (cat pair auto-completes, Favor-give gives).
func _drag_up_play(card: Dictionary) -> void:
	var cid := int(card["id"])
	# v1.9 claim: drag the Nope out to the centre to play it.
	if _claim_pid >= 0 and viewer_id == _claim_pid \
			and String(card["name"]) == EKCard.NOPE:
		for m in engine.legal_moves(viewer_id):
			if String(m.get("type", "")) == "play_nope":
				apply_ui_action(m)
				return
		selected_ids = [cid]
		_sig_hand = ""
		_refresh()
		return
	var acting := engine.acting_player_id()
	if viewer_id != acting or engine.pending_open():
		selected_ids = [cid]
		_sig_hand = ""
		_refresh()
		return
	if engine.state.stage == EKGameState.STAGE_DEFUSE:
		if String(card["name"]) == "defuse" and _defuse_phase in ["ready", "timing"]:
			_defuse_card_played()
		return
	if engine.state.stage == EKGameState.STAGE_CHOOSE_CARD_TO_GIVE:
		apply_ui_action({"type": "give_card", "player_id": viewer_id,
			"card_id": cid})
		return
	if String(card["name"]) == "cat_card":
		for m in engine.legal_moves(viewer_id):
			if String(m.get("type", "")) == "play_cat_pair" \
					and (int(m["card_id"]) == cid
						or int(m["second_card_id"]) == cid):
				apply_ui_action(m)
				return
		selected_ids = [cid]
		_sig_hand = ""
		_refresh()
		return
	if _legal_card_ids(viewer_id)["singles"].has(cid):
		apply_ui_action({"type": "play_card", "player_id": viewer_id,
			"card_id": cid})
	else:
		selected_ids = [cid]
		_sig_hand = ""
		_refresh()


## v1.24: viewer's hand as id -> card dict, cached. Fingerprint is
## viewer + size + id checksum (O(n) ints, no allocation); rebuilt
## from the engine hand only when it changes. This replaces the old
## _card_in_hand, which rebuilt engine.view_for() (sort + a dict per
## card + discard) on EVERY call — and the hit-test called it per
## slot, twice per browse motion (~200 view rebuilds at 50 cards).
func _hand_cards() -> Dictionary:
	if viewer_id < 0 or engine == null:
		return {}
	var hand: Array = engine.state.player_by_id(viewer_id).hand
	var checksum := 0
	for c in hand:
		checksum = (checksum * 31 + int(c.id)) & 0x7fffffff
	var key := "%d|%d|%d" % [viewer_id, hand.size(), checksum]
	if key != _hand_cache_key:
		_hand_cache_key = key
		_hand_card_cache.clear()
		for c in hand:
			_hand_card_cache[int(c.id)] = c.to_dict()
	return _hand_card_cache


func _card_in_hand(cid: int) -> Dictionary:
	return _hand_cards().get(cid, {})


func _update_desc(hand: Array) -> void:
	if selected_ids.is_empty():
		_desc_label.text = ""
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
	if _draw_button != null:
		_draw_button.disabled = not (my_turn and stage == EKGameState.STAGE_NONE)
	_play_button.disabled = true
	_play_button.text = "بازی کن"
	if _draw_hint != null:
		_draw_hint.visible = _claim_pid < 0 and _steal_pid < 0
	if _claim_pid >= 0 and viewer_id == _claim_pid:
		_play_button.text = "🚫 نه!"
		var selc := _card_in_hand(int(selected_ids[0])) \
			if selected_ids.size() == 1 else {}
		_play_button.disabled = String(selc.get("name", "")) != EKCard.NOPE \
			or not _can_nope(viewer_id)
		return
	if not my_turn:
		return
	if stage == EKGameState.STAGE_DEFUSE:
		if bool(engine.state.stage_data.get("has_defuse", true)):
			_play_button.text = "🧯 خنثی‌ساز را بازی کن! (%s)" \
				% fa_num(int(ceil(maxf(0.0, _defuse_time_left))))
		else:
			_play_button.text = "💣 بمب داره می‌ترکه! (%s)" \
				% fa_num(int(ceil(maxf(0.0, _defuse_time_left))))
		var sel := _card_in_hand(int(selected_ids[0])) \
			if selected_ids.size() == 1 else {}
		_play_button.disabled = _defuse_phase not in ["ready", "timing"] \
			or String(sel.get("name", "")) != "defuse"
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


# ------------------------------------------------- v1.4 touch interaction
## Touch intent model (no centre-phone lock):
##  - slide over the fan  -> browse: card under finger enlarges, nothing
##    attaches to the finger;
##  - pull up, NO timer -> pick up instantly:
##    card attaches, neighbours part around the preview slot, sideways
##    drag reorders, releasing in the hand commits the slot;
##  - drag a picked playable card into the centre play zone and release
##    -> play it (cat pair shows a translucent x2 ghost partner);
##  - draw by pulling the top deck card toward your hand past
##    DRAW_PULL_THRESHOLD (release earlier = snap back, short tap also
##    draws); the drawn face flips privately in your hand only.

func _any_overlay_visible() -> bool:
	for o in [_cover_overlay, _nope_overlay, _target_overlay,
			_future_overlay, _defuse_overlay, _result_overlay,
			_settings_overlay, _kitten_overlay, _explosion_overlay]:
		if o != null and is_instance_valid(o) and o.visible:
			return true
	return false


## v1.8 multitouch router. Godot emulates mouse events from the FIRST
## touch only (emulate_mouse_from_touch), so in v1.7 the peek-anchor
## thumb consumed that emulation and the playing finger was dead —
## and the same flaw hit every hold+tap combination in the game.
## Now: the first touch keeps driving Controls through emulation
## exactly as before, and every additional touch is routed here by
## touch index — anchor, fan, deck, buttons (menu, overlays, table
## Nope seats, cover, result, settings), defuse slider, seat-card
## drags, menu scroll, option buttons and name fields. Each gesture
## has exactly one owner finger; extra fingers cannot hijack or
## stick another finger's gesture.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_on_touch_event(event as InputEventScreenTouch)
		return
	if event is InputEventScreenDrag:
		_on_touch_drag(event as InputEventScreenDrag)
		return
	# v1.18 first-finger drag scroll for menu/help (emulated mouse
	# path): press on non-button menu area, drag, fling.
	if _menu_panel != null and _menu_panel.visible \
			and not _any_overlay_visible():
		if event is InputEventMouseButton:
			var mbm := event as InputEventMouseButton
			if mbm.button_index == MOUSE_BUTTON_LEFT:
				if mbm.pressed:
					var hitm := _hit_control(mbm.global_position)
					if hitm.get("control") is ScrollContainer:
						_start_touch_gesture(MOUSE_OWNER,
							mbm.global_position, hitm["control"])
				elif _touch_gestures.has(MOUSE_OWNER):
					_manual_release(MOUSE_OWNER, mbm.global_position, false)
		elif event is InputEventMouseMotion \
				and _touch_gestures.has(MOUSE_OWNER):
			var mmm := event as InputEventMouseMotion
			_manual_motion(MOUSE_OWNER, mmm.global_position, mmm.relative)
	# Mouse path: desktop pointer, or the emulated first touch.
	if engine == null or _game_panel == null or not _game_panel.visible:
		return
	if _cover_mode != "" or _any_overlay_visible():
		return
	if _peek_required() and not _peek_open:
		# Hand closed: the anchor opens it, the v1.10 held card may
		# still move/release — and v1.13: drawing from the centre
		# deck never needs the thumb (it is a public turn action).
		if event is InputEventMouseButton:
			var mb0 := event as InputEventMouseButton
			if mb0.button_index == MOUSE_BUTTON_LEFT and mb0.pressed \
					and _in_anchor_zone(mb0.global_position):
				_anchor_mouse = true
				_peek_anchor_down()
			elif mb0.button_index == MOUSE_BUTTON_LEFT and mb0.pressed \
					and _held_drag_card_id() < 0 \
					and _drag.is_empty() and _deck_pull.is_empty() \
					and _can_draw() \
					and _deck_global_rect().grow(14.0) \
					.has_point(mb0.global_position):
				_deck_press(mb0.global_position, MOUSE_OWNER)
			elif mb0.button_index == MOUSE_BUTTON_LEFT \
					and not mb0.pressed \
					and not _deck_pull.is_empty() \
					and int(_deck_pull.get("owner", MOUSE_OWNER)) == MOUSE_OWNER:
				_deck_release(mb0.global_position)
			elif mb0.button_index == MOUSE_BUTTON_LEFT \
					and not mb0.pressed and _held_drag_card_id() >= 0 \
					and int(_drag.get("owner", MOUSE_OWNER)) == MOUSE_OWNER:
				_fan_release(mb0.global_position)
		elif event is InputEventMouseMotion:
			var mm0 := event as InputEventMouseMotion
			if not _deck_pull.is_empty() \
					and int(_deck_pull.get("owner", MOUSE_OWNER)) == MOUSE_OWNER:
				_deck_motion(mm0.global_position)
			elif _held_drag_card_id() >= 0 \
					and int(_drag.get("owner", MOUSE_OWNER)) == MOUSE_OWNER:
				_fan_motion(mm0.global_position, mm0.velocity)
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			if _in_anchor_zone(mb.global_position) and _peek_required():
				return # anchor thumb, not a card grab
			if not _drag.is_empty() or not _deck_pull.is_empty():
				return # another finger owns the gesture
			if _can_draw() and _deck_global_rect().grow(14.0) \
					.has_point(mb.global_position):
				_deck_press(mb.global_position, MOUSE_OWNER)
			elif viewer_id >= 0 and _hand_box.visible:
				var card := _card_under_finger(mb.global_position)
				if not card.is_empty():
					_fan_press(mb.global_position, card, MOUSE_OWNER)
		else:
			if _anchor_mouse:
				_anchor_mouse = false
				_peek_anchor_up()
				return
			if not _deck_pull.is_empty() \
					and int(_deck_pull.get("owner", MOUSE_OWNER)) == MOUSE_OWNER:
				_deck_release(mb.global_position)
			elif not _drag.is_empty() \
					and int(_drag.get("owner", MOUSE_OWNER)) == MOUSE_OWNER:
				_fan_release(mb.global_position)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if not _deck_pull.is_empty() \
				and int(_deck_pull.get("owner", MOUSE_OWNER)) == MOUSE_OWNER:
			_deck_motion(mm.global_position)
		elif not _drag.is_empty() \
				and int(_drag.get("owner", MOUSE_OWNER)) == MOUSE_OWNER:
			_fan_motion(mm.global_position, mm.velocity)


func _on_touch_event(st: InputEventScreenTouch) -> void:
	if st.device == EMULATED_DEVICE:
		return # mouse-emulated touch (desktop): mouse path handles it
	if st.pressed:
		if _active_touches.has(st.index):
			return
		_active_touches[st.index] = st.position
		if _emulated_touch_index < 0:
			_emulated_touch_index = st.index
		# Any finger may become the peek anchor, first or later.
		if _peek_required() and _anchor_touch_index < 0 \
				and _in_anchor_zone(st.position):
			_anchor_touch_index = st.index
			_peek_anchor_down()
			return
		if st.index == _emulated_touch_index:
			return # first finger: emulated mouse + GUI drive it
		_manual_press(st.index, st.position)
	else:
		var was_anchor := st.index == _anchor_touch_index
		_active_touches.erase(st.index)
		if st.index == _emulated_touch_index:
			_emulated_touch_index = -1
		if was_anchor:
			_anchor_touch_index = -1
			_peek_anchor_up() # cancels other fingers' gestures safely
			return
		_manual_release(st.index, st.position, st.canceled)


func _on_touch_drag(sd: InputEventScreenDrag) -> void:
	if sd.device == EMULATED_DEVICE:
		return
	if not _active_touches.has(sd.index):
		return
	_active_touches[sd.index] = sd.position
	if sd.index == _anchor_touch_index:
		return # anchor thumb sliding must not browse or press anything
	if _touch_gestures.has(sd.index):
		_manual_motion(sd.index, sd.position, sd.relative)
	elif not _drag.is_empty() \
			and int(_drag.get("owner", MOUSE_OWNER)) == sd.index:
		_fan_motion(sd.position, sd.velocity)
	elif not _deck_pull.is_empty() \
			and int(_deck_pull.get("owner", MOUSE_OWNER)) == sd.index:
		_deck_motion(sd.position)


## Press from a non-emulated (second+) finger.
func _manual_press(index: int, pos: Vector2) -> void:
	# v1.10: while a dragged card is out and the rest of the hand is
	# hidden, no new finger may press anything (anchor re-press is
	# handled before this); the card finger owns the stage.
	if _peek_required() and not _peek_open and _held_drag_card_id() >= 0:
		return
	# Topmost real control first:
	# any screen or overlay, even while the anchor thumb is held.
	var hit := _hit_control(pos)
	var control: Control = hit.get("control")
	if control != null:
		_start_touch_gesture(index, pos, control)
		return
	if bool(hit.get("occluded", false)):
		return # e.g. overlay dim or a disabled button: nothing under it
	# Otherwise the game gestures: deck pull and fan, same rules as
	# the mouse path (no overlay/cover, peek open when required).
	if engine == null or _game_panel == null or not _game_panel.visible:
		return
	if _cover_mode != "" or _any_overlay_visible():
		return
	if not _drag.is_empty() or not _deck_pull.is_empty():
		return # one card/deck gesture at a time
	if _in_anchor_zone(pos) and _peek_required():
		return # thumb zone while anchor already held
	# v1.13: deck pull needs no thumb; the fan still does.
	if _can_draw() and _deck_global_rect().grow(14.0).has_point(pos):
		_deck_press(pos, index)
	elif _peek_required() and not _peek_open:
		return
	elif viewer_id >= 0 and _hand_box.visible:
		var card := _card_under_finger(pos)
		if not card.is_empty():
			_fan_press(pos, card, index)


func _manual_motion(index: int, pos: Vector2, relative: Vector2) -> void:
	var g: Dictionary = _touch_gestures.get(index, {})
	if g.is_empty():
		return
	var control: Control = g.get("control")
	if control == null or not is_instance_valid(control):
		_touch_gestures.erase(index)
		return
	match String(g.get("kind", "")):
		"button":
			# v1.18: dragging a button inside a scroll area scrolls
			# (help/menu) instead of pressing it.
			var sc0: ScrollContainer = g.get("scroll")
			if sc0 != null and is_instance_valid(sc0) \
					and pos.distance_to(g.get("start", pos)) > 18.0:
				control.modulate = g.get("modulate", Color.WHITE)
				g = {"kind": "scroll", "control": sc0, "vel": 0.0,
					"last_msec": Time.get_ticks_msec()}
				_touch_gestures[index] = g
				control = sc0
			else:
				control.modulate = _button_press_tint(g) \
					if _control_has_point(control, pos) \
					else g.get("modulate", Color.WHITE)
				return
		"slider":
			_set_slider_from_pos(control as HSlider, pos)
		"seat":
			_seat_motion(pos, int(g["pid"]), control,
				bool(g["in_game"]), index)
		"scroll":
			var sc := control as ScrollContainer
			sc.scroll_vertical = maxi(0,
				sc.scroll_vertical - int(relative.y))
			var now := Time.get_ticks_msec()
			var dt := maxf(1.0, float(now - int(g.get("last_msec", now))))
			g["vel"] = lerpf(float(g.get("vel", 0.0)),
				-relative.y * 1000.0 / dt, 0.55) # px/s for momentum
			g["last_msec"] = now
			_touch_gestures[index] = g


func _manual_release(index: int, pos: Vector2, canceled: bool) -> void:
	if _touch_gestures.has(index):
		var g: Dictionary = _touch_gestures[index]
		_touch_gestures.erase(index)
		var control: Control = g.get("control")
		if control == null or not is_instance_valid(control):
			return
		match String(g.get("kind", "")):
			"scroll":
				if not canceled and absf(float(g.get("vel", 0.0))) > 120.0:
					_scroll_momentum.append({"sc": control,
						"vel": float(g["vel"])})
			"button":
				control.modulate = g.get("modulate", Color.WHITE)
				if not canceled and _control_has_point(control, pos) \
						and control.is_visible_in_tree() \
						and not (control as BaseButton).disabled:
					if control.has_meta("guard_name"):
						control.set_meta("guard_hold_ms",
							Time.get_ticks_msec()
							- int(g.get("start_msec", 0)))
					_activate_button(control as BaseButton)
			"seat":
				_seat_release(int(g["pid"]), control,
					bool(g["in_game"]), index)
			"lineedit":
				if not canceled and _control_has_point(control, pos):
					(control as LineEdit).grab_focus()
			_:
				pass # slider/scroll already applied live
		return
	if not _drag.is_empty() \
			and int(_drag.get("owner", MOUSE_OWNER)) == index:
		if canceled:
			_drag = {}
			_browse_id = -1
			_clear_pair_ghost()
			_layout_fan()
			_refresh() # v1.10: returned card re-hides with the hand
		else:
			_fan_release(pos)
	elif not _deck_pull.is_empty() \
			and int(_deck_pull.get("owner", MOUSE_OWNER)) == index:
		if canceled:
			_deck_pull = {}
			_clear_pull_card()
			if _pile_widgets.has("draw_view"):
				(_pile_widgets["draw_view"] as Control).modulate = Color.WHITE
		else:
			_deck_release(pos)


func _cancel_touch_gesture(index: int) -> void:
	if not _touch_gestures.has(index):
		return
	var g: Dictionary = _touch_gestures[index]
	var control: Control = g.get("control")
	if control == null or not is_instance_valid(control):
		return
	if String(g.get("kind", "")) == "button":
		control.modulate = g.get("modulate", Color.WHITE)
	elif String(g.get("kind", "")) == "seat":
		_seat_release(int(g["pid"]), control, bool(g["in_game"]), index)


func _button_press_tint(g: Dictionary) -> Color:
	var base: Color = g.get("modulate", Color.WHITE)
	return Color(base.r * 1.3, base.g * 1.3, base.b * 1.3, base.a)


func _activate_button(b: BaseButton) -> void:
	if b is OptionButton:
		(b as OptionButton).show_popup()
		return
	if b.toggle_mode:
		b.button_pressed = not b.button_pressed # emits toggled
	b.pressed.emit()


func _set_slider_from_pos(slider: HSlider, pos: Vector2) -> void:
	if slider == null or slider.size.x <= 0.0:
		return
	var local := slider.get_global_transform().affine_inverse() * pos
	var ratio := clampf(local.x / slider.size.x, 0.0, 1.0)
	slider.value = slider.min_value \
		+ ratio * (slider.max_value - slider.min_value)


func _start_touch_gesture(index: int, pos: Vector2,
		control: Control) -> void:
	if control is HSlider:
		_touch_gestures[index] = {"kind": "slider", "control": control}
		_set_slider_from_pos(control as HSlider, pos)
	elif control is LineEdit:
		_touch_gestures[index] = {"kind": "lineedit", "control": control}
	elif control is ScrollContainer:
		_touch_gestures[index] = {"kind": "scroll", "control": control,
			"vel": 0.0, "last_msec": Time.get_ticks_msec()}
	elif control.has_meta("seat_pid"):
		var pid := int(control.get_meta("seat_pid"))
		var in_game := bool(control.get_meta("seat_in_game"))
		_seat_press(pos, pid, control, in_game, index)
		if not _seat_drag.is_empty() \
				and int(_seat_drag.get("owner", MOUSE_OWNER)) == index:
			_touch_gestures[index] = {"kind": "seat", "control": control,
				"pid": pid, "in_game": in_game}
	elif control is BaseButton:
		_touch_gestures[index] = {"kind": "button", "control": control,
			"modulate": control.modulate, "start": pos,
			"start_msec": Time.get_ticks_msec(),
			"scroll": _scroll_ancestor(control)}
		control.modulate = _button_press_tint(_touch_gestures[index])


## Topmost actionable control at pos for a manual finger, honouring
## z-order, tree order, rotation (table seats), clipping (menu
## scroll) and occlusion by overlay dims / disabled buttons.
## Returns {control, occluded}.
func _hit_control(pos: Vector2) -> Dictionary:
	var state := {"best": null, "best_z": -100000, "best_order": -1,
		"occluders": [], "order": 0}
	_collect_hits(self, pos, state)
	var best: Control = state["best"]
	if best == null:
		return {"control": null,
			"occluded": not (state["occluders"] as Array).is_empty()}
	for occ in state["occluders"]:
		var o: Dictionary = occ
		var oc: Control = o["control"]
		if oc == best or best.is_ancestor_of(oc) or oc.is_ancestor_of(best):
			continue
		if int(o["z"]) > int(state["best_z"]) or (int(o["z"]) == int(state["best_z"]) \
				and int(o["order"]) > int(state["best_order"])):
			return {"control": null, "occluded": true}
	return {"control": best, "occluded": false}


func _collect_hits(node: Node, pos: Vector2, state: Dictionary) -> void:
	if node is CanvasItem and not (node as CanvasItem).visible:
		return
	state["order"] = int(state["order"]) + 1
	var my_order := int(state["order"])
	if node is Control:
		var c := node as Control
		if c.mouse_filter != Control.MOUSE_FILTER_IGNORE \
				and c.size.x > 0.0 and c.size.y > 0.0 \
				and _control_has_point(c, pos):
			_classify_hit(c, my_order, state)
	for child in node.get_children():
		_collect_hits(child, pos, state)


func _scroll_ancestor(c: Control) -> ScrollContainer:
	var n: Node = c
	while n != null:
		if n is ScrollContainer:
			return n as ScrollContainer
		# Overlays sit above the menu: never scroll through them.
		if n is PanelContainer and (n as Control).z_index >= 900:
			return null
		n = n.get_parent()
	return null


func _classify_hit(c: Control, order: int, state: Dictionary) -> void:
	if c is EKCardView:
		return # deck/fan/overlay faces: gesture logic owns these
	var actionable := false
	if c is BaseButton:
		actionable = not (c as BaseButton).disabled
	elif c is HSlider:
		actionable = (c as HSlider).editable
	elif c is LineEdit:
		actionable = (c as LineEdit).editable
	elif c is ScrollContainer:
		actionable = true
	elif c.has_meta("seat_pid"):
		actionable = true
	elif c is Label or c is ProgressBar:
		return # display only: never blocks a manual finger
	elif _scroll_ancestor(c) != null:
		# v1.18: help/menu surfaces drag-scroll instead of occluding.
		c = _scroll_ancestor(c)
		actionable = true
	if actionable:
		var z := _effective_z(c)
		if z > int(state["best_z"]) or (z == int(state["best_z"]) \
				and order > int(state["best_order"])):
			state["best"] = c
			state["best_z"] = z
			state["best_order"] = order
	elif c != self and c.mouse_filter == Control.MOUSE_FILTER_STOP \
			and (c is Panel or c is PanelContainer or c is ColorRect):
		# Only real surfaces (overlay dims, panels) occlude a manual
		# finger; plain layout containers (hand box, rows) must not,
		# or the second finger can never grab a fan card.
		(state["occluders"] as Array).append(
			{"control": c, "z": _effective_z(c), "order": order})


func _effective_z(c: Control) -> int:
	var z := 0
	var n: Node = c
	while n is CanvasItem:
		z += (n as CanvasItem).z_index
		if not (n as CanvasItem).z_as_relative:
			break
		n = n.get_parent()
	return z


func _control_has_point(c: Control, pos: Vector2) -> bool:
	var local := c.get_global_transform().affine_inverse() * pos
	if not Rect2(Vector2.ZERO, c.size).has_point(local):
		return false
	# Respect clipping ancestors (menu ScrollContainer).
	var p := c.get_parent()
	while p is Control:
		var pc := p as Control
		if pc.clip_contents and not pc.get_global_rect().has_point(pos):
			return false
		p = pc.get_parent()
	return true


func _can_draw() -> bool:
	# v1.25 audit: no second action during draw suspense/reveal.
	return viewer_id >= 0 and viewer_id == engine.acting_player_id() \
		and is_human(viewer_id) and not engine.pending_open() \
		and engine.state.stage == EKGameState.STAGE_NONE \
		and _cover_mode == "" and not _draw_suspense_active \
		and not _draw_reveal_active and not _game_paused()


func _card_centre_global(cid: int) -> Vector2:
	var cv = _hand_views.get(cid)
	if cv != null and is_instance_valid(cv):
		return (cv as Control).get_global_rect().get_center()
	return _hand_box.get_global_rect().get_center()


## v1.24: centre of the card's VISIBLE strip (what a finger can
## actually aim at) in global coords. Smoke/screenshot gestures aim
## here, matching the visible-strip hit-test.
func _card_strip_global(cid: int) -> Vector2:
	if _fan_slots.has(cid):
		var slot: Dictionary = _fan_slots[cid]
		var cs: Vector2 = slot.get("card_size", CARD_SIZE)
		var local := Vector2(
			float(slot.get("left", 0.0))
				+ float(slot.get("strip_w", cs.x)) * 0.5,
			# Visible band: lower rows cover the bottom ~48% of
			# upper rows, so aim at the top quarter (title strip).
			float(slot.get("top", 0.0)) + cs.y * 0.26)
		return _hand_box.get_global_rect().position + local
	return _card_centre_global(cid)


func _card_under_finger(pos: Vector2) -> Dictionary:
	# v1.24 ACCURACY: hit owner = topmost VISIBLE card strip, not
	# nearest centre. Cards overlap left-to-right and lower rows
	# draw above upper rows, so a covered card only shows its left
	# `spacing` px (and upper rows only their top band). The old
	# nearest-centre zones were offset from the visible strips by
	# (cardW - pitch) / 2 = 37-83px, so pressing the strip you see
	# selected a neighbour. Now: among stable slot rects containing
	# the point, the highest z (row * 40 + col) wins — exactly the
	# card drawn on top there. One O(n) pass over cached slots, no
	# view rebuilds. Stable geometry only (never live animated
	# rects — enlarging must not move its own hit zone, v1.12).
	_fan_hit_count += 1
	var hand_rect := _hand_box.get_global_rect()
	if pos.y < hand_rect.position.y - 70.0 \
			or pos.y > hand_rect.position.y + hand_rect.size.y + 30.0:
		return {}
	var local := pos - hand_rect.position
	var cards := _hand_cards()
	var best_id := -1
	var best_z := -1
	# Fallback (finger in a gap / just outside the fan): nearest
	# visible-strip centre, so edge presses still grab something.
	var fb_id := -1
	var fb_score := 1e18
	for cid_v in _fan_slots.keys():
		var cid := int(cid_v)
		if not cards.has(cid):
			continue
		var slot: Dictionary = _fan_slots[cid]
		var cs: Vector2 = slot.get("card_size", CARD_SIZE)
		var left := float(slot.get("left",
			(slot["centre"] as Vector2).x - cs.x * 0.5))
		var top := float(slot.get("top",
			(slot["centre"] as Vector2).y - cs.y * 0.5))
		if local.x >= left and local.x < left + cs.x \
				and local.y >= top and local.y < top + cs.y:
			var z := int(slot.get("z", 0))
			if z > best_z:
				best_z = z
				best_id = cid
		var spacing := maxf(float(slot.get("spacing", 40.0)), 28.0)
		var strip_cx := left + minf(float(slot.get("strip_w", cs.x)), spacing) * 0.5
		var dx := (local.x - strip_cx) / spacing
		var dy := (local.y - (top + cs.y * 0.5)) \
			/ maxf(float(slot.get("row_step", cs.y * 0.52)), 40.0)
		var score := dx * dx + dy * dy
		if score < fb_score:
			fb_score = score
			fb_id = cid
	if best_id >= 0:
		return cards[best_id]
	if fb_id >= 0:
		return cards[fb_id]
	# No slots yet (first frame): fall back to hand order centre.
	var order: Array = _hand_order.get(viewer_id, [])
	if order.is_empty():
		return {}
	return _card_in_hand(int(order[order.size() / 2]))


## Continuous slot coordinate under the finger (v1.12): nearest
## stable slot plus the fractional offset within it, so horizontal
## movement maps monotonically to focus even at 20 cards / 3 rows.
func _browse_focus_at(pos: Vector2, card: Dictionary = {}) -> float:
	# v1.24: caller passes its single hit-test result; only press
	# (no result yet) hit-tests here.
	if card.is_empty():
		card = _card_under_finger(pos)
	if card.is_empty():
		return _browse_focus_target
	var cid := int(card["id"])
	if not _fan_slots.has(cid):
		return _browse_focus_target
	var slot: Dictionary = _fan_slots[cid]
	var local := pos - _hand_box.get_global_rect().position
	var spacing := maxf(float(slot.get("spacing", 40.0)), 28.0)
	# Fraction within the visible strip, not the covered centre.
	var strip_cx := float(slot.get("left", 0.0)) \
		+ float(slot.get("strip_w", spacing)) * 0.5
	var frac := clampf((local.x - strip_cx) / spacing, -0.5, 0.5)
	var n := maxi(_hand_order.get(viewer_id, []).size(), 1)
	return clampf(float(slot["idx"]) + frac, 0.0, float(n - 1))


func _slot_score(cid: int, pos: Vector2) -> float:
	if not _fan_slots.has(cid):
		return 1e18
	var slot: Dictionary = _fan_slots[cid]
	var local := pos - _hand_box.get_global_rect().position
	var centre: Vector2 = slot["centre"]
	var cs: Vector2 = slot.get("card_size", CARD_SIZE)
	var dx := (local.x - centre.x) / maxf(float(slot.get("spacing", 40.0)), 28.0)
	var dy := (local.y - centre.y) / maxf(float(slot.get("row_step", cs.y * 0.52)), 40.0)
	return dx * dx + dy * dy



## v1.35: browse focus candidate = nearest visible-strip centre
## (topmost-at-centre flips when large cards overlap heavily).
func _browse_candidate(pos: Vector2) -> Dictionary:
	_fan_hit_count += 1
	var local := pos - _hand_box.get_global_rect().position
	var cards := _hand_cards()
	var best_id := -1
	var best_score := 1e18
	var cur_score := 1e18
	for cid_v in _fan_slots.keys():
		var cid := int(cid_v)
		if not cards.has(cid):
			continue
		var slot: Dictionary = _fan_slots[cid]
		var cs: Vector2 = slot.get("card_size", CARD_SIZE)
		var left := float(slot.get("left", 0.0))
		var top := float(slot.get("top", 0.0))
		var spacing := maxf(float(slot.get("spacing", 40.0)), 28.0)
		var strip_cx := left + minf(float(slot.get("strip_w", cs.x)), spacing) * 0.5
		var dx := (local.x - strip_cx) / spacing
		var dy := (local.y - (top + cs.y * 0.26)) \
			/ maxf(float(slot.get("row_step", cs.y * 0.52)), 40.0)
		var score := dx * dx + dy * dy * 2.25
		if cid == _browse_id:
			cur_score = score
		if score < best_score:
			best_score = score
			best_id = cid
	if best_id < 0:
		return {}
	if best_id != _browse_id and cur_score < 1e17 \
			and best_score > cur_score - 1.45:
		return _card_in_hand(_browse_id)
	return _card_in_hand(best_id)

func _fan_press(pos: Vector2, card: Dictionary,
		owner := MOUSE_OWNER) -> void:
	if card.is_empty() or viewer_id < 0:
		return
	var cid := int(card["id"])
	_fan_velocity = 0.0
	_browse_id = cid
	# v1.22: press alone never enlarges; horizontal scroll does.
	_browse_scroll_active = false
	_browse_strength = 0.0
	if _fan_slots.is_empty():
		_layout_fan() # first frame: stable slots before measuring
	_browse_focus_target = _browse_focus_at(pos, card)
	_browse_focus = _browse_focus_target
	_browse_point_target = pos - _hand_box.get_global_rect().position
	_browse_point = _browse_point_target
	# v1.24 direction lock: "" undecided, "browse" once a real
	# horizontal scroll starts, "pickup" once a vertical-dominant
	# pull freezes focus. One gesture, one intent.
	_drag = {"state": "browse", "card_id": cid, "card": card,
		"owner": owner, "viewer": viewer_id,
		"start": pos, "last": pos, "still_pos": pos,
		"still_since": Time.get_ticks_msec(), "moved": false,
		"tilt": 0.0, "partner_id": -1,
		"lock": "", "frozen": false, "grab_frac": Vector2(0.5, 0.62)}


func _fan_motion(pos: Vector2, velocity: Vector2) -> void:
	if _drag.is_empty():
		return
	if int(_drag.get("viewer", viewer_id)) != viewer_id:
		_cancel_card_gestures() # turn/viewer changed mid-gesture
		return
	var perf_t0 := Time.get_ticks_usec()
	_drag["last"] = pos
	if pos.distance_to(_drag["start"]) > 12.0:
		_drag["moved"] = true
	if String(_drag.get("state", "")) == "browse":
		# v1.5 no-timer pickup: pull up and the card attaches
		# immediately, no holding still; sideways then reorders.
		var delta: Vector2 = pos - (_drag["still_pos"] as Vector2)
		var slide: Vector2 = pos - (_drag["start"] as Vector2)
		# v1.24 direction lock + focus freeze: once the pull is
		# >=12px up and vertical-dominant, focus stops switching
		# sideways, so a diagonal pull-up grabs the card you
		# browsed to, not the neighbour it crosses (sim: wrong-card
		# pickup at 40-55 degrees fell from 5-93% to 0-48%, and to
		# ~0% at typical angles). Reversing back down unlocks.
		var pull_dominant := absf(delta.y) >= absf(delta.x) * 0.6 \
			or (velocity.y <= -150.0
				and absf(velocity.y) >= absf(velocity.x) * 0.6)
		if delta.y <= -FAN_FREEZE_PULL_PX and pull_dominant:
			_drag["frozen"] = true
			_drag["lock"] = "pickup"
		elif bool(_drag.get("frozen", false)) and delta.y > -6.0:
			_drag["frozen"] = false
			_drag["lock"] = ""
		if delta.y <= -PICKUP_PULL_PX and pull_dominant:
			# Vertical-dominant pull picks up; a mostly-horizontal
			# slide along the fan arc (middle cards sit higher)
			# keeps browsing instead of grabbing mid-slide.
			_pickup_card()
		else:
			# v1.22: focus enlarge starts only on a real horizontal
			# scroll (sideways slide, not a tap or vertical pull).
			if not _browse_scroll_active \
					and absf(slide.x) >= 14.0 \
					and absf(slide.x) >= absf(slide.y) * 0.9:
				_browse_scroll_active = true
				if String(_drag.get("lock", "")) == "":
					_drag["lock"] = "browse"
				# Start most of the way up; _process ramps the
				# rest and _animate_fan lerps the visuals, so
				# the card grows smoothly, never pops.
				_browse_strength = maxf(_browse_strength, 0.92)
			_browse_point_target = pos \
				- _hand_box.get_global_rect().position
			if not bool(_drag.get("frozen", false)):
				# v1.24: ONE hit-test per motion event, reused for
				# focus coordinate + switch decision. No layout or
				# view rebuild in the motion path; _process smooths
				# the visual point and relayouts only while moving.
				var card := _browse_candidate(pos)
				_browse_focus_target = _browse_focus_at(pos, card)
				if not card.is_empty() \
						and int(card["id"]) != int(_drag["card_id"]) \
						and _fan_slots.has(int(_drag["card_id"])) \
						and _fan_slots.has(int(card["id"])):
					# Hysteresis on the VISIBLE-STRIP boundary:
					# same row, finger must cross the strip edge
					# by 7px; across rows, the row edge by 10px.
					# Boundary tremor can never flip focus back
					# and forth; one card only ever enlarges.
					var cur_slot: Dictionary = \
						_fan_slots[int(_drag["card_id"])]
					var new_slot: Dictionary = \
						_fan_slots[int(card["id"])]
					var local_p := pos \
						- _hand_box.get_global_rect().position
					var do_switch := true # candidate score hysteresis
					if int(cur_slot.get("row", 0)) \
							== int(new_slot.get("row", 0)):
						if int(new_slot.get("col", 0)) \
								> int(cur_slot.get("col", 0)):
							do_switch = local_p.x > float(
								new_slot.get("left", 0.0)) + FAN_HYST_X
						else:
							do_switch = local_p.x < float(
								new_slot.get("left", 0.0)) + float(
								new_slot.get("strip_w", 0.0)) \
								- FAN_HYST_X
					else:
						var new_cs: Vector2 = new_slot.get(
							"card_size", CARD_SIZE)
						if int(new_slot.get("row", 0)) \
								> int(cur_slot.get("row", 0)):
							# Moving down into a lower (topmost) row:
							# cross its top edge by 10px.
							do_switch = local_p.y > float(
								new_slot.get("top", 0.0)) + FAN_HYST_Y
						else:
							# Moving up: cross above the current
							# row's top edge by 10px.
							do_switch = local_p.y < float(
								cur_slot.get("top", 0.0)) \
								- FAN_HYST_Y \
								or local_p.y < float(
								new_slot.get("top", 0.0)) \
								+ float(new_slot.get("row_step", new_cs.y * 0.52)) - FAN_HYST_Y
					if do_switch:
						_drag["card_id"] = int(card["id"])
						_drag["card"] = card
						_browse_id = int(card["id"])
			if pos.distance_to(_drag["still_pos"]) > 18.0 \
					and pos.y >= (_drag["still_pos"] as Vector2).y - 10.0:
				_drag["still_pos"] = pos
				_drag["still_since"] = Time.get_ticks_msec()
		_fan_perf_last_usec = Time.get_ticks_usec() - perf_t0
		return
	# Picked up: card follows the finger at the preserved grab
	# point (v1.24: no jump to a fixed centre offset); preview slot
	# from finger x/y with 0.15-slot hysteresis.
	var hand_global := _hand_box.get_global_rect().position
	_drag["target_pos"] = _picked_target_pos(pos)
	_drag["tilt"] = clampf(velocity.x * 0.012, -18.0, 18.0)
	var order: Array = _hand_order.get(viewer_id, [])
	if order.size() > 1:
		var local := pos - hand_global
		var new_insert := _insert_idx_at(local, order.size())
		if new_insert >= 0 \
				and new_insert != int(_drag.get("insert_idx", -1)):
			_drag["insert_idx"] = new_insert
			_layout_fan() # neighbours part only on slot change
	_fan_perf_last_usec = Time.get_ticks_usec() - perf_t0


## v1.24: reorder preview slot from stable slot geometry with
## 0.15-slot hysteresis. The continuous slot coordinate (row from
## finger height, column from finger x within that row's strips)
## must cross the current slot's boundary by 0.15 slot before the
## preview moves, so resting near a boundary no longer flips the
## gap ~45x/s (sim: ~1 flip, wrong-final 23-29% -> ~3%).
func _insert_idx_at(local: Vector2, n: int) -> int:
	# v1.38: identical responsive metrics as _layout_fan, so the
	# reorder preview can never disagree with the drawn fan.
	var metrics := _current_fan_metrics(n)
	var card_size: Vector2 = metrics["card_size"]
	var inset := float(metrics["inset"])
	var width := float(metrics["avail_w"]) + 8.0
	var box_h := _hand_box.size.y
	if box_h < 100.0:
		box_h = 380.0
	var counts: Array = metrics["counts"]
	var rows := counts.size()
	var spacing := float(metrics["spacing"])
	var row_step := float(metrics["row_step"])
	var bottom_y := box_h - card_size.y - 28.0
	# Row by VISIBLE band (same ownership as hit-test): the
	# lowest row whose top edge is at/above the finger owns it;
	# above the fan = top row, below = bottom row.
	var row := 0
	for r in rows:
		var top_r := bottom_y - row_step * float(rows - 1 - r)
		if local.y >= top_r:
			row = r
	var row_n := int(counts[row])
	var row_total := card_size.x + spacing * float(maxi(row_n - 1, 0))
	var start_x := inset + (width - row_total) * 0.5
	# Continuous column: strip centres are start_x + spacing*col +
	# strip_w/2; use the strip grid so the gap tracks the finger.
	var col_f := (local.x - start_x - spacing * 0.5) / spacing
	var row_start := 0
	for r in row:
		row_start += int(counts[r])
	var cur := int(_drag.get("insert_idx", -1))
	var candidate := clampi(row_start + int(round(col_f)), 0, n - 1)
	if cur >= 0 and rows > 1:
		var cur_row := 0
		var acc := 0
		for r2 in rows:
			if cur < acc + int(counts[r2]):
				cur_row = r2
				break
			acc += int(counts[r2])
		if row != cur_row:
			var lower := maxi(row, cur_row)
			var bound_y := bottom_y - row_step * float(rows - 1 - lower)
			if absf(local.y - bound_y) < 14.0:
				return cur
	if cur < 0 or candidate == cur:
		return candidate
	# Hysteresis in slot units along the candidate's row: the
	# finger's continuous index must pass cur +/- (0.5 + 0.15).
	var cont_idx := float(row_start) + col_f
	if candidate > cur and cont_idx < float(cur) + 0.5 + FAN_INSERT_HYST:
		return cur
	if candidate < cur and cont_idx > float(cur) - 0.5 - FAN_INSERT_HYST:
		return cur
	return candidate


## v1.24 grab-point preservation: unscaled top-left target such
## that the exact point of the card under the finger at pickup
## stays under the finger at the picked scale. No jump.
func _picked_target_pos(pos: Vector2) -> Vector2:
	var card_size := _fan_card_size()
	var grab: Vector2 = _drag.get("grab_frac", Vector2(0.5, 0.62))
	var hand_global := _hand_box.get_global_rect().position
	var pivot := Vector2(card_size.x * 0.5, card_size.y)
	var visual_topleft := (pos - hand_global) \
		- Vector2(grab.x * card_size.x, grab.y * card_size.y) \
		* FAN_PICKED_SCALE
	return visual_topleft + pivot * (FAN_PICKED_SCALE - 1.0)


func _pickup_card() -> void:
	if _drag.is_empty() or String(_drag.get("state", "")) != "browse":
		return
	# Pick up the card the finger is actually over (focus target),
	# even if the hysteresis band has not switched _browse_id yet.
	var fc := _card_in_hand(_browse_id)
	if fc.is_empty():
		fc = _card_under_finger(_drag.get("last", Vector2.ZERO))
	if not fc.is_empty():
		_drag["card_id"] = int(fc["id"])
		_drag["card"] = fc
	var cid := int(_drag["card_id"])
	var card: Dictionary = _drag["card"]
	var order: Array = _hand_order.get(viewer_id, [])
	_drag["state"] = "picked"
	_drag["orig_idx"] = order.find(cid)
	_drag["insert_idx"] = order.find(cid)
	var cv = _hand_views.get(cid)
	if cv != null and is_instance_valid(cv):
		var cvc := cv as Control
		_drag["target_pos"] = cvc.position
		# v1.24 preserve the grab point: fraction of the card's
		# VISUAL rect (lifted/enlarged while browsing) under the
		# finger right now, so the card does not jump on pickup.
		var cs := _fan_card_size()
		var pivot := Vector2(cs.x * 0.5, cs.y)
		var vis_topleft := cvc.position + pivot \
			- Vector2(pivot.x * cvc.scale.x, pivot.y * cvc.scale.y)
		var finger_local: Vector2 = (_drag.get("last", Vector2.ZERO)
			as Vector2) - _hand_box.get_global_rect().position
		var vis_size := Vector2(cs.x * cvc.scale.x, cs.y * cvc.scale.y)
		if vis_size.x > 1.0 and vis_size.y > 1.0:
			_drag["grab_frac"] = Vector2(
				clampf((finger_local.x - vis_topleft.x) / vis_size.x,
					0.05, 0.95),
				clampf((finger_local.y - vis_topleft.y) / vis_size.y,
					0.05, 0.95))
	_browse_id = -1
	# Cat pair: translucent x2 ghost of the partner rides along.
	_drag["partner_id"] = -1
	if String(card.get("name", "")) == "cat_card":
		for m in engine.legal_moves(viewer_id):
			if String(m.get("type", "")) == "play_cat_pair" \
					and (int(m["card_id"]) == cid
						or int(m["second_card_id"]) == cid):
				var partner := int(m["second_card_id"]) \
					if int(m["card_id"]) == cid else int(m["card_id"])
				_drag["partner_id"] = partner
				_show_pair_ghost(_card_in_hand(partner))
				break
	_click()
	_layout_fan()


func _show_pair_ghost(partner: Dictionary) -> void:
	_clear_pair_ghost()
	if partner.is_empty():
		return
	_pair_ghost = EKCardView.new(partner, false, _fan_card_size())
	_pair_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pair_ghost.modulate = Color(1, 1, 1, 0.55)
	_pair_ghost.z_index = 190
	_pair_ghost.set_elevation(0.75) # v1.30
	_pair_ghost.z_as_relative = false
	_pair_ghost.pivot_offset = Vector2(_fan_card_size().x * 0.5,
		_fan_card_size().y)
	add_child(_pair_ghost)


func _clear_pair_ghost() -> void:
	if _pair_ghost != null and is_instance_valid(_pair_ghost):
		_pair_ghost.queue_free()
	_pair_ghost = null


func _fan_release(pos: Vector2) -> void:
	if _drag.is_empty():
		return
	var state := String(_drag.get("state", ""))
	var card: Dictionary = _drag.get("card", {})
	var cid := int(_drag.get("card_id", -1))
	var was_moved := bool(_drag.get("moved", false))
	var insert_idx := int(_drag.get("insert_idx", -1))
	_drag = {}
	_browse_id = -1
	_browse_focus = -1.0
	_browse_focus_target = -1.0
	_browse_point = Vector2.INF
	_browse_point_target = Vector2.INF
	_browse_scroll_active = false
	_browse_strength = 0.0
	_clear_pair_ghost()
	if state == "picked":
		# v1.15 (Hosein): Defuse is dragged onto the DISCARD pile
		# like every other card — no separate centre target. Other
		# cards may also use the centre play-zone rect.
		var on_discard := _discard_global_rect().grow(36.0).has_point(pos)
		var defuse_drop := _defuse_phase in ["ready", "timing"] \
			and String(card.get("name", "")) == "defuse"
		if ((on_discard or (not defuse_drop
				and _play_zone_rect().grow(30.0).has_point(pos)))) \
				and _card_playable_now(card):
			_drag_up_play(card)
			return
		# Released over the hand: commit the preview reorder slot.
		var hand_rect := _hand_box.get_global_rect()
		if pos.y >= hand_rect.position.y - 90.0 and insert_idx >= 0:
			var order: Array = _hand_order.get(viewer_id, []).duplicate()
			var cur := order.find(cid)
			if cur >= 0 and insert_idx != cur:
				order.remove_at(cur)
				order.insert(clampi(insert_idx, 0, order.size()), cid)
				_hand_order[viewer_id] = order
				var views: Array = []
				for id in order:
					if _hand_views.has(int(id)):
						views.append(_hand_views[int(id)])
				for vi in views.size():
					_hand_box.move_child(views[vi], vi)
				_click()
		_layout_fan()
		_refresh() # v1.10: returned card re-hides if thumb is up
		return
	# Browse release: a short tap selects, a slide just ends browsing.
	if not was_moved and not card.is_empty():
		_on_card_tapped(card)
	else:
		_layout_fan()


func _card_playable_now(card: Dictionary) -> bool:
	if card.is_empty() or viewer_id < 0:
		return false
	if _draw_suspense_active or _draw_reveal_active:
		return false # v1.25 audit: one committed action at a time
	# v1.9 claim: only the Nope is playable, dragged to centre.
	if _claim_pid >= 0:
		return viewer_id == _claim_pid \
			and String(card.get("name", "")) == EKCard.NOPE \
			and _can_nope(viewer_id)
	if viewer_id != engine.acting_player_id() or engine.pending_open():
		return false
	if engine.state.stage == EKGameState.STAGE_DEFUSE:
		return _defuse_phase in ["ready", "timing"] \
			and String(card.get("name", "")) == "defuse"
	if engine.state.stage == EKGameState.STAGE_CHOOSE_CARD_TO_GIVE:
		return true
	if engine.state.stage != EKGameState.STAGE_NONE:
		return false
	var legal := _legal_card_ids(viewer_id)
	if legal["singles"].has(int(card["id"])):
		return true
	return String(card.get("name", "")) == "cat_card" \
		and legal["pair_variants"].has(int(card.get("variant", -1)))


func _play_zone_rect() -> Rect2:
	var vp := get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(720, 1280)
	var w := minf(520.0, vp.x - 120.0)
	return Rect2(Vector2((vp.x - w) * 0.5, vp.y * 0.40),
		Vector2(w, 185.0))


func _discard_global_rect() -> Rect2:
	if _pile_widgets.has("discard_view"):
		var dv = _pile_widgets["discard_view"]
		if dv != null and is_instance_valid(dv):
			return (dv as EKPileView).top_global_rect()
	var vp := get_viewport_rect().size
	return Rect2(Vector2(vp.x * 0.5 + 12, vp.y * 0.30), PILE_SIZE)


func _update_play_zone() -> void:
	if _play_zone == null:
		return
	var show := not _drag.is_empty() \
		and String(_drag.get("state", "")) == "picked" \
		and _card_playable_now(_drag.get("card", {}))
	# v1.15: during the defuse countdown the discard pile itself
	# glows as the target, before any card is picked up.
	if _defuse_phase in ["ready", "timing"] and _pile_widgets.has("discard_view"):
		var dv0 = _pile_widgets["discard_view"]
		if dv0 != null and is_instance_valid(dv0) and not show:
			var pulse := 1.12 + 0.18 * sin(Time.get_ticks_msec() / 160.0)
			(dv0 as Control).modulate = Color(pulse, pulse * 0.82, 0.72)
	# v1.5 UX review: the big centre panel overlapped piles/log and
	# read as clutter; the discard pile itself is the drop target and
	# highlights instead. Play-zone rect still accepts drops.
	_play_zone.visible = false
	if _pile_widgets.has("discard_view"):
		var dv = _pile_widgets["discard_view"]
		if dv != null and is_instance_valid(dv):
			if show and _discard_global_rect().grow(36.0).has_point(
					_drag.get("last", Vector2.ZERO)):
				(dv as Control).modulate = Color(1.35, 1.35, 0.9)
			elif engine != null and engine.state.discard_pile.is_empty():
				(dv as Control).modulate = Color.WHITE # empty slot style is in EKPileView
			else:
				(dv as Control).modulate = Color.WHITE
	if not show:
		return
	var rect := _play_zone_rect()
	_play_zone.position = rect.position
	_play_zone.size = rect.size
	var card: Dictionary = _drag["card"]
	var inside := rect.grow(30.0).has_point(_drag.get("last", Vector2.ZERO)) \
		or _discard_global_rect().grow(36.0).has_point(
			_drag.get("last", Vector2.ZERO))
	var text := "🃏 روی دورریز رها کن تا بازی شود"
	if String(card.get("name", "")) == "cat_card":
		text = "🐱🐱 جفت گربه ×۲ — رها کن تا بدزدی!"
	elif engine.state.stage == EKGameState.STAGE_CHOOSE_CARD_TO_GIVE:
		text = "🙏 رها کن تا این کارت را بدهی"
	if _play_zone_label.text != text:
		_play_zone_label.text = text
	var col := Color(0.16, 0.62, 0.35, 0.92) if inside \
		else Color(0.16, 0.40, 0.28, 0.55)
	_play_zone.add_theme_stylebox_override("panel", _panel_style(col))


func _deck_global_rect() -> Rect2:
	if _pile_widgets.has("draw_view"):
		var dv = _pile_widgets["draw_view"]
		if dv != null and is_instance_valid(dv):
			return (dv as EKPileView).top_global_rect()
	var vp := get_viewport_rect().size
	return Rect2(Vector2(vp.x * 0.5 - PILE_SIZE.x - 12, vp.y * 0.30), PILE_SIZE)


func _deck_press(pos: Vector2, owner := MOUSE_OWNER) -> void:
	if not _can_draw():
		return
	var rect := _deck_global_rect()
	_clear_pull_card()
	_pull_card = EKCardView.new({}, true, rect.size)
	_pull_card.set_elevation(0.7) # v1.30 pulled card lifted
	_pull_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pull_card.z_index = 210
	_pull_card.z_as_relative = false
	_pull_card.position = rect.position
	_pull_card.pivot_offset = rect.size * 0.5
	add_child(_pull_card)
	if _pile_widgets.has("draw_view"):
		(_pile_widgets["draw_view"] as Control).modulate = \
			Color(1, 1, 1, 0.45)
	_deck_pull = {"start": pos, "last": pos, "origin": rect.position,
		"grab_offset": pos - rect.position, "owner": owner,
		"since": Time.get_ticks_msec()}


func _deck_motion(pos: Vector2) -> void:
	if _deck_pull.is_empty():
		return
	_deck_pull["last"] = pos
	if _pull_card != null and is_instance_valid(_pull_card):
		_pull_card.position = pos - (_deck_pull["grab_offset"] as Vector2)
		var pulled := pos.y - (_deck_pull["start"] as Vector2).y
		_pull_card.rotation_degrees = clampf(
			(pos.x - (_deck_pull["start"] as Vector2).x) * 0.04, -12.0, 12.0)
		_pull_card.scale = Vector2.ONE * (1.12 if pulled \
			>= DRAW_PULL_THRESHOLD else 1.0)


func _deck_release(pos: Vector2) -> void:
	if _deck_pull.is_empty():
		return
	var start: Vector2 = _deck_pull["start"]
	var pulled := pos.y - start.y
	var tapped := pos.distance_to(start) < 14.0 \
		and Time.get_ticks_msec() - int(_deck_pull["since"]) < 350
	_deck_pull = {}
	if _pile_widgets.has("draw_view"):
		(_pile_widgets["draw_view"] as Control).modulate = Color.WHITE
	if pulled >= DRAW_PULL_THRESHOLD or tapped:
		# v1.11 (Hosein): the pulled card must fly straight from
		# where the finger released it into the hand — it used to
		# vanish, reappear on the deck, then fly. Keep it in place
		# through the suspense beat; the flip starts from here.
		if _pull_card != null and is_instance_valid(_pull_card):
			_draw_anim_from = _pull_card.position
		else:
			_draw_anim_from = _deck_global_rect().position
		_commit_draw_with_suspense(viewer_id) # v1.7 suspense beat
	else:
		# Released early: the card snaps back onto the deck, no draw.
		if _pull_card != null and is_instance_valid(_pull_card):
			var card := _pull_card
			_pull_card = null
			var tw := create_tween().bind_node(card)
			tw.tween_property(card, "position",
				_deck_global_rect().position, 0.18)
			tw.tween_callback(card.queue_free)
		_click()


func _clear_pull_card() -> void:
	if _pull_card != null and is_instance_valid(_pull_card):
		_pull_card.queue_free()
	_pull_card = null


## v1.13 draw insert (Hosein): the drawn card slides beautifully
## INTO the player's fan — neighbours part as the layout retargets,
## the card flies from where the finger released it along a soft
## arc into its exact slot and settles there. No returning to the
## deck, no hand suddenly disappearing, no fade-out duplicate.
## The face flips privately only while the hand is actually open
## (thumb held, or single-human); with the hand hidden the card
## travels face-down into the hand position and is never revealed.
func _animate_drawn_flip(card: Dictionary) -> void:
	if card.is_empty() or not _game_panel.visible:
		_draw_reveal_active = false
		_draw_reveal_for = -1
		_draw_reveal_deadline_msec = 0
		_clear_pull_card()
		_draw_anim_from = Vector2.INF
		return
	var rect := _deck_global_rect()
	var start := rect.position
	if _draw_anim_from != Vector2.INF:
		start = _draw_anim_from
	_draw_anim_from = Vector2.INF
	_clear_pull_card()
	# Rebuild the hand WITH the new card first: neighbours retarget
	# and part smoothly (fan lerp) while the card flies in.
	_sig_hand = ""
	_refresh()
	_layout_fan()
	var hand_rect := _hand_box.get_global_rect()
	var cid := int(card.get("id", -1))
	var dest := Vector2(hand_rect.get_center().x - rect.size.x * 0.5,
		hand_rect.position.y + 30.0)
	var dest_rot := 0.0
	var dest_scale := Vector2.ONE
	if _fan_targets.has(cid):
		dest = hand_rect.position + (_fan_targets[cid]["pos"] as Vector2)
		dest_rot = float(_fan_targets[cid].get("rot", 0.0))
		dest_scale = _fan_targets[cid].get("scale", Vector2.ONE)
	var hand_open := _peek_open or not _peek_required()
	_last_draw_anim = {"from": start, "to": dest,
		"hand_open": hand_open, "card_id": cid}
	# Hide the real fan view until the flying card lands in its slot.
	_draw_insert_cid = cid
	var fan_view = _hand_views.get(cid)
	if fan_view != null and is_instance_valid(fan_view):
		(fan_view as Control).visible = false
	var view := EKCardView.new({}, true, rect.size)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.z_index = 1100 # above overlays: drawer must see the insert
	view.set_elevation(0.85) # v1.30 flight shadow
	view.z_as_relative = false
	view.size = rect.size
	view.position = start
	view.pivot_offset = rect.size * 0.5
	add_child(view)
	var dur := 0.05 if fast_mode else 0.55
	var mid := (start + dest) * 0.5 + Vector2(0, -70.0) # soft arc
	var tw := create_tween().bind_node(view)
	tw.tween_method(func(t: float) -> void:
		if not is_instance_valid(view):
			return
		var a := start.lerp(mid, t)
		var b := mid.lerp(dest, t)
		view.position = a.lerp(b, t)
		view.rotation_degrees = lerpf(view.rotation_degrees,
			dest_rot, t)
		var sc := Vector2.ONE.lerp(dest_scale, t)
		if hand_open:
			# Private flip midway: squeeze, swap face, open again.
			var flip := absf(cos(t * PI))
			sc.x *= maxf(flip, 0.06)
			if t >= 0.5 and view.face_down:
				view.set_card(card, false)
		view.scale = sc, 0.0, 1.0, dur) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func() -> void:
		_draw_insert_cid = -1
		if is_instance_valid(view):
			view.queue_free()
		# Land: the real card appears exactly where the flyer was.
		var fv = _hand_views.get(cid)
		if fv != null and is_instance_valid(fv):
			(fv as Control).visible = hand_open
			(fv as Control).position = dest - hand_rect.position
			(fv as Control).rotation_degrees = dest_rot
			(fv as Control).scale = dest_scale
		_sig_overlays = ""
		_refresh())
	if hand_open and not fast_mode:
		tw.tween_interval(0.30) # a beat to read the new card
	_draw_reveal_token += 1
	_finish_draw_reveal_later(_generation, _draw_reveal_token)


func _finish_draw_reveal_later(gen: int, token: int) -> void:
	await get_tree().create_timer(0.12 if fast_mode else 0.95).timeout
	while _game_paused() and gen == _generation \
			and token == _draw_reveal_token:
		await get_tree().create_timer(0.05).timeout
	if gen != _generation or token != _draw_reveal_token or engine == null:
		return # a newer reveal/restart owns this state
	_draw_reveal_active = false
	_draw_reveal_for = -1
	_draw_reveal_deadline_msec = 0
	_refresh()
	_drive()


## Bots pull the top card back to their seat, face never shown.
func _animate_bot_draw(pid: int) -> void:
	var rect := _deck_global_rect()
	var start := rect.position
	if game_mode == "table" and table_public:
		var vp := get_viewport_rect().size
		start = Vector2(vp.x * 0.5 - PILE_SIZE.x * 0.5, vp.y * 0.42)
	var view := EKCardView.new({}, true, rect.size)
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.z_index = 215
	view.set_elevation(0.8) # v1.30 flight shadow
	view.z_as_relative = false
	view.position = start
	view.pivot_offset = rect.size * 0.5
	add_child(view)
	var dest := Vector2(get_viewport_rect().size.x * 0.5 - PILE_SIZE.x * 0.5, 60.0)
	if _seat_positions.has(pid):
		var frac: Vector2 = _seat_positions[pid]
		dest = frac * get_viewport_rect().size - rect.size * 0.5
	var dur := 0.05 if fast_mode else 0.55
	var tw := create_tween().bind_node(view)
	tw.tween_property(view, "position", dest, dur) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(view, "scale", Vector2(0.55, 0.55), dur)
	tw.tween_property(view, "modulate:a", 0.0, 0.15)
	tw.tween_callback(view.queue_free)


## v1.27: a card changing hands (Favor give, cat-pair steal) flies
## face-down across the public stage from the giver's seat to the
## receiver's seat, with a «از X به Y» label — clear who gave to
## whom, and the card face never leaks to the table.
func _seat_centre(pid: int) -> Vector2:
	var vp := get_viewport_rect().size
	if vp.x < 100.0:
		vp = Vector2(720, 1280)
	if _seat_positions.has(pid):
		return (_seat_positions[pid] as Vector2) * vp
	return Vector2(vp.x * (0.2 + 0.6 * float(maxi(0, pid))
		/ float(maxi(1, configs.size() - 1))), vp.y * 0.16)


func _animate_card_transfer(from_pid: int, to_pid: int) -> void:
	if from_pid < 0 or to_pid < 0 or from_pid == to_pid \
			or engine == null:
		return
	_last_transfer = {"from": from_pid, "to": to_pid,
		"face_down": true}
	if _turn_banner != null:
		_turn_banner.visible = false # stale giver banner off stage
		_turn_banner_time = 0.0
	var size := Vector2(120, 168)
	var start := _seat_centre(from_pid) - size * 0.5
	var dest := _seat_centre(to_pid) - size * 0.5
	var vp := get_viewport_rect().size
	# Route through the public centre stage so the flight is
	# visible even between two top seats (never behind the banner).
	var mid := Vector2((start.x + dest.x) * 0.5,
		maxf((start.y + dest.y) * 0.5 - 40.0, vp.y * 0.30))
	var view := EKCardView.new({}, true, size) # face-down, always
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.z_index = 216
	view.set_elevation(0.85) # v1.30 transfer flight shadow
	view.z_as_relative = false
	view.size = size # root Control: minimum size alone renders 0x0
	view.position = start
	view.pivot_offset = size * 0.5
	view.scale = Vector2(0.7, 0.7)
	add_child(view)
	_transfer_view = view
	var tag := _label("🃏 از %s به %s" % [player_label(from_pid),
		player_label(to_pid)], 24, true)
	tag.z_index = 217
	tag.z_as_relative = false
	tag.size = Vector2(360, 40)
	tag.position = start + Vector2(size.x * 0.5 - 180, -72)
	add_child(tag)
	var dur := 0.05 if fast_mode else 0.85
	_transfer_until_msec = Time.get_ticks_msec() \
		+ int((dur + 0.12) * 1000.0)
	var tw := create_tween().bind_node(view)
	tw.set_parallel(true)
	tw.tween_property(view, "position", mid, dur * 0.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(view, "scale", Vector2.ONE, dur * 0.5)
	tw.tween_property(view, "rotation_degrees", 8.0, dur * 0.5)
	tw.tween_property(tag, "position",
		mid + Vector2(size.x * 0.5 - 180, -72), dur * 0.5)
	tw.chain().set_parallel(true)
	tw.tween_property(view, "position", dest, dur * 0.5) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(view, "scale", Vector2(0.7, 0.7), dur * 0.5)
	tw.tween_property(view, "rotation_degrees", 0.0, dur * 0.5)
	tw.tween_property(tag, "position",
		dest + Vector2(size.x * 0.5 - 180, -72), dur * 0.5)
	tw.chain().tween_interval(0.12 if not fast_mode else 0.01)
	tw.tween_callback(func() -> void:
		if is_instance_valid(view):
			view.queue_free()
		if is_instance_valid(tag):
			tag.queue_free()
		if _transfer_view == view:
			_transfer_view = null)


# ------------------------------------------------------- kitten reveal

func _show_kitten_reveal(pid: int, card: Dictionary) -> void:
	_kitten_reveal = {"player_id": pid, "card": card}
	_kitten_token += 1
	var token := _kitten_token
	_clear_box(_kitten_box)
	_kitten_box.add_child(_label("💥 گربهٔ انفجاری!", 38, true))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var cv := EKCardView.new(card, false, Vector2(170, 238))
	cv.disabled = true
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(cv)
	_kitten_box.add_child(row)
	var defuse_stage := engine.state.stage == EKGameState.STAGE_DEFUSE \
		and engine.acting_player_id() == pid
	var has_defuse := defuse_stage \
		and bool(engine.state.stage_data.get("has_defuse", true))
	# v1.14 (Hosein): second person for the drawer, no «فهمیدم»
	# button, and the defuse timer starts IMMEDIATELY.
	var text := ""
	if is_human(pid):
		text = "گربهٔ انفجاری کشیدی!"
		if not defuse_stage:
			text += "\n🧯 خنثی شد!"
		elif has_defuse:
			text += "\n🧯 فقط %s ثانیه فرصت داری «خنثی‌ساز» را خودت بکشی روی دورریز!" \
				% fa_num(int(DEFUSE_TIMER_SEC))
		else:
			text += "\n💣 خنثی‌ساز نداری! بمب %s ثانیه دیگه منفجر می‌شه…" \
				% fa_num(int(DEFUSE_TIMER_SEC))
	else:
		text = "%s گربهٔ انفجاری کشید!" % player_label(pid)
		text += "\n🧯 خنثی شد!" if not defuse_stage else \
			"\n🧯 خنثی می‌کند…" if has_defuse \
			else "\n💣 خنثی ندارد! بمب %s ثانیه دیگه منفجر می‌شه…" \
				% fa_num(int(DEFUSE_TIMER_SEC))
	_kitten_box.add_child(_label(text, 24, true))
	_ensure_overlay_panel(_kitten_overlay)
	_kitten_overlay.visible = true
	_fx_at("kitten")
	_kitten_deadline_msec = Time.get_ticks_msec() + 2400
	_begin_defuse_flow(pid) # v1.21: timer ALWAYS runs, defuse or not
	# Reveal dismisses itself; no tap needed.
	var gen := _generation
	await _delay(1.1)
	while _game_paused() and gen == _generation and token == _kitten_token:
		await get_tree().create_timer(0.05).timeout
	if token != _kitten_token or gen != _generation or engine == null:
		return
	if _kitten_reveal.is_empty():
		return
	_kitten_reveal = {}
	_kitten_overlay.visible = false
	_sig_overlays = ""
	_refresh()
	_drive()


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
	# Cover (pass-device / privacy) has top priority. Actually remove the
	# hand from the screen too; a translucent cover alone is not privacy.
	_cover_overlay.visible = _cover_mode != ""
	# v1.22: public target window (steal/Favor) — separated from the
	# peek gate entirely. It shows with NO thumb held (private view
	# of the chooser, or the public table) and forces the hand
	# hidden for as long as it is open, thumb or no thumb.
	var target_open := acting >= 0 and is_human(acting) \
		and _is_target_stage(stage) and _cover_mode == "" \
		and _kitten_reveal.is_empty() \
		and not engine.pending_open() \
		and _pending_explosion.is_empty() \
		and (viewer_id == acting
			or (game_mode == "table" and table_public and viewer_id < 0))
	# During a Nope window in a multi-human game the phone is shared:
	# the viewer's fan hand must not sit on top of (or leak through)
	# the reaction overlay. A sole human keeps their hand visible.
	var held_id := _held_drag_card_id()
	var hide_hand := viewer_id < 0 or _cover_mode != "" \
		or target_open \
		or not _kitten_reveal.is_empty() \
		or (engine.pending_open() and human_count() > 1
			and not (_claim_pid == viewer_id
				and (_peek_open or held_id >= 0))) \
		or (_peek_required() and not _peek_open and held_id < 0) \
		or not _pending_explosion.is_empty()
	if _hand_box != null:
		_hand_box.visible = not hide_hand
	if _hand_spacer != null:
		_hand_spacer.visible = hide_hand
		# v1.10: with the thumb up only the dragged-out card shows.
		for cid in _hand_views.keys():
			var cv = _hand_views[cid]
			if cv != null and is_instance_valid(cv):
				(cv as Control).visible = not hide_hand \
					and int(cid) != _draw_insert_cid \
					and (_peek_open or held_id < 0 \
						or int(cid) == held_id)
	if _hand_title != null:
		_hand_title.visible = not hide_hand and held_id < 0
	if _desc_label != null:
		_desc_label.visible = not hide_hand and held_id < 0 \
			and (not _peek_required() or _peek_open)
	if _cover_mode != "" and rebuild:
		_build_cover()
	_nope_overlay.visible = engine.pending_open() and _cover_mode == "" \
		and game_mode != "table"
	if _nope_overlay.visible and rebuild:
		_build_nope()
	# v1.5: one panel at a time — while the kitten reveal is up, the
	# defuse/target/future panels stay hidden (they overlapped unreadably).
	# v1.22: human_stage (peek-gated) now covers only the PRIVATE
	# stages — See the Future, defuse position, give-card. The
	# public target window above does not consult the thumb at all.
	var human_stage := acting >= 0 and is_human(acting) \
		and viewer_id == acting and _cover_mode == "" \
		and _kitten_reveal.is_empty() \
		and not engine.pending_open() \
		and not (game_mode == "table" and table_public) \
		and (not _peek_required() or _peek_open)
	_target_overlay.visible = target_open
	if _target_overlay.visible and rebuild:
		_build_target(stage)
	_future_overlay.visible = human_stage \
		and stage == EKGameState.STAGE_VIEWING_FUTURE
	if _future_overlay.visible and rebuild:
		_build_future(view)
	# v1.7: position slider only after the Defuse was dragged in time.
	_defuse_overlay.visible = human_stage \
		and stage == EKGameState.STAGE_DEFUSE \
		and _defuse_phase == "position" \
		and Time.get_ticks_msec() >= _defuse_safe_until_msec
	if _defuse_overlay.visible and rebuild:
		_build_defuse(view)
	# v1.27: the Favor prompt shows even before the thumb is held
	# (hand stays hidden); Hosein: «هیچ جا نگفت کارتش رو انتخاب کنه».
	_give_banner.visible = acting >= 0 and is_human(acting) \
		and viewer_id == acting and _cover_mode == "" \
		and _kitten_reveal.is_empty() and not engine.pending_open() \
		and not (game_mode == "table" and table_public) \
		and stage == EKGameState.STAGE_CHOOSE_CARD_TO_GIVE
	if _give_banner.visible:
		# Below the piles/gauge, above the hand — never under gauge.
		_give_banner.offset_top = get_viewport_rect().size.y * 0.535
		var requester := int(engine.state.stage_data.get(
			"requester_id", -1))
		_give_label.text = "🙏 %s از %s «لطف» خواست.\n%s، شستت رو نگه دار و کارتی که می‌خوای بدی رو انتخاب کن." \
			% [player_label(requester), player_label(acting),
				player_label(acting)]
	_result_overlay.visible = engine.state.phase == EKGameState.PHASE_GAME_OVER \
		and _pending_explosion.is_empty()
	if _result_overlay.visible:
		_ensure_overlay_panel(_result_overlay)
	if _result_overlay.visible and rebuild:
		_build_result()


func _show_privacy_cover() -> void:
	_cover_mode = "privacy"
	_cover_for = -1
	_refresh()


func _build_cover() -> void:
	# v1.10: the only cover left is the background privacy cover.
	# Turn changes never block on a «من بازیکن فلان هستم» window.
	_clear_box(_cover_box)
	_cover_box.add_child(_label("🔒", 72))
	_cover_box.add_child(_label("دست‌ها مخفی شدند", 34, true))
	_cover_box.add_child(_label(
		"بازی از صفحه خارج شد؛ برای ادامه لمس کن.", 22))
	var resume := _big_button("ادامه بده 👆", C_TEAL)
	resume.pressed.connect(func() -> void:
		_click()
		_cover_mode = ""
		_refresh()
		_drive())
	_cover_box.add_child(resume)


func _build_nope() -> void:
	_clear_box(_nope_box)
	var p: Dictionary = engine.state.pending
	var card := {"name": p["card_name"], "variant": p["variant"]}
	_nope_box.add_child(_label("🚫 پنجرهٔ «نه!»", 34, true))
	_nope_countdown_label = _label("❄️ همه یخ بزنن!", 40, true)
	_nope_box.add_child(_nope_countdown_label)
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
	_style_bar(_nope_bar)
	var total := maxi(1, int(p["expires_at_ms"]) - int(p["started_at_ms"]))
	_nope_bar.max_value = total
	_nope_bar.value = maxi(0, int(p["expires_at_ms"]) - engine.now_ms)
	_nope_box.add_child(_nope_bar)
	for pid in configs.size():
		if not is_human(pid):
			continue
		var b := _big_button("🚫 نه! — %s" % player_label(pid),
			Color(0.45, 0.12, 0.16))
		# Always looks active; secret check on press, bluff = same press
		# animation and no effect. No early close: fixed window always.
		var who := pid
		b.pressed.connect(func() -> void: press_nope_button(who))
		_nope_box.add_child(b)
	_nope_box.add_child(_label("پنجره همیشه تا آخرش می‌ماند؛ معلوم نمی‌شود چه کسی «نه» دارد.", 19))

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
		var b := _big_button("%s · %s — %s کارت" % [
			EKCharacters.name_fa(_avatar_for(target)), player_label(target),
			fa_num(size)], EKTableLayout.color_for(target).darkened(0.15))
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
	var close := _big_button("فهمیدم — ببند 👆", C_TEAL)
	close.pressed.connect(func() -> void:
		apply_ui_action({"type": "close_future", "player_id": acting}))
	_future_box.add_child(close)


func _build_defuse(view: Dictionary) -> void:
	_clear_box(_defuse_box)
	var acting := engine.acting_player_id()
	var pile_size := int(view["draw_pile_size"])
	_defuse_box.add_child(_label("💥 گربهٔ انفجاری!", 36, true))
	_defuse_box.add_child(_label(
		"«خنثی‌ساز» 🧯 استفاده شد. گربه را مخفیانه کجای دسته برگردانی؟\n(۰ = روی دسته، %s = ته دسته)"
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
		var b := _big_button(String(preset[0]), C_SURFACE_2)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var value := int(preset[1])
		b.pressed.connect(func() -> void:
			_click()
			slider.value = value)
		presets.add_child(b)
	_defuse_box.add_child(presets)
	var confirm := _big_button("🧯 خنثی کن و برگردان", Color(0.10, 0.38, 0.26))
	confirm.custom_minimum_size = Vector2(0, 84)
	confirm.pressed.connect(func() -> void:
		apply_ui_action({"type": "defuse", "player_id": acting,
			"insert_index": int(slider.value)}))
	_defuse_box.add_child(confirm)


func _build_result() -> void:
	_clear_box(_result_box)
	var winner := engine.state.winner_id
	_result_box.add_child(_label("🏆", 64))
	var winner_centre := CenterContainer.new()
	var winner_portrait := TextureRect.new()
	winner_portrait.texture = EKCharacters.portrait_texture(_avatar_for(winner))
	winner_portrait.custom_minimum_size = Vector2(210, 280)
	winner_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	winner_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	winner_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	winner_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	winner_centre.add_child(winner_portrait)
	_result_box.add_child(winner_centre)
	_result_box.add_child(_label("%s (%s) برنده شد!" % [player_label(winner),
		EKCharacters.name_fa(_avatar_for(winner))], 40, true))
	_result_box.add_child(_label("آخرین بازماندهٔ گربه‌های انفجاری 🐱", 22))
	var again := _big_button("🔁 دوباره بازی کن", C_TEAL)
	again.pressed.connect(func() -> void:
		_click()
		start_game(configs, 0, PENDING_WINDOW_MS, game_mode, seat_order))
	_result_box.add_child(again)
	var menu := _big_button("🏠 برگشت به منو", C_SURFACE_2)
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
	if _claim_pid >= 0 and viewer_id == _claim_pid:
		for m in engine.legal_moves(viewer_id):
			if String(m.get("type", "")) == "play_nope":
				apply_ui_action(m)
				return
		return
	var stage := engine.state.stage
	if stage == EKGameState.STAGE_DEFUSE and _defuse_phase in ["ready", "timing"] \
			and selected_ids.size() == 1:
		var sel := _card_in_hand(int(selected_ids[0]))
		if String(sel.get("name", "")) == "defuse":
			_defuse_card_played()
		return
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
		match String(event.get("type", "")):
			"eliminated":
				if _explosion_fx_done:
					_explosion_fx_done = false
				else:
					_fx_at("explosion")
			"defused":
				_fx_at("defuse", _discard_global_rect().get_center() if _game_panel.visible else Vector2.INF)
			"nope_played":
				_fx_at("nope", _discard_global_rect().get_center() if _game_panel.visible else Vector2.INF)
			"card_played":
				_fx_at("play", _discard_global_rect().get_center() if _game_panel.visible else Vector2.INF)
			"card_drawn":
				_fx_at("draw", _deck_global_rect().get_center() if _game_panel.visible else Vector2.INF)
		if String(event.get("type", "")) == "eliminated":
			# v1.39: cinematic blast first, then the 5s summary.
			_pending_explosion = {"player_id":
				int(event.get("player_id", -1))}
			_explosion_summary_at_msec = Time.get_ticks_msec() \
				+ (100 if fast_mode else 1150)
		# v1.27: public transfer animation (Favor give / steal) —
		# face-down card flies giver seat -> receiver seat, labelled
		# who -> who, card face never shown to the table.
		if String(event.get("type", "")) == "card_given":
			_animate_card_transfer(int(event.get("player_id", -1)),
				int(event.get("requester_id", -1)))
		elif String(event.get("type", "")) == "card_stolen":
			_animate_card_transfer(int(event.get("target_id", -1)),
				int(event.get("player_id", -1)))
		if String(event.get("type", "")) == "kitten_drawn":
			_clear_pull_card()
			_draw_anim_from = Vector2.INF
			_show_kitten_reveal(int(event.get("player_id", -1)),
				event.get("card", {}))
		elif String(event.get("type", "")) == "card_drawn" \
				and int(event.get("player_id", -1)) == viewer_id \
				and viewer_id >= 0 and is_human(viewer_id):
			_draw_reveal_active = true
			_draw_reveal_deadline_msec = Time.get_ticks_msec() + (2000 if fast_mode else 2500)
			_draw_reveal_for = viewer_id
			_animate_drawn_flip(event.get("card", {}))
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
		"defuse_timeout":
			return "⏰ %s دیر رسید؛ با «خنثی‌ساز» در دست منفجر شد!" % player_label(pid)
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
	if game_mode != "table":
		failures.append("v1.13 game does not start in table mode")
	# v1.18: acting human auto-enters private view, no pick-up tap.
	if engine.acting_player_id() >= 0 \
			and is_human(engine.acting_player_id()) \
			and not _game_panel.visible:
		failures.append("v1.18 acting human not auto-entered")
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
	# v1.10/v1.13: no blocking pass window, no pass mode. Table
	# stage first; pickup shows banner, hand behind thumb zone.
	start_game([
		{"kind": "human", "difficulty": "", "name": "الف"},
		{"kind": "human", "difficulty": "", "name": "ب"},
	], 777, 400)
	await get_tree().process_frame
	# v1.18: no «من X هستم» friction — private view opens by itself,
	# viewer is acting player, hand still thumb-gated (checked below).
	if _table_panel.visible or not _game_panel.visible:
		failures.append("v1.18 two-human game did not auto-enter private view")
	if viewer_id != engine.acting_player_id():
		failures.append("v1.18 viewer is not acting player after auto-enter")
	for node in find_children("*", "Button", true, false):
		if "هستم" in (node as Button).text:
			failures.append("v1.18 pick-up button still exists: " + (node as Button).text)
	if _cover_mode != "" or _cover_overlay.visible:
		failures.append("v1.10 blocking pass window still shown")
	if viewer_id != engine.acting_player_id():
		failures.append("v1.10 viewer is not the acting player")
	if not _turn_banner.visible \
			or not ("نوبت" in _turn_banner_label.text):
		failures.append("v1.10 turn banner not shown")
	if _turn_banner.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		failures.append("v1.10 turn banner blocks touches")
	if _hand_box.visible:
		failures.append("v1.10 hand visible before thumb zone held")
	_show_privacy_cover()
	if _cover_mode != "privacy":
		failures.append("privacy cover not shown")
	if _hand_box.visible or _hand_title.visible:
		failures.append("privacy cover leaves hand visible")
	if _cover_overlay.z_index <= 200:
		failures.append("cover overlay below fan-card z_index")
	# Nope window (multi-human): fan hand must hide, overlay on top.
	_cover_mode = ""
	var actor := engine.acting_player_id()
	viewer_id = actor
	_refresh()
	var opened := false
	for m in engine.legal_moves(actor):
		if String(m.get("type", "")) == "play_card":
			var r := apply_ui_action(m)
			if bool(r.get("ok", false)) and engine.pending_open():
				opened = true
				break
	if not opened:
		failures.append("smoke could not open a Nope window")
	else:
		if _hand_box.visible or _hand_title.visible:
			failures.append("Nope window leaves fan hand visible")
		# v1.13 table stage: bar only on the public table.
		if not _table_panel.visible or not _table_bar.visible:
			failures.append("v1.13 Nope window not on table stage")
		if _nope_overlay.visible:
			failures.append("v1.13 legacy Nope overlay shown in table mode")
	# v1.3: sound OFF by default (absent setting), toggle flips+persist.
	var absent := "user://smoke_absent_settings.cfg"
	if FileAccess.file_exists(absent):
		DirAccess.remove_absolute(absent)
	if _load_sound_setting(absent):
		failures.append("sound not off by default when setting absent")
	var tmp_cfg := "user://smoke_settings.cfg"
	if FileAccess.file_exists(tmp_cfg):
		DirAccess.remove_absolute(tmp_cfg)
	set_sound_enabled(true, tmp_cfg)
	if not sound_enabled or not _load_sound_setting(tmp_cfg):
		failures.append("sound toggle on did not persist")
	set_sound_enabled(false, tmp_cfg)
	if sound_enabled or _load_sound_setting(tmp_cfg):
		failures.append("sound toggle off did not persist")
	sound_enabled = _load_sound_setting() # restore real setting
	_open_settings()
	if not _settings_overlay.visible or _sound_toggle_btn == null:
		failures.append("settings overlay/toggle not shown")
	_settings_overlay.visible = false
	# v1.3: no repeated turn banner text; arrow shows direction instead.
	if "نوبت اوست" in _status_label.text or "نفر بعدی" in _status_label.text:
		failures.append("turn banner text still in status")
	for w in _player_widgets:
		var t: String = (w["label"] as Label).text
		if "نوبت اوست" in t or "نفر بعدی" in t:
			failures.append("turn banner text still on player panel")
	# v1.3: draggable seats — moving a card changes clockwise order.
	_show_seating([
		{"kind": "human", "difficulty": "", "name": "الف"},
		{"kind": "human", "difficulty": "", "name": "ب"},
		{"kind": "human", "difficulty": "", "name": "ج"},
		{"kind": "human", "difficulty": "", "name": "د"},
	])
	await get_tree().process_frame
	var order_before := seat_order.duplicate()
	# Drag the bottom player (first clockwise from right) to the top:
	# their place in the order must change.
	var bottom_pid := -1
	for pid in _seat_positions.keys():
		if (_seat_positions[pid] as Vector2).y > 0.8:
			bottom_pid = int(pid)
	if bottom_pid < 0:
		failures.append("no bottom seat found for drag test")
	else:
		_move_seat_to(bottom_pid, Vector2(0.62, 0.10))
		if seat_order == order_before:
			failures.append("dragging seat did not change turn order")
		if seat_order != EKTableLayout.order_from_positions(_seat_positions):
			failures.append("seat order not clockwise from positions")
		_update_seating_preview()
		if _seating_arrow == null or not _seating_arrow.visible:
			failures.append("seating arrow preview not visible")
	_seating_panel.visible = false
	# v1.4 touch intent: browse -> hold pickup -> play zone; deck pull
	# snap-back vs commit; kitten reveal public, hand hidden under it.
	start_game([
		{"kind": "human", "difficulty": "", "name": "انسان"},
		{"kind": "ai", "difficulty": "medium", "name": "ربات"},
	], 20261226, 400)
	engine.state.play_order = [0, 1]
	engine.state.current_pos = 0
	_enter_private_view(0)
	var crafted: Array = []
	var specs := [[EKCard.ATTACK, 0], [EKCard.SKIP, 0], [EKCard.CAT_CARD, 1],
		[EKCard.CAT_CARD, 1], [EKCard.DEFUSE, 0]]
	for i in specs.size():
		crafted.append(EKCard.new(951 + i, String(specs[i][0]),
			int(specs[i][1])))
	engine.state.player_by_id(0).hand = crafted
	_hand_order[0] = [951, 952, 953, 954, 955]
	_sig_hand = ""
	_sig_piles = ""
	_refresh()
	await get_tree().process_frame
	await get_tree().process_frame
	for cid in _fan_targets.keys():
		var cv0 = _hand_views.get(cid)
		if cv0 != null and is_instance_valid(cv0):
			cv0.position = _fan_targets[cid]["pos"]
	_fan_press(_card_strip_global(951), _card_in_hand(951))
	if _browse_id != 951 or String(_drag.get("state", "")) != "browse":
		failures.append("v1.4 browse press failed")
	_fan_motion(_card_strip_global(953), Vector2(300, 0))
	if _browse_id != 953:
		failures.append("v1.4 browse slide did not switch card")
	await get_tree().create_timer(0.45).timeout
	if String(_drag.get("state", "")) != "browse":
		failures.append("v1.5 pickup fired on hold timer (must be none)")
	_fan_motion(_card_strip_global(953) + Vector2(0, -60),
		Vector2(0, -300))
	if String(_drag.get("state", "")) != "picked":
		failures.append("v1.5 pull-up pickup failed drag=%s browse=%d" % [str(_drag), _browse_id])
	if int(_drag.get("partner_id", -1)) != 954 or _pair_ghost == null:
		failures.append("v1.4 cat-pair ghost missing")
	_fan_motion(_play_zone_rect().get_center(), Vector2(0, -300))
	_update_play_zone()
	if _play_zone.visible:
		failures.append("v1.5 clutter play-zone panel still shown")
	_fan_release(_hand_box.get_global_rect().get_center())
	if _pair_ghost != null or not _drag.is_empty():
		failures.append("v1.4 release did not clear drag/ghost")
	var pile_before: int = engine.state.draw_pile.size()
	var deck_c := _deck_global_rect().get_center()
	_deck_press(deck_c)
	_deck_motion(deck_c + Vector2(0, 60))
	_deck_release(deck_c + Vector2(0, 60))
	if engine.state.draw_pile.size() != pile_before:
		failures.append("v1.4 short deck pull drew a card (no snap-back)")
	_deck_press(deck_c)
	_deck_motion(deck_c + Vector2(0, DRAW_PULL_THRESHOLD + 40.0))
	_deck_release(deck_c + Vector2(0, DRAW_PULL_THRESHOLD + 40.0))
	if not _draw_suspense_active:
		failures.append("v1.7 draw suspense not started on full pull")
	await get_tree().create_timer(0.15).timeout
	if engine.state.draw_pile.size() != pile_before - 1:
		failures.append("v1.4 full deck pull did not draw")
	# Kitten: public reveal, hand hidden, dismiss -> private defuse.
	engine.state.play_order = [0, 1]
	engine.state.current_pos = 0
	_enter_private_view(0)
	engine.state.draw_pile.push_front(
		EKCard.new(960, EKCard.EXPLODING_KITTEN, 0))
	apply_ui_action({"type": "draw_card", "player_id": 0})
	if _kitten_reveal.is_empty() or not _kitten_overlay.visible:
		failures.append("v1.4 kitten reveal not shown")
	_refresh()
	if _hand_box.visible:
		failures.append("v1.4 kitten reveal leaves hand visible")
	if _defuse_overlay.visible:
		failures.append("v1.5 defuse panel overlaps kitten reveal")
	# v1.39: second-person text, no «فهمیدم» button; bomb/screen
	# visible in the ready beat, full 7s clock starts after it.
	var kitten_text := ""
	for ch in _kitten_box.get_children():
		if ch is Label:
			kitten_text += (ch as Label).text + " "
		if ch is Button:
			failures.append("v1.14 kitten reveal still has a button")
	if not ("کشیدی" in kitten_text):
		failures.append("v1.14 kitten text not second person: " + kitten_text)
	if _defuse_phase != "ready" or _defuse_time_left != DEFUSE_TIMER_SEC:
		failures.append("v1.39 ready beat/clock not held at full 7s phase=%s left=%f"
			% [_defuse_phase, _defuse_time_left])
	if not ("۷" in kitten_text):
		failures.append("v1.39 kitten text does not say 7 seconds: " + kitten_text)
	# v1.6: tall-phone aspect (~20:9, expand) — kitten panel and its
	# kitten panel must stay fully inside the viewport, and every
	# overlay dim must exactly cover the viewport (stale anchor offsets
	# pushed the panel off-screen on Hosein's phone).
	get_tree().root.size = Vector2i(720, 1600)
	await get_tree().process_frame
	await get_tree().process_frame
	var vp := get_viewport_rect()
	var panel_rect: Rect2 = (_kitten_box.get_parent().get_parent()
		as Control).get_global_rect()
	if not vp.encloses(panel_rect):
		failures.append("v1.6 kitten panel outside tall viewport: %s vs %s"
			% [panel_rect, vp])
	var ok_btn: Control = _kitten_box.get_child(
		_kitten_box.get_child_count() - 1)
	if not vp.encloses(ok_btn.get_global_rect()):
		failures.append("v1.6 kitten button outside tall viewport: %s"
			% ok_btn.get_global_rect())
	for o in [_cover_overlay, _nope_overlay, _target_overlay,
			_future_overlay, _defuse_overlay, _result_overlay,
			_settings_overlay, _kitten_overlay]:
		if (o as Control).get_global_rect() != vp:
			failures.append("v1.6 overlay does not cover tall viewport: %s"
				% (o as Control).get_global_rect())
	get_tree().root.size = Vector2i(720, 1280)
	await get_tree().process_frame
	_kitten_reveal = {}
	_kitten_overlay.visible = false
	_sig_overlays = ""
	# v1.7: solo human goes straight to the 6s self-play timer; the
	# position slider appears only after dragging the Defuse in.
	_begin_defuse_flow(0)
	_refresh()
	if _defuse_phase not in ["ready", "timing"] or not _defuse_target.visible:
		failures.append("v1.39 defuse ready/target not shown")
	if _defuse_overlay.visible:
		failures.append("v1.7 position slider shown before defuse drag")
	_defuse_card_played()
	_refresh()
	if _defuse_phase != "position" or _defuse_overlay.visible:
		failures.append("v1.39 safe-exit beat not shown before position UI")
	await get_tree().create_timer(0.2).timeout
	if not _defuse_overlay.visible:
		failures.append("v1.7 defuse position overlay not shown after drag")
	apply_ui_action({"type": "defuse", "player_id": 0,
		"insert_index": 3})
	if _defuse_phase != "":
		failures.append("v1.7 defuse phase not cleared after defuse")
	# v1.5: enlarged piles, discard-pile drop plays, draw reveal
	# happens privately BEFORE the pass cover.
	start_game([
		{"kind": "human", "difficulty": "", "name": "الف"},
		{"kind": "human", "difficulty": "", "name": "ب"},
	], 31337, 400)
	await get_tree().process_frame
	await get_tree().process_frame
	if _deck_global_rect().size.x < 170.0 \
			or _discard_global_rect().size.x < 170.0:
		failures.append("v1.5 centre piles not enlarged")
	var drawer := engine.acting_player_id()
	_cover_mode = ""
	_enter_private_view(drawer)
	engine.state.draw_pile.push_front(EKCard.new(970, EKCard.SKIP, 0))
	apply_ui_action({"type": "draw_card", "player_id": drawer})
	if not _draw_reveal_active or _draw_reveal_for != drawer:
		failures.append("v1.5 draw reveal not active for drawer")
	if _cover_mode != "" or viewer_id != drawer:
		failures.append("v1.10 window came before draw reveal")
	await get_tree().create_timer(0.35).timeout
	if _draw_reveal_active:
		failures.append("v1.5 draw reveal never finished")
	if human_count() > 1 and engine.acting_player_id() != drawer:
		# v1.13 table: after the insert the phone returns to the
		# public table; no window, nobody's hand visible.
		if _cover_mode != "" or _cover_overlay.visible:
			failures.append("v1.10 pass window after draw reveal")
		# v1.18: next human auto-enters; no table wait, no pick-up tap.
		if _table_panel.visible or viewer_id != engine.acting_player_id():
			failures.append("v1.18 next player did not auto-enter after draw")
		if _hand_box.visible:
			failures.append("v1.10 next hand visible without thumb")
	# Discard drop: pick up a playable card, release on discard pile.
	start_game([
		{"kind": "human", "difficulty": "", "name": "انسان"},
		{"kind": "ai", "difficulty": "medium", "name": "ربات"},
	], 20261227, 400)
	engine.state.play_order = [0, 1]
	engine.state.current_pos = 0
	_enter_private_view(0)
	engine.state.player_by_id(0).hand = [
		EKCard.new(971, EKCard.ATTACK, 0),
		EKCard.new(972, EKCard.DEFUSE, 0)]
	_hand_order[0] = [971, 972]
	_sig_hand = ""
	_sig_piles = ""
	_refresh()
	await get_tree().process_frame
	await get_tree().process_frame
	for cid in _fan_targets.keys():
		var cv1 = _hand_views.get(cid)
		if cv1 != null and is_instance_valid(cv1):
			cv1.position = _fan_targets[cid]["pos"]
	_fan_press(_card_centre_global(971), _card_in_hand(971))
	_fan_motion(_card_centre_global(971) + Vector2(0, -60),
		Vector2(0, -300))
	if String(_drag.get("state", "")) != "picked":
		failures.append("v1.5 pickup failed for discard-drop test")
	var discard_before: int = engine.state.discard_pile.size()
	_fan_motion(_discard_global_rect().get_center(), Vector2(0, -300))
	_fan_release(_discard_global_rect().get_center())
	if engine.state.discard_pile.size() != discard_before + 1 \
			and not engine.pending_open():
		failures.append("v1.5 drop on discard pile did not play card")
	# --- v1.7: Peek anchor, defuse timeout explosion, summary, gauge.
	start_game([
		{"kind": "human", "difficulty": "", "name": "الف"},
		{"kind": "human", "difficulty": "", "name": "ب"},
		{"kind": "ai", "difficulty": "medium", "name": "ربات"},
	], 20261228, 400)
	await get_tree().process_frame
	engine.state.play_order = [0, 1, 2]
	engine.state.current_pos = 0
	_cover_mode = ""
	_enter_private_view(0)
	if not _peek_required():
		failures.append("v1.7 peek not required in multi-human game")
	if _hand_box.visible:
		failures.append("v1.7 hand visible before anchor held")
	var vp_now := get_viewport_rect().size
	for r in _anchor_rects():
		if (r as Rect2).end.y > vp_now.y * 0.80:
			failures.append("v1.7 anchor too close to bottom edge")
	_peek_anchor_down()
	_refresh()
	if not _peek_open or not _hand_box.visible:
		failures.append("v1.7 anchor hold did not open hand")
	_peek_anchor_up()
	_refresh()
	if _peek_open or _hand_box.visible:
		failures.append("v1.7 anchor release did not hide hand")
	var chance := _kitten_chance()
	if int(chance["kittens"]) != 2 or int(chance["percent"]) <= 0:
		failures.append("v1.7 kitten gauge wrong: %s" % str(chance))
	if _play_button.get_global_rect().end.y > vp_now.y - 40.0:
		failures.append("v1.7 play button hugs bottom edge %s vp %s panel %s" % [_play_button.get_global_rect(), vp_now, _game_panel.position])
	# Defuse timer expiry: explode holding the Defuse, summary shows.
	engine.state.play_order = [0, 1, 2]
	engine.state.current_pos = 0
	_enter_private_view(0)
	engine.state.player_by_id(0).hand = [
		EKCard.new(980, EKCard.DEFUSE, 0),
		EKCard.new(981, EKCard.SKIP, 0)]
	engine.state.draw_pile.push_front(
		EKCard.new(982, EKCard.EXPLODING_KITTEN, 0))
	apply_ui_action({"type": "draw_card", "player_id": 0})
	_kitten_token += 1
	_kitten_reveal = {}
	_kitten_overlay.visible = false
	if _defuse_phase != "ready":
		failures.append("v1.39 multi-human defuse ready not auto-started")
	_start_defuse_timer(0) # ready beat done: full 7s clock running
	_defuse_time_left = 0.01
	await get_tree().create_timer(0.2).timeout
	if engine.state.player_by_id(0).is_alive:
		failures.append("v1.7 defuse timer expiry did not explode")
	if _pending_explosion.is_empty() or not _explosion_overlay.visible:
		failures.append("v1.7 explosion summary not shown")
	_finish_explosion_summary()
	if _explosion_overlay.visible:
		failures.append("v1.7 explosion summary did not dismiss")

	# --- v1.8: real multitouch. Anchor thumb (touch 0, the emulated
	# first touch) held while a second finger plays a card, pulls
	# the deck, taps a button; anchor release cancels mid-drag.
	var touch := func(idx: int, pos: Vector2, pressed: bool) -> void:
		var ev := InputEventScreenTouch.new()
		ev.index = idx
		ev.position = pos
		ev.pressed = pressed
		_input(ev)
	var tdrag := func(idx: int, pos: Vector2) -> void:
		var ev := InputEventScreenDrag.new()
		ev.index = idx
		ev.position = pos
		ev.relative = Vector2.ZERO
		_input(ev)
	var setup_peek_game := func() -> void:
		start_game([
			{"kind": "human", "difficulty": "", "name": "الف"},
			{"kind": "human", "difficulty": "", "name": "ب"},
			{"kind": "ai", "difficulty": "medium", "name": "ربات"},
		], 20261229, 400)
		engine.state.play_order = [0, 1, 2]
		engine.state.current_pos = 0
		_cover_mode = ""
		engine.state.player_by_id(0).hand = [
			EKCard.new(990, EKCard.ATTACK, 0),
			EKCard.new(991, EKCard.DEFUSE, 0)]
		_hand_order[0] = [990, 991]
		_sig_hand = ""
		_sig_piles = ""
		_enter_private_view(0)
	setup_peek_game.call()
	await get_tree().process_frame
	await get_tree().process_frame
	var anchor_pos: Vector2 = (_anchor_rects()[0] as Rect2).get_center()
	touch.call(0, anchor_pos, true)
	_refresh()
	if not _peek_open or _anchor_touch_index != 0:
		failures.append("v1.8 anchor touch did not open peek")
	for cid in _fan_targets.keys():
		var cv2 = _hand_views.get(cid)
		if cv2 != null and is_instance_valid(cv2):
			cv2.position = _fan_targets[cid]["pos"]
	var card_pos := _card_centre_global(990)
	touch.call(1, card_pos, true)
	if String(_drag.get("state", "")) != "browse" \
			or int(_drag.get("owner", -99)) != 1:
		failures.append("v1.8 second finger did not grab fan card")
	tdrag.call(1, card_pos + Vector2(0, -60))
	if String(_drag.get("state", "")) != "picked":
		failures.append("v1.8 second finger pull-up pickup failed")
	if not _peek_open:
		failures.append("v1.8 peek closed while anchor still held")
	var discard_v18: int = engine.state.discard_pile.size()
	tdrag.call(1, _discard_global_rect().get_center())
	touch.call(1, _discard_global_rect().get_center(), false)
	if engine.state.discard_pile.size() != discard_v18 + 1 \
			and not engine.pending_open():
		failures.append("v1.8 second finger drop on discard did not play")
	touch.call(0, anchor_pos, false)
	_refresh()
	if _peek_open or _hand_box.visible:
		failures.append("v1.8 anchor release did not hide hand")
	# Deck pull with anchor held.
	setup_peek_game.call()
	await get_tree().process_frame
	await get_tree().process_frame
	touch.call(0, anchor_pos, true)
	_refresh()
	var pile_v18: int = engine.state.draw_pile.size()
	var deck_pos := _deck_global_rect().get_center()
	touch.call(1, deck_pos, true)
	if _deck_pull.is_empty() \
			or int(_deck_pull.get("owner", -99)) != 1:
		failures.append("v1.8 second finger did not grab deck")
	tdrag.call(1, deck_pos + Vector2(0, DRAW_PULL_THRESHOLD + 40.0))
	touch.call(1, deck_pos + Vector2(0, DRAW_PULL_THRESHOLD + 40.0), false)
	await get_tree().create_timer(0.2).timeout
	if engine.state.draw_pile.size() != pile_v18 - 1:
		failures.append("v1.8 second finger deck pull did not draw")
	touch.call(0, anchor_pos, false)
	# v1.10: anchor release mid-drag keeps the dragged card out,
	# hides the rest; re-press reopens without duplicating it;
	# returning it re-hides everything. Card is never played.
	setup_peek_game.call()
	await get_tree().process_frame
	await get_tree().process_frame
	touch.call(0, anchor_pos, true)
	_refresh()
	for cid in _fan_targets.keys():
		var cv3 = _hand_views.get(cid)
		if cv3 != null and is_instance_valid(cv3):
			cv3.position = _fan_targets[cid]["pos"]
	var card_pos3 := _card_centre_global(990)
	touch.call(1, card_pos3, true)
	tdrag.call(1, card_pos3 + Vector2(0, -60))
	if String(_drag.get("state", "")) != "picked":
		failures.append("v1.10 pickup before thumb release failed")
	var discard_v18b: int = engine.state.discard_pile.size()
	touch.call(0, anchor_pos, false)
	_refresh()
	if _peek_open or _held_drag_card_id() != 990:
		failures.append("v1.10 dragged card not held out after thumb up")
	if not _hand_box.visible or not (_hand_views[990] as Control).visible:
		failures.append("v1.10 held card not visible after thumb up")
	if (_hand_views[991] as Control).visible or _hand_title.visible:
		failures.append("v1.10 rest of hand leaked after thumb up")
	if _peek_prompt.visible:
		failures.append("v1.10 peek prompt covers held card")
	if engine.state.discard_pile.size() != discard_v18b:
		failures.append("v1.10 held drag played the card by itself")
	# Card finger still moves it while the thumb is up.
	tdrag.call(1, Vector2(360, 700))
	if int(_drag.get("card_id", -1)) != 990:
		failures.append("v1.10 held card lost its finger")
	# Re-press thumb: hand reopens, same single dragged card view.
	var views_before := _hand_views.size()
	touch.call(2, anchor_pos, true)
	_refresh()
	if not _peek_open or not (_hand_views[991] as Control).visible:
		failures.append("v1.10 thumb re-press did not reopen hand")
	if _hand_views.size() != views_before \
			or int(_drag.get("card_id", -1)) != 990:
		failures.append("v1.10 thumb re-press duplicated dragged card")
	var held_views := 0
	for child in _hand_box.get_children():
		if child is EKCardView \
				and int(child.card.get("id", -1)) == 990:
			held_views += 1
	if held_views != 1:
		failures.append("v1.10 dragged card view duplicated: %d" % held_views)
	# Thumb up again, then return the card: everything re-hides.
	touch.call(2, anchor_pos, false)
	_refresh()
	if _held_drag_card_id() != 990:
		failures.append("v1.10 card not held out on second thumb up")
	touch.call(1, _hand_box.get_global_rect().get_center(), false)
	_refresh()
	if not _drag.is_empty() or _hand_box.visible \
			or (_hand_views[990] as Control).visible:
		failures.append("v1.10 returned card did not re-hide")
	if engine.state.discard_pile.size() != discard_v18b:
		failures.append("v1.10 returned card was played")
	# Large hand (14 cards): fan fits width, two-touch browse +
	# pickup + play still work with the anchor held.
	setup_peek_game.call()
	var big_hand: Array = [EKCard.new(995, EKCard.ATTACK, 0)]
	for i in 13:
		big_hand.append(EKCard.new(996 + i, EKCard.SKIP, 0))
	engine.state.player_by_id(0).hand = big_hand
	_hand_order[0] = []
	for c in big_hand:
		_hand_order[0].append(c.id)
	_sig_hand = ""
	_sig_piles = ""
	_refresh()
	await get_tree().process_frame
	await get_tree().process_frame
	var fan_left := 1e9
	var fan_right := -1e9
	for c in big_hand:
		var tpos: Vector2 = _fan_targets[c.id]["pos"]
		fan_left = minf(fan_left, tpos.x)
		fan_right = maxf(fan_right, tpos.x + _fan_card_size().x)
	if fan_left < -4.0 or fan_right > _hand_box.size.x + 4.0:
		failures.append("v1.8 large-hand fan overflows: %f..%f of %f"
			% [fan_left, fan_right, _hand_box.size.x])
	touch.call(0, anchor_pos, true)
	_refresh()
	for cid in _fan_targets.keys():
		var cv4 = _hand_views.get(cid)
		if cv4 != null and is_instance_valid(cv4):
			cv4.position = _fan_targets[cid]["pos"]
	var big_pos := _card_strip_global(995)
	touch.call(1, big_pos, true)
	tdrag.call(1, _card_strip_global(1002))
	if _browse_id != 1002:
		failures.append("v1.8 large-hand browse did not reach card 1002 (at %d, drag %s)" % [_browse_id, str(_drag.get("state", ""))])
	tdrag.call(1, _card_strip_global(995))
	tdrag.call(1, _card_strip_global(995) + Vector2(0, -60))
	if String(_drag.get("state", "")) != "picked":
		failures.append("v1.8 large-hand pickup failed")
	var discard_big: int = engine.state.discard_pile.size()
	tdrag.call(1, _discard_global_rect().get_center())
	touch.call(1, _discard_global_rect().get_center(), false)
	if engine.state.discard_pile.size() != discard_big + 1 \
			and not engine.pending_open():
		failures.append("v1.8 large-hand drop on discard did not play")
	touch.call(0, anchor_pos, false)
	# --- v1.11: exact arrow, centred piles, fan rows, draw flight.
	setup_peek_game.call()
	await get_tree().process_frame
	await get_tree().process_frame
	# Piles v1.14: deck left, discard right, pair centred, fan size,
	# gauge above the deck.
	var deck_r := _deck_global_rect()
	var disc_r := _discard_global_rect()
	var vp_c := get_viewport_rect().size.x * 0.5
	if deck_r.get_center().x >= disc_r.get_center().x:
		failures.append("v1.14 deck is not left of discard")
	var pair_c := (deck_r.position.x + disc_r.end.x) * 0.5
	if absf(pair_c - vp_c) > 8.0:
		failures.append("v1.11 piles not centred: pair %f vs vp %f"
			% [pair_c, vp_c])
	# v1.29: widget footprint reserves stack-rise room; the TOP
	# FACE is exactly PILE_SIZE for both piles.
	if deck_r.size != PILE_SIZE or disc_r.size != PILE_SIZE:
		failures.append("v1.29 pile top size != PILE_SIZE: %s %s"
			% [deck_r.size, disc_r.size])
	if _fan_card_size().x < 180.0 or CARD_SIZE.x <= 196.0 \
			or PILE_SIZE.x <= 196.0:
		failures.append("v1.22 fan/pile not enlarged: fan %s pile %s"
			% [_fan_card_size(), PILE_SIZE])
	var gauge_r: Rect2 = (_pile_widgets["gauge"] as Control) \
		.get_global_rect()
	# v1.15: ring gauge floats in the gap between the piles.
	if gauge_r.get_center().y > deck_r.position.y + 30.0 \
			or gauge_r.get_center().x < deck_r.get_center().x \
			or gauge_r.get_center().x > disc_r.get_center().x:
		failures.append("v1.15 ring gauge not in pile gap: %s vs %s"
			% [gauge_r, deck_r])
	# v1.29: bases level; top faces differ by exactly the honest
	# height difference (taller pile's top sits higher).
	var deck_pv := _pile_widgets["draw_view"] as EKPileView
	var disc_pv := _pile_widgets["discard_view"] as EKPileView
	if absf(deck_pv.global_position.y - disc_pv.global_position.y) > 6.0 \
			or absf((disc_r.position.y - deck_r.position.y)
			- (deck_pv.height_px() - disc_pv.height_px())) > 6.0:
		failures.append("v1.29 pile bases not level / height offset wrong")
	# v1.20: no turn arrow in game view (halo marks current).
	_update_game_arrow()
	if _game_arrow.visible:
		failures.append("v1.20 game arrow should be hidden")
	# Fan rows: 8->1, 14->2, 20->3, targets carry their row.
	if _fan_rows(8) != 1 or _fan_rows(14) != 2 or _fan_rows(20) != 3:
		failures.append("v1.11 fan row counts wrong")
	for spec_n in [14, 20]:
		setup_peek_game.call()
		var hand_n: Array = []
		for i in spec_n:
			hand_n.append(EKCard.new(1300 + i, EKCard.SKIP, 0))
		engine.state.player_by_id(0).hand = hand_n
		_hand_order[0] = []
		for c in hand_n:
			_hand_order[0].append(c.id)
		_sig_hand = ""
		_refresh()
		await get_tree().process_frame
		var rows_seen := {}
		for c in hand_n:
			rows_seen[int(_fan_targets[c.id].get("row", -1))] = true
		if rows_seen.size() != _fan_rows(spec_n):
			failures.append("v1.11 %d-card hand rows %s"
				% [spec_n, str(rows_seen.keys())])
	# Draw flight: starts at release point below deck, ends in hand.
	setup_peek_game.call()
	await get_tree().process_frame
	await get_tree().process_frame
	_last_draw_anim = {}
	var deck_c2 := _deck_global_rect().get_center()
	_deck_press(deck_c2)
	_deck_motion(deck_c2 + Vector2(0, DRAW_PULL_THRESHOLD + 60.0))
	_deck_release(deck_c2 + Vector2(0, DRAW_PULL_THRESHOLD + 60.0))
	if _pull_card == null:
		failures.append("v1.11 pulled card vanished on release")
	await get_tree().create_timer(0.25).timeout
	if _last_draw_anim.is_empty():
		failures.append("v1.11 draw flight not recorded")
	else:
		var from_p: Vector2 = _last_draw_anim["from"]
		var to_p: Vector2 = _last_draw_anim["to"]
		if from_p.y < _deck_global_rect().position.y + 80.0:
			failures.append("v1.11 draw flight restarted at deck: %s"
				% from_p)
		if not _hand_box.get_global_rect().grow(60.0).has_point(to_p):
			failures.append("v1.11 draw flight does not end in hand: %s"
				% to_p)
	# --- v1.12: smooth browse (stable slots + continuous focus +
	# hysteresis) at 8/14/20 cards, prev->current arrow, race guards.
	for spec_n2 in [8, 14, 20]:
		setup_peek_game.call()
		var hand_b: Array = []
		for i in spec_n2:
			hand_b.append(EKCard.new(1400 + i, EKCard.SKIP, 0))
		engine.state.player_by_id(0).hand = hand_b
		_hand_order[0] = []
		for c in hand_b:
			_hand_order[0].append(c.id)
		_sig_hand = ""
		_refresh()
		await get_tree().process_frame
		await get_tree().process_frame
		_peek_anchor_down()
		await get_tree().process_frame
		_layout_fan()
		var view_ids_before := {}
		for c in hand_b:
			view_ids_before[c.id] = (_hand_views[c.id] as Object).get_instance_id()
		var slot_centres: Array = []
		for c in hand_b:
			slot_centres.append(_hand_box.get_global_rect().position
				+ (_fan_slots[c.id]["centre"] as Vector2))
		var focus_seq: Array = []
		var browse_seq: Array = []
		# Realistic horizontal browse: slide left->right within each
		# row (a finger cannot teleport from a row's right end to the
		# next row's left end without crossing that row backwards).
		var counts_b := _fan_row_counts(spec_n2)
		var row_start_idx := 0
		for r in counts_b.size():
			var row_n := int(counts_b[r])
			_fan_press(slot_centres[row_start_idx],
				_card_in_hand(1400 + row_start_idx))
			browse_seq.append(_browse_id)
			for i in range(row_start_idx + 1, row_start_idx + row_n):
				var a: Vector2 = slot_centres[i - 1]
				var b: Vector2 = slot_centres[i]
				for step in range(1, 9):
					var pos: Vector2 = a.lerp(b, float(step) / 8.0)
					_fan_motion(pos + Vector2(0, 2.0 if step % 2 else -2.0),
						Vector2(300, 0))
					focus_seq.append(_browse_point_target)
					browse_seq.append(_browse_id)
				var settled_id := _browse_id
				for j in 6:
					_fan_motion(b + Vector2(6.0 if j % 2 else -6.0, 0),
						Vector2.ZERO)
					if _browse_id != settled_id:
						failures.append("v1.12 boundary jitter flipped browse spec=%d settled=%d now=%d b=%s box=%s" % [spec_n2, settled_id, _browse_id, str(b), str(_hand_box.size)])
					browse_seq.append(_browse_id)
			if String(_drag.get("state", "")) != "browse":
				failures.append("v1.12 %d-card horizontal drag picked up" % spec_n2)
			_fan_release(slot_centres[row_start_idx + row_n - 1])
			focus_seq.append(Vector2.INF) # row break: new gesture
			row_start_idx += row_n
		var track_ok := focus_seq.size() > 10
		for i in range(1, focus_seq.size()):
			if focus_seq[i] != Vector2.INF and focus_seq[i - 1] != Vector2.INF \
					and (focus_seq[i] as Vector2).distance_to(focus_seq[i - 1]) > 90.0:
				track_ok = false
		if not track_ok:
			failures.append("v1.12 %d-card browse focus jumped" % spec_n2)
		var seen_max := -1
		var oscillated := false
		for bid in browse_seq:
			var idx_b := int(bid) - 1400
			if idx_b < seen_max:
				oscillated = true
			seen_max = maxi(seen_max, idx_b)
		if oscillated:
			failures.append("v1.12 %d-card browse oscillated (flicker)" % spec_n2)
		if seen_max != spec_n2 - 1:
			failures.append("v1.12 %d-card browse did not reach last card" % spec_n2)
		for c in hand_b:
			if (_hand_views[c.id] as Object).get_instance_id() \
					!= view_ids_before[c.id]:
				failures.append("v1.12 hand views rebuilt during browse")
				break
		_peek_anchor_up()
	# Race guards: stale expiry/double-begin are idempotent no-ops.
	setup_peek_game.call()
	await get_tree().process_frame
	var discard_race: int = engine.state.discard_pile.size()
	_claim_pid = -1
	_claim_expired()
	_steal_pid = -1
	_defuse_expired(0)
	if engine.state.discard_pile.size() != discard_race:
		failures.append("v1.12 stale timer expiry changed state")
	# Drag cancelled atomically when a committed action lands mid-drag.
	_peek_anchor_down()
	await get_tree().process_frame
	_fan_press(_card_centre_global(990), _card_in_hand(990))
	_fan_motion(_card_centre_global(990) + Vector2(0, -60), Vector2(0, -300))
	if String(_drag.get("state", "")) != "picked":
		failures.append("v1.12 race setup pickup failed")
	apply_ui_action({"type": "play_card", "player_id": 0, "card_id": 990})
	if not _drag.is_empty():
		failures.append("v1.12 drag survived a committed action")
	# Viewer change mid-gesture cancels instead of playing blind.
	setup_peek_game.call()
	await get_tree().process_frame
	_peek_anchor_down()
	await get_tree().process_frame
	_fan_press(_card_centre_global(990), _card_in_hand(990))
	viewer_id = 1
	_fan_motion(_card_centre_global(990) + Vector2(40, 0), Vector2(300, 0))
	if not _drag.is_empty():
		failures.append("v1.12 drag survived viewer change")
	viewer_id = 0
	_peek_anchor_up()
	# Previous-player helper skips correctly in play order.
	engine.state.play_order = [0, 1, 2]
	engine.state.current_pos = 1
	if engine.state.previous_player_id() != 0 \
			or engine.state.next_player_id() != 2:
		failures.append("v1.12 previous/next player helper wrong")
	engine.state.current_pos = 0
	if engine.state.previous_player_id() != 2:
		failures.append("v1.12 previous player wrap wrong")

	# --- v1.13: single left-middle thumb zone, draw without thumb,
	# draw insert into visible hand, table-only menu with bots.
	setup_peek_game.call()
	await get_tree().process_frame
	await get_tree().process_frame
	var rects113 := _anchor_rects()
	if rects113.size() != 1:
		failures.append("v1.13 thumb zone is not single: %d" % rects113.size())
	else:
		var zr: Rect2 = rects113[0]
		var vps := get_viewport_rect().size
		if zr.position.x != 0.0 or zr.end.x > vps.x * 0.2:
			failures.append("v1.13 thumb zone not on left edge: %s" % zr)
		if absf(zr.get_center().y - vps.y * 0.5) > vps.y * 0.03:
			failures.append("v1.13 thumb zone not vertically centred: %s" % zr)
	_refresh()
	if _anchor_right != null and _anchor_right.visible:
		failures.append("v1.13 right thumb zone still visible")
	if not _anchor_left.visible:
		failures.append("v1.13 left thumb zone not visible")
	# Right edge no longer opens the hand.
	var right_pos := Vector2(get_viewport_rect().size.x - 30.0,
		get_viewport_rect().size.y * 0.5)
	touch.call(3, right_pos, true)
	if _peek_open:
		failures.append("v1.13 right edge still opens peek")
	touch.call(3, right_pos, false)
	# Draw WITHOUT thumb: first finger pulls the deck, hand closed.
	if _peek_open or _hand_box.visible:
		failures.append("v1.13 hand open before no-thumb draw test")
	var pile113: int = engine.state.draw_pile.size()
	var deck113 := _deck_global_rect().get_center()
	touch.call(0, deck113, true)
	# Emulated first touch drives mouse path: simulate that too.
	var mb113 := InputEventMouseButton.new()
	mb113.button_index = MOUSE_BUTTON_LEFT
	mb113.pressed = true
	mb113.global_position = deck113
	_input(mb113)
	if _deck_pull.is_empty():
		failures.append("v1.13 deck press without thumb ignored")
	var mm113 := InputEventMouseMotion.new()
	mm113.global_position = deck113 + Vector2(0, DRAW_PULL_THRESHOLD + 50.0)
	_input(mm113)
	var mb113u := InputEventMouseButton.new()
	mb113u.button_index = MOUSE_BUTTON_LEFT
	mb113u.pressed = false
	mb113u.global_position = deck113 + Vector2(0, DRAW_PULL_THRESHOLD + 50.0)
	_input(mb113u)
	touch.call(0, deck113 + Vector2(0, DRAW_PULL_THRESHOLD + 50.0), false)
	await get_tree().create_timer(0.25).timeout
	if engine.state.draw_pile.size() != pile113 - 1:
		failures.append("v1.13 draw without thumb did not draw")
	if bool(_last_draw_anim.get("hand_open", true)):
		failures.append("v1.13 hidden-hand draw claimed hand open")
	# Draw WITH thumb held: hand stays visible, card inserts into it.
	setup_peek_game.call()
	await get_tree().process_frame
	await get_tree().process_frame
	touch.call(0, anchor_pos, true)
	_refresh()
	if not _peek_open or not _hand_box.visible:
		failures.append("v1.13 thumb hold did not open hand")
	var hand_before113: int = engine.state.player_by_id(0).hand_size()
	engine.state.draw_pile.push_front(EKCard.new(1501, EKCard.SKIP, 0))
	apply_ui_action({"type": "draw_card", "player_id": 0})
	if not _peek_open:
		failures.append("v1.13 draw closed the peek hand")
	if not _hand_box.visible:
		failures.append("v1.13 hand disappeared during draw insert")
	if not bool(_last_draw_anim.get("hand_open", false)):
		failures.append("v1.13 open-hand draw not recorded open")
	if int(_last_draw_anim.get("card_id", -1)) != 1501:
		failures.append("v1.13 draw insert card wrong")
	var to113: Vector2 = _last_draw_anim.get("to", Vector2.INF)
	# Fan slot may sit above the hand box (card taller than box);
	# it must still land in the fan band, horizontally inside.
	var hand_r113 := _hand_box.get_global_rect()
	if to113.x < hand_r113.position.x - 40.0 \
			or to113.x > hand_r113.end.x \
			or to113.y < hand_r113.position.y - 80.0 \
			or to113.y > hand_r113.end.y:
		failures.append("v1.13 insert does not end in fan slot: %s hand %s vp %s" % [to113, _hand_box.get_global_rect(), get_viewport_rect().size])
	await get_tree().create_timer(0.3).timeout
	if engine.state.player_by_id(0).hand_size() != hand_before113 + 1:
		failures.append("v1.13 drawn card not in hand after insert")
	if _draw_insert_cid != -1:
		failures.append("v1.13 insert guard stuck")
	touch.call(0, anchor_pos, false)
	# Menu: no mode selector, bots selectable, seating keeps kinds.
	_show_menu()
	await get_tree().process_frame
	if not _menu_panel.visible:
		failures.append("v1.13 menu not shown")
	_count_option.selected = 2 # 4 players
	_slot_kinds = [0, 3, 1, 0, 2]
	_rebuild_slots()
	await get_tree().process_frame
	for row in _slots_box.get_children():
		var kind_btn := row.get_child(2) as OptionButton # v1.18 avatar first
		if kind_btn == null or kind_btn.disabled:
			failures.append("v1.13 seat kind selector disabled in menu")
	_start_from_menu()
	await get_tree().process_frame
	if not _seating_panel.visible:
		failures.append("v1.13 menu start did not go to seating")
	if String(configs[1].get("kind", "")) != "ai" \
			or String(configs[1].get("difficulty", "")) != "hard" \
			or String(configs[2].get("difficulty", "")) != "easy" \
			or String(configs[0].get("kind", "")) != "human":
		failures.append("v1.13 table seating lost bot selection: %s"
			% str(configs))
	_seating_panel.visible = false
	# v1.18 avatar selection + touch scroll (help/menu).
	_show_menu()
	await get_tree().process_frame
	await get_tree().process_frame
	var av_before := _slot_avatars[0]
	var row0 := _slots_box.get_child(0) as HBoxContainer
	var av_btn := row0.get_child(0) as Button
	if av_btn == null or av_btn.custom_minimum_size.y < 64.0:
		failures.append("v1.18 avatar picker missing/small")
	else:
		var tap_down := InputEventMouseButton.new()
		tap_down.button_index = MOUSE_BUTTON_LEFT
		tap_down.pressed = true
		tap_down.position = Vector2(40, 40)
		_on_slot_avatar_input(tap_down, 0)
		var tap_up := InputEventMouseButton.new()
		tap_up.button_index = MOUSE_BUTTON_LEFT
		tap_up.pressed = false
		tap_up.position = Vector2(40, 40)
		_on_slot_avatar_input(tap_up, 0)
		if _slot_avatars[0] != (av_before + 1) % EKCatAvatar.AVATAR_COUNT:
			failures.append("v1.18 avatar tap did not cycle")
		if int(_menu_configs()[0].get("avatar", -1)) != _slot_avatars[0]:
			failures.append("v1.18 avatar not in configs")
	_menu_panel.scroll_vertical = 100000 # help text at the bottom
	await get_tree().process_frame
	var help_pos := Vector2(360, 640)
	var hit_h := _hit_control(help_pos)
	if not (hit_h.get("control") is ScrollContainer):
		# help may be below fold; any menu surface must resolve to scroll
		hit_h = _hit_control(Vector2(360, 640))
	if hit_h.get("control") is ScrollContainer:
		var scroll_before: int = _menu_panel.scroll_vertical
		_start_touch_gesture(7, Vector2(360, 640), hit_h["control"])
		_manual_motion(7, Vector2(360, 780), Vector2(0, 140))
		if _menu_panel.scroll_vertical >= scroll_before:
			failures.append("v1.18 touch drag did not scroll menu/help")
		_manual_release(7, Vector2(360, 780), false)
	else:
		failures.append("v1.18 menu surface not touch-scrollable: %s" % str(hit_h))

	# --- v1.9 table stage: bar-only pending, coloured circles,
	# 4s claim (real + bluff). Favor give: v1.27 no timer (below).
	fast_mode = false # real 3s/4s/5s timers; actions below are instant
	start_game(_table_demo_configs(), 20261226, PENDING_WINDOW_MS,
		"table", [0, 1, 2, 3])
	engine.state.play_order = [0, 1, 2, 3]
	engine.state.current_pos = 0
	engine.state.player_by_id(1).hand.append(EKCard.new(960, EKCard.NOPE, 0))
	engine.state.player_by_id(0).hand.append(EKCard.new(961, EKCard.FAVOR, 0))
	apply_ui_action({"type": "play_card", "player_id": 0, "card_id": 961})
	await get_tree().process_frame
	if not engine.pending_open() or not _table_panel.visible:
		failures.append("v1.9 pending not on table stage")
	if _table_center_label.text != "" or _table_countdown_label.visible \
			or not _table_bar.visible:
		failures.append("v1.9 table pending must be bar only, no text")
	var circle_sb := (_profile_widgets[1]["nope"] as Button) \
		.get_theme_stylebox("normal") as StyleBoxFlat
	if circle_sb == null or circle_sb.corner_radius_top_left < 30:
		failures.append("v1.9 nope button is not a circle")
	press_nope_button(1)
	await get_tree().process_frame
	if _claim_pid != 1 or not _game_panel.visible or _hand_box.visible:
		failures.append("v1.9 claim did not open peek-gated private hand")
	_peek_anchor_down()
	await get_tree().process_frame
	if not _hand_box.visible:
		failures.append("v1.9 claim hand not visible with anchor held")
	_drag_up_play(_card_in_hand(960))
	await get_tree().process_frame
	if _claim_pid != -1 or not engine.pending_open() \
			or not bool(engine.state.pending.get("is_noped", false)):
		failures.append("v1.9 claim Nope drag did not nope the favor")
	if not _table_panel.visible:
		failures.append("v1.9 phone did not return to table after Nope")
	# Bluff claim by a player with no Nope: identical claim, but
	# v1.25 expiry RESUMES the window (no shielding); it then
	# resolves normally when the remaining window runs out.
	press_nope_button(2)
	if _claim_pid != 2:
		failures.append("v1.9 bluff claim did not start")
	_claim_expired()
	await get_tree().process_frame
	if not engine.pending_open():
		failures.append("v1.25 claim expiry force-resolved pending")
	press_nope_button(2)
	if _claim_pid >= 0:
		failures.append("v1.25 repeat claim on same window allowed")
	engine.advance_time(100000)
	_drain_events_to_log()
	_refresh()
	_drive()
	await get_tree().process_frame
	if engine.pending_open():
		failures.append("v1.25 resumed window did not resolve")
	# Favor: fresh favor (the first was noped), resolve, choose
	# target -> v1.27: straight to target's private view, prompt
	# banner, NO timer bar, game waits for their choice.
	var favor_actor := engine.acting_player_id()
	engine.state.player_by_id(favor_actor).hand.append(
		EKCard.new(962, EKCard.FAVOR, 0))
	apply_ui_action({"type": "play_card", "player_id": favor_actor,
		"card_id": 962})
	engine.advance_time(100000)
	_drain_events_to_log()
	_refresh()
	_drive()
	await get_tree().process_frame
	favor_actor = engine.acting_player_id()
	var thief_size: int = engine.state.player_by_id(favor_actor).hand_size()
	apply_ui_action({"type": "choose_target", "player_id": favor_actor,
		"target_id": 1})
	await get_tree().process_frame
	if _steal_pid != 1 or table_public or not _game_panel.visible \
			or viewer_id != 1 or not _steal_opened:
		failures.append("v1.27 favor did not go to target private view")
	if _table_bar.visible or _stage_bar.visible:
		failures.append("v1.27 favor timer bar still shown")
	if not _give_banner.visible or not ("لطف" in _give_label.text) \
			or not ("انتخاب کن" in _give_label.text):
		failures.append("v1.27 favor prompt banner missing: "
			+ _give_label.text)
	if _hand_box.visible:
		failures.append("v1.27 favor hand must stay hidden until thumb")
	# No timer: waiting (even fast-forwarded) changes nothing.
	var favor_hand_before: int = engine.state.player_by_id(1).hand_size()
	for wait127 in 30:
		_process(1.0)
	await get_tree().process_frame
	if engine.state.stage != EKGameState.STAGE_CHOOSE_CARD_TO_GIVE \
			or engine.state.player_by_id(1).hand_size() \
				!= favor_hand_before or _steal_pid != 1:
		failures.append("v1.27 favor auto-gave a card without choice")
	_peek_anchor_down()
	await get_tree().process_frame
	var give_id := int(_ordered_hand(1, engine.view_for(1)["players"][1]
		.get("hand", []))[0]["id"])
	_drag_up_play(_card_in_hand(give_id))
	await get_tree().process_frame
	if _steal_pid != -1 or engine.state.player_by_id(favor_actor) \
			.hand_size() != thief_size + 1:
		failures.append("v1.27 favor give did not transfer chosen card")
	if engine.acting_player_id() != favor_actor \
			or engine.state.current_player_id() != favor_actor:
		failures.append("v1.27 favor did not return turn to requester")
	if int(_last_transfer.get("from", -1)) != 1 \
			or int(_last_transfer.get("to", -1)) != favor_actor \
			or not bool(_last_transfer.get("face_down", false)):
		failures.append("v1.27 favor transfer animation missing/leaky")
	fast_mode = true
	# --- v1.14: single arrow, no guide panel, swapped piles,
	# higher browse lift, no repetitive chance text.
	setup_peek_game.call()
	await get_tree().process_frame
	await get_tree().process_frame
	_refresh()
	if _peek_prompt.visible:
		failures.append("v1.14 big guide panel still shown")
	if _suspense_label.visible or _suspense_label.text != "":
		failures.append("v1.14 repetitive suspense text still shown")
	var deck_r114 := _deck_global_rect()
	var disc_r114 := _discard_global_rect()
	if deck_r114.get_center().x >= disc_r114.get_center().x:
		failures.append("v1.14 piles not swapped (deck must be left)")
	_return_to_table()
	await get_tree().process_frame
	if _game_arrow.visible:
		failures.append("v1.14 duplicate game arrow over table")
	if not _table_arrow.visible:
		failures.append("v1.14 table arrow missing")
	# Browse lift: focused card rises well above its slot.
	setup_peek_game.call()
	await get_tree().process_frame
	await get_tree().process_frame
	touch.call(0, anchor_pos, true)
	_refresh()
	for cid in _fan_targets.keys():
		var cv114 = _hand_views.get(cid)
		if cv114 != null and is_instance_valid(cv114):
			cv114.position = _fan_targets[cid]["pos"]
	var first114 := int(_ordered_hand(0, engine.view_for(0)["players"][0].get("hand", []))[0]["id"])
	touch.call(1, _card_centre_global(first114), true)
	tdrag.call(1, _card_centre_global(first114) + Vector2(30, 0))
	_layout_fan()
	if _browse_id >= 0 and _fan_targets.has(_browse_id) and _fan_slots.has(_browse_id):
		var slot_y114: float = (_fan_slots[_browse_id]["centre"] as Vector2).y - _fan_card_size().y * 0.5
		var lift114: float = slot_y114 - (_fan_targets[_browse_id]["pos"] as Vector2).y
		if lift114 < 100.0:
			failures.append("v1.14 browse lift too low: %f" % lift114)
	else:
		failures.append("v1.14 browse did not focus a card")
	touch.call(1, _card_centre_global(first114) + Vector2(30, 0), false)
	touch.call(0, anchor_pos, false)
	# --- v1.15: minimal path connects ALL seats, centre piles +
	# ring gauge in seating, defuse drops on discard only.
	_show_seating([
		{"kind": "human", "difficulty": "", "name": "الف"},
		{"kind": "human", "difficulty": "", "name": "ب"},
		{"kind": "ai", "difficulty": "medium", "name": "ج"},
		{"kind": "ai", "difficulty": "hard", "name": "د"},
	])
	await get_tree().process_frame
	await get_tree().process_frame
	if _seating_arrow == null or _seating_arrow.path_points.size() != 4:
		failures.append("v1.15 seating path does not connect all seats")
	if _seating_piles == null or not _seating_piles.visible \
			or _seating_piles.get_node_or_null("deck") == null \
			or _seating_piles.get_node_or_null("discard") == null \
			or _seating_piles.get_node_or_null("gauge") == null:
		failures.append("v1.15 seating centre piles/gauge missing")
	_seating_panel.visible = false
	# Table path + piles.
	setup_peek_game.call()
	await get_tree().process_frame
	_return_to_table()
	await get_tree().process_frame
	await get_tree().process_frame
	if _table_arrow == null or _table_arrow.path_points.size() \
			!= configs.size():
		failures.append("v1.15 table path does not connect all players")
	if _table_piles == null or not _table_piles.is_visible_in_tree():
		failures.append("v1.15 table centre piles missing")
	# Defuse: release over centre play-zone must NOT defuse;
	# release on discard must.
	setup_peek_game.call()
	await get_tree().process_frame
	await get_tree().process_frame
	engine.state.draw_pile.push_front(
		EKCard.new(1950, EKCard.EXPLODING_KITTEN, 0))
	apply_ui_action({"type": "draw_card", "player_id": 0})
	await get_tree().process_frame
	_kitten_token += 1
	_kitten_reveal = {}
	_kitten_overlay.visible = false
	_defuse_phase = ""
	_start_defuse_timer(0)
	_refresh()
	await get_tree().process_frame
	await get_tree().process_frame
	var defuse_card := {}
	for c in _ordered_hand(0, engine.view_for(0)["players"][0].get("hand", [])):
		if String(c["name"]) == "defuse":
			defuse_card = c
	if defuse_card.is_empty():
		failures.append("v1.15 no defuse card for drop test")
	else:
		var off_discard := Vector2(150, _play_zone_rect().get_center().y)
		_drag = {"state": "picked", "card": defuse_card,
			"card_id": int(defuse_card["id"]), "moved": true,
			"insert_idx": 0, "last": off_discard}
		_fan_release(off_discard)
		if _defuse_phase != "timing":
			failures.append("v1.15 defuse accepted off-discard drop")
		_drag = {"state": "picked", "card": defuse_card,
			"card_id": int(defuse_card["id"]), "moved": true,
			"insert_idx": 0, "last": _discard_global_rect().get_center()}
		_fan_release(_discard_global_rect().get_center())
		if _defuse_phase != "position":
			failures.append("v1.15 defuse drop on discard failed")
	fast_mode = true
	# --- v1.19 fixed rim arrows; v1.31 five approved characters.
	if EKCatAvatar.AVATAR_COUNT != 5:
		failures.append("v1.31 avatar count not 5")
	# Phase 3: all five approved characters load at lobby/seat/
	# portrait resolutions; no intro strip in lobby (slot avatars
	# only), seat identity + winner portrait use the same mapping.
	for ci3 in EKCharacters.COUNT:
		if EKCharacters.avatar_texture(ci3, 76.0) == null \
				or EKCharacters.avatar_texture(ci3, 112.0) == null \
				or EKCharacters.portrait_texture(ci3) == null:
			failures.append("phase3 character texture missing %d" % ci3)
	_show_menu()
	_count_option.selected = 3 # 5 players
	_rebuild_slots()
	await get_tree().process_frame
	if _slot_avatar_views.size() != 5:
		failures.append("phase3 lobby slot avatars != 5")
	for ci3 in EKCharacters.COUNT:
		_pick_avatar(ci3, ci3, false)
		if (_slot_avatar_views[ci3] as EKCatAvatar).character != ci3:
			failures.append("phase3 lobby character mismatch %d" % ci3)
	var menu_avatar_nodes := 0
	var stack3: Array = [_menu_panel]
	while not stack3.is_empty():
		var node3: Node = stack3.pop_back()
		if node3 is EKCatAvatar:
			menu_avatar_nodes += 1
		for child3 in node3.get_children():
			stack3.append(child3)
	if menu_avatar_nodes != 5:
		failures.append("phase3 lobby intro strip present nodes=%d" % menu_avatar_nodes)
	for count3 in range(2, 6):
		var cfgs3: Array = []
		for seat3 in count3:
			cfgs3.append({"kind": "human" if seat3 % 2 == 0 else "ai",
				"difficulty": "" if seat3 % 2 == 0 else "medium",
				"name": "بازیکن %d" % (seat3 + 1), "avatar": seat3})
		_show_seating(cfgs3)
		await get_tree().process_frame
		var seat_chars3: Array = []
		var highlighted3 := 0
		for node3 in _seating_panel.get_children():
			if node3.has_meta("avatar"):
				var sav3: EKCatAvatar = node3.get_meta("avatar")
				seat_chars3.append(sav3.character)
				if sav3.highlighted:
					highlighted3 += 1
		if seat_chars3.size() != count3:
			failures.append("phase3 seat avatars count=%d want=%d" % [seat_chars3.size(), count3])
		for seat3 in count3:
			if seat3 not in seat_chars3:
				failures.append("phase3 seat character missing count=%d seat=%d" % [count3, seat3])
	_seating_panel.visible = false
	start_game([
		{"kind": "human", "difficulty": "", "name": "الف", "avatar": 0},
		{"kind": "ai", "difficulty": "medium", "name": "ب", "avatar": 1},
		{"kind": "ai", "difficulty": "hard", "name": "ج", "avatar": 2},
		{"kind": "human", "difficulty": "", "name": "د", "avatar": 3},
		{"kind": "ai", "difficulty": "easy", "name": "ه", "avatar": 4},
	], 20261231, 400, "table", [0, 1, 2, 3, 4])
	await get_tree().process_frame
	for winner3 in EKCharacters.COUNT:
		engine.state.winner_id = winner3
		_build_result()
		var portrait_ok3 := false
		var rstack3: Array = [_result_box]
		while not rstack3.is_empty():
			var rnode3: Node = rstack3.pop_back()
			if rnode3 is TextureRect:
				var rtex3 := (rnode3 as TextureRect).texture
				if rtex3 != null and rtex3.resource_path == EKCharacters.portrait_path(winner3):
					portrait_ok3 = true
			for rchild3 in rnode3.get_children():
				rstack3.append(rchild3)
		if not portrait_ok3:
			failures.append("phase3 winner portrait mismatch %d" % winner3)
	var fixed_a := EKTurnArrow.fixed_arrow_positions(Vector2(720, 1280))
	var fixed_b := EKTurnArrow.fixed_arrow_positions(Vector2(720, 1280))
	if fixed_a.size() != EKTurnArrow.FIXED_ARROW_COUNT or fixed_a != fixed_b:
		failures.append("v1.19 fixed arrow positions unstable")
	var min_gap := 99999.0
	for i in fixed_a.size():
		for j in range(i + 1, fixed_a.size()):
			min_gap = minf(min_gap, fixed_a[i].distance_to(fixed_a[j]))
	if min_gap < 120.0:
		failures.append("v1.19 fixed arrows overlap/too close: %f" % min_gap)
	# Seat movement must not move fixed arrows: positions depend
	# only on viewport, verified above; blink travels sequentially.
	var probe := EKTurnArrow.new()
	add_child(probe)
	probe.set_path([Vector2(360, 120), Vector2(360, 1160)], 0, 1)
	probe._phase = 0.0
	var blink0 := probe.blink_brightness(0)
	var blink_far := probe.blink_brightness(4)
	if blink0 <= blink_far:
		failures.append("v1.19 blink pulse not sequential")
	probe.queue_free()
	# --- v1.20 halo turn, unified hot dynamite gauge, avatar picker.
	var gauge_probe := EKKittenGauge.new(Vector2(176, 214))
	add_child(gauge_probe)
	gauge_probe.set_percent(8, "٪۸")
	var heat_low := gauge_probe.heat_level()
	var sparks_low := gauge_probe.spark_count()
	if gauge_probe.risk_state() != "low" \
			or gauge_probe.vibration_amplitude() != 0.0 \
			or gauge_probe.smoke_count() != 0:
		failures.append("risk low state wrong at 8%")
	gauge_probe.set_percent(65, "٪۶۵")
	if gauge_probe.heat_level() <= heat_low or gauge_probe.spark_count() <= sparks_low:
		failures.append("v1.20 dynamite does not get hotter/sparkier")
	if gauge_probe.risk_state() != "high" or gauge_probe.smoke_count() <= 0 \
			or gauge_probe.vibration_amplitude() <= 0.7:
		failures.append("risk high state wrong at 65%")
	# Exact threshold boundaries: 19 low, 20/49 medium, 50 high.
	for spec_risk in [[19, "low"], [20, "medium"], [49, "medium"], [50, "high"]]:
		gauge_probe.set_percent(int(spec_risk[0]), "")
		if gauge_probe.risk_state() != String(spec_risk[1]):
			failures.append("risk boundary wrong at %d%%" % int(spec_risk[0]))
	gauge_probe.set_percent(35, "٪۳۵")
	if gauge_probe.risk_state() != "medium" \
			or gauge_probe.vibration_amplitude() <= 0.0 \
			or gauge_probe.vibration_amplitude() >= 1.9 \
			or gauge_probe.smoke_count() != 0:
		failures.append("risk medium state wrong at 35%")
	# Countdown ring is separate: setting it never moves percent.
	gauge_probe.set_countdown_fraction(0.5)
	if gauge_probe.percent != 35 or gauge_probe.countdown_fraction != 0.5:
		failures.append("countdown ring leaked into percent")
	gauge_probe.set_countdown_fraction(-1.0)
	# Probability exactness: displayed percent is always
	# round(100 * kittens in draw pile / draw pile size).
	if engine != null:
		var saved_draw: Array = engine.state.draw_pile.duplicate()
		var rig_draw: Array = []
		for i in 7:
			rig_draw.append(EKCard.new(6100 + i,
				EKCard.EXPLODING_KITTEN if i < 3 else EKCard.SKIP, 0))
		engine.state.draw_pile = rig_draw
		var chance_rig := _kitten_chance()
		if int(chance_rig["kittens"]) != 3 or int(chance_rig["deck"]) != 7 \
				or int(chance_rig["percent"]) != 43:
			failures.append("kitten chance not exact 3/7: %s" % str(chance_rig))
		engine.state.draw_pile = []
		if int(_kitten_chance()["percent"]) != 0:
			failures.append("kitten chance empty pile not 0")
		engine.state.draw_pile = saved_draw
	gauge_probe.queue_free()
	_show_menu()
	await get_tree().process_frame
	_open_avatar_picker(0)
	await get_tree().process_frame
	if not _avatar_picker_overlay.visible:
		failures.append("v1.20 avatar picker did not open")
	_pick_avatar(0, 3)
	if _slot_avatars[0] != 3 or _avatar_picker_overlay.visible:
		failures.append("v1.20 avatar pick failed")
	if int(_menu_configs()[0].get("avatar", -1)) != 3:
		failures.append("v1.20 picked avatar not in configs")
	setup_peek_game.call()
	await get_tree().process_frame
	await get_tree().process_frame
	_refresh()
	await get_tree().process_frame
	if _game_arrow != null and _game_arrow.visible:
		failures.append("v1.20 turn arrow visible in game view")
	# Phase 3 cleanup: no duplicate avatar in top game header;
	# identity lives in seat/profile cards only. Header keeps
	# nameplate + count, current name stays gold.
	var header_avatar := false
	var header_gold_name := false
	for w in _player_widgets:
		if w.has("avatar"):
			header_avatar = true
		var nl: Label = w["name_label"]
		if nl.get_theme_color("font_color") == Color(1.0, 0.82, 0.30):
			header_gold_name = true
	# v1.34 supersedes phase3: profile avatars in the header are
	# intentional (profiles were too small); gold name still marks turn.
	if not header_avatar:
		failures.append("v1.34 header profile avatar missing")
	if not header_gold_name:
		failures.append("phase3 current-player gold name missing")
	# Visual upgrade: emblem cards for all types, English-only
	# printed text, five SEPARATE special-cat species artworks
	# (no character chips; Fuse/Luna/Miso/Bramble/Zora are avatars
	# only), card back preserved, no Persian on any card face.
	for cname4 in ["exploding_kitten", "defuse", "attack", "skip",
			"favor", "shuffle", "see_the_future", "cat_card", "nope"]:
		if EKCardCatalog.texture_for({"name": cname4, "variant": 0}) == null:
			failures.append("card texture missing " + cname4)
		var den4 := String(EKCardCatalog.info(cname4).get("desc_en", ""))
		if den4 == "":
			failures.append("desc_en missing " + cname4)
		for ch4 in den4:
			if ch4.unicode_at(0) >= 0x600 and ch4.unicode_at(0) <= 0x6FF:
				failures.append("Persian in card text " + cname4)
	if EKCardCatalog.back_texture() == null:
		failures.append("card back missing")
	var species4 := ["BEARD CAT", "CATTERMELON", "HAIRY POTATO CAT",
		"RAINBOW-RALPHING CAT", "TACOCAT"]
	var species_tex4 := {}
	for v4 in 5:
		var en4 := EKCardCatalog.variant_en(
			{"name": "cat_card", "variant": v4})
		if en4 != species4[v4]:
			failures.append("cat species name wrong %d: %s" % [v4, en4])
		var tex4 := EKCardCatalog.texture_for(
			{"name": "cat_card", "variant": v4})
		if tex4 == null or species_tex4.has(tex4):
			failures.append("cat species artwork not separate %d" % v4)
		species_tex4[tex4] = true
		if EKCardCatalog.fa_name({"name": "cat_card", "variant": v4}) \
				in EKCharacters.NAMES_FA:
			failures.append("avatar name leaked onto cat card %d" % v4)
	var probe_card4 := EKCardView.new(
		{"name": "cat_card", "variant": 2}, false, Vector2(208, 291))
	add_child(probe_card4)
	if probe_card4.get("_chip") != null:
		failures.append("character chip still drawn on cat card")
	probe_card4.queue_free()
	var probe_back4 := EKCardView.new({}, true, Vector2(214, 300))
	add_child(probe_back4)
	if probe_back4.get("_chip") != null:
		failures.append("chip leaked onto card back")
	probe_back4.queue_free()
	var game_gauge: EKKittenGauge = _pile_widgets.get("gauge")
	if game_gauge == null or game_gauge.get("connector_to") != null:
		failures.append("v1.38 dotted gauge connector still present")
	elif game_gauge.get_global_rect().intersects(
			(_pile_widgets["draw_view"] as Control).get_global_rect()):
		failures.append("v1.20 gauge overlaps draw deck")
	# --- v1.21 no seat rectangles, no-defuse timer, visible heat.
	gauge_probe = EKKittenGauge.new(Vector2(176, 214))
	add_child(gauge_probe)
	gauge_probe.set_percent(27, "٪۲۷")
	if gauge_probe.risk_state() != "medium" or gauge_probe.spark_count() < 8:
		failures.append("risk medium not visible at 27%: heat=%f sparks=%d"
			% [gauge_probe.heat_level(), gauge_probe.spark_count()])
	gauge_probe.set_percent(80, "٪۸۰")
	if gauge_probe.risk_state() != "high" or gauge_probe.heat_level() < 0.9:
		failures.append("risk high not red-hot at 80%")
	gauge_probe.queue_free()
	start_game([
		{"kind": "human", "difficulty": "", "name": "الف"},
		{"kind": "human", "difficulty": "", "name": "ب"},
		{"kind": "ai", "difficulty": "medium", "name": "ربات"},
	], 20261230, 400)
	await get_tree().process_frame
	engine.state.play_order = [0, 1, 2]
	engine.state.current_pos = 0
	_cover_mode = ""
	_enter_private_view(0)
	engine.state.player_by_id(0).hand = [EKCard.new(985, EKCard.SKIP, 0)]
	_hand_order[0] = [985]
	engine.state.draw_pile.push_front(
		EKCard.new(986, EKCard.EXPLODING_KITTEN, 0))
	apply_ui_action({"type": "draw_card", "player_id": 0})
	if engine.state.stage != EKGameState.STAGE_DEFUSE \
			or not engine.state.player_by_id(0).is_alive \
			or _defuse_phase != "ready" or not _defuse_target.visible:
		failures.append("v1.39 no-defuse kitten did not start ready/full timer")
	if bool(engine.state.stage_data.get("has_defuse", true)):
		failures.append("v1.21 has_defuse flag wrong")
	_kitten_token += 1
	_kitten_reveal = {}
	_kitten_overlay.visible = false
	_start_defuse_timer(0)
	_defuse_time_left = 0.01
	await get_tree().create_timer(0.25).timeout
	if engine.state.player_by_id(0).is_alive:
		failures.append("v1.21 no-defuse timer expiry did not explode")
	_finish_explosion_summary()
	# Table seat panels: no border in any state (next/steal/current).
	_steal_pid = 1
	_rebuild_table()
	_table_panel.visible = true
	_refresh_table()
	for pid in _profile_widgets.keys():
		var psb := (_profile_widgets[pid]["panel"] as PanelContainer) \
			.get_theme_stylebox("panel") as StyleBoxFlat
		if psb.border_width_left > 0 or psb.border_width_top > 0 \
				or psb.border_width_right > 0 or psb.border_width_bottom > 0:
			failures.append("v1.21 seat rectangle border still present pid=%d" % pid)
	_steal_pid = -1
	_table_panel.visible = false
	# --- v1.22 public target windows, pile/gauge depth, fan focus.
	# Steal target: visible with NO thumb, hand forced hidden.
	var setup_target_game := func(hand122: Array) -> void:
		start_game([
			{"kind": "human", "difficulty": "", "name": "الف"},
			{"kind": "human", "difficulty": "", "name": "ب"},
			{"kind": "ai", "difficulty": "medium", "name": "ربات"},
		], 20261231, 400)
		engine.state.play_order = [0, 1, 2]
		engine.state.current_pos = 0
		_cover_mode = ""
		_enter_private_view(0)
		engine.state.player_by_id(0).hand = hand122
		_hand_order[0] = []
		for c in hand122:
			_hand_order[0].append(c.id)
		_sig_hand = ""
		_sig_piles = ""
		_refresh()
	setup_target_game.call([
		EKCard.new(1701, EKCard.CAT_CARD, 1),
		EKCard.new(1702, EKCard.CAT_CARD, 1),
		EKCard.new(1703, EKCard.DEFUSE, 0)])
	await get_tree().process_frame
	await get_tree().process_frame
	apply_ui_action({"type": "play_cat_pair", "player_id": 0,
		"card_id": 1701, "second_card_id": 1702})
	engine.advance_time(100000)
	_drain_events_to_log()
	_refresh()
	_drive()
	await get_tree().process_frame
	if engine.state.stage != EKGameState.STAGE_CHOOSE_STEAL_TARGET:
		failures.append("v1.22 steal target stage not reached: %s"
			% engine.state.stage)
	if _peek_open or not _target_overlay.visible:
		failures.append("v1.22 steal target not visible without thumb")
	if _hand_box.visible or _hand_title.visible:
		failures.append("v1.22 hand visible under steal target window")
	for cid in _hand_views.keys():
		if (_hand_views[cid] as Control).visible:
			failures.append("v1.22 hand card leaked under steal target")
			break
	var target_text122 := ""
	for ch in _target_box.get_children():
		if ch is Label:
			target_text122 += (ch as Label).text
	if not ("بدزدی" in target_text122):
		failures.append("v1.22 steal target title wrong: " + target_text122)
	_update_peek_nodes()
	if _anchor_left.visible:
		failures.append("v1.22 thumb zone shown during public target")
	_peek_anchor_down() # thumb must NOT open the hand here
	_refresh()
	if _peek_open or _hand_box.visible or not _target_overlay.visible:
		failures.append("v1.22 thumb opened hand over target window")
	apply_ui_action({"type": "choose_target", "player_id": 0,
		"target_id": 1})
	await get_tree().process_frame
	if _target_overlay.visible:
		failures.append("v1.22 steal target window stuck after choice")
	if int(_last_transfer.get("from", -1)) != 1 \
			or int(_last_transfer.get("to", -1)) != 0 \
			or not bool(_last_transfer.get("face_down", false)):
		failures.append("v1.27 steal transfer animation missing/leaky")
	# Favor target: same public, thumb-free, hand-hidden behaviour.
	setup_target_game.call([
		EKCard.new(1711, EKCard.FAVOR, 0),
		EKCard.new(1712, EKCard.DEFUSE, 0),
		EKCard.new(1713, EKCard.SKIP, 0)])
	await get_tree().process_frame
	await get_tree().process_frame
	apply_ui_action({"type": "play_card", "player_id": 0,
		"card_id": 1711})
	engine.advance_time(100000)
	_drain_events_to_log()
	_refresh()
	_drive()
	await get_tree().process_frame
	if engine.state.stage != EKGameState.STAGE_CHOOSE_FAVOR_TARGET \
			or _peek_open or not _target_overlay.visible \
			or _hand_box.visible:
		failures.append("v1.22 favor target not public/thumb-free/hand-hidden")
	target_text122 = ""
	for ch in _target_box.get_children():
		if ch is Label:
			target_text122 += (ch as Label).text
	if not ("لطف" in target_text122):
		failures.append("v1.22 favor target title wrong: " + target_text122)
	apply_ui_action({"type": "choose_target", "player_id": 0,
		"target_id": 1})
	await get_tree().process_frame
	if _target_overlay.visible or _steal_pid != 1 \
			or viewer_id != 1 or table_public \
			or not _give_banner.visible or _hand_box.visible:
		failures.append("v1.27 favor choice did not start private give")
	_steal_pid = -1
	_steal_opened = false
	# See the Future stays PRIVATE: hidden without thumb, thumb opens.
	setup_target_game.call([
		EKCard.new(1721, EKCard.SEE_THE_FUTURE, 0),
		EKCard.new(1722, EKCard.DEFUSE, 0),
		EKCard.new(1723, EKCard.SKIP, 0)])
	await get_tree().process_frame
	await get_tree().process_frame
	apply_ui_action({"type": "play_card", "player_id": 0,
		"card_id": 1721})
	engine.advance_time(100000)
	_drain_events_to_log()
	_refresh()
	_drive()
	await get_tree().process_frame
	if engine.state.stage != EKGameState.STAGE_VIEWING_FUTURE \
			or _future_overlay.visible or _hand_box.visible:
		failures.append("v1.22 future leaked without thumb")
	_peek_anchor_down()
	_refresh()
	await get_tree().process_frame
	if not _peek_open or not _future_overlay.visible \
			or not _hand_box.visible:
		failures.append("v1.22 future did not open with thumb held")
	_peek_anchor_up()
	_refresh()
	if _future_overlay.visible or _hand_box.visible:
		failures.append("v1.22 future stayed open after thumb up")
	_peek_anchor_down()
	apply_ui_action({"type": "close_future", "player_id": 0})
	_peek_anchor_up()
	# Pile size + stack depth (game piles and table centre piles).
	setup_peek_game.call()
	engine.state.discard_pile.append(EKCard.new(1731, EKCard.SKIP, 0))
	engine.state.discard_pile.append(EKCard.new(1732, EKCard.ATTACK, 0))
	engine.state.discard_pile.append(EKCard.new(1733, EKCard.SHUFFLE, 0))
	engine.state.discard_pile.append(EKCard.new(1734, EKCard.NOPE, 0))
	_sig_piles = ""
	_refresh()
	await get_tree().process_frame
	await get_tree().process_frame
	if PILE_SIZE.x <= 196.0 or TABLE_PILE_SIZE.x <= 138.0 \
			or SEATING_PILE_SIZE.x <= 150.0:
		failures.append("v1.22 centre piles not enlarged")
	var draw122 := _pile_widgets["draw_view"] as EKPileView
	var disc122 := _pile_widgets["discard_view"] as EKPileView
	if draw122 == null or disc122 == null \
			or draw122.pile_count != engine.state.draw_pile.size() \
			or disc122.pile_count != 4 or disc122.top_card_id() != 1734 \
			or disc122.previous_ids() != [1731, 1732, 1733] \
			or draw122.height_px() <= disc122.height_px():
		failures.append("v1.29 pile view state wrong draw=%s disc=%s"
			% [str(draw122.pile_count) if draw122 else "null",
			str(disc122.pile_count) if disc122 else "null"])
	_return_to_table()
	await get_tree().process_frame
	await get_tree().process_frame
	var table_deck122 := _table_piles.get_node_or_null("deck") as EKPileView
	if table_deck122 == null \
			or table_deck122.pile_count != engine.state.draw_pile.size() \
			or table_deck122.rotation_degrees != 0.0 \
			or table_deck122.height_px() <= 0.0:
		failures.append("v1.29 table centre pile wrong")
	# Gauge depth layers present, heat behaviour unchanged.
	gauge_probe = EKKittenGauge.new(Vector2(176, 214))
	add_child(gauge_probe)
	if gauge_probe.depth_layers < 4:
		failures.append("v1.22 gauge depth layers missing")
	gauge_probe.set_percent(27, "٪۲۷")
	if gauge_probe.risk_state() != "medium" or gauge_probe.heat_level() < 0.4:
		failures.append("gauge risk behaviour changed at 27%")
	gauge_probe.queue_free()
	# Fan focus: press alone = no enlarge; horizontal scroll =
	# focused card larger/higher, neighbours part, no clipping.
	setup_peek_game.call()
	var hand122: Array = []
	for i in 8:
		hand122.append(EKCard.new(1741 + i, EKCard.SKIP, 0))
	engine.state.player_by_id(0).hand = hand122
	_hand_order[0] = []
	for c in hand122:
		_hand_order[0].append(c.id)
	_sig_hand = ""
	_refresh()
	await get_tree().process_frame
	await get_tree().process_frame
	_peek_anchor_down()
	await get_tree().process_frame
	_layout_fan()
	for cid in _fan_targets.keys():
		var cv122 = _hand_views.get(cid)
		if cv122 != null and is_instance_valid(cv122):
			cv122.position = _fan_targets[cid]["pos"]
			cv122.scale = Vector2.ONE
	_fan_press(_card_strip_global(1744), _card_in_hand(1744))
	_layout_fan()
	if _browse_scroll_active or _browse_strength > 0.01 \
			or (_fan_targets[1744]["scale"] as Vector2).x > 1.01:
		failures.append("v1.22 fan enlarged on press alone")
	_fan_motion(_card_strip_global(1745), Vector2(300, 0))
	_browse_point = _browse_point_target # settle focus for measure
	_layout_fan()
	var focus_id122 := _browse_id
	var focus_scale122: Vector2 = _fan_targets[focus_id122]["scale"]
	var focus_slot_y122: float = (_fan_slots[focus_id122]["centre"] \
		as Vector2).y - _fan_card_size().y * 0.5
	var focus_lift122: float = focus_slot_y122 \
		- (_fan_targets[focus_id122]["pos"] as Vector2).y
	if not _browse_scroll_active or focus_scale122.x < 1.12 \
			or _fan_card_size().y * focus_scale122.x < 330.0 \
			or focus_lift122 < 120.0:
		failures.append("v1.22 scroll focus not larger/higher: scale %s lift %f"
			% [focus_scale122, focus_lift122])
	var part122 := 0.0
	for nb in [focus_id122 - 1, focus_id122 + 1]:
		if _fan_targets.has(nb) and _fan_slots.has(nb):
			var slot_x122: float = (_fan_slots[nb]["centre"] as Vector2).x \
				- _fan_card_size().x * 0.5
			part122 = maxf(part122, absf(
				(_fan_targets[nb]["pos"] as Vector2).x - slot_x122))
	if part122 < 6.0:
		failures.append("v1.22 neighbours did not part: %f" % part122)
	var focus_pos122: Vector2 = _fan_targets[focus_id122]["pos"]
	if focus_pos122.x < -44.0 or focus_pos122.x \
			+ _fan_card_size().x * focus_scale122.x \
			> _hand_box.size.x + 44.0:
		failures.append("v1.22 focused card clipped sideways: %s" % focus_pos122)
	_fan_release(_card_strip_global(1745))
	_peek_anchor_up()
	# Large hand (14) scroll focus still prominent + inside width.
	setup_peek_game.call()
	var hand122b: Array = []
	for i in 14:
		hand122b.append(EKCard.new(1761 + i, EKCard.SKIP, 0))
	engine.state.player_by_id(0).hand = hand122b
	_hand_order[0] = []
	for c in hand122b:
		_hand_order[0].append(c.id)
	_sig_hand = ""
	_refresh()
	await get_tree().process_frame
	await get_tree().process_frame
	_peek_anchor_down()
	await get_tree().process_frame
	_layout_fan()
	for cid in _fan_targets.keys():
		var cv122b = _hand_views.get(cid)
		if cv122b != null and is_instance_valid(cv122b):
			cv122b.position = _fan_targets[cid]["pos"]
	_fan_press(_card_strip_global(1761), _card_in_hand(1761))
	_fan_motion(_card_strip_global(1767), Vector2(300, 0))
	_browse_point = _browse_point_target
	_layout_fan()
	var big_scale122: Vector2 = _fan_targets[_browse_id]["scale"]
	var big_pos122: Vector2 = _fan_targets[_browse_id]["pos"]
	if big_scale122.x < 1.12 \
			or _fan_card_size().y * big_scale122.x < 330.0 \
			or big_pos122.x < -44.0 \
			or big_pos122.x + _fan_card_size().x * big_scale122.x \
				> _hand_box.size.x + 44.0:
		failures.append("v1.22 large-hand focus weak/clipped: scale %s pos %s"
			% [big_scale122, big_pos122])
	_fan_release(_card_strip_global(1767))
	_peek_anchor_up()
	# --- v1.23 single layered focus, multi-row (14/20 cards):
	# finger y selects row, x selects slot, only the topmost
	# single card lifts/enlarges; rows never co-focus.
	for spec123 in [14, 20]:
		setup_peek_game.call()
		var hand123: Array = []
		for i in spec123:
			hand123.append(EKCard.new(1800 + i, EKCard.SKIP, 0))
		engine.state.player_by_id(0).hand = hand123
		_hand_order[0] = []
		for c in hand123:
			_hand_order[0].append(c.id)
		_sig_hand = ""
		_refresh()
		await get_tree().process_frame
		await get_tree().process_frame
		_peek_anchor_down()
		await get_tree().process_frame
		_layout_fan()
		var centres123: Array = []
		for c in hand123:
			centres123.append(_hand_box.get_global_rect().position
				+ (_fan_slots[c.id]["centre"] as Vector2))
		# Overlap hit-test: shared area of adjacent same-row cards
		# belongs to the right (topmost) card only.
		var overlap123: Vector2 = (centres123[0] + centres123[1]) * 0.5
		if int(_card_under_finger(overlap123).get("id", -1)) != 1801:
			failures.append("v1.23 %d overlap not topmost card" % spec123)
		var counts123 := _fan_row_counts(spec123)
		var start123 := 0
		var seq123: Array = []
		for r in counts123.size():
			var row_n123 := int(counts123[r])
			_fan_press(centres123[start123],
				_card_in_hand(1800 + start123))
			for i in range(start123 + 1, start123 + row_n123):
				var a123: Vector2 = centres123[i - 1]
				var b123: Vector2 = centres123[i]
				for step in range(1, 9):
					var pos123: Vector2 = a123.lerp(b123,
						float(step) / 8.0)
					_fan_motion(pos123, Vector2(300, 0))
					_layout_fan()
					var lifted123 := 0
					for cid123 in _fan_targets.keys():
						var sc123: Vector2 = _fan_targets[cid123]["scale"]
						if sc123.x > 1.05:
							lifted123 += 1
							if int(cid123) != _browse_id:
								failures.append(
									"v1.23 %d non-focus card enlarged"
									% spec123)
					if lifted123 > 1:
						failures.append(
							"v1.23 %d co-focus: %d cards enlarged"
							% [spec123, lifted123])
					seq123.append(_browse_id)
				# Boundary jitter at the settled centre: no flip.
				var settled123 := _browse_id
				for j in 6:
					_fan_motion(b123 + Vector2(
						6.0 if j % 2 else -6.0, 0), Vector2.ZERO)
					if _browse_id != settled123:
						failures.append(
							"v1.23 %d boundary jitter flipped" % spec123)
			if _browse_id != 1800 + start123 + row_n123 - 1:
				failures.append("v1.23 %d row %d did not reach last"
					% [spec123, r])
			_fan_release(centres123[start123 + row_n123 - 1])
			start123 += row_n123
		var max123 := -1
		for bid123 in seq123:
			if int(bid123) - 1800 < max123:
				failures.append("v1.23 %d focus oscillated" % spec123)
				break
			max123 = maxi(max123, int(bid123) - 1800)
		_peek_anchor_up()
	# --- v1.16 official style + overlay watchdog.
	if get_node_or_null("party_background") == null:
		failures.append("v1.16 party wood background missing")
	_show_seating([
		{"kind": "human", "difficulty": "", "name": "الف"},
		{"kind": "human", "difficulty": "", "name": "ب"},
		{"kind": "ai", "difficulty": "medium", "name": "ج"},
	])
	await get_tree().process_frame
	await get_tree().process_frame
	var avatar_count116 := 0
	for node in _seating_panel.get_children():
		if node.has_meta("avatar"):
			avatar_count116 += 1
	if avatar_count116 != 3:
		failures.append("v1.16 cat avatars missing in seating: %d" % avatar_count116)
	if _seating_arrow == null or _seating_arrow.path_points.size() != 3:
		failures.append("v1.16 chevron seats missing")
	# Watchdog: stuck kitten dim must clear by deadline.
	_kitten_reveal = {"player_id": 0, "card": {}}
	_kitten_overlay.visible = true
	_kitten_deadline_msec = Time.get_ticks_msec() - 1
	_process(0.016)
	if _kitten_overlay.visible or not _kitten_reveal.is_empty():
		failures.append("v1.16 kitten overlay watchdog did not clear")
	# Explosion panel inside viewport.
	_pending_explosion = {"player_id": 0}
	_show_explosion_summary()
	await get_tree().create_timer(0.25).timeout
	var epanel116: Control = _explosion_overlay.get_child(0).get_child(0)
	var erect116 := epanel116.get_global_rect()
	var vp116 := get_viewport_rect().size
	if erect116.position.y < 0.0 or erect116.position.y + erect116.size.y > vp116.y - 40.0:
		failures.append("v1.16 explosion panel clipped: %s vp %s overlay %s center %s root %s" % [erect116, vp116, _explosion_overlay.get_global_rect(), (_explosion_overlay.get_child(0) as Control).get_global_rect(), get_global_rect()])
	_explosion_deadline_msec = Time.get_ticks_msec() - 1
	_process(0.016)
	if _explosion_overlay.visible:
		failures.append("v1.16 explosion watchdog did not clear")
	_fx_at("explosion")
	if _fx == null or _fx.active_count() < 1:
		failures.append("v1.16 FX layer inactive")
	# Second finger taps a real button (sound toggle in settings).
	_open_settings()
	await get_tree().process_frame
	var sound_before := sound_enabled
	touch.call(0, Vector2(360, 200), true)
	var toggle_pos := _sound_toggle_btn.get_global_rect().get_center()
	touch.call(1, toggle_pos, true)
	touch.call(1, toggle_pos, false)
	if sound_enabled == sound_before:
		failures.append("v1.8 second finger button tap did not activate")
	set_sound_enabled(sound_before)
	touch.call(0, Vector2(360, 200), false)
	_settings_overlay.visible = false
	# --- v1.24 fan drag: visible-strip hit owner, direction lock +
	# focus freeze, hysteresis, grab preservation, 1-5 row layout
	# fitting 50 cards, cached views/cards, motion perf budget.
	# Deterministic at 8/16/20/35/50 cards.
	var rows124 := {8: 1, 16: 2, 20: 3, 35: 4, 50: 5}
	for spec124 in [8, 16, 20, 35, 50]:
		setup_peek_game.call()
		var types124 := [EKCard.ATTACK, EKCard.SKIP, EKCard.FAVOR,
			EKCard.NOPE, EKCard.SHUFFLE, EKCard.SEE_THE_FUTURE,
			EKCard.CAT_CARD, EKCard.DEFUSE]
		var hand124: Array = []
		for i in spec124:
			var t124 := String(types124[i % types124.size()])
			hand124.append(EKCard.new(2000 + i, t124,
				1 if t124 == EKCard.CAT_CARD else 0))
		engine.state.player_by_id(0).hand = hand124
		_hand_order[0] = []
		for c in hand124:
			_hand_order[0].append(c.id)
		_sig_hand = ""
		_sig_piles = ""
		_refresh()
		await get_tree().process_frame
		await get_tree().process_frame
		_peek_anchor_down()
		await get_tree().process_frame
		_layout_fan()
		for cid in _fan_targets.keys():
			var cv124 = _hand_views.get(cid)
			if cv124 != null and is_instance_valid(cv124):
				cv124.position = _fan_targets[cid]["pos"]
				cv124.rotation_degrees = float(_fan_targets[cid]["rot"])
				cv124.scale = Vector2.ONE
		# Layout: rows, readable strip, fits inside thumb insets,
		# individual card identity preserved (no grouping).
		if _fan_rows(spec124) != int(rows124[spec124]):
			failures.append("v1.24 %d rows %d != %d" % [spec124,
				_fan_rows(spec124), int(rows124[spec124])])
		if _hand_views.size() != spec124:
			failures.append("v1.24 %d views %d (grouping?)"
				% [spec124, _hand_views.size()])
		var min_left124 := 1e9
		var max_right124 := -1e9
		var spacing124 := 0.0
		for c in hand124:
			var slot124: Dictionary = _fan_slots[c.id]
			spacing124 = float(slot124["spacing"])
			min_left124 = minf(min_left124, float(slot124["left"]))
			max_right124 = maxf(max_right124, float(slot124["left"])
				+ (slot124["card_size"] as Vector2).x)
		if spacing124 < 40.0:
			failures.append("v1.24 %d strip spacing %.1f < 40"
				% [spec124, spacing124])
		if min_left124 < 78.0 or max_right124 > _hand_box.size.x - 78.0:
			failures.append("v1.24 %d fan past insets %.0f..%.0f of %.0f"
				% [spec124, min_left124, max_right124, _hand_box.size.x])
		# Hit accuracy: pressing each visible strip selects it.
		var hit_ok124 := 0
		for c in hand124:
			if int(_card_under_finger(
					_card_strip_global(c.id)).get("id", -1)) == c.id:
				hit_ok124 += 1
		if hit_ok124 != spec124:
			failures.append("v1.24 %d hit accuracy %d/%d"
				% [spec124, hit_ok124, spec124])
		# Browse bottom row: single focus, monotonic, reaches last.
		var counts124 := _fan_row_counts(spec124)
		var bstart124: int = int(spec124) - int(counts124[-1])
		var first124: int = 2000 + bstart124
		var last124: int = 2000 + int(spec124) - 1
		var view_ids124 := {}
		for c in hand124:
			view_ids124[c.id] = (_hand_views[c.id] as Object) \
				.get_instance_id()
		_fan_press(_card_strip_global(first124),
			_card_in_hand(first124))
		var pa124 := _card_strip_global(first124)
		var pb124 := _card_strip_global(last124)
		var prev_col124 := -1
		var mono124 := true
		for step in range(1, 25):
			_fan_motion(pa124.lerp(pb124, float(step) / 24.0),
				Vector2(300, 0))
			_layout_fan()
			var lifted124 := 0
			for cid124 in _fan_targets.keys():
				if (_fan_targets[cid124]["scale"] as Vector2).x > 1.05:
					lifted124 += 1
					if int(cid124) != _browse_id:
						failures.append(
							"v1.24 %d non-focus enlarged" % spec124)
			if lifted124 > 1:
				failures.append("v1.24 %d co-focus %d"
					% [spec124, lifted124])
			var col124 := int(_fan_slots[_browse_id]["col"]) \
				if _fan_slots.has(_browse_id) else -1
			if col124 < prev_col124:
				mono124 = false
			prev_col124 = maxi(prev_col124, col124)
		if not mono124 or _browse_id != last124:
			failures.append("v1.24 %d browse mono=%s end=%d want %d"
				% [spec124, str(mono124), _browse_id, last124])
		if String(_drag.get("lock", "")) != "browse":
			failures.append("v1.24 %d browse lock=%s"
				% [spec124, String(_drag.get("lock", ""))])
		_fan_release(pb124)
		for c in hand124:
			if (_hand_views[c.id] as Object).get_instance_id() \
					!= view_ids124[c.id]:
				failures.append("v1.24 %d views rebuilt" % spec124)
				break
		# Diagonal pickup: 50 degrees from vertical, focus frozen
		# after 12px up, correct card picked at 24px.
		var diag124: int = first124 + 2
		var dp124 := _card_strip_global(diag124)
		_fan_press(dp124, _card_in_hand(diag124))
		for step in range(1, 8):
			var dy124 := -4.0 * float(step)
			_fan_motion(dp124 + Vector2(-dy124 * 1.19, dy124),
				Vector2(357, -300))
			if step >= 3 and String(_drag.get("state", "")) == "browse" \
					and _browse_id != diag124:
				failures.append("v1.24 %d freeze lost focus to %d"
					% [spec124, _browse_id])
		if String(_drag.get("state", "")) != "picked" \
				or int(_drag.get("card_id", -1)) != diag124:
			failures.append("v1.24 %d diagonal pickup state=%s card=%d"
				% [spec124, String(_drag.get("state", "")),
				int(_drag.get("card_id", -1))])
		# Reorder hysteresis: jitter at the insert boundary must
		# not flip the preview slot; a real move changes it once.
		var cur_ins124 := int(_drag.get("insert_idx", -1))
		var next_id124 := int(_hand_order[0][cur_ins124 + 1]) \
			if cur_ins124 + 1 < spec124 else -1
		if next_id124 > 0 and _fan_slots.has(next_id124):
			var bound124 := _hand_box.get_global_rect().position \
				+ Vector2(float(_fan_slots[next_id124]["left"]),
					float(_fan_slots[diag124]["top"])
					+ _fan_card_size().y * 0.26)
			var flips124 := 0
			var prev_ins124 := cur_ins124
			for j in 20:
				_fan_motion(bound124 + Vector2(
					3.0 if j % 2 else -3.0, 0), Vector2.ZERO)
				if int(_drag.get("insert_idx", -1)) != prev_ins124:
					flips124 += 1
					prev_ins124 = int(_drag.get("insert_idx", -1))
			if flips124 != 0:
				failures.append("v1.24 %d insert jitter flips=%d cur=%d next=%d bound=%s spacing=%.1f"
					% [spec124, flips124, cur_ins124, next_id124, str(bound124), spacing124])
			_fan_motion(bound124 + Vector2(spacing124 * 0.9, 0),
				Vector2(300, 0))
			if int(_drag.get("insert_idx", -1)) == cur_ins124:
				failures.append("v1.24 %d insert did not move" % spec124)
		# Grab preservation: finger point of card stays under finger.
		var grab124: Vector2 = _drag.get("grab_frac",
			Vector2(0.5, 0.62))
		var move124 := _hand_box.get_global_rect().get_center() \
			+ Vector2(40, -80)
		_fan_motion(move124, Vector2(100, -100))
		var cs124 := _fan_card_size()
		var pivot124 := Vector2(cs124.x * 0.5, cs124.y)
		var vis124: Vector2 = (_drag["target_pos"] as Vector2) \
			+ pivot124 - pivot124 * FAN_PICKED_SCALE
		var under124 := vis124 + Vector2(grab124.x * cs124.x,
			grab124.y * cs124.y) * FAN_PICKED_SCALE
		var finger124 := move124 - _hand_box.get_global_rect().position
		if under124.distance_to(finger124) > 1.5:
			failures.append("v1.24 %d grab point drift %.1f"
				% [spec124, under124.distance_to(finger124)])
		_fan_release(_hand_box.get_global_rect().get_center())
		# Play to discard: first Attack in hand order.
		var atk124 := -1
		for cid124 in _hand_order[0]:
			if String(_card_in_hand(int(cid124)).get("name", "")) \
					== EKCard.ATTACK:
				atk124 = int(cid124)
				break
		var disc124 := engine.state.discard_pile.size()
		if atk124 > 0:
			var ap124 := _card_strip_global(atk124)
			_fan_press(ap124, _card_in_hand(atk124))
			_fan_motion(ap124 + Vector2(0, -40), Vector2(0, -300))
			_fan_motion(_discard_global_rect().get_center(),
				Vector2(0, -300))
			_fan_release(_discard_global_rect().get_center())
			if engine.state.discard_pile.size() != disc124 + 1 \
					and not engine.pending_open():
				failures.append("v1.24 %d play-to-discard failed"
					% spec124)
			# Resolve pending so privacy check is the thumb gate.
			engine.advance_time(100000)
			_drain_events_to_log()
			_refresh()
		# Thumb privacy: release hides every hand view.
		_peek_anchor_up()
		_refresh()
		await get_tree().process_frame
		var leaked124 := 0
		for cid124 in _hand_views.keys():
			var cv124c = _hand_views[cid124]
			if cv124c != null and is_instance_valid(cv124c) \
					and (cv124c as Control).visible \
					and _hand_box.visible:
				leaked124 += 1
		if leaked124 > 0:
			failures.append("v1.24 %d thumb-up leaked %d cards"
				% [spec124, leaked124])
		# Perf at 50: 200 browse motions, one hit-test each, zero
		# layout rebuilds in the motion path, <3ms script/motion.
		if spec124 == 50:
			# Fresh game: the play-to-discard above resolved an
			# Attack and moved the turn/viewer.
			setup_peek_game.call()
			var hand50: Array = []
			for i in 50:
				hand50.append(EKCard.new(2200 + i, EKCard.SKIP, 0))
			engine.state.player_by_id(0).hand = hand50
			_hand_order[0] = []
			for c in hand50:
				_hand_order[0].append(c.id)
			_sig_hand = ""
			_refresh()
			await get_tree().process_frame
			await get_tree().process_frame
			_peek_anchor_down()
			await get_tree().process_frame
			_layout_fan()
			var ids50: Array = _hand_order[0].duplicate()
			var p50a := _card_strip_global(int(ids50[40]))
			var p50b := _card_strip_global(int(ids50[49]))
			_fan_press(p50a, _card_in_hand(int(ids50[40])))
			var hits0 := _fan_hit_count
			var layouts0 := _fan_layout_count
			var t0 := Time.get_ticks_usec()
			for i in 200:
				var f50 := float(i % 20) / 19.0
				_fan_motion(p50a.lerp(p50b, f50), Vector2(300, 0))
			var total_usec := Time.get_ticks_usec() - t0
			print("V124 PERF 50 cards: %.1f usec/motion, hits=%d/200, "
				% [float(total_usec) / 200.0, _fan_hit_count - hits0]
				+ "layouts=%d, last=%d usec"
				% [_fan_layout_count - layouts0,
				_fan_perf_last_usec])
			if total_usec / 200 >= 3000:
				failures.append("v1.24 perf %d usec/motion >= 3000"
					% (total_usec / 200))
			if _fan_hit_count - hits0 != 200:
				failures.append("v1.24 hit-tests %d != 200 motions"
					% (_fan_hit_count - hits0))
			if _fan_layout_count != layouts0:
				failures.append("v1.24 browse motion rebuilt layout")
			_fan_release(p50b)
			# Frame cost: layout + animate at 50 cards.
			var lt0 := Time.get_ticks_usec()
			for i in 200:
				_browse_point_target = p50a.lerp(p50b,
					float(i % 20) / 19.0) \
					- _hand_box.get_global_rect().position
				_browse_point = _browse_point_target
				_layout_fan()
				_animate_fan(1.0 / 60.0)
			print("V124 PERF frame layout+animate 50 cards: %.1f usec"
				% (float(Time.get_ticks_usec() - lt0) / 200.0))
			_peek_anchor_up()
	# --- v1.25 bot-stall watchdog + full gameplay audit fixes.
	# Exact Hosein screenshot rig: player2 bot owed 2, hand 1,
	# player3 eliminated, deck 1 kitten (100%), discard 41 Attack
	# on top, player1 human hand 9. Every possible bot card and
	# difficulty must make progress, never stall on the table.
	fast_mode = true
	var rig125 := func(bot_card: String, difficulty: String) -> void:
		start_game([
			{"kind": "human", "difficulty": "", "name": "بازیکن ۱"},
			{"kind": "ai", "difficulty": difficulty, "name": "بازیکن ۲"},
			{"kind": "ai", "difficulty": "easy", "name": "بازیکن ۳"},
		], 20261227, 400, "table", [0, 1, 2])
		engine.state.play_order = [0, 1, 2]
		engine.state.current_pos = 1
		engine.state.turns_remaining = 3 # owed 2
		var human_hand125: Array = []
		for i in 9:
			human_hand125.append(EKCard.new(3000 + i, EKCard.SKIP, 0))
		engine.state.player_by_id(0).hand = human_hand125
		engine.state.player_by_id(1).hand = [
			EKCard.new(3010, bot_card, 1 if bot_card == EKCard.CAT_CARD else 0)]
		engine.state.player_by_id(2).hand = []
		engine.state.player_by_id(2).is_alive = false
		engine.state.dead_players = [2]
		engine.state.draw_pile = [
			EKCard.new(3020, EKCard.EXPLODING_KITTEN, 0)]
		var discard125: Array = []
		for i in 40:
			discard125.append(EKCard.new(3100 + i, EKCard.SKIP, 0))
		discard125.append(EKCard.new(3140, EKCard.ATTACK, 0))
		engine.state.discard_pile = discard125
		table_public = true
		viewer_id = -1
		_game_panel.visible = false
		_table_panel.visible = true
		_rebuild_table()
		_refresh()
	for diff125 in ["easy", "medium", "hard"]:
		for card125 in [EKCard.ATTACK, EKCard.SKIP, EKCard.SHUFFLE,
				EKCard.FAVOR, EKCard.SEE_THE_FUTURE, EKCard.DEFUSE,
				EKCard.NOPE, EKCard.CAT_CARD]:
			rig125.call(card125, diff125)
			_drive()
			var progressed125 := false
			for wait125 in 120:
				await get_tree().create_timer(0.025).timeout
				if engine.state.phase == EKGameState.PHASE_GAME_OVER \
						or engine.acting_player_id() == 0 \
						or engine.state.discard_pile.size() > 41:
					progressed125 = true
					break
			if not progressed125:
				failures.append("v1.25 screenshot rig stalled diff=%s card=%s stage=%s defuse=%s busy=%s" % [diff125, card125, engine.state.stage, _defuse_phase, str(_ai_busy)])
			if _defuse_phase != "" and engine.state.stage != EKGameState.STAGE_DEFUSE:
				failures.append("v1.25 stale defuse phase diff=%s card=%s" % [diff125, card125])
	# Gate injection: each stale gate alone must recover.
	for gate125 in ["ai", "suspense", "defuse", "claim", "steal",
			"kitten", "reveal"]:
		rig125.call(EKCard.NOPE, "medium")
		match gate125:
			"ai":
				_ai_busy = true
				_ai_token_gen = _generation
				_ai_deadline_msec = Time.get_ticks_msec() - 1
			"suspense":
				_draw_suspense_active = true
				_suspense_deadline_msec = Time.get_ticks_msec() - 1
			"defuse":
				_defuse_phase = "bot"
				_defuse_player = 1
			"claim":
				_claim_pid = 0
			"steal":
				_steal_pid = 0
			"kitten":
				_kitten_reveal = {"player_id": 1, "card": {}}
				_kitten_overlay.visible = false
			"reveal":
				_draw_reveal_active = true
				_draw_reveal_deadline_msec = Time.get_ticks_msec() - 1
		_process(0.4)
		var recovered125 := false
		for wait125 in 120:
			await get_tree().create_timer(0.025).timeout
			if engine.state.phase == EKGameState.PHASE_GAME_OVER \
					or engine.state.discard_pile.size() > 41:
				recovered125 = true
				break
		if not recovered125:
			failures.append("v1.25 gate %s did not recover" % gate125)
	# Auto-defuse at empty pile: no defuse stage, no timer gate.
	rig125.call(EKCard.DEFUSE, "medium")
	engine.state.current_pos = 0
	engine.state.turns_remaining = 1
	engine.state.player_by_id(0).hand = [EKCard.new(3200, EKCard.DEFUSE, 0)]
	table_public = false
	_picked_up_for = 0
	viewer_id = 0
	_table_panel.visible = false
	_game_panel.visible = true
	apply_ui_action({"type": "draw_card", "player_id": 0})
	await get_tree().create_timer(0.2).timeout
	if engine.state.stage != EKGameState.STAGE_NONE or _defuse_phase != "":
		failures.append("v1.25 human auto-defuse left gate stage=%s phase=%s" % [engine.state.stage, _defuse_phase])
	# Direct restart clears claim/steal gates.
	_claim_pid = 0
	_steal_pid = 0
	start_game([
		{"kind": "human", "difficulty": "", "name": "الف"},
		{"kind": "ai", "difficulty": "medium", "name": "ب"},
	], 777, 400)
	if _claim_pid >= 0 or _steal_pid >= 0:
		failures.append("v1.25 restart kept claim/steal gate")
	# Eliminated human cannot claim/freeze a Nope window.
	start_game([
		{"kind": "human", "difficulty": "", "name": "الف"},
		{"kind": "ai", "difficulty": "medium", "name": "ب"},
		{"kind": "human", "difficulty": "", "name": "ج"},
	], 778, 3000, "table", [0, 1, 2])
	engine.state.play_order = [0, 1, 2]
	engine.state.current_pos = 0
	engine.state.player_by_id(2).is_alive = false
	engine.state.player_by_id(2).hand = []
	engine.state.player_by_id(0).hand = [EKCard.new(3300, EKCard.ATTACK, 0)]
	table_public = true
	_table_panel.visible = true
	_game_panel.visible = false
	_rebuild_table()
	apply_ui_action({"type": "play_card", "player_id": 0, "card_id": 3300})
	press_nope_button(2)
	if _claim_pid >= 0:
		failures.append("v1.25 eliminated player claimed Nope window")
	# Second screenshot rig: player3 bot drew then froze, hand 4,
	# player2 bot hand 10, player1 eliminated, deck 1 kitten,
	# discard 37 Shuffle on top. Drawn-kitten defuse stage with a
	# lost/stale timer owner must recover in every variant.
	for variant125 in ["lost", "stale_bot", "stale_timing"]:
		start_game([
			{"kind": "human", "difficulty": "", "name": "بازیکن ۱"},
			{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۲"},
			{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۳"},
		], 20261228, 400, "table", [0, 1, 2])
		engine.state.play_order = [0, 1, 2]
		engine.state.current_pos = 2
		engine.state.turns_remaining = 1
		engine.state.player_by_id(0).hand = []
		engine.state.player_by_id(0).is_alive = false
		engine.state.dead_players = [0]
		var p2hand125: Array = []
		for i in 10:
			p2hand125.append(EKCard.new(3400 + i, EKCard.SKIP, 0))
		engine.state.player_by_id(1).hand = p2hand125
		engine.state.player_by_id(2).hand = [
			EKCard.new(3420, EKCard.EXPLODING_KITTEN, 0),
			EKCard.new(3421, EKCard.DEFUSE, 0),
			EKCard.new(3422, EKCard.NOPE, 0),
			EKCard.new(3423, EKCard.CAT_CARD, 1)]
		engine.state.draw_pile = [EKCard.new(3430, EKCard.EXPLODING_KITTEN, 0)]
		var discard2_125: Array = []
		for i in 36:
			discard2_125.append(EKCard.new(3500 + i, EKCard.SKIP, 0))
		discard2_125.append(EKCard.new(3536, EKCard.SHUFFLE, 0))
		engine.state.discard_pile = discard2_125
		engine.state.stage = EKGameState.STAGE_DEFUSE
		engine.state.stage_player_id = 2
		engine.state.stage_data = {"has_defuse": true}
		table_public = true
		viewer_id = -1
		_game_panel.visible = false
		_table_panel.visible = true
		_rebuild_table()
		_refresh()
		if variant125 == "stale_bot":
			_defuse_phase = "bot"
			_defuse_player = 2
			_defuse_deadline_msec = Time.get_ticks_msec() - 1
		elif variant125 == "stale_timing":
			_defuse_phase = "timing"
			_defuse_player = 2
			_defuse_time_left = 6.0
			_defuse_deadline_msec = Time.get_ticks_msec() - 1
		_process(0.4)
		var progressed2_125 := false
		for wait125 in 160:
			await get_tree().create_timer(0.025).timeout
			if engine.state.phase == EKGameState.PHASE_GAME_OVER \
					or engine.state.stage != EKGameState.STAGE_DEFUSE \
					or engine.state.discard_pile.size() > 37:
				progressed2_125 = true
				break
		if not progressed2_125:
			failures.append("v1.25 second screenshot rig stalled variant=%s phase=%s" % [variant125, _defuse_phase])
	# v1.25 audit: owner claim cannot shield; after expiry another
	# human can still claim and Nope.
	start_game([
		{"kind": "human", "difficulty": "", "name": "الف"},
		{"kind": "human", "difficulty": "", "name": "ب"},
		{"kind": "ai", "difficulty": "medium", "name": "ج"},
	], 779, 3000, "table", [0, 1, 2])
	engine.state.play_order = [0, 1, 2]
	engine.state.current_pos = 0
	engine.state.player_by_id(0).hand = [EKCard.new(3600, EKCard.ATTACK, 0)]
	engine.state.player_by_id(1).hand = [EKCard.new(3601, EKCard.NOPE, 0)]
	table_public = true
	_table_panel.visible = true
	_game_panel.visible = false
	_rebuild_table()
	apply_ui_action({"type": "play_card", "player_id": 0, "card_id": 3600})
	press_nope_button(0) # owner bluff-claims own card
	if _claim_pid != 0:
		failures.append("v1.25 owner claim visual missing")
	_claim_expired()
	if not engine.pending_open():
		failures.append("v1.25 owner claim shielded the card")
	press_nope_button(1)
	if _claim_pid != 1:
		failures.append("v1.25 real Nope claim blocked after bluff")
	_claim_expired()
	engine.advance_time(100000)
	_drain_events_to_log()
	# v1.25 audit: edit-layout pauses timers; suspense blocks input.
	_edit_layout = true
	if not _game_paused():
		failures.append("v1.25 edit layout does not pause timers")
	_edit_layout = false
	_draw_suspense_active = true
	if _can_draw() or _card_playable_now({"id": 1, "name": EKCard.SKIP}):
		failures.append("v1.25 input allowed during draw suspense")
	_draw_suspense_active = false
	# Illegal AI action is rejected by the legal-move guard.
	if _is_legal_action(1, {"type": "play_card", "player_id": 1, "card_id": 999999}):
		failures.append("v1.25 illegal AI action passed guard")
	# v1.26 (Hosein): all-AI selection respected exactly — seat 1
	# is NOT forced human; spectator game plays itself to the end
	# (nope/defuse/favor/steal included), no hand ever opens.
	# v1.26 regression: EVERY seat-kind combination (2-5 players,
	# human/easy/medium/hard per seat) survives menu -> configs
	# exactly; no seat is ever rewritten to human.
	_show_menu()
	for count126 in range(2, 6):
		_count_option.selected = count126 - 2
		var combos126 := 1
		for _i in count126:
			combos126 *= 4
		for combo126 in combos126:
			var rest126 := combo126
			for seat126 in 5:
				_slot_kinds[seat126] = rest126 % 4
				rest126 /= 4
			var cfgs126 := _menu_configs()
			if cfgs126.size() != count126:
				failures.append("v1.26 combo size count=%d" % count126)
				break
			for seat126 in count126:
				var want126: Dictionary = KIND_VALUES[_slot_kinds[seat126]]
				if String(cfgs126[seat126].get("kind", "")) != String(want126["kind"]) \
						or String(cfgs126[seat126].get("difficulty", "")) != String(want126["difficulty"]):
					failures.append("v1.26 combo rewritten count=%d combo=%d seat=%d" % [count126, combo126, seat126])
					break
	_count_option.selected = 3 # 5 players
	_slot_kinds = [1, 2, 1, 2, 3] # easy/medium/easy/medium/hard
	_start_from_menu()
	if human_count() != 0 or String(configs[0].get("kind", "")) != "ai" \
			or String(configs[0].get("difficulty", "")) != "easy":
		failures.append("v1.26 all-AI menu selection not respected: %s" % str(configs))
	if not _seating_panel.visible:
		failures.append("v1.26 all-AI seating not shown")
	var allbot_cfgs := configs.duplicate(true)
	for game126 in [[allbot_cfgs, 20261227], [[
			{"kind": "ai", "difficulty": "easy", "name": "الف"},
			{"kind": "ai", "difficulty": "hard", "name": "ب"}], 777], [[
			{"kind": "ai", "difficulty": "medium", "name": "الف"},
			{"kind": "ai", "difficulty": "medium", "name": "ب"},
			{"kind": "ai", "difficulty": "hard", "name": "ج"}], 31337]]:
		start_game(game126[0], int(game126[1]), 400, "table")
		await get_tree().process_frame
		if human_count() != 0 or viewer_id != -1 or not table_public \
				or _game_panel.visible or not _table_panel.visible:
			failures.append("v1.26 spectator view wrong viewer=%d public=%s" % [viewer_id, str(table_public)])
		for pid126 in configs.size():
			if press_nope_button(pid126):
				failures.append("v1.26 spectator tap acted for bot %d" % pid126)
		var steps126 := 0
		var pending_sig126 := ""
		while engine.state.phase != EKGameState.PHASE_GAME_OVER and steps126 < 6000:
			steps126 += 1
			if viewer_id != -1 or _game_panel.visible:
				failures.append("v1.26 bot hand opened viewer=%d" % viewer_id)
				break
			if engine.pending_open():
				var sig126 := _pending_signature()
				if sig126 != pending_sig126:
					pending_sig126 = sig126
					await get_tree().create_timer(0.09).timeout # bot Nope chance
				else:
					engine.advance_time(10000)
					_drain_events_to_log()
					_refresh()
					_drive()
			await get_tree().create_timer(0.01).timeout
		if engine.state.phase != EKGameState.PHASE_GAME_OVER \
				or engine.state.winner_id < 0:
			failures.append("v1.26 all-bot game did not finish steps=%d stage=%s" % [steps126, engine.state.stage])
	# v1.27 edge: bot Favor target chooses itself (no human prompt,
	# no timer); turn returns to the human requester.
	fast_mode = true
	start_game([
		{"kind": "human", "difficulty": "", "name": "الف"},
		{"kind": "ai", "difficulty": "hard", "name": "ربات"},
	], 12701, 400, "table", [0, 1])
	engine.state.play_order = [0, 1]
	engine.state.current_pos = 0
	engine.state.player_by_id(0).hand = [EKCard.new(3700, EKCard.FAVOR, 0)]
	engine.state.player_by_id(1).hand = [EKCard.new(3701, EKCard.SKIP, 0),
		EKCard.new(3702, EKCard.DEFUSE, 0)]
	_enter_private_view(0)
	apply_ui_action({"type": "play_card", "player_id": 0, "card_id": 3700})
	engine.advance_time(100000)
	_drain_events_to_log()
	_refresh()
	_drive()
	for wait127b in 100:
		await get_tree().create_timer(0.02).timeout
		if engine.state.stage == EKGameState.STAGE_NONE:
			break
	if engine.state.stage != EKGameState.STAGE_NONE \
			or engine.state.player_by_id(0).hand_size() != 1 \
			or engine.state.player_by_id(1).hand_size() != 1 \
			or engine.acting_player_id() != 0 or _steal_pid >= 0 \
			or _give_banner.visible:
		failures.append("v1.27 bot favor target did not choose/return")
	# v1.27 edge: sole-human target (bot requester) — prompt + hand
	# visible without thumb (no other human to hide from), waits.
	start_game([
		{"kind": "ai", "difficulty": "medium", "name": "ربات"},
		{"kind": "human", "difficulty": "", "name": "الف"},
	], 12702, 400, "table", [0, 1])
	engine.state.play_order = [0, 1]
	engine.state.current_pos = 0
	engine.state.player_by_id(0).hand = [EKCard.new(3710, EKCard.FAVOR, 0)]
	engine.state.player_by_id(1).hand = [EKCard.new(3711, EKCard.SKIP, 0),
		EKCard.new(3712, EKCard.DEFUSE, 0)]
	table_public = true
	_table_panel.visible = true
	_game_panel.visible = false
	_rebuild_table()
	apply_ui_action({"type": "play_card", "player_id": 0, "card_id": 3710})
	engine.advance_time(100000)
	_drain_events_to_log()
	_refresh()
	_drive()
	await get_tree().process_frame
	if _steal_pid != 1 or viewer_id != 1 or table_public \
			or not _give_banner.visible or not _hand_box.visible \
			or _stage_bar.visible or _table_bar.visible:
		failures.append("v1.27 sole-human favor prompt/hand wrong steal=%d viewer=%d public=%s banner=%s hand=%s stagebar=%s tablebar=%s stage=%s" % [_steal_pid, viewer_id, str(table_public), str(_give_banner.visible), str(_hand_box.visible), str(_stage_bar.visible), str(_table_bar.visible), engine.state.stage])
	for wait127c in 30:
		_process(1.0)
	if engine.state.stage != EKGameState.STAGE_CHOOSE_CARD_TO_GIVE \
			or engine.state.player_by_id(1).hand_size() != 2:
		failures.append("v1.27 sole-human favor auto-gave")
	selected_ids = [3711]
	_on_play_button()
	await get_tree().process_frame
	if engine.state.player_by_id(0).hand_size() != 1 \
			or engine.state.player_by_id(1).hand_size() != 1 \
			or engine.acting_player_id() != 0:
		failures.append("v1.27 sole-human chosen card not given")
	# v1.27 edge: requester owed 2 turns keeps both after Favor.
	start_game([
		{"kind": "human", "difficulty": "", "name": "الف"},
		{"kind": "human", "difficulty": "", "name": "ب"},
	], 12703, 400, "table", [0, 1])
	engine.state.play_order = [0, 1]
	engine.state.current_pos = 0
	engine.state.turns_remaining = 3 # owed_turns() == 2
	engine.state.player_by_id(0).hand = [EKCard.new(3720, EKCard.FAVOR, 0)]
	engine.state.player_by_id(1).hand = [EKCard.new(3721, EKCard.SKIP, 0)]
	_enter_private_view(0)
	apply_ui_action({"type": "play_card", "player_id": 0, "card_id": 3720})
	engine.advance_time(100000)
	_drain_events_to_log()
	_refresh()
	_drive()
	await get_tree().process_frame
	if viewer_id != 1 or not _give_banner.visible or _hand_box.visible:
		failures.append("v1.27 owed-turn favor private view wrong")
	apply_ui_action({"type": "give_card", "player_id": 1, "card_id": 3721})
	await get_tree().process_frame
	if engine.state.current_player_id() != 0 or engine.owed_turns() != 2 \
			or engine.acting_player_id() != 0:
		failures.append("v1.27 favor consumed requester owed turn")
	# v1.29 Phase 2A honest piles: count-true monotonic height,
	# squared deck (no dummy identities), discard = top + at most
	# four REAL previous cards, compact settle, one shadow that
	# grows with height, no stale/duplicate cards on updates.
	start_game([
		{"kind": "human", "difficulty": "", "name": "الف"},
		{"kind": "ai", "difficulty": "medium", "name": "ربات"},
	], 12901, 400, "table", [0, 1])
	engine.state.play_order = [0, 1]
	engine.state.current_pos = 0
	_enter_private_view(0)
	engine.state.discard_pile = [
		EKCard.new(3801, EKCard.SKIP, 0), EKCard.new(3802, EKCard.ATTACK, 1),
		EKCard.new(3803, EKCard.SHUFFLE, 0), EKCard.new(3804, EKCard.FAVOR, 0),
		EKCard.new(3805, EKCard.NOPE, 0), EKCard.new(3806, EKCard.SKIP, 1),
		EKCard.new(3807, EKCard.ATTACK, 0), EKCard.new(3808, EKCard.FAVOR, 1),
		EKCard.new(3809, EKCard.SHUFFLE, 1), EKCard.new(3810, EKCard.SKIP, 2)]
	_sig_piles = ""
	_refresh()
	var disc129 := _pile_widgets.get("discard_view") as EKPileView
	var deck129 := _pile_widgets.get("draw_view") as EKPileView
	if disc129 == null or deck129 == null:
		failures.append("v1.29 pile views missing")
	else:
		if disc129.pile_count != 10 or disc129.top_card_id() != 3810 \
				or disc129.previous_ids() != [3806, 3807, 3808, 3809]:
			failures.append("v1.29 discard identity wrong count=%d top=%d prev=%s"
				% [disc129.pile_count, disc129.top_card_id(),
				str(disc129.previous_ids())])
		for cid129 in disc129.previous_ids():
			var st129 := disc129.settle_for(int(cid129))
			if absf(float(st129["rot"])) > 2.3 \
					or absf((st129["offset"] as Vector2).x) > 5.1 \
					or absf((st129["offset"] as Vector2).y) > 4.1:
				failures.append("v1.29 discard settle too wild")
				break
		if deck129.pile_count != engine.state.draw_pile.size() \
				or not deck129.previous_ids().is_empty() \
				or deck129.rotation_degrees != 0.0 \
				or disc129.rotation_degrees != 0.0:
			failures.append("v1.29 deck identity/rotation wrong")
		# Height honesty at the spec counts (214px reference).
		var h129 := {}
		for n129 in [0, 1, 2, 5, 15, 30, 45]:
			h129[n129] = EKPileView.height_for_count(n129, 214.0)
		if h129[0] != 0.0 or h129[1] != 0.0 or h129[2] > 1.5 \
				or not (h129[2] < h129[5] and h129[5] < h129[15] \
				and h129[15] < h129[30] and h129[30] < h129[45]) \
				or h129[15] < 6.0 or h129[30] < 14.0 or h129[45] > 26.5:
			failures.append("v1.29 height curve dishonest %s" % str(h129))
		# Responsive: smaller pile, proportionally smaller height.
		if EKPileView.height_for_count(30, 150.0) \
				>= EKPileView.height_for_count(30, 214.0):
			failures.append("v1.29 height not responsive")
		# Draw update: one card leaves, height drops, no stale top.
		var before129 := deck129.pile_count
		var h_before129 := deck129.height_px()
		engine.state.draw_pile.pop_front()
		_sig_piles = ""
		_refresh()
		if deck129.pile_count != before129 - 1 \
				or deck129.height_px() >= h_before129:
			failures.append("v1.29 draw update stale")
		# Discard update: new top, previous window slides, no dup.
		engine.state.discard_pile.append(
			EKCard.new(3811, EKCard.NOPE, 1))
		_sig_piles = ""
		_refresh()
		if disc129.top_card_id() != 3811 \
				or disc129.previous_ids() != [3807, 3808, 3809, 3810]:
			failures.append("v1.29 discard update stale prev=%s"
				% str(disc129.previous_ids()))
		# Empty / single / pair discard states stay honest.
		engine.state.discard_pile = []
		_sig_piles = ""
		_refresh()
		if disc129.pile_count != 0 or disc129.height_px() != 0.0 \
				or not disc129.previous_ids().is_empty() \
				or disc129.top_card_id() != -1:
			failures.append("v1.29 empty discard not flat")
		engine.state.discard_pile = [EKCard.new(3820, EKCard.SKIP, 0)]
		_sig_piles = ""
		_refresh()
		if disc129.pile_count != 1 or disc129.height_px() != 0.0 \
				or not disc129.previous_ids().is_empty():
			failures.append("v1.29 single discard wrong")
		engine.state.discard_pile.append(
			EKCard.new(3821, EKCard.ATTACK, 0))
		_sig_piles = ""
		_refresh()
		if disc129.previous_ids() != [3820] \
				or disc129.height_px() > 1.5:
			failures.append("v1.29 pair discard wrong")
		# Duplicate/top-in-previous guard on the component itself.
		var probe129 := EKPileView.new(EKPileView.Kind.DISCARD, PILE_SIZE)
		probe129.set_pile(45, {"id": 99, "name": "skip", "variant": 0}, [
			{"id": 99, "name": "skip", "variant": 0},
			{"id": 98, "name": "attack", "variant": 0},
			{"id": 98, "name": "attack", "variant": 0},
			{"id": 97, "name": "nope", "variant": 0},
			{"id": 96, "name": "favor", "variant": 0},
			{"id": 95, "name": "shuffle", "variant": 0},
			{"id": 94, "name": "skip", "variant": 1}])
		if probe129.previous_ids() != [97, 96, 95, 94] \
				or probe129.height_px() < 24.0:
			failures.append("v1.29 duplicate guard wrong prev=%s"
				% str(probe129.previous_ids()))
		var shadow_lo129 := probe129.shadow_grow_px()
		probe129.set_pile(2)
		if probe129.shadow_grow_px() >= shadow_lo129 \
				or probe129.pile_count != 2:
			failures.append("v1.29 shadow not proportional")
		probe129.free()
	# v1.30 Phase 2B unified shadow: one upper-left light,
	# monotonic elevation, card lift, pile integration.
	var p_rest := EKShadow.params(0.0)
	var p_lift := EKShadow.params(1.0)
	if (p_rest["offset"] as Vector2).x <= 0.0 \
			or (p_rest["offset"] as Vector2).y <= 0.0 \
			or (p_lift["offset"] as Vector2).length() \
				<= (p_rest["offset"] as Vector2).length() \
			or int(p_lift["size"]) <= int(p_rest["size"]):
		failures.append("v1.30 shadow model not unified/monotonic")
	var cv130 := EKCardView.new({"id": 7, "name": "skip", "variant": 0},
		false, Vector2(120, 168))
	var sb_rest := cv130.get_theme_stylebox("normal") as StyleBoxFlat
	var rest_off := sb_rest.shadow_offset
	cv130.set_elevation(0.9)
	var sb_lift := cv130.get_theme_stylebox("normal") as StyleBoxFlat
	if sb_lift.shadow_offset.length() <= rest_off.length() \
			or sb_lift.shadow_size <= sb_rest.shadow_size \
			or sb_lift.shadow_offset.x <= 0.0:
		failures.append("v1.30 card elevation shadow wrong")
	cv130.set_selected(true)
	var sb_sel := cv130.get_theme_stylebox("normal") as StyleBoxFlat
	if sb_sel.shadow_color.g > 0.2:
		failures.append("v1.30 selected gold glow shadow remains")
	cv130.free()
	# Table view: nameplate + physical Nope button present.
	table_public = true
	_table_panel.visible = true
	_game_panel.visible = false
	_rebuild_table()
	await get_tree().process_frame
	var w128: Dictionary = _profile_widgets.get(0, {})
	var nope128 := w128.get("nope") as Button
	if nope128 == null:
		failures.append("v1.28 table Nope button missing")
	else:
		var nsb128 := nope128.get_theme_stylebox("normal") as StyleBoxFlat
		var psb128 := nope128.get_theme_stylebox("pressed") as StyleBoxFlat
		if nsb128 == null or nsb128.border_width_bottom < 5 \
				or nsb128.shadow_size < 8 or psb128.shadow_size >= nsb128.shadow_size:
			failures.append("v1.28 Nope button not physical")
	var name128 := w128.get("name_label") as Label
	if name128 == null or not (name128.get_parent() is PanelContainer):
		failures.append("v1.28 brass nameplate missing")
	# ---- v1.34 (Hosein approved list) ----
	# 1. Card aspect: every front/back texture is 720x1008 (5:7)
	# and any requested view size normalises to 5:7, no stretch.
	for cname in ["attack", "defuse", "exploding_kitten", "favor",
			"nope", "see_the_future", "shuffle", "skip"]:
		var t134 := EKCardCatalog.texture_for(
			{"name": cname, "variant": 0})
		if t134 == null or t134.get_size() != Vector2(720, 1008):
			failures.append("v1.34 card art not 720x1008: " + cname)
	for v134 in 5:
		var ts134 := EKCardCatalog.texture_for(
			{"name": "cat_card", "variant": v134})
		if ts134 == null or ts134.get_size() != Vector2(720, 1008):
			failures.append("v1.34 species art not 720x1008: %d" % v134)
	var back134 := EKCardCatalog.back_texture()
	if back134 == null or back134.get_size() != Vector2(720, 1008):
		failures.append("v1.34 card back not 720x1008")
	var probe134 := EKCardView.new({"name": "cat_card", "variant": 0},
		false, Vector2(150, 150))
	if absf(probe134.custom_minimum_size.x
			/ probe134.custom_minimum_size.y
			- EKCardView.CARD_ASPECT) > 0.001:
		failures.append("v1.34 card view aspect not normalised 5:7")
	probe134.set_card_size(Vector2(333, 100))
	if absf(probe134.size.x / probe134.size.y
			- EKCardView.CARD_ASPECT) > 0.001:
		failures.append("v1.34 set_card_size aspect not 5:7")
	probe134.free()
	for sz134 in [CARD_SIZE, PILE_SIZE, TABLE_PILE_SIZE,
			SEATING_PILE_SIZE]:
		if absf(sz134.x / sz134.y - EKCardView.CARD_ASPECT) > 0.01:
			failures.append("v1.34 size constant off-aspect %s" % sz134)
	# 5. Bomb gauge: sprite present, risk boundaries exact,
	# formula = round(100 * kittens / draw pile).
	var g134 := EKKittenGauge.new(Vector2(124, 200))
	if EKKittenGauge._sprite() == null:
		failures.append("v1.34 bomb sprite missing")
	for pair134 in [[0, "low"], [19, "low"], [20, "medium"],
			[49, "medium"], [50, "high"], [100, "high"]]:
		g134.set_percent(int(pair134[0]), "")
		if g134.risk_state() != String(pair134[1]):
			failures.append("v1.34 risk boundary %d != %s"
				% [int(pair134[0]), String(pair134[1])])
	g134.set_countdown_fraction(0.5)
	if g134.countdown_fraction != 0.5 or g134.percent != 100:
		failures.append("v1.34 countdown ring not separate")
	g134.free()
	var saved_pile134: Array = engine.state.draw_pile.duplicate()
	var rig134: Array = []
	for i in 15:
		rig134.append(EKCard.new(7100 + i,
			EKCard.EXPLODING_KITTEN if i < 4 else EKCard.SKIP, 0))
	engine.state.draw_pile = rig134
	if int(_kitten_chance()["percent"]) != 27:
		failures.append("v1.34 chance formula 4/15 != 27%%")
	engine.state.draw_pile = [EKCard.new(7200,
		EKCard.EXPLODING_KITTEN, 0)]
	if int(_kitten_chance()["percent"]) != 100:
		failures.append("v1.34 chance formula 1/1 != 100%%")
	engine.state.draw_pile = []
	if int(_kitten_chance()["percent"]) != 0:
		failures.append("v1.34 chance formula empty != 0%%")
	engine.state.draw_pile = saved_pile134
	# 4. Menu/settings guard: short tap blocked, long-press allowed.
	if _guard_allows(0) or _guard_allows(GUARD_HOLD_MS - 1) \
			or not _guard_allows(GUARD_HOLD_MS) \
			or not _guard_allows(2000):
		failures.append("v1.34 guard hold threshold wrong")
	var guarded134 := 0
	for node134 in find_children("*", "Button", true, false):
		if (node134 as Button).has_meta("guard_name"):
			guarded134 += 1
	if guarded134 < 4:
		failures.append("v1.34 guarded buttons missing: %d" % guarded134)
	# 3+6. Play button bottom-pinned with hand hidden; larger
	# profiles/piles constants.
	if PROFILE_SIZE.x < 240.0 or TABLE_PILE_SIZE.x < 170.0:
		failures.append("v1.34 components not enlarged")
	_game_panel.visible = true
	_table_panel.visible = false
	_hand_box.visible = false
	_hand_spacer.visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	var vp134 := get_viewport_rect().size
	if vp134.y > 400.0 and _play_button.get_global_rect().end.y \
			< vp134.y - 160.0:
		failures.append("v1.34 play button not bottom-pinned %s vp %s"
			% [_play_button.get_global_rect(), vp134])
	if _play_button.get_global_rect().position.y < vp134.y * 0.55:
		failures.append("v1.34 play button in middle/thumb zone %s"
			% _play_button.get_global_rect())
	# v1.38: no duplicate pending centre card / reserved slot.
	table_public = true
	_table_panel.visible = true
	_game_panel.visible = false
	_rebuild_table()
	_refresh_table()
	await get_tree().process_frame
	await get_tree().process_frame
	if get("_table_card_holder") != null:
		failures.append("v1.38 duplicate centre card holder present")
	# 2-5 players, human/bot mixes incl. all-bot, seats respected.
	for n134 in [2, 3, 4, 5]:
		var cfgs134: Array = []
		for i in n134:
			cfgs134.append({"kind": "ai", "difficulty": "medium",
				"name": "ربات %d" % (i + 1), "avatar": i})
		start_game(cfgs134, 20261228 + n134, 400, "table",
			range(n134))
		await get_tree().process_frame
		if configs.size() != n134 or human_count() != 0:
			failures.append("v1.34 all-bot %d seats not respected"
				% n134)
	start_game([
		{"kind": "human", "difficulty": "", "name": "حسین", "avatar": 0},
		{"kind": "ai", "difficulty": "easy", "name": "ربات", "avatar": 1},
		{"kind": "human", "difficulty": "", "name": "سارا", "avatar": 2},
	], 20261228, 400, "table", [0, 1, 2])
	await get_tree().process_frame
	if human_count() != 2:
		failures.append("v1.34 human/bot mix not respected")
	# Large hand: 50 cards lay out in 5 rows without error.
	engine.state.play_order = [0, 1, 2]
	engine.state.current_pos = 0
	_cover_mode = ""
	viewer_id = 0
	_game_panel.visible = true
	_table_panel.visible = false
	_peek_open = true
	var big134: Array = []
	for i in 50:
		big134.append(EKCard.new(7300 + i, EKCard.SKIP, 0))
	engine.state.player_by_id(0).hand = big134
	_hand_order[0] = []
	for c134 in big134:
		_hand_order[0].append(c134.id)
	_sig_hand = ""
	_refresh()
	await get_tree().process_frame
	if _fan_rows(50) != 5 or _hand_views.size() < 50:
		failures.append("v1.34 large hand layout wrong rows=%d views=%d"
			% [_fan_rows(50), _hand_views.size()])
	# ---- v1.35 layered defuse stage + larger profiles ----
	fast_mode = false # real 7s clock for exact fraction/text checks
	get_tree().root.size = Vector2i(720, 1600)
	start_game([
		{"kind": "human", "difficulty": "", "name": "حسین", "avatar": 0},
		{"kind": "ai", "difficulty": "medium", "name": "ربات", "avatar": 1},
	], 20261228, 400, "table", [0, 1])
	engine.state.play_order = [0, 1]
	engine.state.current_pos = 0
	_cover_mode = ""
	_enter_private_view(0)
	engine.state.draw_pile.push_front(
		EKCard.new(7350, EKCard.EXPLODING_KITTEN, 0))
	apply_ui_action({"type": "draw_card", "player_id": 0})
	_kitten_token += 1
	_kitten_reveal = {}
	_kitten_overlay.visible = false
	_defuse_phase = ""
	_start_defuse_timer(0)
	_defuse_time_left = 5.2
	_refresh()
	await get_tree().process_frame
	await get_tree().process_frame
	_update_defuse_target()
	if _defuse_layer == null or not _defuse_layer.visible:
		failures.append("v1.35 defuse layer not visible")
	else:
		if _defuse_layer.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			failures.append("v1.35 defuse layer blocks touches")
		if _defuse_layer.get_index() >= _game_panel.get_index():
			failures.append("v1.35 defuse layer not below game panel")
		# v1.39: ring/clock/progress share the dial centre; ring is
		# a perfect circle of radius 0.66*0.94*body radius, body is
		# drawn at a uniform scale, numerals are English serif 06.
		if absf(_defuse_layer.center.x - 360.0) > 1.0:
			failures.append("v1.39 large bomb not screen-centred")
		if absf(_defuse_layer.ring_radius()
				- _defuse_layer.radius * 0.66 * 0.94) > 0.01:
			failures.append("v1.39 countdown ring radius wrong")
		if _defuse_layer.display_text() != "%02d" % int(ceil(
				maxf(0.0, _defuse_time_left))):
			failures.append("v1.39 countdown text not synced: "
				+ _defuse_layer.display_text())
		if absf(_defuse_layer.fraction
				- clampf(_defuse_time_left / 7.0, 0.0, 1.0)) > 0.02:
			failures.append("v1.39 fraction not synced to real 7s timer")
		if _defuse_layer.radius < 150.0:
			failures.append("v1.39 bomb too small on tall screen r=%.0f"
				% _defuse_layer.radius)
		if _defuse_layer.get("drag_start") != null \
				or _defuse_layer.get("arrow_tip") != null:
			failures.append("v1.36 drag path state still present")
		if DEFUSE_TIMER_SEC != 7.0 or DEFUSE_READY_SEC <= 0.0:
			failures.append("v1.39 defuse timer != full 7s after ready")
		if not selected_ids.is_empty():
			failures.append("v1.36 DEFUSE auto-forwarded/selected")
		# Full-size piles: bomb never shrinks deck/discard.
		if _deck_global_rect().size.distance_to(PILE_SIZE) > 2.0 \
				or _discard_global_rect().size.distance_to(PILE_SIZE) > 2.0:
			failures.append("v1.36 piles shrunk deck=%s discard=%s"
				% [_deck_global_rect().size, _discard_global_rect().size])
		# Fuse rises through the deck/discard gap, flame visible.
		var gap_x := (_deck_global_rect().end.x
			+ _discard_global_rect().position.x) * 0.5
		if absf(_defuse_layer.fuse_tip().x - gap_x) > 42.0:
			failures.append("v1.39 fuse flame not in pile gap x=%.0f gap=%.0f"
				% [_defuse_layer.fuse_tip().x, gap_x])
		if _discard_global_rect().position.x <= _deck_global_rect().position.x:
			failures.append("v1.35 discard not right of deck")
	if not ("خنثی‌ساز" in _defuse_hint_label.text):
		failures.append("v1.35 banner terminology wrong")
	if _defuse_target.get_global_rect().intersects(
			_players_row.get_global_rect()):
		failures.append("v1.35 banner overlaps profiles")
	if _defuse_target.get_global_rect().intersects(
			_deck_global_rect()):
		failures.append("v1.35 banner overlaps piles")
	if PROFILE_SIZE != Vector2(272, 296):
		failures.append("v1.35 profile size not enlarged")
	var header_av135 = _player_widgets[0].get("avatar") as Control
	if header_av135 == null \
			or header_av135.custom_minimum_size.x < 80.0:
		failures.append("v1.35 header profile avatar not enlarged")
	if _game_panel.get_theme_constant("margin_top") < 24:
		failures.append("v1.35 top safe area missing")
	# Drag DEFUSE through the visual layer onto the discard.
	var defuse_id135 := -1
	for c135 in engine.state.player_by_id(0).hand:
		if c135.card_name == EKCard.DEFUSE:
			defuse_id135 = c135.id
	if defuse_id135 < 0:
		failures.append("v1.36 DEFUSE missing from hand")
	else:
		var dp135 := _card_strip_global(defuse_id135)
		_fan_press(dp135, _card_in_hand(defuse_id135))
		_fan_motion(dp135 + Vector2(0, -60), Vector2(0, -300))
		_fan_motion(_discard_global_rect().get_center(),
			Vector2(0, -300))
		_fan_release(_discard_global_rect().get_center())
		if _defuse_phase != "position":
			failures.append("v1.36 drag DEFUSE to discard failed phase=%s"
				% _defuse_phase)
		if _defuse_layer.mode != "defused":
			failures.append("v1.39 defuse did not enter safe-exit state")
	fast_mode = true
	# ---- v1.38 responsive fan + profiles + removals ----
	# Pure metrics across common phone aspects (box heights are
	# the hand area each aspect leaves; width is the 720 logical
	# canvas minus margins). 9 cards must use tall room instead
	# of the old ~148x208 width cap, on every aspect.
	var m_tall9 := _fan_metrics(9, Vector2(684, 575), true, 1606.0)
	var m_norm9 := _fan_metrics(9, Vector2(684, 391), true, 1280.0)
	var m_short9 := _fan_metrics(9, Vector2(684, 300), true, 1152.0)
	if (m_tall9["card_size"] as Vector2).y < 300.0 \
			or float(m_tall9["spacing"]) < 64.0:
		failures.append("v1.38 tall 9-card fan still small %s strip %.0f"
			% [m_tall9["card_size"], float(m_tall9["spacing"])])
	if (m_norm9["card_size"] as Vector2).y < 235.0 \
			or float(m_norm9["spacing"]) < 64.0:
		failures.append("v1.38 normal 9-card fan still small %s"
			% [m_norm9["card_size"]])
	if (m_short9["card_size"] as Vector2).y < 175.0:
		failures.append("v1.38 short 9-card fan too small %s"
			% [m_short9["card_size"]])
	if (m_tall9["card_size"] as Vector2).y \
			<= (m_norm9["card_size"] as Vector2).y \
			or (m_norm9["card_size"] as Vector2).y \
			<= (m_short9["card_size"] as Vector2).y:
		failures.append("v1.38 fan does not scale with aspect")
	for spec138 in [[14, 391.0, 1280.0], [20, 575.0, 1606.0],
			[35, 391.0, 1280.0], [50, 391.0, 1280.0],
			[50, 575.0, 1606.0]]:
		var mm138 := _fan_metrics(int(spec138[0]),
			Vector2(684, float(spec138[1])), true, float(spec138[2]))
		var cs138: Vector2 = mm138["card_size"]
		var total138 := cs138.y + float(mm138["row_step"]) \
			* float(int(mm138["rows"]) - 1)
		var row_w138 := cs138.x + float(mm138["spacing"]) \
			* float(int(mm138["max_row"]) - 1)
		if float(mm138["spacing"]) < 42.0 or total138 > float(spec138[1]) \
				or row_w138 > float(mm138["avail_w"]) + 1.0:
			failures.append("v1.38 fan metrics overflow n=%d strip %.0f total %.0f row %.0f"
				% [int(spec138[0]), float(mm138["spacing"]),
				total138, row_w138])
	# Header profiles: 5 players tall >=76, short >=68, fewer larger.
	if _header_avatar_size(5) < 76.0 or _header_avatar_size(2) < 88.0:
		failures.append("v1.38 header profiles not enlarged")
	# Pending on public table: card once (discard), bar only centre.
	start_game([
		{"kind": "human", "difficulty": "", "name": "حسین", "avatar": 0},
		{"kind": "ai", "difficulty": "medium", "name": "بازیکن ۲", "avatar": 1},
		{"kind": "ai", "difficulty": "hard", "name": "بازیکن ۳", "avatar": 2},
	], 20261228, PENDING_WINDOW_MS, "table", [0, 1, 2])
	engine.state.play_order = [0, 1, 2]
	engine.state.current_pos = 0
	engine.state.player_by_id(0).hand = [
		EKCard.new(8501, EKCard.SEE_THE_FUTURE, 0),
		EKCard.new(8502, EKCard.SKIP, 0)]
	_hand_order[0] = [8501, 8502]
	apply_ui_action({"type": "play_card", "player_id": 0,
		"card_id": 8501})
	table_public = true
	viewer_id = -1
	_game_panel.visible = false
	_table_panel.visible = true
	_rebuild_table()
	_refresh_table()
	await get_tree().process_frame
	await get_tree().process_frame
	var centre_cards138 := 0
	for node138 in _table_panel.find_children("*", "Control", true, false):
		# Pile top/previous cards are legitimate; a duplicate
		# pending card would be an EKCardView outside the piles.
		if node138 is EKCardView and not _table_piles.is_ancestor_of(node138):
			centre_cards138 += 1
	if not engine.pending_open() or centre_cards138 != 0 \
			or not _table_bar.visible:
		failures.append("v1.38 pending duplicate centre card cards=%d bar=%s"
			% [centre_cards138, str(_table_bar.visible)])
	# ---- v1.39 unified mechanical bombs ----
	# Small bomb: exact English percent, band colours, smooth ring,
	# fuse physically shortening toward the collar as risk rises.
	var bomb139 := EKKittenGauge.new(Vector2(110, 177))
	add_child(bomb139)
	bomb139.show_caption = false
	bomb139.set_percent(75, "")
	if bomb139.display_text() != "75%":
		failures.append("v1.39 small bomb text != 75%")
	var col19 := EKBombVisual.risk_color(19.0)
	var col20 := EKBombVisual.risk_color(20.0)
	var col49 := EKBombVisual.risk_color(49.0)
	var col50 := EKBombVisual.risk_color(50.0)
	if not (col19.g > col19.r and col20.r > col20.g
			and col49.r > col49.g and col50.r > col50.g * 2.5):
		failures.append("v1.39 risk band colours wrong")
	if absf(bomb139.ring_radius()
			- bomb139.body_radius() * 0.66 * 0.94) > 0.01:
		failures.append("v1.39 small ring radius wrong")
	bomb139._display_fraction = 0.0
	var fuse_low139 := bomb139.fuse_tip_position()
	bomb139._display_fraction = 1.0
	var fuse_high139 := bomb139.fuse_tip_position()
	var collar139 := bomb139.bomb_center() + Vector2(0.02, -1.04) \
		* bomb139.body_radius()
	if fuse_high139.distance_to(collar139) \
			>= fuse_low139.distance_to(collar139):
		failures.append("v1.39 small fuse does not shorten with risk")
	bomb139.set_percent(100, "")
	bomb139._display_fraction = 0.0
	bomb139._process(0.05)
	if bomb139.display_fraction() <= 0.0 \
			or bomb139.display_fraction() >= 1.0:
		failures.append("v1.39 small ring does not move smoothly")
	if bomb139.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		failures.append("v1.39 small bomb blocks touches")
	bomb139.queue_free()
	# Uniform scale only: destination rect / texture size identical
	# in x and y for both approved variants.
	for large139 in [false, true]:
		var tex139 := EKBombVisual.large_texture() if large139 \
			else EKBombVisual.small_texture()
		if tex139 == null or EKBombVisual.serif_font() == null:
			failures.append("v1.39 bomb artwork/serif font missing")
		else:
			var rect139: Rect2 = EKBombVisual.body_rect(large139,
				Vector2(360, 700), 150.0)[0]
			var sx139 := rect139.size.x / tex139.get_size().x
			var sy139 := rect139.size.y / tex139.get_size().y
			if absf(sx139 - sy139) > 0.0001:
				failures.append("v1.39 bomb texture stretched non-uniformly")
	# Large bomb state machine: entrance bounce, fuse travel in
	# sync with fraction, defused freezes/extinguishes, exploded
	# is a distinct aftermath at 00.
	var layer139 := EKDefuseLayer.new()
	add_child(layer139)
	layer139.set_state(Vector2(360, 800), 160.0, 1.0, "07", Rect2())
	layer139.restart_entrance()
	if layer139.mode != "counting" or layer139.display_text() != "07" \
			or layer139._entrance_scale() >= 0.9:
		failures.append("v1.39 entrance/ready state wrong")
	layer139._enter = 0.7
	if layer139._entrance_scale() <= 1.0:
		failures.append("v1.39 entrance has no cinematic bounce")
	layer139._enter = 1.0
	var tip_full139 := layer139.fuse_tip()
	layer139.set_state(Vector2(360, 800), 160.0, 0.25, "02", Rect2())
	var tip_low139 := layer139.fuse_tip()
	var collar_l139 := Vector2(360, 800) + Vector2(0.10, -1.02) * 160.0
	if tip_low139.distance_to(collar_l139) \
			>= tip_full139.distance_to(collar_l139):
		failures.append("v1.39 large fuse does not shorten with time")
	layer139.play_defused()
	if layer139.mode != "defused" or layer139.display_text() != "02" \
			or not layer139.is_animating_exit():
		failures.append("v1.39 defused safe-exit state wrong")
	layer139.restart_entrance()
	layer139.set_state(Vector2(360, 800), 160.0, 0.0, "00", Rect2())
	layer139.play_exploded()
	if layer139.mode != "exploded" or layer139.display_text() != "00":
		failures.append("v1.39 exploded aftermath state wrong")
	if layer139.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		failures.append("v1.39 large bomb blocks touches")
	layer139.queue_free()
	# FX caps: cinematic explosion stays inside the particle budget.
	var fx139 := EKFXLayer.new()
	add_child(fx139)
	fx139.burst(Vector2(360, 700), "explosion")
	if fx139.particle_count() <= 40 \
			or fx139.particle_count() > EKFXLayer.MAX_PARTICLES:
		failures.append("v1.39 explosion particles out of budget %d"
			% fx139.particle_count())
	fx139.queue_free()
	get_tree().root.size = Vector2i(720, 1280)
	fast_mode = true
	if failures.is_empty():
		print("UI SMOKE PASS actions=%d saw_pending=%s log_lines=%d phase=%s"
			% [actions, str(saw_pending), game_log_lines,
			engine.state.phase])
		return true
	for f in failures:
		print("UI SMOKE FAIL: ", f)
	return false

