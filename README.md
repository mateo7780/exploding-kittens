# Exploding Cats — Godot 4

Offline card game. Stage 2: **pure-logic core engine**. Stage 3: **Persian
UI + Pass & Play** (main menu, game table, pass-device cover, Nope window,
target/future/defuse overlays, result screen). Rules are implemented exactly
as extracted in stage 1 from the fan-made source
(`../REPORT_FA.md`, `../rules-extract.json`, DomiIRL/exploding-kittens
@ `0af5be3`). Project name is "Exploding Cats".

**Artwork:** at Hosein's instruction the original card images from the
cloned source repo are used (`assets/cards/`, see `assets/cards/NOTICE.md`
for the honest licence status: they are scans of the official printed
cards; the source repo's MIT licence covers its code, not necessarily this
artwork; this is a private/offline build). A coloured procedural fallback
face is kept for any missing image. Font: Vazirmatn (OFL 1.1, licence in
`assets/fonts/OFL.txt`) — Godot's default font has no Persian glyphs.

## Layout

```
project.godot            Godot 4.4, mobile renderer, 720x1280 portrait
data/cards.json          card catalog (counts, variants, effects)
data/rules.json          setup / turn flow / edge cases, machine-readable
scripts/core/
  card.gd                EKCard — {id, name, variant}, sort order
  player.gd              EKPlayer — hand + queries (pairs, sorted hand)
  deck.gd                EKDeck — base-deck composition, seeded shuffle
  game_state.gd          EKGameState — full state, view_for() hidden-info view
  rules_validator.gd     EKRulesValidator — validate_action(), legal_moves(), can_nope()
  turn_manager.gd        EKTurnManager — turns-remaining counter, Attack stacking
  game_engine.gd         EKGameEngine — setup, actions, pending/Nope window, events
scripts/ui/
  main.gd                menu + table + overlays + pass-&-play + AI driving
  card_view.gd           EKCardView — artwork face / coloured fallback
  card_catalog.gd        Persian names, colours, artwork lookup
scenes/main.tscn         main scene (portrait 720x1280, touch-first)
assets/cards/            card artwork copied from source repo (see NOTICE.md)
assets/fonts/            Vazirmatn Regular/Bold (OFL)
tests/run_tests.gd       headless core test suite (432 checks)
tests/ui_smoke.gd        headless UI smoke test
```

## Run tests

```
godot --headless --path . --import          # once, registers global classes
godot --headless --path . --script tests/run_tests.gd
# RESULT: 432 passed, 0 failed   (exit code 0)
godot --headless --path . --script tests/ui_smoke.gd   # or: -- --smoke
# UI SMOKE PASS ...   (exit code 0)
godot --path .          # play (menu -> 2-5 slots Human/AI -> start)
# screenshots (needs a display or Xvfb):
xvfb-run godot --rendering-driver opengl3 --path . -- --screenshot-game=/tmp/game.png
# also --screenshot-menu=... and --screenshot-cover=...
```

Verified with Godot 4.4.1-stable (linux x86_64).

## Engine API (for UI/AI builders)

```gdscript
var engine := EKGameEngine.new()
engine.setup(player_count, seed, names, config)  # 2..5 players; seed 0 = random
engine.legal_moves(player_id)        # Array of action Dictionaries
engine.apply_action(action)          # -> {ok, error, events}; illegal = no state change
engine.view_for(player_id)           # hidden-info-safe state for rendering / bot input
engine.acting_player_id()            # who must act; -1 during Nope window / game over
engine.advance_time(delta_ms)        # drive the Nope-window clock (UI: from _process)
engine.drain_events()                # queued event Dictionaries
engine.event_emitted.connect(...)    # same events as a signal
```

Convenience wrappers: `play_card`, `play_cat_pair`, `play_nope`, `draw_card`,
`choose_target`, `give_card`, `close_future`, `defuse(player, insert_index)`,
`resolve_pending_now()`.

Action dictionaries: `play_card{player_id,card_id}`,
`play_cat_pair{player_id,card_id,second_card_id}`, `play_nope{...}`,
`draw_card{player_id}`, `choose_target{player_id,target_id}`,
`give_card{player_id,card_id}`, `close_future{player_id}`,
`defuse{player_id,insert_index}` (legal moves enumerate every index
`0..draw_pile.size()`).

Config: `pending_window_ms` (default 3000, as source) and
`auto_resolve_pending` (default false). The engine owns no real timer: the
caller advances its clock. For bots/headless play, either jump the clock
past expiry after giving bots a chance to Nope, or set
`pending_window_ms=0` / `auto_resolve_pending=true` to resolve immediately
(Nope then impossible). Events carry `visible_to` when private (drawn card,
stolen/given card, future view); absent means public. The defuse insert
position is deliberately not in any event.

## Rules implemented

- 2–5 players, play order shuffled once; 45-card base deck; hand = 7 from
  deck + 1 forced Defuse; then extra Defuses `min(6-N, 2)` and Exploding
  Kittens `N-1` shuffled into the draw pile (totals 50/52/54/55 cards).
- Play any number of cards, then draw (top = index 0) to end the turn.
- Every non-Nope play discards the card(s) immediately (cat pair: both) and
  opens a pending window (default 3000 ms); the effect resolves on expiry
  unless Noped. Nope toggles cancellation, restarts the window; you cannot
  Nope your own un-noped card or Nope right after your own Nope, but may
  re-Nope after someone else. Noped cards stay in the discard, turn continues.
- Attack: end your turn(s) without drawing; next alive player owes 2 turns,
  stacking 4/6/8 (source counter: `turns_remaining += 3`, end-of-turn
  decrement; `owed_turns = max(1, counter-1)`). Attacking after completing
  one owed turn passes remaining+2. Skip closes exactly one owed turn.
- Favor: target (alive, ≥1 card) chooses a card to give; single valid
  target auto-selected; unplayable with no valid target. Cat pair (same
  variant) is the only combo: steal 1 random card from a chosen valid
  target. If all targets vanish during the Nope window, the effect fizzles
  (as in source).
- Shuffle; See the Future (top 3, private, order unchanged, close to
  continue); Defuse reinsert at chosen index `0..size` (0 = top), then turn
  ends; empty-pile defuse auto-reinserts on top with no prompt.
- Kitten without Defuse: eliminated, whole hand to discard, turn passes;
  last alive player wins. Empty-pile draw eliminates (source guard).

## Deviations from source

1. **Cat cards: 5 variants × 4 copies** instead of the source bug
   (4 variants × 5; variant 4 artwork never dealt). Total stays 20.
   Nope stays ×4 exactly as the source deck (its 5th artwork unused).
2. **Explicit action results** `{ok, error}` instead of the source's
   catch-and-log silent no-op. State is unchanged on illegal actions either
   way; this is an API improvement, not a rules change.
3. **Elimination while owing turns**: owed turns are discarded and the next
   player starts with 1 (source counter could keep a dead player current;
   the extract specifies the turn passes).
4. No lobby/networking/chat/player-removal (multiplayer-only in source);
   no optional open-cards/spectator rules (can be added to `view_for`).

## UI / Pass & Play (stage 3)

- Menu: 2-5 slots, each Human / AI Easy / AI Medium / AI Hard with an
  editable name, Persian how-to-play summary, big touch buttons.
- Table: only the current viewer's hand is rendered (`view_for`), draw pile
  + count, discard top, other players as panels with hand counts / alive /
  owed-turns, public-only event log (private events with `visible_to` never
  reach the log), tap a card for its Persian description, Play / Draw
  buttons, cat-pair selection (tap two matching cats).
- Overlays: Nope window (5 s countdown bar, a named Nope button per
  eligible human, "nobody Nopes" fast-forward; bots decide via the AI),
  target choice (favor / cat pair), See-the-Future peek (private), Defuse
  insert position (slider + top/middle/bottom presets), favor give-card
  banner over the hand, result screen (play again / menu).
- Privacy: with 2+ humans a pass-device cover hides the hand between human
  turns (also before favor-give / future / defuse stages for a different
  human); on `NOTIFICATION_APPLICATION_FOCUS_OUT` / paused a privacy cover
  appears immediately and the Nope clock freezes. AI turns run
  automatically with delays and public announcements, no hand reveal
  (with a single human, their own hand stays visible during AI turns).
- Sound: one tiny generated UI click (no audio exists in the source).
- AI hookup: `scripts/ai/game_ai.gd` (class `EKAI`, static
  `choose_action(engine, player_id, difficulty) -> Dictionary`, difficulty
  `"easy"/"medium"/"hard"`, `{}` = pass in a Nope window) is used when
  present and loadable; otherwise a simple legal-move fallback picker in
  `main.gd` drives the bots, so the UI works with or without the AI module.

## Stage 5 — Android APK + source snapshot (2026-12-25)

- Tests (Godot 4.4.1 headless): core `432 passed, 0 failed`; AI
  `881 passed, 0 failed` (210 bot-vs-bot games); UI smoke PASS.
- Android: `export_presets.cfg` preset "Android", package
  `ir.zenmax.explodingcats`, version 1.0 (code 1), portrait, min SDK 21 /
  target SDK 34 (Godot 4.4.1 template), **no permissions at all** (no
  INTERNET — fully offline), arm64-v8a only (armeabi-v7a dropped so the
  debug APK stays under Telegram's bot upload limit; Hosein's phone is
  arm64), debug-keystore signed. Exported APK:
  `publish/ExplodingCats-1.0.apk` (not in this repo snapshot).
- **Snapshot note:** this GitHub snapshot contains only UTF-8 text
  (`.gd`/`.gd.uid`, `.tscn`, `project.godot`, `export_presets.cfg`, data
  JSON, README/NOTICE/OFL, and `.import` metadata). Omitted binaries,
  kept locally only: the 42 card images under `assets/cards/` (see
  `assets/cards/NOTICE.md` for licence status), the two Vazirmatn `.ttf`
  fonts, `icon.png`, the `.godot/` import cache, and `publish/` (APK).
  To rebuild from this snapshot, restore those binaries at the same
  paths first.

## v1.1 — Table mode update (2026-12-25)

Approved by Hosein after on-phone discussion of the Nope information leak:

- **Modes:** solo vs bots, pass-and-play, and **table mode** (phone in the
  middle of the table). Pre-game seating screen: profile cards at each
  seat (2-5 layouts, rotated toward the player), tap two cards to swap
  seats; play follows physical seat order with a random starter.
- **Public table view:** per-player profile cards (colour/avatar/name,
  hand count, owed turns, greyed when eliminated), current-player
  highlight, next-player badge, direction arrow (engine `direction`
  var ready for a future Reverse card; none in base game). The phone is
  picked up only for private actions (own hand, favor give, future peek,
  defuse, target choice).
- **Nope privacy:** fixed 4 s always-on reaction window after every card
  play — identical duration whether or not anyone holds a Nope, never
  closes early, no named reactors. Every player has their own «نه!»
  button that always looks active; pressing it without a Nope (or as the
  actor) gives the identical bluff animation and reveals nothing.
  Original rule kept: any non-actor may Nope.
- **Target choice:** Favor and cat-pair steal let the player choose the
  target in 3+ player games (single valid target auto-selects).
- **Fan hand:** overlapping fan of large cards; tap raises/enlarges,
  drag up plays, drag sideways reorders/browses with inertia.
- Tests: core 432, AI 881, table/Nope-privacy/target 56
  (`tests/table_tests.gd`), UI smoke PASS.
- Android v1.1 (code 2), package `ir.zenmax.explodingcats`, no
  permissions, debug-signed, arm64. APK `publish/ExplodingCats-1.1.apk`
  (binaries omitted from snapshot as before). Screenshots (seating /
  table / fan) taken under Xvfb; emoji glyphs show as tofu there —
  on-phone rendering still to be confirmed by Hosein.

## v1.2 — Privacy cover fix + table/fan feel (2026-12-25)

- Fixed privacy-cover bug Hosein caught on his phone: fan cards
  (z_index up to 200) drew above the «دست‌ها مخفی شدند» cover. Overlays
  now z_index=1000 (z_as_relative=false) and the hand box/title are
  hidden under the cover; smoke assertions guard the z-order and the
  cover screenshot shows no hand at all.
- Free-drag seating: profile cards can be dragged anywhere around the
  table; turn order = clockwise angle order (`order_from_positions`),
  card rotation follows position. Direction arrow on the table.
- Larger fan cards on a felt-green table; settings button.
- Tests: core 432, AI 881, table 60, UI smoke PASS.
- Android v1.2 (code 3), no permissions, debug-signed, arm64:
  `publish/ExplodingCats-1.2.apk`, sha256
  4ece2d51611831c657365c31d56a982bf04d90851baeb143a0b9818072b9580a.
  On-phone feel/rendering still to be confirmed by Hosein.

## v1.4 — Touch intent, no centre-phone lock (2026-12-26)

- No centre-phone lock: after a private action the public table (with
  per-player Nope buttons) returns immediately; only secret choices
  (defuse reinsert position, future peek, target choice) stay private.
- Hand touch intent: sliding over the fan browses (card under finger
  enlarges, nothing attaches); holding still 300ms picks the card up;
  neighbours part around the preview slot and releasing in the hand
  commits the reorder. Dragging a picked playable card into the centre
  play zone and releasing plays it; a cat pair shows a translucent x2
  ghost partner. Tap still selects, play button still works.
- Draw by pulling the top deck card toward your hand: release past the
  110px threshold (or short-tap the deck) to draw, release earlier and
  it snaps back. The drawn face flips privately in the drawer's hand;
  bots visibly pull a face-down card back to their seat.
- Exploding kitten is revealed publicly first (hand hidden under the
  reveal); only the defuse reinsert position stays secret.
- Table layout + per-player Nope fixed window kept from v1.3.
- Tests: core 432, AI 881, table 60, UI smoke PASS (incl. v1.4 browse/
  pickup/ghost/play-zone/deck-pull snap-back+commit/kitten assertions).
  Screenshots (seating/table/fan/cover/browse/pickup/playzone/catpair/
  deckpull/kitten) reviewed under Xvfb; emoji tofu there only.
- Android v1.4 (code 5), no permissions, debug-signed, arm64:
  `publish/ExplodingCats-1.4.apk` (28,904,379 bytes), sha256
  8f8a3622bff77213a1a74d2afb6cb692371f852f8b3d1babccde1237d5f9648a.
  On-phone test still pending Hosein's report.

## v1.6 — Kitten panel off-screen fix (2026-12-26)

- Hosein's phone photo: kitten reveal panel cut off at the bottom,
  «فهمیدم» button below the screen edge, game stuck. Cause: overlay
  full-rect anchors kept stale offsets on tall (expand-aspect)
  viewports. `_full_rect()` now resets anchors AND offsets for all
  overlays and full-screen panels; kitten card slightly smaller.
- Smoke test asserts kitten panel + button inside a 720x1600 tall
  viewport and every overlay exactly covering it.

## v1.7 — Peek, Nope freeze, defuse timer, explosion summary (2026-12-26)

- Peek: multi-human hand visible only while a thumb holds an edge
  anchor (lower third, clear of bottom edge); release hides instantly
  and cancels drag; public coloured frame + name while open; hand
  closes after play/draw so the phone is the public stage.
- Nope freeze: big countdown + "everyone freeze" on reaction window
  (overlay and table centre); fixed window/privacy rules unchanged.
- Draw suspense beat before every draw commits; kitten-chance gauge
  (kittens/deck %) beside the piles, green-to-red.
- Defuse self-play: 6s countdown after public kitten reveal; human
  drags Defuse to centre (Pass & Play timer starts on ready tap;
  anchor release hides hand but timer keeps running), then secret
  reinsert choice. Expiry explodes holding the Defuse (core
  defuse_timeout). Bots react after a difficulty delay and can miss.
- Explosion summary 5s (tap to skip): who exploded, players/deck/
  kittens/chance remaining; winner screen after it.
- Visual uplift: warm wooden radial table, gold-framed panels, tilted
  piles, action buttons clear of the bottom edge.
- Tests: core 441, AI 881, table 60, UI smoke PASS (incl. v1.7 peek/
  gauge/defuse-timeout/explosion assertions). Screenshots normal +
  tall 720x1600 reviewed under Xvfb; emoji tofu there only.

## v1.8 multitouch + large hand
- Real multitouch everywhere via touch-index router: Peek anchor held
  with one thumb while another finger browses/picks up/plays cards,
  pulls the deck, taps buttons/overlays, drags seats/slider, scrolls
  menu. Anchor release cancels gestures and hides the hand.
- Large hand: cards shrink dynamically past 8 cards (14 cards fit with
  readable strips), browse enlarge stronger, horizontal fan slide
  browses without grabbing; vertical pull still picks up (no timer).
- Tests: core 441, AI 881, table 60, UI smoke PASS incl. two-touch
  anchor+play/deck/button/cancel and 14-card hand assertions.

## v1.9 table stage (Hosein's design)
- Phone centre-table is the neutral stage: no popup window and no
  guide text during reaction/steal — only a draining timer bar.
- Every Nope-able action (incl. Shuffle): 3s reaction bar on the
  table with per-player coloured circles. Pressing your own circle
  stops the bar and starts your 4s claim timer: hand opens privately
  (peek-anchor finger gate, identical for a bluff), drag your Nope
  to the centre to play it; expiry resolves the original action.
  Bots press their circle (pulse) then play inside the window.
- Favor steal: victim shown highlighted on the table, hand hidden
  until they press their circle and hold the anchor; 5s to give a
  card (bar keeps draining if the finger lifts) or the engine gives
  a random card to the thief.
- Tests: core 441, AI 881, table 60, UI smoke PASS incl. v1.9
  bar-only pending, circle, real+bluff claim, steal give assertions.
  Screenshots normal + tall 720x1600 in screenshots/v19/ reviewed.

## v1.10 thumb zone + no pass window
- Per-player coloured thumb zone (named anchor): hold to reveal your
  own hand. Drag a card out and lift the thumb — only that card stays
  visible, the rest of the hand hides; return/cancel it and it
  re-hides; re-pressing the thumb reopens the hand with the same
  single dragged card (no duplicate).
- The blocking «من بازیکن فلان هستم» window is gone: turn changes
  show a brief non-blocking «نوبت …» banner, the active seat stays
  highlighted and the anchor carries the player's colour and name.
  The background privacy cover remains.
- Tests: core 441, AI 881, table 60, UI smoke PASS incl. v1.10
  thumb-release held card, re-press no-duplicate, return re-hide,
  no-window/banner assertions. Screenshots normal + tall 720x1600
  in screenshots/v110/ reviewed; emoji tofu in Xvfb only.

## v1.11 graphic fixes
- Exact seat-to-seat turn arrow, draw flight straight into the hand,
  two-row fan for large hands (third row only when very big), centre
  piles exactly centred and fan-card sized.

## v1.12 arrow direction + smooth browse + race guards
- Turn arrow starts at the previous player and points at the current
  player («نوبت رسید به این»), table and game views.
- Fan browse root-cause fix: hit-testing used live animated card
  rects, so enlarging a card moved its own centre and selection
  oscillated between neighbours (flicker, hard horizontal slide).
  Now stable slot geometry + continuous 2D focus with hysteresis;
  enlarge/lift are distance weights, smoothed frame-rate
  independently, no hand rebuild per motion event. Verified by
  simulated horizontal drags at 8/14/20 cards (monotonic per row,
  boundary jitter cannot flip, same view instances).
- Race audit: token-owned async state (peek snap, AI move, draw
  suspense/reveal, bot defuse), idempotent timer expiry
  (claim/steal/defuse), committed actions and viewer changes cancel
  stale gestures atomically, tweens bound to their nodes, kitten
  dismiss double-tap guard, stale AI busy flag cannot stall a new
  game. Tests: core 441, AI 881, table 60, UI smoke PASS.
  Screenshots normal + tall 720x1600 in screenshots/v112/ reviewed.

## v1.13 single thumb zone, draw insert, table-only with bots

- Thumb zone: ONE zone only, middle of the left edge (higher than the
  old lower-third strips); the right anchor is gone. Held-card and
  multitouch behaviour unchanged.
- Draw insert: the drawn card slides along a soft arc into its exact
  fan slot while neighbours part; the hand never suddenly disappears
  and the card never returns to the deck. The face flips privately
  only while the hand is open; with the hand hidden it travels
  face-down into the hand position.
- Drawing from the centre deck no longer requires holding the thumb.
- Pass & Play removed entirely: table mode is the only mode, and in
  table setup every seat can be human or a bot (easy/medium/hard).
  Menu has no mode selector; at least one human is enforced.


## v1.19 fixed rim arrows + ten avatars
- Turn arrows fixed at eight positions around table rim; moving seats
  never moves them, direction shown by sequential blinking, subtle/few.
  2-player fixed spacing prevents overlap.
- Five new original avatars (pirate, astronaut, crown, ninja, wizard)
  added to original five; ten selectable per player pre-game.
- Dark wood classic, original card images/shape unchanged.

## v1.21 no seat rectangles, always-on dynamite timer, visible heat
- Seat profile rectangles removed in every state/colour (blue
  next-player, red steal-victim); buttons focus_mode none. Turn =
  avatar gold halo, steal = draining bar only.
- Kitten drawn: dynamite timer always runs full 6s countdown even
  with no Defuse (human + bots), then explodes on expiry; Defuse
  played in time defuses as before. Core stage_data.has_defuse.
- Dynamite heat visibly scales: heat floor + full by ~50%, stronger
  glow/core/sparks; ~27% clearly orange/sparking, higher red-hot.
- Tests: core 444, AI 881, table 60, UI smoke PASS. Screenshots
  screenshots/v121/ normal + tall 720x1600 reviewed.

## v1.22 public target windows, 3D piles/gauge, scroll-focus fan
- Cat-pair steal («از چه کسی بدزدی؟») and Favor («از چه کسی لطف
  بخواهی؟») target windows are public: they show WITHOUT holding
  the thumb, the thumb zone is not offered, and the hand is forced
  hidden while the window is open. See the Future and the private
  give-card choice keep the thumb behaviour.
- Centre draw/discard piles slightly larger (game 214x300, table
  150x210, seating 162x227) with layered stack edges + contact
  shadow that follow the real pile height (empty discard flat).
  Original card images/shape unchanged.
- Unified gauge+dynamite depth pass: contact shadow, bevelled
  brass dial rim, glass highlight, needle shadow, cylindrical
  stick shading, band/plate shadows. Heat/spark behaviour unchanged.
- Fan hand cards larger (208x291, was 196x274); focus enlarge/lift
  only during a horizontal scroll (never on press/tap), focused
  card bigger/higher (x1.44, lift 154; large hands x1.46/126),
  neighbours part sideways, continuous weights (no flicker),
  large-hand rows/readability kept, no clipping normal or tall.
- Tests: core 444, AI 881, table 60, UI smoke PASS incl. v1.22
  target-privacy (visible without peek, hand hidden, future still
  private), pile size/depth, gauge depth, focused scale/lift
  assertions. Screenshots screenshots/v122/ normal + tall
  720x1600 reviewed (menu/table/seating/fan/browse/large hand/
  target steal+favor/future-private/gauge).
- Android v1.22 (code 23), no permissions, debug-signed, arm64:
  `publish/ExplodingCats-1.22.apk` (30,563,868 bytes), sha256
  1ae3cc98e1c897c80234869bc5b06fe34bf2e33b16ada235e85f68496f94ba92.
  On-phone test still pending Hosein's report.

## v1.23 single layered fan focus (multi-row)
- Horizontal fan scroll: exactly ONE card lifts/enlarges. The old
  1.55-slot distance falloff lifted overlapping neighbours together
  («دو کارت روی هم با هم فوکوس میشن»). Now only _browse_id gets
  lift/scale; neighbours in any row only part sideways.
- Layered hit-test on stable slots: finger y selects the row
  (topmost band containing y; lower rows draw above upper), finger
  x selects the slot by nearest fixed centre in that row (tie ->
  right/top card). A shared overlap area belongs to one card.
- Hysteresis on fixed centres: same-row switch needs finger x past
  the centre midpoint +4px; row switch needs y past the row
  midpoint +8px. Boundary jitter cannot flip; rows never co-focus.
- Pickup takes the single focused card, not a boundary neighbour.
- Tests: core 444, AI 881, table 60, UI smoke PASS incl. v1.23
  simulated drags at 14/20 cards (multi-row): at every step at
  most one enlarged card and it is _browse_id, monotonic sequence,
  boundary jitter inert, overlap hit-test returns topmost card.
  Screenshots screenshots/v123/ browse+largefocus normal + tall
  720x1600 reviewed (single lifted card, neighbours flat).
- Android v1.23 (code 24), no permissions, debug-signed, arm64:
  `publish/ExplodingCats-1.23.apk` (30,567,964 bytes), sha256
  33ee7330755fd8c50bacdceebfc8bab4e3eb66738b6131e1d36cee46e46571e1.
  On-phone test pending Hosein's report.

## v1.24 fan drag performance / accuracy / gesture + 50-card layout
- Performance: viewer's hand cached as id->card map (fingerprint
  rebuilt only on change); `_card_in_hand` no longer rebuilds
  `engine.view_for()` per call. One hit-test per browse motion
  (reused for focus + switch), zero view/layout rebuild in the
  motion path (neighbours re-part only when the insert slot
  changes), slot/target dicts reused in place, visible-only view
  writes/animation, settled cards skipped, card-view style cache.
  Measured headless at 50 cards: ~82us script per browse motion,
  ~224us layout+animate per frame (budget 3ms).
- Accuracy: hit owner = topmost VISIBLE card strip (highest-z
  stable slot rect containing the finger), not nearest centre —
  pressing the strip you see now selects that card. The enlarged
  focus card is centred on its visible strip so it stays under
  the finger; parting distance is measured in slot units.
- Gesture: direction lock browse vs pickup; focus freezes once a
  vertical-dominant pull is 12px up (diagonal pull-up grabs the
  browsed card, not the neighbour); pickup threshold 30 -> 24px
  (dominance 0.6 kept); browse hysteresis 7px x / 10px y on the
  strip boundary; reorder insert hysteresis 0.15 slot (row by
  visible band); animation rate 14 -> 18/s; grab point preserved
  on pickup so the card does not jump.
- Layout: 1-5 rows (<=8/16/27/40/50+), card-height floor
  168 -> 100, no 34px spacing floor: a 50-card hand fits inside
  the thumb insets with ~44-46px visible strips (was 87px
  overflow per side). Focus scale from an absolute ~315px visual
  height target for 4-5 row hands. No same-type grouping: every
  card keeps its individual identity/playability (grouping was
  not needed once 5 rows fit). Name strip font shrinks with card
  size. Original card images/shape, dark-wood design, table mode,
  thumb privacy, public target windows, gauge+dynamite, gold
  halo, ten avatars, sound off by default: unchanged. No rule
  changes.
- Tests: core 444, AI 881, table 60, UI smoke PASS incl. v1.24
  deterministic 8/16/20/35/50-card checks (hit accuracy 100% on
  visible strips, browse single-focus monotonic, diagonal pickup
  correct card, reorder boundary jitter 0 flips, play to discard,
  thumb-up privacy, perf counters). Screenshots screenshots/v124/
  menu/table/fan8/fan20/fan50 normal + tall 720x1600 judged
  (5-row 50-card fan fits, focus readable, no clipping; emoji
  tofu in Xvfb only).
- Android v1.24 (code 25), no permissions, debug-signed, arm64:
  `publish/ExplodingCats-1.24.apk` (30,580,252 bytes), sha256
  7691ec2a0dbcdad2b795d6688d41bf3bf00bfdf4cb05d6f46981345b0f060d72.
  On-phone test pending Hosein's report.

## v1.25 — bot-stall fix + full gameplay audit
- Root cause (Hosein screenshots, deck 1 = 100% kitten): drawing
  the kitten with a Defuse when the pile empties auto-defuses in
  the engine (no defuse stage), but the UI unconditionally
  started the defuse timer flow; its coroutine returned without
  clearing the phase gate, and `_drive()` early-returned on that
  gate forever — clean table, bot never acts. Human variant same.
- Fix: defuse flow only when the engine is really in defuse
  stage; auto-defuse shows «خنثی شد!»; plus a progress watchdog
  reconciling every async gate (AI busy, suspense, draw reveal,
  kitten, claim, steal, defuse) against engine truth with
  deadlines and periodic re-drive, so no lost coroutine can
  stall a turn. Second screenshot (bot drew, then froze in
  defuse stage) covered by defuse-deadline recovery.
- Audit fixes: Nope claim expiry resumes the remaining window
  instead of force-resolving (bluff/owner claim cannot shield a
  card; one claim per player per window; bots re-evaluate);
  eliminated player cannot claim; bot Nope sequence fits the 3s
  window with 4 bots; illegal/empty AI action falls back to a
  legal move; pending clock accumulates fractional ms; timers
  pause behind privacy cover/settings/avatar picker/edit-layout
  and async wakes re-check pause; input blocked during draw
  suspense/reveal; defuse reinsert position peek-gated again;
  bot defuse drag-target panel no longer shows on public table;
  return-to-table/menu/start clear peek, gestures and all gates;
  engine setup validation no longer destroys previous game,
  pre-setup calls guarded, view_for deep-copies pending/future.
- Core rules verified vs source (setup counts, attack stacking,
  favor/steal, Nope parity, defuse/elimination/win, deck end):
  no core rule bug found.
- Tests: core 444, AI 881, table 60, UI smoke PASS incl. exact
  screenshot rigs (bot owed 2 hand 1 deck 1 discard 41; bot drew
  hand 4 deck 1 discard 37), gate-injection recovery, claim
  shielding, auto-defuse. Screenshots screenshots/v125/
  menu/table/botturn/botdrew normal + tall 720x1600 judged.
- Android v1.25 (code 26), no permissions, debug-signed, arm64:
  `publish/ExplodingCats-1.25.apk` (30,592,540 bytes), sha256
  c5b6fcd8f7c5efaffb08ac0b9bf9454caef47a64e86ea455cb787fba2c137c7e.
  On-phone test pending Hosein's report.

## v1.26 — all-bot spectator game (seat selection respected exactly)
- Root cause (Hosein screenshots): he set every seat to AI, but
  `_start_from_menu()` enforced "at least one human" and silently
  rewrote seat 1 to human (dropping its avatar too), so its hand
  opened and the bots' game stalled waiting for a human who was
  never chosen.
- Fix (principled, no workaround): the forced-human gate is gone;
  every seat selection is respected exactly and all-AI is a valid
  spectator game — public table only, viewer nobody, no hand ever
  opens, bots play to completion incl. Nope/defuse/Favor/steal.
  Taps on bot «نه!» circles do nothing (bots Nope themselves);
  a bot hand can never enter the private view; `is_human` no
  longer defaults a missing kind to human.
- Regression: smoke checks every seat-kind combination for 2-5
  players (human/easy/medium/hard per seat, 1360 combos) survives
  menu -> configs exactly, plus three full all-bot games (5/2/3
  players) finishing with a winner and no hand opened.
- Tests: core 444, AI 881, table 60, UI smoke PASS. Screenshots
  screenshots/v126/allbots{,-tall}.png judged (spectator table,
  bots mid-Nope-window, no hand; emoji tofu in Xvfb only).
- Android v1.26 (code 27), no permissions, debug-signed, arm64:
  `publish/ExplodingCats-1.26.apk` (30,596,636 bytes), sha256
  729b4acc5aa4ea9f038d894150c7dffdfad4f38543b009387f0de2babed6dfca.
  On-phone test pending Hosein's report.

## v1.27 — Favor choice waits for the target + transfer animation
- Hosein screenshot: Favor was automatic even for a human target —
  a 5s timer bar on the public table, no prompt, random card on
  expiry. Root cause: the v1.9 "steal" gate kept the target on the
  table until they pressed their own «نه!» circle.
- Fix: NO timer for Favor choice, ever. The game waits and goes
  straight to the target player's private view; a prompt banner
  («X از Y «لطف» خواست — شستت رو نگه دار و کارتی که می‌خوای بدی
  رو انتخاب کن») shows even before the thumb is held, the hand
  stays thumb-gated, and nothing moves until the target chooses.
  Bot targets choose via AI. After the give, the requester's turn
  continues (owed turns untouched). Steal stays random (no choice).
- Transfer animation: a card changing hands (Favor give, cat-pair
  steal) flies face-down across the public table from giver seat
  to receiver seat with an «از X به Y» label; the table is held
  during the flight, then the turn flows on. Card face never
  leaks. (Also fixed the same latent 0x0-size bug in bot-draw.)
- Edge tests in smoke: human target waits indefinitely (30s of
  _process, no auto-give), bot target chooses, sole-human target
  prompt+hand, requester owed-2 keeps both turns, transfer
  recorded face-down for Favor and steal.
- Tests: core 444, AI 881, table 60, UI smoke PASS. Screenshots
  screenshots/v127/favor{,-tall}.png + transfer{,-tall}.png judged
  (prompt banner clear of gauge; face-down card mid-flight on the
  public table with who->who label; emoji tofu in Xvfb only).
- Android v1.27 (code 28), no permissions, debug-signed, arm64:
  `publish/ExplodingCats-1.27.apk` (30,600,732 bytes), sha256
  f874f33b85b9d76fa6b64a452fc7589714ab083628ca988125f7945c06f365ef.
  On-phone test pending Hosein's report.

## v1.29 — Phase 2A honest pile rendering
- New reusable `scripts/ui/visual/pile_view.gd` (`EKPileView`)
  renders both centre piles (game, table, seating) from real
  state only: actual count, real top card / card back, and for
  the discard at most four real previous cards settled within
  ±5px / ±2.2° of the common centre. No dummy identities, no
  scattered full-card underlays, no random placement.
- Deck is squared: aligned bottom/right stock faces whose
  height is linear in the real count (2 nearly flat, 15 clearly
  thicker, 30 substantial, 45 max ~26px at reference size),
  monotonic at every count. One contact shadow grows with
  height; the top card itself is shadowless. Both piles share
  one upright perspective (old +2°/-4°/-3° tilts removed) and
  scale proportionally with pile size.
- Removed fake depth from `card_view.gd`/`main.gd`:
  `_pile_depth_for`, `_deck_underlays`, `_pile_underlays`,
  `set_pile_depth`, `set_pile_underlays`, dummy ids and the
  layered slab/underlay shadows. Gameplay, input ownership
  (deck pull, discard drop), animations and original card art
  unchanged; animation/input anchors now use the pile's top
  face rect.
- Tests: core 444, AI 881, table 60, UI smoke PASS, including
  heights at 0/1/2/5/15/30/45, discard identity window,
  draw/discard updates with no stale/duplicate cards, empty/
  single/pair discard, duplicate guard, shadow proportionality
  and responsive scaling. Screenshots screenshots/v129/
  piles{45,30,15,5,2,1,0} + polish normal/tall 720x1600 +
  seating/table judged (emoji tofu in Xvfb only).
- Android v1.29 (code 30), no permissions, debug-signed, arm64:
  `publish/ExplodingCats-1.29.apk` (30,621,385 bytes), sha256
  b180c51acddef8997314b2fe0eb3bc720f633d9add8c5ab652451a0a7c3a37b9.
  On-phone test pending Hosein's report.

## v1.31 — Phase 3 character integration
- Five approved original characters (Fuse, Luna, Miso, Bramble, Zora)
  integrated: lobby selection by tapping/holding the avatar beside
  each player's name, avatar inside each seat/profile card with gold
  active-player halo, prominent winner portrait in result overlay.
  Duplicate top-header avatar and lobby introduction row removed.
- 15 optimized character assets under `assets/characters/`
  (128/256 avatars + card portrait per character). Gameplay, AI,
  card logic/art, turn management and privacy behavior unchanged.
- Tests: core 444, AI 881, table 60, UI smoke PASS.
- Android v1.31 (code 32), no permissions, debug-signed, arm64:
  `publish/ExplodingCats-1.31.apk` (32,423,196 bytes), sha256
  dd3b2e7d873bd3351ee445f8c4df386c34a02b57936edf139a3fff3fe384fb7d.
- Snapshot note: character PNGs are binaries omitted from the
  UTF-8 GitHub snapshot (only their `.import` metadata and README
  are pushed); restore `assets/characters/` locally to rebuild.

## v1.32 — Phase 4 design system pilot, premium cards, paw table
- Design system (`scripts/ui/visual/design_system.gd`): emerald/brass
  tokens, Persian RTL typography, reusable buttons/panels/dialogs;
  pilot applied to main menu + settings dialog only.
- Nine premium card designs + Fuse card back, English-only card text
  with exact existing rules; species badges (FUSE/LUNA/MISO/BRAMBLE/
  ZORA) keep cat pairs readable. Deck/discard honest piles preserved.
- Table surface: dark emerald leather with realistic irregular cat
  paw impressions (wandering trails, varied pressure), walnut/brass
  frame preserved. Gameplay, AI, touch, Persian UI unchanged.
- Tests: core 444, AI 881, table 60, UI smoke PASS.
- Android v1.32 (code 33), no permissions, debug-signed, arm64:
  `publish/ExplodingCats-1.32.apk` (32,191,737 bytes), sha256
  b1e11c9c0f431253d813e43b9b6400dea1c57da743c8dab35a6c94ccb30b3680.
- Snapshot note: card/character PNGs are binaries omitted from the
  UTF-8 GitHub snapshot; restore `assets/` locally to rebuild.

## v1.33 — design-fidelity cards, species, dynamite gauge
- Cards are the EXACT approved concept artwork, technically
  cropped only: action cards from the card-identity-stronger
  board, species from the special-cats board, dynamite/gauge
  risk states from the probability-risk-states board (all
  confirmed by Hosein). No redrawn/reinvented designs. English
  printed text with exact rules, Persian UI unchanged, card back
  preserved unchanged (EXPLODING CATS branding). Species source
  cards are taller than the game ratio: centred on board-sampled
  emerald padding, no distortion or text loss.
- Cat cards are again the five separate special-cat species with
  one artwork each (`assets/cards/cat_card/0..4.png`): Beard Cat,
  Cattermelon, Hairy Potato Cat, Rainbow-Ralphing Cat, Tacocat —
  4 copies each, pair of the same species steals 1 random card.
  The merged group artwork and character chips are gone;
  Fuse/Luna/Miso/Bramble/Zora are player avatars only.
- Dynamite + probability gauge is the exact approved painted
  object per risk state (striped sticks, metallic binding,
  engraved brass paw medallion, rope fuse, mounted gauge,
  countdown ring, glow/sparks/smoke), background keyed to
  transparency. Only the dial face inside the painted housing is
  overlaid so needle/percent stay exact. The defuse countdown is
  a separate plain brass tick ring behind the sprite.
- Probability exact and unchanged:
  `round(100 * remaining Exploding Kittens in draw pile / total
  remaining draw-pile cards)`, 0 on an empty pile; needle, zones
  and displayed number always agree.
- Risk presentation is visual only, on the displayed percent:
  LOW 0-19 green/stable/no vibration; MEDIUM 20-49 amber/subtle
  vibration/stronger sparks; HIGH 50-100 red/pulsating
  vibration/stronger sparks + smoke. No warning sound (existing
  audio is an optional UI click, off by default).
- Gameplay, AI, turn flow, effects, probability, touch and RTL
  behaviour unchanged; local table/pass-and-play only.
- Tests: core 444, AI 881, table 60, UI smoke PASS (incl. species
  artworks separate, risk boundaries 19/20/49/50, exact probability
  3/7=43% and empty pile 0). Screenshots inspected:
  `../screenshots/visual-upgrade/fidelity/` (concept vs intended vs
  side-by-side vs in-game normal/tall/table/cat-pair/gauge states).
- Android v1.33 (code 34), no permissions, debug-signed, arm64:
  `publish/ExplodingCats-1.33.apk` (37,505,665 bytes), sha256
  ea75dae3bee8273ee614c24b481beb5a040c4aa46d5ea31d67d6a5a8e3f4f04b.
- Snapshot note: card/gauge/character PNGs are binaries omitted from
  the UTF-8 GitHub snapshot; restore `assets/` locally to rebuild.

## v1.34 — card aspect, modern bomb, larger table, touch guard
Hosein's approved six-item list after phone screenshots:
1. Card fronts match the card back's exact 5:7 aspect (720x1008
   art for every front/back). Species cards were narrow with dark
   side margins: slice-recomposed at uniform 1.27x from the exact
   approved art (title/paw/text slices intact, art window cropped
   vertically, emerald frame mat + brass pinstripe) — no stretch,
   no redraw. `EKCardView` normalises any requested size to 5:7.
   Reproduce with `tools/reframe_v134_assets.py`.
2. The played card on the public table has its own reserved slot
   below the deck/discard captions; it never overlays labels or
   the reaction bar.
3. The play button stays pinned to the bottom: when the hand
   hides (peek closed/cover/Nope) a spacer takes the hand's
   expanding slot instead of the actions floating mid-screen
   over the thumb zone.
4. In-game menu/settings (private view and table corners) need a
   deliberate 600ms long-press; a short/accidental tap only shows
   a Persian hint. Works for both the emulated-mouse finger and
   extra fingers via the multitouch router.
5. Dynamite replaced by the exact approved modern bomb (right
   spherical metal bomb from the comparison concept: integrated
   brass gauge, paw medallion, braided lit fuse), background
   keyed to transparency (`assets/gauge/bomb.png`). Only the dial
   face inside the housing is overlaid so zones/needle/percent
   stay exact; risk glow green 0-19 / amber 20-49 / red 50-100;
   formula unchanged `round(100 * kittens / draw pile)`; defuse
   countdown remains a separate plain brass tick ring.
6. Larger components: table piles 170x238, seating piles
   175x245, centre played card 150x210, profiles 244x262 with
   118px avatars (clamped on-screen), header profile avatars,
   bigger captions/Nope/play button, fan cards grow on tall
   screens (exact 5:7, capped 372px tall).
Gameplay, AI, rules, turns, privacy, touch, Persian UI and
English card text unchanged; five species separate; Fuse/Luna/
Miso/Bramble/Zora avatars only; local only.
Tests: core 444, AI 881, table 60, UI smoke PASS (incl. v1.34
assertions: aspect/no-margin art sizes, centre-slot overlap,
play-button position, menu guard threshold, bomb risk
boundaries 19/20/49/50 + formula 4/15=27%, 1/1=100%, empty=0%,
2-5 players all-bot + human/bot mix, 50-card hand).
Screenshots inspected: `../screenshots/v134/` (menu, game,
hidden-hand, seating, fan, centre card, all-bots, gauge
low/mid/hot, large hand at 720x1280; game/centre/all-bots/menu
at 720x1600).
Android v1.34 (code 35), no permissions, debug-signed, arm64:
`publish/ExplodingCats-1.34.apk` (36,329,689 bytes), sha256
6b5ab0b36f715e9022cb5d8a8a684b0eaffc41a86c31f294fa410662bc475f06.
Snapshot note: card/gauge/character PNGs are binaries omitted
from the UTF-8 GitHub snapshot; restore `assets/` locally (or
regenerate species/bomb via `tools/reframe_v134_assets.py` from
the approved concepts) to rebuild.

## v1.35 — layered defuse stage, larger profiles
Approved layered mockup implemented exactly: large cinematic
modern bomb in a visual background layer (mouse_filter IGNORE,
below piles/labels/hand/buttons), exactly concentric inside a
single depleting countdown arc (orange→red) with the seconds
badge at 12 o'clock; soft red-orange danger glow behind the
bomb only; deck left / discard right unchanged with labels
readable above the glow; golden discard highlight + arrow and
a dotted drag path from the DEFUSE top edge curving beside the
bomb to the arrow; inner explosion-chance gauge brighter with
exact formula (remaining kittens / remaining draw pile ×100),
needle and green/amber/red zones; short braided fuse with
clearance from badge/labels/arrow; DEFUSE auto-selected and
pulled forward in the ordered fan; slim Persian banner above
the piles («خنثی‌ساز»), printed card text English; top safe
area. Player profiles enlarged: table/seat avatars 134px,
profile cards 260×284, header avatars 68px on tall screens.
Fan browse focus/hysteresis hardened for large overlapping
cards; stale fan targets pruned; defuse state cleared on new
game. Gameplay/AI/rules/turns unchanged; local only.
Tests: core 444, AI 881, table 60, UI smoke PASS (incl. v1.35
assertions: layer below game panel + touch-through, badge at
12 o'clock, bomb size on tall screen, gauge percent = formula,
drag path origin/arrow, discard right of deck, banner clear of
profiles/piles, enlarged profiles, safe area, real drag of
DEFUSE through the layer onto the discard).
Screenshots inspected: `../screenshots/v135/` (defuse at
720x1280 and 720x1600, game/table at 720x1600).
Android v1.35 (code 36), no permissions, debug-signed, arm64:
`publish/ExplodingCats-1.35.apk` (36,346,238 bytes), sha256
06208b25703a92123b4f3136dd71c6792641f8ff4f28367732f5ea5792892fff.
Snapshot note: card/gauge/character PNGs are binaries omitted
from the UTF-8 GitHub snapshot; restore `assets/` locally to
rebuild.

## v1.36 — plain large bomb, full-size cards, 10s defuse
Hosein strict rules for the large-bomb state: the inner gauge is
removed completely (no dial, needle, zones, percent or EXPLOSION
CHANCE text — the sprite's painted housing is covered by a plain
dark armoured plate with seam ring, rivets and an engraved paw).
Only the dark metallic body, short braided fuse, outer orange-red
countdown progress arc and the seconds badge at 12 o'clock remain.
The bomb is a pure background layer (mouse_filter IGNORE, below
the game panel) with soft radial darkness/glow; it never shrinks
or moves anything: 5-player HUD, deck (left) and discard (right)
stay PILE_SIZE, the fanned hand keeps its normal full size, and
layout heights are identical in and out of the defuse state.
Captions stay readable above the glow (Persian UI numerals, card
text English, no mixed percent label). Fuse is short/curved with
clearance from captions and badge. The dotted drag path and
golden arrow are removed and DEFUSE is no longer auto-selected or
pulled forward — the player finds it in their own hand. Defuse
timer is now 10 seconds (bot reaction ranges rescaled; watchdog
deadline 13s). Gameplay/AI/rules otherwise unchanged; local only.
Tests: core 444, AI 881, table 60, UI smoke PASS (incl. v1.36
assertions: no gauge/percent/path state, timer = 10s, nothing
pre-selected, piles full PILE_SIZE, fuse clearance from badge
and captions, real drag of DEFUSE onto the discard).
Screenshots inspected: `../screenshots/v136/` (5-player defuse at
720x1600 and 720x1280; deck 70 / discard 18 full size).
Android v1.36 (code 37), no permissions, debug-signed, arm64:
`publish/ExplodingCats-1.36.apk` (36,346,238 bytes), sha256
`e96f44729e53841f537b0405d847b354575279a4169698555ad35e1709f835e3`.
Snapshot note: card/gauge/character PNGs are binaries omitted
from the UTF-8 GitHub snapshot; restore `assets/` locally to
rebuild.

## v1.37 — brass paw medallion bomb centre
Hosein chose option A for the empty large-bomb centre: a large
raised antique-brass paw medallion (four oval toes over a broad
three-lobed pad, layered relief shading with the shared upper-left
light, contact shadow, recessed dark field, double engraved brass
rings and rivets) now fills the plate that covers the sprite's
painted gauge. Everything else is preserved exactly: no inner
gauge/needle/zones/percent/EXPLOSION CHANCE text, bomb as pure
background layer (mouse_filter IGNORE, below the game panel),
5-player HUD and deck-left/discard-right positions unchanged,
full-size piles and fanned hand above the bomb, outer countdown
arc with seconds badge at 12 o'clock, short braided fuse with
clearance, no dotted drag path or golden arrow, DEFUSE not
auto-selected (player finds it), 10-second defuse timer, Persian
UI numerals with English card text. Gameplay/AI/rules unchanged;
local only.
Tests: core 444, AI 881, table 60, UI smoke PASS (incl. v1.37
medallion scale assertion plus all v1.35/v1.36 layer, timer,
full-size pile, fuse-clearance and real-drag assertions).
Screenshots inspected: `../screenshots/v137/` (5-player defuse at
720x1600 and 720x1280; brass paw medallion fills the bomb centre).
Android v1.37 (code 38), no permissions, debug-signed, arm64:
`publish/ExplodingCats-1.37.apk` (36,346,238 bytes), sha256
`4a053a2f58f9b1a539c469f4d5f3ff89208cbfc1027d4a5008564913b3634a50`.
Snapshot note: card/gauge/character PNGs are binaries omitted
from the UTF-8 GitHub snapshot; restore `assets/` locally to
rebuild.

## v1.38 — responsive fan, larger profiles, removals
Hosein's collected list after v1.37 phone screenshots. Root cause
of the small hand was confirmed in code: the multi-row fan width
cap forced spacing = 0.62 card widths, so a 9-card hand stayed
~148x208 regardless of phone height and tall-screen room stayed
empty. `_fan_metrics()` now solves card size from the actual hand
box (aspect-driven) plus a minimum visible/touchable strip per
covered card: 9 cards reach 305px tall on a tall phone (strip
>=64px), ~239px at 720x1280 and ~179px on a short 720x1152,
with row step kept at 52% so upper-row centres stay in their own
visible band (no browse oscillation) and 50 cards keep a >=42px
strip. Layout, reorder preview and hit-testing share the one
metrics solve; focus enlarges to an absolute ~345px height and
fan rotation scales down on large cards so nothing leaves the
screen. Player profiles enlarged responsively: header avatars
76px (5 players, tall) to 92px (2 players), 68px minimum on
short phones, table/seat profile cards 272x296 with 142px
avatars, menu slot avatars 84px. The small bomb's dotted
connector lines are removed entirely (property and drawing).
The duplicate pending centre card on the public table and its
210px reserved slot are removed — the played card shows once, on
the discard, with only the reaction bar in the centre (2-3
player tables centre piles+bar in the free space; 4-5 keep piles
at their old height clear of side seats). Gameplay/AI/rules/
turns/privacy unchanged; local only; Persian UI, English cards.
Tests: core 444, AI 881, table 60, UI smoke PASS (incl. v1.38
metrics across tall/normal/short aspects at 9/14/20/35/50 cards,
header profile sizes, no connector, pending card once on
discard with bar visible).
Screenshots inspected: `../screenshots/v138/` (fan9 at
720x1600/1280/1152, tablepending at 720x1600/1280, largehand
and defuse5 at 720x1600; emoji tofu only under Xvfb).
Android v1.38 (code 39), no permissions, debug-signed, arm64:
`publish/ExplodingCats-1.38.apk` (36,350,334 bytes), sha256
`15365a5774df7d3bed6feac861053418470e732e4168ade9c9df54b6c7aeb31a`.
Snapshot note: card/gauge/character PNGs are binaries omitted
from the UTF-8 GitHub snapshot; restore `assets/` locally to
rebuild.

## v1.39 — unified mechanical bombs, 7s defuse after ready
Hosein approved the unified mechanical bombs (unified-bombs-polish
mockup + bomb-animation-v2 approved small/large layers). The exact
approved artwork is extracted by `tools/make_v139_bomb_assets.py`
into `assets/gauge/bomb_small.png` / `bomb_large.png` (emerald
despill, baked fuse/dial numerals erased, body restored to a true
circle); in game it is only ever drawn at a uniform scale, never
stretched, shared drawing in `scripts/ui/bomb_visual.gd`.
- Small probability bomb: spherical brass body, turning gears,
  perfect-circle ring + gold English serif percent (e.g. 75%)
  sharing the one dial centre; ring is the exact probability
  `round(100 * remaining Exploding Kittens / remaining draw
  pile)`, green 0-19 / amber 20-49 / red 50-100 smoothly, and the
  braided fuse physically shortens with its flame travelling
  toward the bomb as probability rises (subtle capped sparks/
  smoke).
- Large countdown bomb: same mechanical family as a pure
  background layer (mouse_filter IGNORE, below piles/hand/HUD,
  full-size cards, layout unchanged). Central gold English serif
  07..00 and the perfect-circle progress ring share the dial
  centre. The defuse timer is now a full 7 seconds and starts
  only after the bomb/screen is visible and the player is ready
  (0.55s cinematic entrance bounce with sparks, clock held at
  07, dragging DEFUSE during the beat counts as ready); fuse,
  flame, gears, final vibration/sparks/light and the explosion
  are all synced to the real 7s timer. Bot reactions rescaled.
- Distinct endings: defusing stops the clock, extinguishes the
  flame, turns the ring safe-green and exits before the position
  choice (never explodes); expiry plays a multi-stage cinematic
  explosion at the bomb centre (flash, layered fireball, radial
  sparks, tumbling fragments, shock rings, smoke aftermath)
  before the summary. Particle caps: small <=14 sparks, large
  <=22, FX <=110 total (low-end phones).
- Persian UI unchanged (help/kitten text now say 7 seconds),
  printed card text English. Serif numerals use Liberation Serif
  Bold (OFL, `assets/fonts/SERIF-NOTICE.md`).
- Tests: core 444, AI 881, table 60, UI smoke PASS (incl. v1.39
  geometry: uniform scale, ring radius/centre, fuse shortening
  both bombs, band colours, smooth ring, entrance bounce,
  defused/exploded states, FX cap, ready beat holding the full
  7s, fraction/text synced to the real timer, layer below game
  panel + touch-through, full-size piles, real DEFUSE drag).
  Screenshots inspected: `../screenshots/v139/` (gauge 7%/75%,
  ready 07, counting 05 normal+tall, final 01, defused safe,
  exploded, fan9 regression, contact sheet + states GIF; emoji
  tofu only under Xvfb). On-phone test still pending.
- Android v1.39 (code 40), no permissions, debug-signed, arm64:
  `publish/ExplodingCats-1.39.apk` (36,945,065 bytes), sha256
  `e4bec926c64e06bf3fc01e82f85885ef0ce4cb734343f3b4e593d8ae08672569`.
- Snapshot note: bomb/card/character PNGs and font TTFs are
  binaries omitted from the UTF-8 GitHub snapshot (only their
  `.import` metadata, notices and the asset tool are pushed);
  restore `assets/` locally (or regenerate the bombs with
  `tools/make_v139_bomb_assets.py` from the approved layers) to
  rebuild. This push also carries the pending v1.38 text changes.
