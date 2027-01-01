extends Node2D

const ARENA_SIZE := Vector2(2360, 1480)
const DEFAULT_IP := "127.0.0.1"
const DEFAULT_PORT := 7777
const MAX_PLAYERS := 2
const PVP_WIN_KILLS := 5
const HIGHSCORE_PATH := "user://highscore.cfg"

enum GameState { MENU, PLAYING, PAUSED, GAMEOVER }
enum NetMode { SOLO, HOST, CLIENT }
enum MatchMode { COOP, PVP }

var state := GameState.MENU
var net_mode := NetMode.SOLO
var match_mode := MatchMode.COOP
var local_peer_id := 1
var local_username := "Bumblebee1"
var selected_character := "bumblebee"
var local_profile: Dictionary = {}

var _pending_auth_mode := "login"
var _pending_username := ""
var _pending_password := ""
var _peer: ENetMultiplayerPeer

var score := 0
var high_score := 0
var wave := 1
var _applied_map_wave := 0
var pvp_kills: Dictionary = {} # peer_id -> kills
var player_kills: Dictionary = {} # peer_id -> enemy/pvp kills
var player_scores: Dictionary = {} # peer_id -> score
var _peer_usernames: Dictionary = {} # peer_id -> account username (host-side)
var _pvp_winner_name := ""
var _enemies_to_spawn := 0
var _spawn_timer := 0.0
var _energon_timer := 0.0
var _wave_break_timer := 0.0
var _sync_timer := 0.0
var _shake_amount := 0.0
var _next_enemy_id := 1
var _next_pickup_id := 1
var _next_proj_id := 1
var _boss_spawned_for_wave := 0
var _highest_boss_step_defeated := -1
var _active_boss_step := -1
var _active_boss_id := ""
var _active_boss_tier := 1
var _active_boss_alt := false
var _rng := RandomNumberGenerator.new()

var _players: Dictionary = {} # peer_id -> Bumblebee
var _local_player: Bumblebee
var _remote_enemies: Dictionary = {}
var _remote_pickups: Dictionary = {}
var _remote_projectiles: Dictionary = {}

var _sfx: SoundFX
var _updater: AutoUpdater
var _arena_bg: ArenaBG
var _world_layer: Node2D
var _obstacles_layer: Node2D
var _props_layer: Node2D
var _pickups_layer: Node2D
var _enemies_layer: Node2D
var _projectiles_layer: Node2D
var _camera: Camera2D

# Custom SVG UI Icons
var _tex_autobot: Texture2D
var _tex_decepticon: Texture2D
var _tex_trophy: Texture2D
var _tex_coop: Texture2D
var _tex_pvp: Texture2D
var _tex_skull: Texture2D
var _tex_check: Texture2D
var _tex_energon: Texture2D

# HUD UI references
var _hud_layer: CanvasLayer
var _hud_root: Control
var _hp_bar: ProgressBar
var _hp_label: Label
var _dash_bar: ProgressBar
var _special_bar: ProgressBar
var _special_title: Label
var _energon_label: Label
var _form_label: Label
var _ally_label: Label
var _net_label: Label
var _score_label: Label
var _wave_label: Label
var _best_label: Label
var _scoreboard_label: Label
var _wave_banner: Label
var _wave_banner_timer := 0.0
var _spectate_label: Label

# Boss progression & HP bar UI
var _boss_order_panel: Panel
var _boss_order_hbox: HBoxContainer
var _boss_panel: Panel
var _boss_bar: ProgressBar
var _boss_name_label: Label

# PvP Kill Feed UI
var _kill_feed_box: VBoxContainer

# Menu & Vitrin UI
var _menu_overlay: ColorRect
var _char_buttons: Dictionary = {} # char_id -> Button
var _char_detail_label: Label
var _preview_robot_tex: TextureRect
var _preview_vehicle_tex: TextureRect
var _stat_hp_bar: ProgressBar
var _stat_spd_bar: ProgressBar
var _stat_atk_bar: ProgressBar
var _wallet_label: Label
var _mode_coop_btn: Button
var _mode_pvp_btn: Button
var _ip_input: LineEdit
var _port_input: LineEdit
var _user_input: LineEdit
var _pass_input: LineEdit
var _status_label: Label
var _update_label: Label
var _update_btn: Button
var _update_bar: ProgressBar

var _vitrin_overlay: ColorRect
var _vitrin_header_stats: Label
var _vitrin_grid: HBoxContainer

var _pause_overlay: ColorRect
var _gameover_overlay: ColorRect
var _gameover_title: Label
var _gameover_stats: Label
var _retry_btn: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_load_high_score()
	local_profile = AuthStore.get_or_create_local_profile(local_username)

	_tex_autobot = load("res://assets/icon_autobot.svg")
	_tex_decepticon = load("res://assets/icon_decepticon.svg")
	_tex_trophy = load("res://assets/icon_trophy.svg")
	_tex_coop = load("res://assets/icon_coop.svg")
	_tex_pvp = load("res://assets/icon_pvp.svg")
	_tex_skull = load("res://assets/icon_skull.svg")
	_tex_check = load("res://assets/icon_check.svg")
	_tex_energon = load("res://assets/energon_cube.svg")

	_sfx = SoundFX.new()
	add_child(_sfx)

	_updater = AutoUpdater.new()
	add_child(_updater)
	_updater.update_status.connect(_on_update_status)
	_updater.update_available.connect(_on_update_available)
	_updater.download_progress.connect(_on_update_progress)

	_connect_multiplayer_signals()
	_build_hud()
	_build_world()
	_show_menu()
	_updater.check_for_updates()


func _next_proj_id_fn() -> int:
	var id := _next_proj_id
	_next_proj_id += 1
	return id


func _connect_multiplayer_signals() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)


func _build_world() -> void:
	_arena_bg = ArenaBG.new()
	_arena_bg.arena_size = ARENA_SIZE
	_arena_bg.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_arena_bg)

	_world_layer = Node2D.new()
	_world_layer.name = "World"
	_world_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_world_layer)

	_obstacles_layer = Node2D.new()
	_obstacles_layer.name = "Obstacles"
	_world_layer.add_child(_obstacles_layer)

	_props_layer = Node2D.new()
	_props_layer.name = "Props"
	_world_layer.add_child(_props_layer)

	_pickups_layer = Node2D.new()
	_pickups_layer.name = "Pickups"
	_world_layer.add_child(_pickups_layer)

	_enemies_layer = Node2D.new()
	_enemies_layer.name = "Enemies"
	_world_layer.add_child(_enemies_layer)

	_projectiles_layer = Node2D.new()
	_projectiles_layer.name = "Projectiles"
	_world_layer.add_child(_projectiles_layer)

	_build_boundaries()
	_apply_map_for_wave(1)

	_camera = Camera2D.new()
	_camera.position_smoothing_enabled = true
	_camera.position_smoothing_speed = 7.5
	var margin := 160
	_camera.limit_left = int(-ARENA_SIZE.x * 0.5 - margin)
	_camera.limit_right = int(ARENA_SIZE.x * 0.5 + margin)
	_camera.limit_top = int(-ARENA_SIZE.y * 0.5 - margin)
	_camera.limit_bottom = int(ARENA_SIZE.y * 0.5 + margin)
	_world_layer.add_child(_camera)

	var lv := int(local_profile["char_levels"].get(selected_character, 1))
	_spawn_player(1, local_username, true, Vector2.ZERO, selected_character, lv)


func _build_boundaries() -> void:
	var half := ARENA_SIZE * 0.5
	var thickness := 44.0
	var walls := [
		[Vector2(0, -half.y - thickness * 0.5), Vector2(ARENA_SIZE.x + thickness * 2, thickness)],
		[Vector2(0, half.y + thickness * 0.5), Vector2(ARENA_SIZE.x + thickness * 2, thickness)],
		[Vector2(-half.x - thickness * 0.5, 0), Vector2(thickness, ARENA_SIZE.y)],
		[Vector2(half.x + thickness * 0.5, 0), Vector2(thickness, ARENA_SIZE.y)],
	]
	for w in walls:
		var body := StaticBody2D.new()
		body.position = w[0]
		body.collision_layer = 1 << 0
		body.collision_mask = 0
		var cs := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = w[1]
		cs.shape = rect
		body.add_child(cs)
		_world_layer.add_child(body)


func _apply_map_for_wave(wave_num: int) -> void:
	var w := maxi(1, wave_num)
	if w == _applied_map_wave:
		return
	_applied_map_wave = w
	if _arena_bg != null:
		_arena_bg.set_theme_for_wave(w)
	_rebuild_level_obstacles(w)


func _rebuild_level_obstacles(wave_num: int) -> void:
	for c in _obstacles_layer.get_children():
		c.queue_free()
	for c in _props_layer.get_children():
		c.queue_free()

	var theme := GameData.get_map_theme(wave_num)
	var tid := str(theme["id"])
	var crate_tex := load("res://assets/crate.svg")
	var rock_tex := load("res://assets/rock.svg")
	var shrub_tex := load("res://assets/shrub.svg")

	var crate_tint := Color.WHITE
	var rock_tint := Color.WHITE
	if tid == "cybertron":
		crate_tint = Color("#38bdf8")
		rock_tint = Color("#64748b")
	elif tid == "volcanic":
		crate_tint = Color("#fb923c")
		rock_tint = Color("#57534e")
	elif tid == "arctic":
		crate_tint = Color("#bae6fd")
		rock_tint = Color("#93c5fd")
	elif tid == "citadel":
		crate_tint = Color("#c084fc")
		rock_tint = Color("#6b21a8")

	var layout_idx := (wave_num - 1) % 5
	var crate_positions: Array[Vector2] = []
	var rock_positions: Array[Vector2] = []

	match layout_idx:
		0:
			crate_positions = [
				Vector2(-380, -280), Vector2(380, -280), Vector2(-380, 280), Vector2(380, 280),
				Vector2(-780, -300), Vector2(780, 300), Vector2(-780, 300), Vector2(780, -300),
				Vector2(0, -470), Vector2(0, 470),
			]
			rock_positions = [
				Vector2(-980, -540), Vector2(980, -540), Vector2(-980, 540), Vector2(980, 540),
				Vector2(-520, -560), Vector2(520, 560), Vector2(-520, 560), Vector2(520, -560),
			]
		1:
			crate_positions = [
				Vector2(-460, -240), Vector2(460, -240), Vector2(-460, 240), Vector2(460, 240),
				Vector2(-880, -420), Vector2(880, -420), Vector2(-880, 420), Vector2(880, 420),
				Vector2(-240, -500), Vector2(240, -500), Vector2(-240, 500), Vector2(240, 500),
			]
			rock_positions = [
				Vector2(-680, 0), Vector2(680, 0), Vector2(-1020, -180), Vector2(1020, 180),
			]
		2:
			crate_positions = [
				Vector2(-320, -360), Vector2(320, -360), Vector2(-320, 360), Vector2(320, 360),
				Vector2(-660, -190), Vector2(660, -190), Vector2(-660, 190), Vector2(660, 190),
				Vector2(-920, -460), Vector2(920, 460),
			]
			rock_positions = [
				Vector2(0, -520), Vector2(0, 520), Vector2(-940, 460), Vector2(940, -460),
				Vector2(-520, -540), Vector2(520, 540),
			]
		3:
			crate_positions = [
				Vector2(-560, -360), Vector2(560, -360), Vector2(-560, 360), Vector2(560, 360),
				Vector2(-900, 0), Vector2(900, 0), Vector2(-260, -460), Vector2(260, 460),
			]
			rock_positions = [
				Vector2(-340, -180), Vector2(340, 180), Vector2(-340, 180), Vector2(340, -180),
				Vector2(-960, -520), Vector2(960, 520), Vector2(-960, 520), Vector2(960, -520),
			]
		_:
			for i in range(8):
				var ang := i * TAU / 8.0 + 0.39
				crate_positions.append(Vector2.from_angle(ang) * 440.0)
			for i in range(6):
				var ang2 := i * TAU / 6.0
				rock_positions.append(Vector2.from_angle(ang2) * 820.0)

	for pos in crate_positions:
		var body := StaticBody2D.new()
		body.position = pos
		body.collision_layer = 1 << 0
		body.collision_mask = 0
		var cs := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(60, 56)
		cs.shape = rect
		body.add_child(cs)
		var sp := Sprite2D.new()
		sp.texture = crate_tex
		sp.scale = Vector2(0.8, 0.8)
		sp.modulate = crate_tint
		body.add_child(sp)
		body.z_index = 2
		_obstacles_layer.add_child(body)

	for pos in rock_positions:
		var body := StaticBody2D.new()
		body.position = pos
		body.collision_layer = 1 << 0
		body.collision_mask = 0
		var cs := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = 30.0
		cs.shape = circle
		body.add_child(cs)
		var sp := Sprite2D.new()
		sp.texture = rock_tex
		sp.scale = Vector2(0.9, 0.9)
		sp.modulate = rock_tint
		body.add_child(sp)
		body.z_index = 2
		_obstacles_layer.add_child(body)

	if tid == "desert" or tid == "arctic":
		var rng_p := RandomNumberGenerator.new()
		rng_p.seed = 777 + wave_num * 31
		for _i in range(22):
			var sp := Sprite2D.new()
			sp.texture = shrub_tex
			sp.position = Vector2(rng_p.randf_range(-1080, 1080), rng_p.randf_range(-640, 640))
			if absf(sp.position.y) < 130.0 or absf(sp.position.x) < 130.0:
				continue
			var sc := rng_p.randf_range(0.6, 0.95)
			sp.scale = Vector2(sc, sc)
			sp.modulate = Color("#bae6fd") if tid == "arctic" else Color.WHITE
			sp.z_index = -5
			_props_layer.add_child(sp)


func _spawn_player(pid: int, display_name: String, is_local: bool, spawn_pos: Vector2, char_id: String = "bumblebee", cosmetic_lv: int = 1) -> Bumblebee:
	if _players.has(pid):
		var existing: Bumblebee = _players[pid]
		existing.set_display_name(display_name)
		existing.set_cosmetic_level(cosmetic_lv)
		existing.apply_character(char_id)
		existing.is_local = is_local
		existing.is_server_sim = (net_mode != NetMode.CLIENT)
		existing.pvp_mode = (match_mode == MatchMode.PVP)
		existing.next_proj_id_cb = Callable(self, "_next_proj_id_fn")
		existing.reset_player(spawn_pos)
		if is_local:
			_local_player = existing
		return existing

	var p := Bumblebee.new()
	p.name = "Player_%d" % pid
	p.peer_id = pid
	p.character_id = char_id
	p.cosmetic_level = maxi(1, cosmetic_lv)
	p.display_name = display_name
	p.is_local = is_local
	p.is_server_sim = (net_mode != NetMode.CLIENT)
	p.pvp_mode = (match_mode == MatchMode.PVP)
	p.next_proj_id_cb = Callable(self, "_next_proj_id_fn")
	p.player_tint = Color.WHITE if pid == 1 else Color(0.92, 0.97, 1.0)
	p.global_position = spawn_pos
	p.setup(_projectiles_layer)
	if is_local:
		_local_player = p
		p.health_changed.connect(_on_local_health_changed)
		p.dash_changed.connect(_on_local_dash_changed)
		p.special_changed.connect(_on_local_special_changed)
		p.form_changed.connect(_on_local_form_changed)
		p.fired.connect(_on_local_player_fired)
		p.special_used.connect(_on_local_player_special_used)
		p.dashed.connect(_on_local_player_dashed)
		p.transformed.connect(_on_local_player_transformed)
		p.rammed.connect(_on_local_player_rammed)
	p.bomb_detonated.connect(_on_any_bomb_detonated)
	p.damaged.connect(func(amt, att_pid): _on_any_player_damaged(pid, amt, att_pid))
	p.died.connect(func(att_pid): _on_any_player_died(pid, att_pid))
	p.respawned.connect(func(): _on_any_player_respawned(pid))
	_world_layer.add_child(p)
	_players[pid] = p
	return p


func _remove_player(pid: int) -> void:
	if _players.has(pid):
		var p: Bumblebee = _players[pid]
		if p == _local_player:
			_local_player = null
		p.queue_free()
		_players.erase(pid)
	pvp_kills.erase(pid)
	player_kills.erase(pid)
	player_scores.erase(pid)
	_peer_usernames.erase(pid)
	_update_ally_label()
	_update_scoreboard_label()


func _clear_all_players() -> void:
	for pid in _players.keys():
		var p: Bumblebee = _players[pid]
		if is_instance_valid(p):
			p.queue_free()
	_players.clear()
	_local_player = null


# ========================
# HUD, MENU & VITRIN UI
# ========================

func _make_icon_rect(tex: Texture2D, sz: Vector2) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return tr


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	add_child(_hud_layer)

	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(_hud_root)

	# --- Top-left status card ---
	var left_panel := _make_panel(Vector2(18, 16), Vector2(308, 206), Color("#dc2626"))
	_hud_root.add_child(left_panel)

	var lv := VBoxContainer.new()
	lv.position = Vector2(14, 10)
	lv.size = Vector2(280, 186)
	lv.add_theme_constant_override("separation", 5)
	left_panel.add_child(lv)

	var hp_row := HBoxContainer.new()
	lv.add_child(hp_row)
	var hp_title := _make_label("CAN", 13, Color("#fde047"))
	hp_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_row.add_child(hp_title)
	_hp_label = _make_label("100 / 100", 13, Color.WHITE)
	hp_row.add_child(_hp_label)

	_hp_bar = _make_bar(Color("#22c55e"), 15)
	_hp_bar.value = 100
	lv.add_child(_hp_bar)

	var dash_title := _make_label("DASH [SPACE / SHIFT]", 11, Color("#93c5fd"))
	lv.add_child(dash_title)
	_dash_bar = _make_bar(Color("#facc15"), 9)
	_dash_bar.value = 100
	lv.add_child(_dash_bar)

	_special_title = _make_label("ÖZEL BOMBA [SAĞ TIK / Q]", 11, Color("#fb923c"))
	lv.add_child(_special_title)
	_special_bar = _make_bar(Color("#fb923c"), 9)
	_special_bar.value = 100
	lv.add_child(_special_bar)

	var en_row := HBoxContainer.new()
	en_row.add_theme_constant_override("separation", 6)
	lv.add_child(en_row)
	en_row.add_child(_make_icon_rect(_tex_energon, Vector2(18, 18)))
	_energon_label = _make_label("ENERGON: 0", 13, Color("#3cf2ff"))
	en_row.add_child(_energon_label)

	_form_label = _make_label("MOD [E/T]: ROBOT", 12, Color("#fde047"))
	lv.add_child(_form_label)

	_ally_label = _make_label("TAKIM: Tek Kişilik", 11, Color("#cbd5e1"))
	lv.add_child(_ally_label)

	# --- Top-center: Boss Progression Strip (with custom Decepticon/Check icons) ---
	_boss_order_panel = _make_panel(Vector2(0, 14), Vector2(590, 44), Color("#c084fc"))
	_boss_order_panel.anchor_left = 0.5
	_boss_order_panel.anchor_right = 0.5
	_boss_order_panel.offset_left = -295
	_boss_order_panel.offset_right = 295
	_hud_root.add_child(_boss_order_panel)

	_boss_order_hbox = HBoxContainer.new()
	_boss_order_hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	_boss_order_hbox.offset_left = 10
	_boss_order_hbox.offset_right = -10
	_boss_order_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_boss_order_hbox.add_theme_constant_override("separation", 6)
	_boss_order_panel.add_child(_boss_order_hbox)
	_refresh_boss_progression_ui()

	# --- Active Boss Health Bar (right below boss order strip) ---
	_boss_panel = _make_panel(Vector2(0, 64), Vector2(480, 58), Color("#e879f9"))
	_boss_panel.anchor_left = 0.5
	_boss_panel.anchor_right = 0.5
	_boss_panel.offset_left = -240
	_boss_panel.offset_right = 240
	_boss_panel.visible = false
	_hud_root.add_child(_boss_panel)

	var bv := VBoxContainer.new()
	bv.position = Vector2(14, 6)
	bv.size = Vector2(452, 46)
	bv.add_theme_constant_override("separation", 4)
	_boss_panel.add_child(bv)

	var boss_hdr := HBoxContainer.new()
	boss_hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	boss_hdr.add_theme_constant_override("separation", 6)
	bv.add_child(boss_hdr)
	boss_hdr.add_child(_make_icon_rect(_tex_decepticon, Vector2(18, 18)))
	_boss_name_label = _make_label("DECEPTICON BOSS", 13, Color("#e879f9"))
	boss_hdr.add_child(_boss_name_label)

	_boss_bar = _make_bar(Color("#c084fc"), 14)
	_boss_bar.value = 100
	bv.add_child(_boss_bar)

	# --- Top-right Scoreboard & Kill Counter Card ---
	var right_panel := _make_panel(Vector2(0, 16), Vector2(296, 174), Color("#facc15"))
	right_panel.anchor_left = 1.0
	right_panel.anchor_right = 1.0
	right_panel.offset_left = -314
	right_panel.offset_right = -18
	_hud_root.add_child(right_panel)

	var rv := VBoxContainer.new()
	rv.position = Vector2(12, 8)
	rv.size = Vector2(272, 158)
	rv.add_theme_constant_override("separation", 3)
	right_panel.add_child(rv)

	_score_label = _make_label("SKOR: 0", 20, Color("#fde047"))
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(_score_label)

	_wave_label = _make_label("DALGA 1 | Çöl Otoyolu", 13, Color("#e2e8f0"))
	_wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(_wave_label)

	_scoreboard_label = _make_label("ÖLDÜRME & SKOR TABLOSU", 12, Color("#38bdf8"))
	_scoreboard_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(_scoreboard_label)

	_best_label = _make_label("EN YÜKSEK: %d" % high_score, 11, Color("#94a3b8"))
	_best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(_best_label)

	_net_label = _make_label("MOD: MENÜ", 11, Color("#38bdf8"))
	_net_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(_net_label)

	# --- PvP Kill Feed (right side, below scoreboard) ---
	_kill_feed_box = VBoxContainer.new()
	_kill_feed_box.anchor_left = 1.0
	_kill_feed_box.anchor_right = 1.0
	_kill_feed_box.offset_left = -336
	_kill_feed_box.offset_right = -18
	_kill_feed_box.offset_top = 200
	_kill_feed_box.offset_bottom = 440
	_kill_feed_box.add_theme_constant_override("separation", 6)
	_kill_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_kill_feed_box)

	# Center wave / spectate banners
	_wave_banner = _make_label("", 34, Color("#fde047"))
	_wave_banner.anchor_left = 0.5
	_wave_banner.anchor_right = 0.5
	_wave_banner.anchor_top = 0.24
	_wave_banner.anchor_bottom = 0.24
	_wave_banner.offset_left = -360
	_wave_banner.offset_right = 360
	_wave_banner.offset_top = -24
	_wave_banner.offset_bottom = 28
	_wave_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wave_banner.add_theme_color_override("font_outline_color", Color(0.06, 0.08, 0.14, 0.95))
	_wave_banner.add_theme_constant_override("outline_size", 8)
	_wave_banner.modulate.a = 0.0
	_hud_root.add_child(_wave_banner)

	_spectate_label = _make_label("", 18, Color("#f87171"))
	_spectate_label.anchor_left = 0.5
	_spectate_label.anchor_right = 0.5
	_spectate_label.anchor_top = 0.17
	_spectate_label.anchor_bottom = 0.17
	_spectate_label.offset_left = -280
	_spectate_label.offset_right = 280
	_spectate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spectate_label.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.08, 0.95))
	_spectate_label.add_theme_constant_override("outline_size", 5)
	_spectate_label.visible = false
	_hud_root.add_child(_spectate_label)

	# Bottom control hint (Left Click = Basic Fire, Right Click = Special Bomb)
	var hint_lbl := _make_label("WASD/Oklar: Hareket  |  Sol Tık/F: Temel Ateş  |  Sağ Tık/Q: Özel Bomba  |  Space: Dash  |  E/T: Dönüşüm  |  Esc: Menü", 13, Color(1, 1, 1, 0.92))
	hint_lbl.anchor_left = 0.5
	hint_lbl.anchor_right = 0.5
	hint_lbl.anchor_top = 1.0
	hint_lbl.anchor_bottom = 1.0
	hint_lbl.offset_left = -560
	hint_lbl.offset_right = 560
	hint_lbl.offset_top = -32
	hint_lbl.offset_bottom = -8
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.1, 0.9))
	hint_lbl.add_theme_constant_override("outline_size", 4)
	_hud_root.add_child(hint_lbl)

	_build_transformers_menu()
	_build_vitrin_overlay()
	_build_pause_and_gameover()


func _build_transformers_menu() -> void:
	_menu_overlay = _make_overlay(Color(0.03, 0.04, 0.09, 0.92))
	var menu_card := _make_center_card(Vector2(1080, 650), Color("#dc2626"))
	_menu_overlay.add_child(menu_card)

	var root_v := VBoxContainer.new()
	root_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_v.offset_left = 24
	root_v.offset_right = -24
	root_v.offset_top = 16
	root_v.offset_bottom = -16
	root_v.add_theme_constant_override("separation", 10)
	menu_card.add_child(root_v)

	# --- Autobot Cybertronian Header Bar ---
	var header_bar := HBoxContainer.new()
	header_bar.add_theme_constant_override("separation", 12)
	root_v.add_child(header_bar)

	header_bar.add_child(_make_icon_rect(_tex_autobot, Vector2(46, 46)))

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_bar.add_child(title_box)

	var title := _make_label("TRANSFORMERS: CYBERTRON ARENA", 26, Color("#facc15"))
	title.add_theme_color_override("font_outline_color", Color(0.08, 0.02, 0.02))
	title.add_theme_constant_override("outline_size", 6)
	title_box.add_child(title)

	var subtitle := _make_label("AUTOBOT KOMUTA MERKEZİ  |  DECEPTICON BOSS SEFERİ & 1v1 PvP", 12, Color("#38bdf8"))
	title_box.add_child(subtitle)

	var vitrin_btn := _make_button("VİTRİN & PROFİL", Color("#9333ea"), Color.WHITE, Vector2(195, 44))
	vitrin_btn.icon = _tex_trophy
	vitrin_btn.expand_icon = true
	vitrin_btn.pressed.connect(_open_vitrin)
	header_bar.add_child(vitrin_btn)

	# --- Mode Selector Bar ---
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 12)
	root_v.add_child(mode_row)
	_mode_coop_btn = _make_button("CO-OP + DECEPTICON BOSS SEFERİ", Color("#22c55e"), Color("#052e16"), Vector2(0, 40))
	_mode_coop_btn.icon = _tex_coop
	_mode_coop_btn.expand_icon = true
	_mode_coop_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_coop_btn.pressed.connect(func(): _select_match_mode(MatchMode.COOP))
	mode_row.add_child(_mode_coop_btn)

	_mode_pvp_btn = _make_button("1v1 SAVAŞ MODU (PvP + KILL FEED)", Color("#1e293b"), Color("#cbd5e1"), Vector2(0, 40))
	_mode_pvp_btn.icon = _tex_pvp
	_mode_pvp_btn.expand_icon = true
	_mode_pvp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_pvp_btn.pressed.connect(func(): _select_match_mode(MatchMode.PVP))
	mode_row.add_child(_mode_pvp_btn)

	# --- Main Two-Column Content ---
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 16)
	root_v.add_child(cols)

	# LEFT COLUMN: Autobot Hangar (5 Characters + Robot/Vehicle Showcase & Stat Bars)
	var left_box := Panel.new()
	left_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_box.size_flags_stretch_ratio = 1.48
	var lsb := StyleBoxFlat.new()
	lsb.bg_color = Color(0.06, 0.08, 0.14, 0.96)
	lsb.border_color = Color("#dc2626")
	lsb.set_border_width_all(2)
	lsb.set_corner_radius_all(12)
	left_box.add_theme_stylebox_override("panel", lsb)
	cols.add_child(left_box)

	var lv := VBoxContainer.new()
	lv.set_anchors_preset(Control.PRESET_FULL_RECT)
	lv.offset_left = 14
	lv.offset_right = -14
	lv.offset_top = 12
	lv.offset_bottom = -12
	lv.add_theme_constant_override("separation", 9)
	left_box.add_child(lv)

	var hangar_hdr := HBoxContainer.new()
	hangar_hdr.add_theme_constant_override("separation", 8)
	lv.add_child(hangar_hdr)
	hangar_hdr.add_child(_make_icon_rect(_tex_autobot, Vector2(20, 20)))
	var h_lbl := _make_label("AUTOBOT HANGARI (5 OYNANABİLİR KARAKTER)", 14, Color("#facc15"))
	h_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hangar_hdr.add_child(h_lbl)
	hangar_hdr.add_child(_make_icon_rect(_tex_energon, Vector2(18, 18)))
	_wallet_label = _make_label("TOPLAM ENERGON: 0", 12, Color("#3cf2ff"))
	hangar_hdr.add_child(_wallet_label)

	# 5 Character Cards Row
	var char_grid := HBoxContainer.new()
	char_grid.add_theme_constant_override("separation", 8)
	lv.add_child(char_grid)

	_char_buttons.clear()
	for cid in GameData.CHARACTER_ORDER:
		var cdata := GameData.get_char(cid)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 126)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.icon = load(str(cdata["robot_tex"]))
		btn.expand_icon = true
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		btn.add_theme_font_size_override("font_size", 12)
		btn.pressed.connect(func(): _select_character(cid))
		char_grid.add_child(btn)
		_char_buttons[cid] = btn

	# Autobot Technical Blueprint / Preview Card (Robot + Vehicle + Stat Bars)
	var det_panel := Panel.new()
	det_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color(0.08, 0.11, 0.19, 0.96)
	dsb.border_color = Color("#38bdf8")
	dsb.set_border_width_all(2)
	dsb.set_corner_radius_all(10)
	det_panel.add_theme_stylebox_override("panel", dsb)
	lv.add_child(det_panel)

	var det_hbox := HBoxContainer.new()
	det_hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	det_hbox.offset_left = 14
	det_hbox.offset_right = -14
	det_hbox.offset_top = 10
	det_hbox.offset_bottom = -10
	det_hbox.add_theme_constant_override("separation", 14)
	det_panel.add_child(det_hbox)

	# Left preview: Robot & Alt-Mode Vehicle side-by-side
	var preview_col := VBoxContainer.new()
	preview_col.custom_minimum_size = Vector2(180, 0)
	preview_col.alignment = BoxContainer.ALIGNMENT_CENTER
	preview_col.add_theme_constant_override("separation", 6)
	det_hbox.add_child(preview_col)

	var prev_row := HBoxContainer.new()
	prev_row.alignment = BoxContainer.ALIGNMENT_CENTER
	prev_row.add_theme_constant_override("separation", 8)
	preview_col.add_child(prev_row)
	_preview_robot_tex = _make_icon_rect(load("res://assets/bumblebee.svg"), Vector2(82, 82))
	_preview_vehicle_tex = _make_icon_rect(load("res://assets/bumblebee_car.svg"), Vector2(86, 68))
	prev_row.add_child(_preview_robot_tex)
	prev_row.add_child(_preview_vehicle_tex)

	var prev_cap := _make_label("ROBOT  /  ARAÇ FORMU [E/T]", 10, Color("#94a3b8"))
	prev_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview_col.add_child(prev_cap)

	# Right info + visual stat bars
	var spec_col := VBoxContainer.new()
	spec_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spec_col.add_theme_constant_override("separation", 5)
	det_hbox.add_child(spec_col)

	_char_detail_label = _make_label("", 12, Color("#e2e8f0"))
	_char_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	spec_col.add_child(_char_detail_label)

	var hp_stat_row := HBoxContainer.new()
	hp_stat_row.add_theme_constant_override("separation", 8)
	spec_col.add_child(hp_stat_row)
	var hp_s_lbl := _make_label("ZIRH / CAN", 11, Color("#4ade80"))
	hp_s_lbl.custom_minimum_size = Vector2(92, 0)
	hp_stat_row.add_child(hp_s_lbl)
	_stat_hp_bar = _make_bar(Color("#22c55e"), 10)
	_stat_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_stat_row.add_child(_stat_hp_bar)

	var spd_stat_row := HBoxContainer.new()
	spd_stat_row.add_theme_constant_override("separation", 8)
	spec_col.add_child(spd_stat_row)
	var spd_s_lbl := _make_label("HIZ / ÇEVİKLİK", 11, Color("#38bdf8"))
	spd_s_lbl.custom_minimum_size = Vector2(92, 0)
	spd_stat_row.add_child(spd_s_lbl)
	_stat_spd_bar = _make_bar(Color("#38bdf8"), 10)
	_stat_spd_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spd_stat_row.add_child(_stat_spd_bar)

	var atk_stat_row := HBoxContainer.new()
	atk_stat_row.add_theme_constant_override("separation", 8)
	spec_col.add_child(atk_stat_row)
	var atk_s_lbl := _make_label("SİLAH GÜCÜ", 11, Color("#facc15"))
	atk_s_lbl.custom_minimum_size = Vector2(92, 0)
	atk_stat_row.add_child(atk_s_lbl)
	_stat_atk_bar = _make_bar(Color("#facc15"), 10)
	_stat_atk_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	atk_stat_row.add_child(_stat_atk_bar)

	var ctrl_note := _make_label("Kontroller: Sol Tık = Temel Ateş (Basılı Tut)  |  Sağ Tık / Q = Özel Bomba  |  E/T = Araç Dönüşümü", 11, Color("#94a3b8"))
	ctrl_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lv.add_child(ctrl_note)

	# RIGHT COLUMN: Account & Connection Panel
	var right_box := Panel.new()
	right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_box.size_flags_stretch_ratio = 1.0
	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color(0.06, 0.08, 0.14, 0.96)
	rsb.border_color = Color(0.22, 0.74, 0.97, 0.55)
	rsb.set_border_width_all(2)
	rsb.set_corner_radius_all(12)
	right_box.add_theme_stylebox_override("panel", rsb)
	cols.add_child(right_box)

	var rv := VBoxContainer.new()
	rv.set_anchors_preset(Control.PRESET_FULL_RECT)
	rv.offset_left = 14
	rv.offset_right = -14
	rv.offset_top = 12
	rv.offset_bottom = -12
	rv.add_theme_constant_override("separation", 8)
	right_box.add_child(rv)

	rv.add_child(_make_label("HESAP & ÇOK OYUNCULU BAĞLANTI", 14, Color("#38bdf8")))

	var net_row := HBoxContainer.new()
	net_row.add_theme_constant_override("separation", 8)
	rv.add_child(net_row)
	var ip_box := VBoxContainer.new()
	ip_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_box.add_child(_make_label("Sunucu IP Adresi", 11, Color("#cbd5e1")))
	_ip_input = _make_input(DEFAULT_IP, "127.0.0.1")
	ip_box.add_child(_ip_input)
	net_row.add_child(ip_box)
	var port_box := VBoxContainer.new()
	port_box.custom_minimum_size = Vector2(96, 0)
	port_box.add_child(_make_label("Port", 11, Color("#cbd5e1")))
	_port_input = _make_input(str(DEFAULT_PORT), "7777")
	port_box.add_child(_port_input)
	net_row.add_child(port_box)

	var user_row := HBoxContainer.new()
	user_row.add_theme_constant_override("separation", 8)
	rv.add_child(user_row)
	var user_box := VBoxContainer.new()
	user_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	user_box.add_child(_make_label("Kullanıcı Adı", 11, Color("#cbd5e1")))
	_user_input = _make_input(local_username, "Örn: Kaan")
	user_box.add_child(_user_input)
	user_row.add_child(user_box)
	var load_prof_btn := _make_button("PROFİL YÜKLE", Color("#334155"), Color("#3cf2ff"), Vector2(114, 34))
	load_prof_btn.size_flags_vertical = Control.SIZE_SHRINK_END
	load_prof_btn.add_theme_font_size_override("font_size", 11)
	load_prof_btn.pressed.connect(_on_load_local_profile_pressed)
	user_row.add_child(load_prof_btn)

	var pass_box := VBoxContainer.new()
	pass_box.add_child(_make_label("Şifre (Host/Client girişi için)", 11, Color("#cbd5e1")))
	_pass_input = _make_input("", "En az 3 karakter")
	_pass_input.secret = true
	pass_box.add_child(_pass_input)
	rv.add_child(pass_box)

	_status_label = _make_label("Host olmak için 'SUNUCU KUR', katılmak için IP girip 'BAĞLAN' deyin.", 11, Color("#94a3b8"))
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rv.add_child(_status_label)

	var btn_row1 := HBoxContainer.new()
	btn_row1.add_theme_constant_override("separation", 8)
	rv.add_child(btn_row1)
	var host_btn := _make_button("SUNUCU KUR (HOST)", Color("#facc15"), Color("#111827"), Vector2(0, 42))
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_btn.pressed.connect(_on_host_pressed)
	btn_row1.add_child(host_btn)
	var join_btn := _make_button("BAĞLAN (GİRİŞ)", Color("#3cf2ff"), Color("#082f49"), Vector2(0, 42))
	join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_btn.pressed.connect(func(): _on_join_pressed("login"))
	btn_row1.add_child(join_btn)

	var btn_row2 := HBoxContainer.new()
	btn_row2.add_theme_constant_override("separation", 8)
	rv.add_child(btn_row2)
	var reg_btn := _make_button("KAYIT OL & BAĞLAN", Color("#22c55e"), Color("#052e16"), Vector2(0, 42))
	reg_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reg_btn.pressed.connect(func(): _on_join_pressed("register"))
	btn_row2.add_child(reg_btn)
	var solo_btn := _make_button("TEK KİŞİLİK OYNA", Color("#334155"), Color("#f8fafc"), Vector2(0, 42))
	solo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	solo_btn.pressed.connect(_on_solo_pressed)
	btn_row2.add_child(solo_btn)

	# Auto-update footer
	var upd_row := HBoxContainer.new()
	upd_row.add_theme_constant_override("separation", 8)
	root_v.add_child(upd_row)
	_update_label = _make_label("Sürüm: v%s" % AutoUpdater.APP_VERSION, 11, Color("#94a3b8"))
	_update_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upd_row.add_child(_update_label)
	_update_btn = _make_button("GÜNCELLE", Color("#4ade80"), Color("#052e16"), Vector2(140, 28))
	_update_btn.visible = false
	_update_btn.pressed.connect(func(): _updater.start_download_and_apply())
	upd_row.add_child(_update_btn)

	_update_bar = _make_bar(Color("#3cf2ff"), 6)
	_update_bar.visible = false
	root_v.add_child(_update_bar)

	_select_match_mode(MatchMode.COOP)
	_select_character(selected_character)
	_refresh_menu_profile_ui()


func _build_vitrin_overlay() -> void:
	_vitrin_overlay = _make_overlay(Color(0.02, 0.04, 0.09, 0.92))
	var card := _make_center_card(Vector2(980, 560), Color("#facc15"))
	_vitrin_overlay.add_child(card)

	var v := _make_vbox_in_card(card, 12)
	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override("separation", 10)
	v.add_child(hdr)
	hdr.add_child(_make_icon_rect(_tex_trophy, Vector2(32, 32)))
	var title := _make_label("AUTOBOT VİTRİNİ & OYUNCU PROFİLİ", 26, Color("#facc15"))
	hdr.add_child(title)

	_vitrin_header_stats = _make_label("", 14, Color("#3cf2ff"))
	_vitrin_header_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_vitrin_header_stats)

	_vitrin_grid = HBoxContainer.new()
	_vitrin_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vitrin_grid.add_theme_constant_override("separation", 10)
	v.add_child(_vitrin_grid)

	var note := _make_label("Not: Karakter seviyeleri oynadıkça artar ve yalnızca kozmetik olarak Vitrin'de ve isim etiketinde görünür (güç artışı vermez).", 12, Color("#94a3b8"))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)

	var close_btn := _make_button("MENÜYE DÖN", Color("#facc15"), Color("#111827"), Vector2(200, 40))
	close_btn.pressed.connect(func(): _vitrin_overlay.visible = false)
	v.add_child(close_btn)
	_vitrin_overlay.visible = false


func _open_vitrin() -> void:
	var uname := _user_input.text.strip_edges()
	if not uname.is_empty() and net_mode != NetMode.CLIENT:
		local_username = uname
		local_profile = AuthStore.get_or_create_local_profile(local_username)
	_refresh_vitrin_ui()
	_vitrin_overlay.visible = true


func _refresh_vitrin_ui() -> void:
	if _vitrin_grid == null:
		return
	for c in _vitrin_grid.get_children():
		c.queue_free()

	var disp := str(local_profile.get("display_name", local_username))
	var wallet := int(local_profile.get("total_energon", 0))
	var kills := int(local_profile.get("total_kills", 0))
	var bosses := int(local_profile.get("bosses_defeated", 0))
	var best_w := int(local_profile.get("best_wave", 1))
	var pvp_w := int(local_profile.get("pvp_wins", 0))
	var hs := int(local_profile.get("high_score", 0))

	_vitrin_header_stats.text = "Komutan: %s  |  Energon: %d  |  Öldürme: %d  |  Boss: %d  |  En İyi Dalga: %d  |  PvP Zafer: %d  |  Skor: %d" % [disp, wallet, kills, bosses, best_w, pvp_w, hs]

	var char_xp: Dictionary = local_profile.get("char_xp", {})
	var char_levels: Dictionary = local_profile.get("char_levels", {})

	for cid in GameData.CHARACTER_ORDER:
		var cdata := GameData.get_char(cid)
		var lv := int(char_levels.get(cid, 1))
		var xp := int(char_xp.get(cid, 0))

		var card := Panel.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var csb := StyleBoxFlat.new()
		csb.bg_color = Color(0.08, 0.11, 0.19, 0.96)
		csb.border_color = Color(str(cdata["accent"]))
		csb.set_border_width_all(2)
		csb.set_corner_radius_all(12)
		card.add_theme_stylebox_override("panel", csb)
		_vitrin_grid.add_child(card)

		var cv := VBoxContainer.new()
		cv.set_anchors_preset(Control.PRESET_FULL_RECT)
		cv.offset_left = 10
		cv.offset_right = -10
		cv.offset_top = 12
		cv.offset_bottom = -12
		cv.alignment = BoxContainer.ALIGNMENT_CENTER
		cv.add_theme_constant_override("separation", 6)
		card.add_child(cv)

		var lv_badge := _make_label("SEVİYE %d" % lv, 15, Color("#facc15"))
		lv_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(lv_badge)

		var tex_rect := _make_icon_rect(load(str(cdata["robot_tex"])), Vector2(96, 96))
		tex_rect.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cv.add_child(tex_rect)

		var cname := _make_label(str(cdata["name"]), 15, Color(str(cdata["accent"])))
		cname.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(cname)

		var crole := _make_label(str(cdata["role"]), 11, Color("#94a3b8"))
		crole.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(crole)

		var xp_bar := _make_bar(Color(str(cdata["accent"])), 8)
		xp_bar.value = GameData.xp_progress_in_level(xp) * 100.0
		cv.add_child(xp_bar)

		var xp_lbl := _make_label("XP: %d / 100" % (xp % 100), 11, Color("#cbd5e1"))
		xp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(xp_lbl)

		var veh_lbl := _make_label(str(cdata["vehicle_label"]), 11, Color("#38bdf8"))
		veh_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(veh_lbl)


func _build_pause_and_gameover() -> void:
	_pause_overlay = _make_overlay(Color(0.05, 0.07, 0.12, 0.72))
	var pause_card := _make_center_card(Vector2(400, 310), Color("#facc15"))
	_pause_overlay.add_child(pause_card)
	var pv := _make_vbox_in_card(pause_card, 12)
	var ptitle := _make_label("DURAKLATILDI", 28, Color("#facc15"))
	ptitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(ptitle)
	var resume_btn := _make_button("DEVAM ET", Color("#3cf2ff"), Color("#082f49"))
	resume_btn.pressed.connect(toggle_pause)
	pv.add_child(resume_btn)
	var restart_p_btn := _make_button("YENİDEN BAŞLAT", Color("#22c55e"), Color("#052e16"))
	restart_p_btn.pressed.connect(func():
		if net_mode != NetMode.CLIENT:
			start_game()
	)
	pv.add_child(restart_p_btn)
	var menu_p_btn := _make_button("ANA MENÜ / ÇIKIŞ", Color("#334155"), Color("#f8fafc"))
	menu_p_btn.pressed.connect(_disconnect_to_menu)
	pv.add_child(menu_p_btn)
	_pause_overlay.visible = false

	_gameover_overlay = _make_overlay(Color(0.09, 0.04, 0.08, 0.82))
	var go_card := _make_center_card(Vector2(480, 340), Color("#ff4d6d"))
	_gameover_overlay.add_child(go_card)
	var gv := _make_vbox_in_card(go_card, 12)
	_gameover_title = _make_label("OYUN BİTTİ", 34, Color("#ff4d6d"))
	_gameover_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gameover_title.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.08))
	_gameover_title.add_theme_constant_override("outline_size", 6)
	gv.add_child(_gameover_title)
	_gameover_stats = _make_label("", 16, Color("#f8fafc"))
	_gameover_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gv.add_child(_gameover_stats)
	_retry_btn = _make_button("TEKRAR OYNA", Color("#facc15"), Color("#111827"))
	_retry_btn.pressed.connect(_on_retry_pressed)
	gv.add_child(_retry_btn)
	var go_menu_btn := _make_button("ANA MENÜ", Color("#334155"), Color("#f8fafc"), Vector2(200, 38))
	go_menu_btn.pressed.connect(_disconnect_to_menu)
	gv.add_child(go_menu_btn)
	_gameover_overlay.visible = false


func _refresh_boss_progression_ui() -> void:
	if _boss_order_hbox == null:
		return
	for c in _boss_order_hbox.get_children():
		c.queue_free()

	if match_mode == MatchMode.PVP:
		_boss_order_panel.visible = false
		return
	_boss_order_panel.visible = (state != GameState.MENU)

	for idx in range(GameData.BOSS_ORDER.size()):
		var bid: String = GameData.BOSS_ORDER[idx]
		var bcfg := GameData.get_boss(bid)
		var is_done: bool = idx <= _highest_boss_step_defeated
		var is_active: bool = (_active_boss_step == idx and _active_boss_id != "")

		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 4)
		_boss_order_hbox.add_child(item)

		if is_done:
			item.add_child(_make_icon_rect(_tex_check, Vector2(14, 14)))
		elif is_active:
			item.add_child(_make_icon_rect(_tex_decepticon, Vector2(16, 16)))

		var col := Color("#4ade80") if is_done else (Color("#facc15") if is_active else Color("#94a3b8"))
		item.add_child(_make_label(str(bcfg["short_name"]), 12 if not is_active else 13, col))

		if idx < GameData.BOSS_ORDER.size() - 1:
			_boss_order_hbox.add_child(_make_label(">", 11, Color("#475569")))

	if _highest_boss_step_defeated >= GameData.BOSS_ORDER.size() - 1 or _active_boss_step >= GameData.BOSS_ORDER.size():
		var next_tier := maxi(2, _active_boss_tier if _active_boss_step >= GameData.BOSS_ORDER.size() else (_highest_boss_step_defeated - GameData.BOSS_ORDER.size() + 3))
		_boss_order_hbox.add_child(_make_label(">", 11, Color("#c084fc")))
		var extra_item := HBoxContainer.new()
		extra_item.add_theme_constant_override("separation", 4)
		_boss_order_hbox.add_child(extra_item)
		if _active_boss_step >= GameData.BOSS_ORDER.size():
			extra_item.add_child(_make_icon_rect(_tex_decepticon, Vector2(16, 16)))
		extra_item.add_child(_make_label("MK.%d" % next_tier, 12, Color("#e879f9")))


func _add_kill_feed_entry(killer_name: String, victim_name: String) -> void:
	if _kill_feed_box == null:
		return
	var entry := Panel.new()
	entry.custom_minimum_size = Vector2(316, 36)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.05, 0.12, 0.90)
	sb.border_color = Color("#ef4444")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	entry.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -10
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	entry.add_child(row)

	row.add_child(_make_label(killer_name, 13, Color("#fde047")))
	row.add_child(_make_icon_rect(_tex_skull, Vector2(18, 18)))
	row.add_child(_make_label(victim_name, 13, Color("#f87171")))

	_kill_feed_box.add_child(entry)
	_sfx.play("kill_feed", 0.05, -5.0)

	while _kill_feed_box.get_child_count() > 5:
		_kill_feed_box.get_child(0).queue_free()

	var tw := create_tween()
	tw.tween_interval(3.4)
	tw.tween_property(entry, "modulate:a", 0.0, 1.0)
	tw.tween_callback(entry.queue_free)


func _on_load_local_profile_pressed() -> void:
	var uname := _user_input.text.strip_edges()
	if uname.length() < 2:
		_set_status("Profil yüklemek için en az 2 karakterlik kullanıcı adı girin.", Color("#f87171"))
		return
	local_username = uname
	local_profile = AuthStore.get_or_create_local_profile(local_username)
	high_score = maxi(high_score, int(local_profile.get("high_score", 0)))
	_refresh_menu_profile_ui()
	_set_status("'%s' profili yüklendi! Energon: %d" % [local_username, int(local_profile.get("total_energon", 0))], Color("#4ade80"))


func _refresh_menu_profile_ui() -> void:
	if _wallet_label != null:
		_wallet_label.text = "TOPLAM ENERGON: %d" % int(local_profile.get("total_energon", 0))

	var char_levels: Dictionary = local_profile.get("char_levels", {})
	for cid in _char_buttons:
		var cid_str := str(cid)
		var btn: Button = _char_buttons[cid]
		var cdata := GameData.get_char(cid_str)
		var lv := int(char_levels.get(cid_str, 1))
		btn.text = "%s\nLv.%d | %d HP" % [str(cdata["name"]), lv, int(cdata["max_health"])]
		var is_sel: bool = (cid_str == selected_character)
		var bg := Color(str(cdata["accent"])) if is_sel else Color("#1e293b")
		var fg := Color("#0f172a") if is_sel else Color("#e2e8f0")
		_style_button(btn, bg, fg)


func _make_input(default_text: String, placeholder: String) -> LineEdit:
	var le := LineEdit.new()
	le.text = default_text
	le.placeholder_text = placeholder
	le.custom_minimum_size = Vector2(0, 34)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.11, 0.14, 0.23, 1.0)
	sb.border_color = Color(0.35, 0.45, 0.65, 0.8)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	le.add_theme_stylebox_override("normal", sb)
	le.add_theme_color_override("font_color", Color.WHITE)
	return le


func _make_panel(pos: Vector2, sz: Vector2, border_col: Color = Color(0.98, 0.80, 0.08, 0.55)) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = sz
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.14, 0.86)
	sb.border_color = border_col
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(12)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _make_bar(fill_color: Color, min_h: int) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, min_h)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.14, 0.17, 0.25, 0.95)
	bg.set_corner_radius_all(6)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(6)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


func _make_overlay(bg_color: Color) -> ColorRect:
	var r := ColorRect.new()
	r.color = bg_color
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_layer.add_child(r)
	return r


func _make_center_card(sz: Vector2, border_col: Color = Color("#facc15")) -> Panel:
	var p := Panel.new()
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = -sz.x * 0.5
	p.offset_right = sz.x * 0.5
	p.offset_top = -sz.y * 0.5
	p.offset_bottom = sz.y * 0.5
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.09, 0.16, 0.97)
	sb.border_color = border_col
	sb.set_border_width_all(3)
	sb.set_corner_radius_all(18)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _make_vbox_in_card(card: Panel, sep: int = 10) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 26
	v.offset_right = -26
	v.offset_top = 18
	v.offset_bottom = -18
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", sep)
	card.add_child(v)
	return v


func _make_button(text: String, bg_col: Color, fg_col: Color, min_sz: Vector2 = Vector2(200, 44)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_sz
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 14)
	_style_button(b, bg_col, fg_col)
	return b


func _style_button(b: Button, bg_col: Color, fg_col: Color) -> void:
	b.add_theme_color_override("font_color", fg_col)
	b.add_theme_color_override("font_hover_color", fg_col)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.set_corner_radius_all(10)
	var sb_h := StyleBoxFlat.new()
	sb_h.bg_color = bg_col.lightened(0.14)
	sb_h.set_corner_radius_all(10)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb)


func _on_update_status(msg: String, color: Color) -> void:
	if _update_label != null:
		_update_label.text = msg
		_update_label.add_theme_color_override("font_color", color)


func _on_update_available(tag: String, _dl_url: String, _rel_url: String, _notes: String) -> void:
	if _update_btn != null:
		_update_btn.text = "İNDİR (%s)" % tag
		_update_btn.visible = true


func _on_update_progress(ratio: float) -> void:
	if _update_bar != null:
		_update_bar.visible = true
		_update_bar.value = ratio * 100.0


func _select_match_mode(mode: MatchMode) -> void:
	match_mode = mode
	if _mode_coop_btn != null and _mode_pvp_btn != null:
		_style_button(_mode_coop_btn, Color("#22c55e") if mode == MatchMode.COOP else Color("#1e293b"), Color("#052e16") if mode == MatchMode.COOP else Color("#cbd5e1"))
		_style_button(_mode_pvp_btn, Color("#ef4444") if mode == MatchMode.PVP else Color("#1e293b"), Color.WHITE if mode == MatchMode.PVP else Color("#cbd5e1"))


func _select_character(char_id: String) -> void:
	selected_character = char_id if GameData.CHARACTERS.has(char_id) else "bumblebee"
	var cdata := GameData.get_char(selected_character)
	var lv := int(local_profile.get("char_levels", {}).get(selected_character, 1))
	if _preview_robot_tex != null:
		_preview_robot_tex.texture = load(str(cdata["robot_tex"]))
	if _preview_vehicle_tex != null:
		_preview_vehicle_tex.texture = load(str(cdata["vehicle_tex"]))
	if _stat_hp_bar != null:
		_stat_hp_bar.value = clampf(float(cdata["max_health"]) / 180.0 * 100.0, 20.0, 100.0)
	if _stat_spd_bar != null:
		_stat_spd_bar.value = clampf(float(cdata["robot_speed"]) / 360.0 * 100.0, 20.0, 100.0)
	if _stat_atk_bar != null:
		var dps := float(cdata["bolt_damage"]) / maxf(0.1, float(cdata["shoot_cooldown"]))
		_stat_atk_bar.value = clampf(dps / 180.0 * 100.0, 25.0, 100.0)
	if _char_detail_label != null:
		_char_detail_label.text = "%s (%s)  |  Seviye %d (Kozmetik)\nSol Tık (Temel): %d Hasar  |  Sağ Tık (Özel): %s\n%s" % [
			str(cdata["name"]), str(cdata["role"]), lv,
			int(cdata["bolt_damage"]), str(cdata["special_name"]), str(cdata["special_desc"])
		]
	_refresh_menu_profile_ui()
	if _local_player != null and state == GameState.MENU:
		_local_player.set_cosmetic_level(lv)
		_local_player.apply_character(selected_character)


# ========================
# NETWORK & AUTH HANDLERS
# ========================

func _set_status(msg: String, color: Color = Color("#94a3b8")) -> void:
	if _status_label != null:
		_status_label.text = msg
		_status_label.add_theme_color_override("font_color", color)


func _on_solo_pressed() -> void:
	_close_network()
	net_mode = NetMode.SOLO
	match_mode = MatchMode.COOP
	local_peer_id = 1
	var uname := _user_input.text.strip_edges()
	local_username = uname if not uname.is_empty() else str(GameData.get_char(selected_character)["name"])
	local_profile = AuthStore.get_or_create_local_profile(local_username)
	var lv := int(local_profile["char_levels"].get(selected_character, 1))
	_peer_usernames.clear()
	_peer_usernames[1] = local_username
	_net_label.text = "MOD: TEK KİŞİLİK"
	_clear_all_players()
	_spawn_player(1, local_username, true, Vector2.ZERO, selected_character, lv)
	start_game()


func _on_host_pressed() -> void:
	var port := int(_port_input.text.strip_edges())
	if port <= 0 or port > 65535:
		_set_status("Geçerli bir port girin (1-65535).", Color("#f87171"))
		return
	var uname := _user_input.text.strip_edges()
	var pw := _pass_input.text
	if uname.length() < 2 or pw.length() < 3:
		_set_status("Kullanıcı adı (min 2) ve şifre (min 3) girin.", Color("#f87171"))
		return

	var res := AuthStore.login(uname, pw)
	if not bool(res["ok"]):
		if str(res["msg"]).contains("Şifre"):
			_set_status(str(res["msg"]), Color("#f87171"))
			return
		res = AuthStore.register(uname, pw)
		if not bool(res["ok"]):
			_set_status(str(res["msg"]), Color("#f87171"))
			return

	_close_network()
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(port, MAX_PLAYERS)
	if err != OK:
		_set_status("Sunucu açılamadı (Port meşgul olabilir). Hata: %d" % err, Color("#f87171"))
		return

	multiplayer.multiplayer_peer = _peer
	net_mode = NetMode.HOST
	local_peer_id = 1
	local_username = str(res["display_name"])
	local_profile = res.get("profile", AuthStore.get_profile(local_username))
	var lv := int(local_profile["char_levels"].get(selected_character, 1))
	high_score = maxi(high_score, int(local_profile.get("high_score", 0)))
	_peer_usernames.clear()
	_peer_usernames[1] = local_username

	var m_str := "PvP" if match_mode == MatchMode.PVP else "CO-OP"
	_net_label.text = "HOST (%s): %d" % [m_str, port]
	_clear_all_players()
	_spawn_player(1, local_username, true, Vector2(-340 if match_mode == MatchMode.PVP else -70, 0), selected_character, lv)
	start_game()
	_show_wave_banner("%s HAZIR | PORT %d" % [m_str, port])


func _on_join_pressed(mode: String) -> void:
	var ip := _ip_input.text.strip_edges()
	var port := int(_port_input.text.strip_edges())
	var uname := _user_input.text.strip_edges()
	var pw := _pass_input.text

	if ip.is_empty():
		_set_status("Sunucu IP adresi girin (örn: 127.0.0.1).", Color("#f87171"))
		return
	if port <= 0 or port > 65535:
		_set_status("Geçerli bir port girin (1-65535).", Color("#f87171"))
		return
	if uname.length() < 2 or pw.length() < 3:
		_set_status("Kullanıcı adı (min 2) ve şifre (min 3) girin.", Color("#f87171"))
		return

	_close_network()
	_pending_auth_mode = mode
	_pending_username = uname
	_pending_password = pw

	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(ip, port)
	if err != OK:
		_set_status("Sunucuya bağlanılamadı. Hata: %d" % err, Color("#f87171"))
		return

	multiplayer.multiplayer_peer = _peer
	net_mode = NetMode.CLIENT
	_set_status("%s:%d adresine bağlanılıyor..." % [ip, port], Color("#3cf2ff"))


func _close_network() -> void:
	if _peer != null:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()


func _disconnect_to_menu() -> void:
	get_tree().paused = false
	_sfx.set_paused(false)
	_sfx.stop_boss_music()
	_sfx.stop_vehicle_engine()
	_close_network()
	net_mode = NetMode.SOLO
	_clear_dynamic_entities()
	_clear_all_players()
	local_profile = AuthStore.get_or_create_local_profile(local_username)
	var lv := int(local_profile["char_levels"].get(selected_character, 1))
	_spawn_player(1, local_username, true, Vector2.ZERO, selected_character, lv)
	_show_menu()
	_set_status("Ana menüye dönüldü.", Color("#94a3b8"))


func _on_connected_to_server() -> void:
	_set_status("Bağlandı! Hesap doğrulanıyor...", Color("#3cf2ff"))
	rpc_id(1, "rpc_request_auth", _pending_auth_mode, _pending_username, _pending_password, selected_character)


func _on_connection_failed() -> void:
	_close_network()
	net_mode = NetMode.SOLO
	_set_status("Sunucuya bağlanılamadı! IP ve Port'u kontrol edin.", Color("#f87171"))


func _on_server_disconnected() -> void:
	_disconnect_to_menu()
	_set_status("Sunucu bağlantısı kesildi.", Color("#f87171"))


func _on_peer_connected(_id: int) -> void:
	if net_mode == NetMode.HOST:
		_show_wave_banner("2. OYUNCU BAĞLANIYOR...")


func _on_peer_disconnected(id: int) -> void:
	if net_mode == NetMode.HOST:
		_remove_player(id)
		_show_wave_banner("2. OYUNCU AYRILDI")


@rpc("any_peer", "reliable")
func rpc_request_auth(mode: String, username: String, password: String, char_id: String = "bumblebee") -> void:
	if net_mode != NetMode.HOST:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	var res := AuthStore.register(username, password) if mode == "register" else AuthStore.login(username, password)
	if not bool(res["ok"]):
		rpc_id(sender_id, "rpc_auth_result", false, str(res["msg"]), "", sender_id, {})
		return

	var disp := str(res["display_name"])
	var prof: Dictionary = res.get("profile", AuthStore.get_profile(disp))
	_peer_usernames[sender_id] = disp

	var valid_char := char_id if GameData.CHARACTERS.has(char_id) else "bumblebee"
	var lv := int(prof.get("char_levels", {}).get(valid_char, 1))

	rpc_id(sender_id, "rpc_auth_result", true, str(res["msg"]), disp, sender_id, prof)

	var spawn_pos := Vector2(340 if match_mode == MatchMode.PVP else 80, 0)
	var p := _spawn_player(sender_id, disp, false, spawn_pos, valid_char, lv)
	p.active = (state == GameState.PLAYING)
	pvp_kills[sender_id] = 0
	player_kills[sender_id] = 0
	player_scores[sender_id] = 0
	if not pvp_kills.has(1):
		pvp_kills[1] = 0
	if not player_kills.has(1):
		player_kills[1] = 0
	if not player_scores.has(1):
		player_scores[1] = 0
	_update_ally_label()
	_update_scoreboard_label()

	var players_info := []
	for pid in _players:
		var pl: Bumblebee = _players[pid]
		players_info.append({
			"id": pid,
			"name": pl.display_name,
			"char_id": pl.character_id,
			"lv": pl.cosmetic_level,
			"pos": pl.global_position,
		})
	rpc("rpc_start_match", players_info, int(match_mode), wave)


@rpc("authority", "reliable")
func rpc_auth_result(ok: bool, message: String, assigned_name: String, peer_id: int, profile: Dictionary = {}) -> void:
	if not ok:
		_close_network()
		net_mode = NetMode.SOLO
		_set_status(message, Color("#f87171"))
		return
	local_peer_id = peer_id
	local_username = assigned_name
	if not profile.is_empty():
		local_profile = profile
	_set_status(message + " Oyuna giriliyor...", Color("#4ade80"))


@rpc("authority", "reliable")
func rpc_profile_sync(profile: Dictionary) -> void:
	if net_mode != NetMode.CLIENT or profile.is_empty():
		return
	local_profile = profile
	_refresh_menu_profile_ui()


@rpc("authority", "reliable")
func rpc_start_match(players_info: Array, mode_int: int = 0, current_wave: int = 1) -> void:
	if net_mode != NetMode.CLIENT:
		return
	match_mode = mode_int as MatchMode
	wave = maxi(1, current_wave)
	_apply_map_for_wave(wave)
	_clear_dynamic_entities()
	_clear_all_players()
	pvp_kills.clear()
	player_kills.clear()
	player_scores.clear()
	for info in players_info:
		var pid := int(info["id"])
		var dname := str(info["name"])
		var cid := str(info.get("char_id", "bumblebee"))
		var lv := int(info.get("lv", 1))
		var pos: Vector2 = info["pos"]
		var p := _spawn_player(pid, dname, pid == local_peer_id, pos, cid, lv)
		p.active = true
		pvp_kills[pid] = 0
		player_kills[pid] = 0
		player_scores[pid] = 0
	state = GameState.PLAYING
	_sfx.set_paused(false)
	_menu_overlay.visible = false
	_vitrin_overlay.visible = false
	_pause_overlay.visible = false
	_gameover_overlay.visible = false
	if _local_player != null:
		var cdata := GameData.get_char(_local_player.character_id)
		_special_title.text = "%s [SAĞ TIK / Q]" % str(cdata["special_name"]).to_upper()
	var m_str := "1v1 PvP" if match_mode == MatchMode.PVP else "CO-OP"
	_net_label.text = "BAĞLI (%s): %s" % [m_str, _ip_input.text.strip_edges()]
	_update_hud_labels()
	_update_ally_label()
	_update_scoreboard_label()
	_refresh_boss_progression_ui()
	_show_wave_banner("SAVAŞ BAŞLADI!" if match_mode == MatchMode.PVP else "CO-OP BAŞLADI!")


@rpc("any_peer", "unreliable_ordered")
func rpc_send_player_input(pos: Vector2, angle: float, dashing: bool, firing: bool, special_firing: bool, vehicle: bool) -> void:
	if net_mode != NetMode.HOST:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if not _players.has(sender_id):
		return
	var p: Bumblebee = _players[sender_id]
	if p.is_downed:
		return
	p.aim_dir = Vector2.from_angle(angle)
	p.is_dashing = dashing
	if vehicle != p.is_vehicle:
		p.set_vehicle_mode(vehicle, true)
	p._target_pos = pos
	p.global_position = pos
	if not vehicle and firing and p._shoot_timer <= 0.0:
		p._shoot_timer = p.shoot_cooldown
		p._fire_bolt()
		var sfx := "ion_shoot" if p.bolt_style == "ion" else "shoot"
		rpc("rpc_play_fx", sfx, pos, p.special_color_hex, "")
	if not vehicle and special_firing and p._special_cd_timer <= 0.0:
		p._special_cd_timer = p.special_cooldown
		p.fire_special_bomb()
		rpc("rpc_play_fx", "bomb_launch", pos, p.special_color_hex, "")


@rpc("authority", "reliable")
func rpc_kill_feed(killer_name: String, victim_name: String) -> void:
	if net_mode != NetMode.CLIENT:
		return
	_add_kill_feed_entry(killer_name, victim_name)


@rpc("authority", "unreliable_ordered")
func rpc_sync_world(snapshot: Dictionary) -> void:
	if net_mode != NetMode.CLIENT:
		return
	score = int(snapshot["score"])
	var new_wave := int(snapshot["wave"])
	if new_wave != wave:
		wave = new_wave
		_apply_map_for_wave(wave)
	match_mode = int(snapshot.get("mode", 0)) as MatchMode
	pvp_kills = snapshot.get("pvp_kills", {})
	player_kills = snapshot.get("player_kills", {})
	player_scores = snapshot.get("player_scores", {})
	_highest_boss_step_defeated = int(snapshot.get("boss_done", -1))
	_active_boss_step = int(snapshot.get("boss_step", -1))
	_active_boss_id = str(snapshot.get("boss_id", ""))
	_active_boss_tier = int(snapshot.get("boss_tier", 1))
	_active_boss_alt = bool(snapshot.get("boss_alt", false))
	_pvp_winner_name = str(snapshot.get("winner", ""))

	var remote_state := int(snapshot["state"])
	if remote_state == GameState.GAMEOVER and state != GameState.GAMEOVER:
		state = GameState.GAMEOVER
		_sfx.stop_boss_music()
		_sfx.stop_vehicle_engine()
		if match_mode == MatchMode.PVP:
			_gameover_title.text = "KAZANAN: %s!" % _pvp_winner_name
			_gameover_title.add_theme_color_override("font_color", Color("#facc15"))
			_gameover_stats.text = "Savaş Modu (1v1 PvP) Tamamlandı!"
		else:
			_gameover_title.text = "OYUN BİTTİ"
			_gameover_title.add_theme_color_override("font_color", Color("#ff4d6d"))
			_gameover_stats.text = "Skor: %d\nUlaşılan Dalga: %d" % [score, wave]
		_retry_btn.text = "HOST YENİDEN BAŞLATSIN"
		_retry_btn.disabled = true
		_gameover_overlay.visible = true
	elif remote_state == GameState.PLAYING and state == GameState.GAMEOVER:
		state = GameState.PLAYING
		_gameover_overlay.visible = false

	# Sync players
	var seen_players := {}
	for pdata in snapshot["players"]:
		var pid := int(pdata["id"])
		seen_players[pid] = true
		var cid := str(pdata.get("char_id", "bumblebee"))
		var lv := int(pdata.get("lv", 1))
		var p: Bumblebee
		if _players.has(pid):
			p = _players[pid]
		else:
			p = _spawn_player(pid, str(pdata["name"]), pid == local_peer_id, pdata["pos"], cid, lv)
		p.active = (state == GameState.PLAYING or (state == GameState.PAUSED and net_mode != NetMode.SOLO))
		p.pvp_mode = (match_mode == MatchMode.PVP)
		p.energon_count = int(pdata["energon"])
		var downed := bool(pdata["downed"])
		var rtimer := float(pdata.get("rtimer", 0.0))
		if pid == local_peer_id:
			var was_downed := p.is_downed
			p.health = int(pdata["hp"])
			p.is_downed = downed
			p.respawn_timer = rtimer
			p.set_cosmetic_level(lv)
			if was_downed and not downed:
				p.global_position = pdata["pos"]
			p.set_display_name(str(pdata["name"]))
			_on_local_health_changed(p.health, p.max_health)
			_energon_label.text = "ENERGON: %d (Toplam: %d)" % [p.energon_count, int(local_profile.get("total_energon", 0))]
		else:
			p.apply_network_state(pdata["pos"], float(pdata["aim"]), int(pdata["hp"]), downed, float(pdata["dash"]), bool(pdata["dashing"]), str(pdata["name"]), cid, bool(pdata.get("vehicle", false)), rtimer, lv)

	for pid in _players.keys():
		if not seen_players.has(pid):
			_remove_player(pid)

	# Sync enemies & Boss bar + Boss Music on Client
	var seen_enemies := {}
	var boss_hp := 0
	var boss_max := 0
	var boss_alive := false
	for edata in snapshot["enemies"]:
		var eid := int(edata["id"])
		seen_enemies[eid] = true
		var etype := str(edata["type"])
		var bid := str(edata.get("boss_id", "megatron"))
		var e: EnemyDrone
		if _remote_enemies.has(eid) and is_instance_valid(_remote_enemies[eid]):
			e = _remote_enemies[eid]
		else:
			e = EnemyDrone.new()
			e.enemy_id = eid
			e.enemy_type = etype
			e.boss_id = bid
			e.is_remote_visual = true
			e.global_position = edata["pos"]
			_enemies_layer.add_child(e)
			_remote_enemies[eid] = e
		e.apply_remote_state(edata["pos"], int(edata["hp"]), bool(edata["flip"]), bool(edata.get("alt", false)), float(edata.get("alt_ang", 0.0)))
		if etype == "boss":
			boss_alive = true
			boss_hp = int(edata["hp"])
			boss_max = int(edata.get("max_hp", 750))
			_active_boss_id = bid
			_active_boss_tier = int(edata.get("tier", 1))
			_active_boss_alt = bool(edata.get("alt", false))

	_update_boss_bar(boss_hp, boss_max)
	if boss_alive and state == GameState.PLAYING:
		_sfx.start_boss_music()
	else:
		_sfx.stop_boss_music()

	for eid in _remote_enemies.keys():
		if not seen_enemies.has(eid):
			var old_e = _remote_enemies[eid]
			if is_instance_valid(old_e):
				old_e.queue_free()
			_remote_enemies.erase(eid)

	# Sync ALL projectiles
	var seen_projs := {}
	for prdata in snapshot.get("projectiles", []):
		var prid := int(prdata["id"])
		seen_projs[prid] = true
		var pr: Projectile
		if _remote_projectiles.has(prid) and is_instance_valid(_remote_projectiles[prid]):
			pr = _remote_projectiles[prid]
		else:
			pr = Projectile.new()
			pr.proj_id = prid
			pr.is_player = bool(prdata["isp"])
			pr.bolt_style = str(prdata["style"])
			pr.bomb_color_hex = str(prdata.get("col", "#facc15"))
			pr.is_remote_visual = true
			pr.global_position = prdata["pos"]
			_projectiles_layer.add_child(pr)
			_remote_projectiles[prid] = pr
		pr.apply_remote_state(prdata["pos"], float(prdata["ang"]), str(prdata.get("col", "")))

	for prid in _remote_projectiles.keys():
		if not seen_projs.has(prid):
			var old_pr = _remote_projectiles[prid]
			if is_instance_valid(old_pr):
				old_pr.queue_free()
			_remote_projectiles.erase(prid)

	# Sync pickups
	var seen_pickups := {}
	for kdata in snapshot["pickups"]:
		var kid := int(kdata["id"])
		seen_pickups[kid] = true
		if not _remote_pickups.has(kid) or not is_instance_valid(_remote_pickups[kid]):
			var pk := Pickup.new()
			pk.pickup_id = kid
			pk.pickup_type = str(kdata["type"])
			pk.is_remote_visual = true
			pk.global_position = kdata["pos"]
			_pickups_layer.add_child(pk)
			_remote_pickups[kid] = pk

	for kid in _remote_pickups.keys():
		if not seen_pickups.has(kid):
			var old_pk = _remote_pickups[kid]
			if is_instance_valid(old_pk):
				old_pk.queue_free()
			_remote_pickups.erase(kid)

	_update_hud_labels()
	_update_ally_label()
	_update_scoreboard_label()
	_refresh_boss_progression_ui()


@rpc("authority", "reliable")
func rpc_play_fx(fx_name: String, pos: Vector2, color_hex: String, text: String) -> void:
	if net_mode != NetMode.CLIENT:
		return
	if fx_name != "":
		_sfx.play(fx_name, 0.06, -6.0)
	if color_hex != "":
		SparkBurst.spawn(_world_layer, pos, Color(color_hex), 12, 165.0, 5.0, 0.32)
	if text != "":
		FloatingText.spawn(_world_layer, pos + Vector2(0, -18), text, Color(color_hex if color_hex != "" else "#fde047"), 19)


# ========================
# GAME LOOP
# ========================

func _show_menu() -> void:
	state = GameState.MENU
	_sfx.set_paused(false)
	_sfx.stop_boss_music()
	_sfx.stop_vehicle_engine()
	if _local_player != null:
		_local_player.active = false
	_menu_overlay.visible = true
	_vitrin_overlay.visible = false
	_pause_overlay.visible = false
	_gameover_overlay.visible = false
	_boss_panel.visible = false
	_boss_order_panel.visible = false
	_spectate_label.visible = false
	_net_label.text = "MOD: MENÜ"
	_refresh_menu_profile_ui()


func start_game() -> void:
	get_tree().paused = false
	_sfx.set_paused(false)
	_sfx.stop_boss_music()
	_sfx.stop_vehicle_engine()
	_clear_dynamic_entities()
	score = 0
	wave = 1
	_applied_map_wave = 0
	_apply_map_for_wave(1)
	_boss_spawned_for_wave = 0
	_highest_boss_step_defeated = -1
	_active_boss_step = -1
	_active_boss_id = ""
	_active_boss_tier = 1
	_active_boss_alt = false
	_pvp_winner_name = ""
	pvp_kills.clear()
	player_kills.clear()
	player_scores.clear()
	for c in _kill_feed_box.get_children():
		c.queue_free()

	_retry_btn.text = "TEKRAR OYNA"
	_retry_btn.disabled = false
	_boss_panel.visible = false
	_spectate_label.visible = false

	var idx := 0
	for pid in _players:
		var p: Bumblebee = _players[pid]
		p.pvp_mode = (match_mode == MatchMode.PVP)
		pvp_kills[pid] = 0
		player_kills[pid] = 0
		player_scores[pid] = 0
		var offset: Vector2
		if match_mode == MatchMode.PVP:
			offset = Vector2(-360 if idx == 0 else 360, 0)
		else:
			offset = Vector2.ZERO if _players.size() == 1 else Vector2(-75 + idx * 150, 0)
		p.reset_player(offset)
		p.active = true
		idx += 1

	state = GameState.PLAYING
	_menu_overlay.visible = false
	_vitrin_overlay.visible = false
	_pause_overlay.visible = false
	_gameover_overlay.visible = false

	if _local_player != null:
		var cdata := GameData.get_char(_local_player.character_id)
		_special_title.text = "%s [SAĞ TIK / Q]" % str(cdata["special_name"]).to_upper()

	for _i in range(6):
		_spawn_pickup("energon")
	if match_mode == MatchMode.COOP:
		_start_wave(1)
	else:
		_enemies_to_spawn = 0
		_show_wave_banner("1v1 SAVAŞ MODU | İLK %d SKOR KAZANIR!" % PVP_WIN_KILLS)

	_update_hud_labels()
	_update_ally_label()
	_update_scoreboard_label()
	_refresh_boss_progression_ui()

	if net_mode == NetMode.HOST:
		var players_info := []
		for pid in _players:
			var pl: Bumblebee = _players[pid]
			players_info.append({
				"id": pid,
				"name": pl.display_name,
				"char_id": pl.character_id,
				"lv": pl.cosmetic_level,
				"pos": pl.global_position,
			})
		rpc("rpc_start_match", players_info, int(match_mode), wave)


func _on_retry_pressed() -> void:
	if net_mode == NetMode.CLIENT:
		return
	start_game()


func toggle_pause() -> void:
	if state == GameState.PLAYING:
		state = GameState.PAUSED
		_pause_overlay.visible = true
		_sfx.set_paused(true)
		if _local_player != null:
			_local_player.input_blocked = true
		if net_mode == NetMode.SOLO:
			get_tree().paused = true
	elif state == GameState.PAUSED:
		state = GameState.PLAYING
		_pause_overlay.visible = false
		_sfx.set_paused(false)
		if _local_player != null:
			_local_player.input_blocked = false
		get_tree().paused = false


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("restart") and net_mode != NetMode.CLIENT and (state == GameState.PLAYING or state == GameState.GAMEOVER):
		start_game()
		return
	if event.is_action_pressed("ui_cancel") and (state == GameState.PLAYING or state == GameState.PAUSED):
		toggle_pause()


func _process(delta: float) -> void:
	_update_camera_and_spectate()

	# Character-specific vehicle engine sound loop
	if state == GameState.PLAYING and _local_player != null and is_instance_valid(_local_player) and not _local_player.is_downed and _local_player.is_vehicle:
		var spd_ratio := _local_player.velocity.length() / maxf(1.0, _local_player.vehicle_speed)
		_sfx.update_vehicle_engine(true, _local_player.character_id, spd_ratio)
	else:
		_sfx.stop_vehicle_engine()

	if _shake_amount > 0.0:
		_shake_amount = maxf(0.0, _shake_amount - 28.0 * delta)
		_camera.offset = Vector2(
			_rng.randf_range(-_shake_amount, _shake_amount),
			_rng.randf_range(-_shake_amount, _shake_amount)
		)
	else:
		_camera.offset = Vector2.ZERO

	if _wave_banner_timer > 0.0:
		_wave_banner_timer -= delta
		_wave_banner.modulate.a = clampf(_wave_banner_timer * 1.3, 0.0, 1.0)

	if state != GameState.PLAYING and not (state == GameState.PAUSED and net_mode != NetMode.SOLO):
		return

	if net_mode == NetMode.CLIENT:
		_sync_timer -= delta
		if _sync_timer <= 0.0 and _local_player != null:
			_sync_timer = 0.03
			var firing_now := (not _local_player.input_blocked) and Input.is_action_pressed("shoot")
			var special_now := (not _local_player.input_blocked) and Input.is_action_pressed("special")
			rpc_id(1, "rpc_send_player_input",
				_local_player.global_position,
				_local_player.aim_dir.angle(),
				_local_player.is_dashing,
				firing_now,
				special_now,
				_local_player.is_vehicle
			)
		return

	# Server / Solo simulation
	_energon_timer -= delta
	if _energon_timer <= 0.0:
		_energon_timer = 2.9
		if _pickups_layer.get_child_count() < 8:
			_spawn_pickup("energon" if match_mode == MatchMode.COOP else ("repair" if _rng.randf() < 0.45 else "energon"))

	if match_mode == MatchMode.COOP:
		var b_hp := 0
		var b_max := 0
		var boss_alive := false
		for child in _enemies_layer.get_children():
			if child is EnemyDrone and child.enemy_type == "boss":
				boss_alive = true
				b_hp = child.hp
				b_max = child.max_hp
				_active_boss_id = child.boss_id
				_active_boss_tier = child.boss_tier
				_active_boss_alt = child.is_alt_mode
				break
		_update_boss_bar(b_hp, b_max)
		if boss_alive and state == GameState.PLAYING:
			_sfx.start_boss_music()
		else:
			_sfx.stop_boss_music()

		if _enemies_to_spawn > 0:
			_spawn_timer -= delta
			if _spawn_timer <= 0.0:
				_spawn_enemy()
				_enemies_to_spawn -= 1
				_spawn_timer = maxf(0.45, 1.15 - wave * 0.05)
		elif _enemies_layer.get_child_count() == 0:
			_wave_break_timer -= delta
			if _wave_break_timer <= 0.0:
				_start_wave(wave + 1)

	if net_mode == NetMode.HOST:
		_sync_timer -= delta
		if _sync_timer <= 0.0:
			_sync_timer = 0.035
			_broadcast_snapshot()


func _update_camera_and_spectate() -> void:
	if _local_player != null and is_instance_valid(_local_player) and not _local_player.is_downed:
		_camera.global_position = _local_player.global_position
		_spectate_label.visible = false
		return

	if state == GameState.PLAYING:
		for pid in _players:
			if pid == local_peer_id:
				continue
			var other: Bumblebee = _players[pid]
			if is_instance_valid(other) and not other.is_downed:
				_camera.global_position = other.global_position
				var rt := _local_player.respawn_timer if _local_player != null else 0.0
				_spectate_label.text = "İZLENİYOR: %s  |  Yeniden Doğuş: %.0fs" % [other.display_name, ceilf(rt)]
				_spectate_label.visible = true
				return
	_spectate_label.visible = false


func _update_boss_bar(hp: int, max_hp: int) -> void:
	if _boss_panel == null:
		return
	if max_hp > 0 and hp > 0 and match_mode == MatchMode.COOP:
		_boss_panel.visible = true
		_boss_bar.max_value = max_hp
		_boss_bar.value = hp
		var bcfg := GameData.get_boss(_active_boss_id)
		var bname := GameData.get_megatron_tier_name(_active_boss_tier) if _active_boss_id == "megatron" else str(bcfg["name"])
		var form_tag := str(bcfg["alt_label"]) if _active_boss_alt else "ROBOT"
		_boss_name_label.text = "%s [%s] (%d / %d)" % [bname, form_tag, hp, max_hp]
		_boss_name_label.add_theme_color_override("font_color", Color(str(bcfg["color"])))
		var fill := _boss_bar.get_theme_stylebox("fill") as StyleBoxFlat
		if fill != null:
			fill.bg_color = Color(str(bcfg["color"]))
	else:
		_boss_panel.visible = false


func _broadcast_snapshot() -> void:
	var p_list := []
	for pid in _players:
		var p: Bumblebee = _players[pid]
		p_list.append({
			"id": pid,
			"name": p.display_name,
			"char_id": p.character_id,
			"lv": p.cosmetic_level,
			"vehicle": p.is_vehicle,
			"pos": p.global_position,
			"aim": p.aim_dir.angle(),
			"hp": p.health,
			"downed": p.is_downed,
			"rtimer": p.respawn_timer,
			"dash": p.get_dash_ratio(),
			"dashing": p.is_dashing,
			"energon": p.energon_count,
		})

	var e_list := []
	for child in _enemies_layer.get_children():
		if child is EnemyDrone:
			var sp := child.get_node_or_null("Sprite2D") as Sprite2D
			e_list.append({
				"id": child.enemy_id,
				"type": child.enemy_type,
				"boss_id": child.boss_id,
				"tier": child.boss_tier,
				"alt": child.is_alt_mode,
				"alt_ang": child.alt_angle,
				"pos": child.global_position,
				"hp": child.hp,
				"max_hp": child.max_hp,
				"flip": sp.flip_h if sp != null else false,
			})

	var pr_list := []
	for child in _projectiles_layer.get_children():
		if child is Projectile:
			pr_list.append({
				"id": child.proj_id,
				"pos": child.global_position,
				"ang": child.rotation,
				"isp": child.is_player,
				"style": child.bolt_style,
				"col": child.bomb_color_hex,
			})

	var k_list := []
	for child in _pickups_layer.get_children():
		if child is Pickup:
			k_list.append({
				"id": child.pickup_id,
				"type": child.pickup_type,
				"pos": child.global_position,
			})

	rpc("rpc_sync_world", {
		"score": score,
		"wave": wave,
		"state": GameState.PLAYING if (state == GameState.PAUSED and net_mode == NetMode.HOST) else state,
		"mode": int(match_mode),
		"pvp_kills": pvp_kills,
		"player_kills": player_kills,
		"player_scores": player_scores,
		"boss_done": _highest_boss_step_defeated,
		"boss_step": _active_boss_step,
		"boss_id": _active_boss_id,
		"boss_tier": _active_boss_tier,
		"boss_alt": _active_boss_alt,
		"winner": _pvp_winner_name,
		"players": p_list,
		"enemies": e_list,
		"projectiles": pr_list,
		"pickups": k_list,
	})


func _start_wave(new_wave: int) -> void:
	wave = new_wave
	_apply_map_for_wave(wave)
	_enemies_to_spawn = 5 + wave * 2 + maxi(0, _players.size() - 1) * 2
	_spawn_timer = 0.6
	_wave_break_timer = 2.2

	for pid in _players:
		var p: Bumblebee = _players[pid]
		if p.is_downed:
			p.revive(int(p.max_health * 0.65))
			FloatingText.spawn(_world_layer, p.global_position + Vector2(0, -30), "CANLANDI!", Color("#4ade80"), 20)
		_grant_player_progress(pid, 15 if wave > 1 else 0, 0, 0, 0, wave, 0)

	var map_name := str(GameData.get_map_theme(wave)["name"])
	var boss_info := GameData.get_boss_for_wave(wave)
	if not boss_info.is_empty() and _boss_spawned_for_wave != wave:
		_boss_spawned_for_wave = wave
		var bid := str(boss_info["boss_id"])
		var btier := int(boss_info["tier"])
		_active_boss_step = int(boss_info["step"])
		_active_boss_id = bid
		_active_boss_tier = btier
		_spawn_boss(bid, btier)
		var btitle := GameData.get_megatron_tier_name(btier) if bid == "megatron" else str(GameData.get_boss(bid)["name"])
		_show_wave_banner("BOSS GELDİ: %s | %s" % [btitle, map_name.to_upper()])
	else:
		_active_boss_step = -1
		_active_boss_id = ""
		_show_wave_banner("DALGA %d  |  %s" % [wave, map_name.to_upper()])

	_update_hud_labels()
	_refresh_boss_progression_ui()
	_sfx.play("wave", 0.03, -5.0)
	if wave > 1:
		_spawn_pickup("energon")
		if _local_player != null and _local_player.health < int(_local_player.max_health * 0.75):
			_spawn_pickup("repair")


func _spawn_boss(bid: String, btier: int = 1) -> void:
	var bcfg := GameData.get_boss(bid)
	var boss := EnemyDrone.new()
	boss.enemy_id = _next_enemy_id
	_next_enemy_id += 1
	boss.enemy_type = "boss"
	boss.boss_id = bid
	boss.boss_tier = btier
	var tier_hp_bonus := maxi(0, btier - 1) * 420
	var coop_scale := 1.0 + float(maxi(0, _players.size() - 1)) * 0.35
	boss.max_hp = int((int(bcfg["base_hp"]) + wave * 65 + tier_hp_bonus) * coop_scale)
	boss.hp = boss.max_hp
	boss.speed = float(bcfg["speed"]) + minf(float(btier - 1) * 14.0, 56.0)
	boss.contact_damage = int(bcfg["contact_damage"]) + (btier - 1) * 4
	boss.global_position = Vector2(0, -ARENA_SIZE.y * 0.5 + 110)
	boss.players_dict = _players
	boss.projectiles_parent = _projectiles_layer
	boss.next_proj_id_cb = Callable(self, "_next_proj_id_fn")
	boss.defeated.connect(_on_enemy_defeated)
	boss.shot_fired.connect(func(_d, _p): _sfx.play("enemy_shoot", 0.06, -9.0))
	boss.boss_transformed.connect(_on_boss_transformed)
	boss.summon_minion.connect(_on_boss_summon_minion)
	_enemies_layer.add_child(boss)
	var bcol := Color(str(bcfg["color"]))
	SparkBurst.spawn(_world_layer, boss.global_position, bcol, 32, 280.0, 8.5, 0.58)
	_sfx.start_boss_music()


func _on_boss_transformed(is_alt: bool, pos: Vector2, bid: String) -> void:
	_sfx.play("boss_transform", 0.03, -2.5)
	var bcfg := GameData.get_boss(bid)
	var txt := "%s MODU!" % str(bcfg["alt_label"]) if is_alt else "ROBOT MODU!"
	FloatingText.spawn(_world_layer, pos + Vector2(0, -48), txt, Color(str(bcfg["color"])), 20)
	if net_mode == NetMode.HOST:
		rpc("rpc_play_fx", "boss_transform", pos, str(bcfg["color"]), txt)


func _on_boss_summon_minion(pos: Vector2) -> void:
	if _enemies_layer.get_child_count() >= 14:
		return
	var enemy := EnemyDrone.new()
	enemy.enemy_id = _next_enemy_id
	_next_enemy_id += 1
	enemy.enemy_type = "scout"
	enemy.max_hp = 42 + wave * 5
	enemy.hp = enemy.max_hp
	enemy.speed = 148.0
	enemy.contact_damage = 12
	enemy.global_position = pos.clamp(-ARENA_SIZE * 0.5 + Vector2(80, 80), ARENA_SIZE * 0.5 - Vector2(80, 80))
	enemy.players_dict = _players
	enemy.projectiles_parent = _projectiles_layer
	enemy.next_proj_id_cb = Callable(self, "_next_proj_id_fn")
	enemy.defeated.connect(_on_enemy_defeated)
	enemy.shot_fired.connect(func(_d, _p): _sfx.play("enemy_shoot", 0.08, -11.0))
	_enemies_layer.add_child(enemy)
	SparkBurst.spawn(_world_layer, enemy.global_position, Color("#38bdf8"), 10, 140.0, 4.5, 0.3)


func _show_wave_banner(text: String) -> void:
	_wave_banner.text = text
	_wave_banner_timer = 2.4
	_wave_banner.modulate.a = 1.0


func _spawn_enemy() -> void:
	var half := ARENA_SIZE * 0.5 - Vector2(70, 70)
	var edge := _rng.randi_range(0, 3)
	var pos := Vector2.ZERO
	match edge:
		0: pos = Vector2(_rng.randf_range(-half.x, half.x), -half.y)
		1: pos = Vector2(_rng.randf_range(-half.x, half.x), half.y)
		2: pos = Vector2(-half.x, _rng.randf_range(-half.y, half.y))
		3: pos = Vector2(half.x, _rng.randf_range(-half.y, half.y))

	var enemy := EnemyDrone.new()
	enemy.enemy_id = _next_enemy_id
	_next_enemy_id += 1
	var use_rammer := wave >= 2 and _rng.randf() < minf(0.45, 0.18 + wave * 0.04)
	enemy.enemy_type = "rammer" if use_rammer else "scout"
	if use_rammer:
		enemy.max_hp = 38 + wave * 6
		enemy.speed = 195.0 + minf(wave * 10.0, 90.0)
		enemy.contact_damage = 18
	else:
		enemy.max_hp = 52 + wave * 8
		enemy.speed = 132.0 + minf(wave * 6.0, 60.0)
		enemy.contact_damage = 12
	enemy.hp = enemy.max_hp
	enemy.global_position = pos
	enemy.players_dict = _players
	enemy.projectiles_parent = _projectiles_layer
	enemy.next_proj_id_cb = Callable(self, "_next_proj_id_fn")
	enemy.defeated.connect(_on_enemy_defeated)
	enemy.shot_fired.connect(func(_d, _p): _sfx.play("enemy_shoot", 0.08, -11.0))
	_enemies_layer.add_child(enemy)
	SparkBurst.spawn(_world_layer, pos, Color("#a855f7"), 8, 120.0, 4.0, 0.3)


func _spawn_pickup(pickup_type: String, custom_pos: Variant = null) -> void:
	var pos := Vector2.ZERO
	if custom_pos != null:
		pos = custom_pos
	else:
		var half := ARENA_SIZE * 0.5 - Vector2(130, 130)
		for _attempt in range(14):
			var cand := Vector2(_rng.randf_range(-half.x, half.x), _rng.randf_range(-half.y, half.y))
			if cand.length() < 110.0:
				continue
			pos = cand
			break

	var p := Pickup.new()
	p.pickup_id = _next_pickup_id
	_next_pickup_id += 1
	p.pickup_type = pickup_type
	p.global_position = pos
	p.collected.connect(_on_pickup_collected)
	_pickups_layer.add_child(p)


func _clear_dynamic_entities() -> void:
	for layer in [_enemies_layer, _pickups_layer, _projectiles_layer]:
		for child in layer.get_children():
			child.queue_free()
	_remote_enemies.clear()
	_remote_pickups.clear()
	_remote_projectiles.clear()


func _grant_player_progress(pid: int, add_xp: int = 0, add_energon: int = 0, add_kills: int = 0, add_bosses: int = 0, wave_reached: int = 0, add_pvp_win: int = 0) -> void:
	if net_mode == NetMode.CLIENT:
		return
	var uname := str(_peer_usernames.get(pid, ""))
	if uname.is_empty() and _players.has(pid):
		uname = (_players[pid] as Bumblebee).display_name
	if uname.is_empty():
		return
	var cid := "bumblebee"
	if _players.has(pid):
		cid = (_players[pid] as Bumblebee).character_id
	var pscore := int(player_scores.get(pid, score))
	var res := AuthStore.record_progress(uname, cid, add_xp, add_energon, add_kills, add_bosses, wave_reached, add_pvp_win, maxi(score, pscore))
	if res.is_empty():
		return
	var prof: Dictionary = res["profile"]
	if pid == local_peer_id:
		local_profile = prof
	elif net_mode == NetMode.HOST:
		rpc_id(pid, "rpc_profile_sync", prof)

	if bool(res.get("leveled_up", false)) and _players.has(pid):
		var p: Bumblebee = _players[pid]
		var new_lv := int(res["new_level"])
		p.set_cosmetic_level(new_lv)
		var msg := "SEVİYE ATLADI! Lv.%d" % new_lv
		FloatingText.spawn(_world_layer, p.global_position + Vector2(0, -44), msg, Color("#facc15"), 21)
		_sfx.play("level_up", 0.03, -4.0)
		if net_mode == NetMode.HOST:
			rpc("rpc_play_fx", "level_up", p.global_position, "#facc15", msg)


func _add_score(points: int, earner_peer_id: int = 0) -> void:
	score += points
	if earner_peer_id > 0:
		player_scores[earner_peer_id] = int(player_scores.get(earner_peer_id, 0)) + points
	elif _players.has(1):
		player_scores[1] = int(player_scores.get(1, 0)) + points

	if score > high_score:
		high_score = score
		_save_high_score()
		AuthStore.update_high_score(local_username, high_score)
	_update_hud_labels()
	_update_scoreboard_label()


func _update_hud_labels() -> void:
	if match_mode == MatchMode.PVP:
		var my_k := int(pvp_kills.get(local_peer_id, 0))
		_score_label.text = "PvP SKOR: %d / %d" % [my_k, PVP_WIN_KILLS]
		_wave_label.text = "1v1 SAVAŞ | %s" % str(GameData.get_map_theme(wave)["name"])
	else:
		_score_label.text = "TAKIM SKORU: %d" % score
		_wave_label.text = "DALGA %d | %s" % [wave, str(GameData.get_map_theme(wave)["name"])]
	_best_label.text = "EN YÜKSEK: %d" % high_score
	if _local_player != null:
		_energon_label.text = "ENERGON: %d (Toplam: %d)" % [_local_player.energon_count, int(local_profile.get("total_energon", 0))]


func _update_scoreboard_label() -> void:
	if _scoreboard_label == null:
		return
	var lines: Array[String] = []
	for pid in _players:
		var p: Bumblebee = _players[pid]
		var k := int(pvp_kills.get(pid, 0)) if match_mode == MatchMode.PVP else int(player_kills.get(pid, 0))
		var sc := int(player_scores.get(pid, 0))
		if match_mode == MatchMode.PVP:
			lines.append("%s: %d / %d Öldürme" % [p.display_name, k, PVP_WIN_KILLS])
		else:
			lines.append("%s: %d Öldürme | %d Skor" % [p.display_name, k, sc])
	_scoreboard_label.text = "\n".join(lines) if not lines.is_empty() else "Öldürme: 0"


func _update_ally_label() -> void:
	if _ally_label == null:
		return
	var allies := []
	for pid in _players:
		if pid == local_peer_id:
			continue
		var p: Bumblebee = _players[pid]
		var st := ("DOĞUYOR %.0fs" % ceilf(p.respawn_timer)) if p.is_downed else ("%d HP" % p.health)
		if match_mode == MatchMode.PVP:
			var k := int(pvp_kills.get(pid, 0))
			allies.append("%s (%d): %s" % [p.display_name, k, st])
		else:
			allies.append("%s: %s" % [p.display_name, st])
	if allies.is_empty():
		_ally_label.text = "TAKIM: Tek Kişilik"
	else:
		_ally_label.text = ("RAKİP: " if match_mode == MatchMode.PVP else "ARKADAŞ: ") + ", ".join(allies)


func _add_shake(amount: float) -> void:
	_shake_amount = maxf(_shake_amount, amount)


func _on_local_health_changed(current: int, max_hp: int) -> void:
	if _hp_bar == null or _hp_label == null:
		return
	_hp_bar.max_value = max_hp
	_hp_bar.value = current
	_hp_label.text = "%d / %d" % [current, max_hp]
	var fill := _hp_bar.get_theme_stylebox("fill") as StyleBoxFlat
	if fill != null:
		var pct := float(current) / maxf(1.0, float(max_hp))
		if pct <= 0.30:
			fill.bg_color = Color("#ef4444")
		elif pct <= 0.60:
			fill.bg_color = Color("#f59e0b")
		else:
			fill.bg_color = Color("#22c55e")


func _on_local_dash_changed(ratio: float) -> void:
	if _dash_bar != null:
		_dash_bar.value = ratio * 100.0


func _on_local_special_changed(ratio: float) -> void:
	if _special_bar != null:
		_special_bar.value = ratio * 100.0


func _on_local_player_fired(_dir: Vector2, char_id: String) -> void:
	var cdata := GameData.get_char(char_id)
	if str(cdata["bolt_style"]) == "ion":
		_sfx.play("ion_shoot", 0.05, -5.0)
		_add_shake(3.8)
	else:
		_sfx.play("shoot", 0.08, -7.0)
		_add_shake(1.8)


func _on_local_player_special_used(_dir: Vector2, _char_id: String, _bomb_kind: String) -> void:
	_sfx.play("bomb_launch", 0.05, -4.0)
	_add_shake(4.5)


func _on_any_bomb_detonated(pos: Vector2, color_hex: String, bomb_kind: String) -> void:
	var sfx_name := "sonic_blast" if bomb_kind == "sonic" else "bomb_explode"
	_sfx.play(sfx_name, 0.06, -4.0)
	_add_shake(6.5)
	if net_mode == NetMode.HOST:
		rpc("rpc_play_fx", sfx_name, pos, color_hex, "")


func _on_local_form_changed(is_vehicle: bool, char_id: String) -> void:
	if _form_label == null:
		return
	var cdata := GameData.get_char(char_id)
	if is_vehicle:
		_form_label.text = "MOD [E/T]: %s (TURBO + ÇARPMA)" % str(cdata["vehicle_label"])
		_form_label.add_theme_color_override("font_color", Color("#38bdf8"))
	else:
		_form_label.text = "MOD [E/T]: %s ROBOT" % str(cdata["name"]).to_upper()
		_form_label.add_theme_color_override("font_color", Color("#fde047"))


func _on_local_player_transformed(_is_vehicle: bool) -> void:
	_sfx.play("transform", 0.03, -2.5)
	_add_shake(4.5)


func _on_local_player_rammed(_enemy_pos: Vector2) -> void:
	_sfx.play("ram", 0.08, -5.0)
	_add_shake(6.0)


func _on_local_player_dashed() -> void:
	_sfx.play("dash", 0.06, -5.0)
	_add_shake(3.5)


func _on_any_player_damaged(pid: int, amount: int, _attacker_peer_id: int) -> void:
	if not _players.has(pid):
		return
	var p: Bumblebee = _players[pid]
	if pid == local_peer_id:
		_sfx.play("hit", 0.06, -3.0)
		_add_shake(8.0)
	FloatingText.spawn(_world_layer, p.global_position + Vector2(0, -28), "-%d" % amount, Color("#ff4d6d"), 22)
	if net_mode == NetMode.HOST:
		rpc("rpc_play_fx", "hit", p.global_position, "#ff4d6d", "-%d" % amount)
	_update_ally_label()


func _on_any_player_respawned(pid: int) -> void:
	if not _players.has(pid):
		return
	var p: Bumblebee = _players[pid]
	FloatingText.spawn(_world_layer, p.global_position + Vector2(0, -32), "YENİDEN DOĞDU!", Color("#4ade80"), 20)
	if net_mode == NetMode.HOST:
		rpc("rpc_play_fx", "heal", p.global_position, "#4ade80", "YENİDEN DOĞDU!")
	_update_ally_label()


func _on_any_player_died(pid: int, attacker_peer_id: int) -> void:
	if not _players.has(pid):
		return
	var victim: Bumblebee = _players[pid]

	if match_mode == MatchMode.PVP:
		if attacker_peer_id > 0 and attacker_peer_id != pid:
			pvp_kills[attacker_peer_id] = int(pvp_kills.get(attacker_peer_id, 0)) + 1
			player_kills[attacker_peer_id] = int(player_kills.get(attacker_peer_id, 0)) + 1
			var attacker_name := "Oyuncu"
			if _players.has(attacker_peer_id):
				attacker_name = (_players[attacker_peer_id] as Bumblebee).display_name
			_add_kill_feed_entry(attacker_name, victim.display_name)
			if net_mode == NetMode.HOST:
				rpc("rpc_kill_feed", attacker_name, victim.display_name)
			_grant_player_progress(attacker_peer_id, 30, 1, 1, 0, wave, 0)
			_show_wave_banner("%s SKOR ALDI!" % attacker_name)
			if int(pvp_kills[attacker_peer_id]) >= PVP_WIN_KILLS:
				_pvp_winner_name = attacker_name
				_grant_player_progress(attacker_peer_id, 60, 5, 0, 0, wave, 1)
				state = GameState.GAMEOVER
				_sfx.stop_boss_music()
				_sfx.stop_vehicle_engine()
				_gameover_title.text = "KAZANAN: %s!" % _pvp_winner_name
				_gameover_title.add_theme_color_override("font_color", Color("#facc15"))
				_gameover_stats.text = "İlk %d skora ulaşan şampiyon oldu!" % PVP_WIN_KILLS
				_gameover_overlay.visible = true
				_sfx.play("wave", 0.0, -2.0)
				if net_mode == NetMode.HOST:
					_broadcast_snapshot()
				return
		victim.respawn_timer = 3.0
		_update_hud_labels()
		_update_ally_label()
		_update_scoreboard_label()
		return

	var any_alive := false
	for id in _players:
		var p: Bumblebee = _players[id]
		if not p.is_downed:
			any_alive = true
			break
	if any_alive:
		victim.respawn_timer = 5.0
		_show_wave_banner("%s DÜŞTÜ | 5s SONRA DOĞACAK" % victim.display_name)
		_update_ally_label()
		return

	state = GameState.GAMEOVER
	_sfx.stop_boss_music()
	_sfx.stop_vehicle_engine()
	_sfx.play("gameover", 0.0, -3.0)
	_add_shake(12.0)
	_save_high_score()
	_gameover_title.text = "OYUN BİTTİ"
	_gameover_title.add_theme_color_override("font_color", Color("#ff4d6d"))
	_gameover_stats.text = "Takım Skoru: %d\nUlaşılan Dalga: %d\nEn Yüksek Skor: %d" % [score, wave, high_score]
	_gameover_overlay.visible = true
	if net_mode == NetMode.HOST:
		_broadcast_snapshot()


func _on_enemy_defeated(enemy_type: String, pos: Vector2, bid: String, btier: int, killer_peer_id: int) -> void:
	var is_boss := (enemy_type == "boss")
	_sfx.play("explosion", 0.1, -3.0 if is_boss else -6.0)
	_add_shake(14.0 if is_boss else 5.0)

	var kpid := killer_peer_id if _players.has(killer_peer_id) else 1
	player_kills[kpid] = int(player_kills.get(kpid, 0)) + 1

	var pts := 120 if enemy_type == "rammer" else 80
	var xp_gain := 14 if enemy_type == "rammer" else 10
	var col_hex := "#fde047"
	var txt := "+%d" % pts

	if is_boss:
		var bcfg := GameData.get_boss(bid)
		pts = int(bcfg["score"]) + maxi(0, btier - 1) * 500
		xp_gain = int(bcfg["xp"]) + maxi(0, btier - 1) * 40
		col_hex = str(bcfg["color"])
		var bname := GameData.get_megatron_tier_name(btier) if bid == "megatron" else str(bcfg["name"])
		txt = "%s YOK EDİLDİ! +%d" % [bname, pts]
		_highest_boss_step_defeated = maxi(_highest_boss_step_defeated, _active_boss_step)
		_active_boss_step = -1
		_active_boss_id = ""
		_sfx.stop_boss_music()
		_refresh_boss_progression_ui()

	_add_score(pts, kpid)
	_grant_player_progress(kpid, xp_gain, 0, 1, 1 if is_boss else 0, wave, 0)
	if is_boss:
		for pid in _players:
			if pid != kpid:
				_grant_player_progress(pid, int(xp_gain * 0.7), 0, 0, 1, wave, 0)

	FloatingText.spawn(_world_layer, pos + Vector2(0, -18), txt, Color(col_hex), 23 if is_boss else 19)
	if net_mode == NetMode.HOST:
		rpc("rpc_play_fx", "explosion", pos, col_hex, txt)

	if is_boss:
		_spawn_pickup("repair", pos + Vector2(-46, 0))
		_spawn_pickup("energon", pos + Vector2(46, 0))
		_spawn_pickup("energon", pos + Vector2(0, 46))
		_spawn_pickup("energon", pos + Vector2(0, -46))
		return

	var roll := _rng.randf()
	if roll < 0.22:
		_spawn_pickup("repair", pos)
	elif roll < 0.46:
		_spawn_pickup("energon", pos)


func _on_pickup_collected(pickup_type: String, pos: Vector2, collector: Node2D) -> void:
	var p := collector as Bumblebee
	if pickup_type == "repair":
		_sfx.play("heal", 0.04, -4.0)
		if p != null:
			p.heal(28)
		FloatingText.spawn(_world_layer, pos + Vector2(0, -18), "+28 CAN", Color("#4ade80"), 20)
		if net_mode == NetMode.HOST:
			rpc("rpc_play_fx", "heal", pos, "#4ade80", "+28 CAN")
	else:
		_sfx.play("energon", 0.06, -5.0)
		if p != null:
			p.energon_count += 1
			p.refund_dash(0.35)
			_grant_player_progress(p.peer_id, 6, 1, 0, 0, wave, 0)
		if match_mode == MatchMode.COOP:
			_add_score(100, p.peer_id if p != null else 1)
		FloatingText.spawn(_world_layer, pos + Vector2(0, -18), "+1 ENERGON" if match_mode == MatchMode.COOP else "DASH +1", Color("#3cf2ff"), 20)
		if net_mode == NetMode.HOST:
			rpc("rpc_play_fx", "energon", pos, "#3cf2ff", "+1 ENERGON" if match_mode == MatchMode.COOP else "DASH +1")


func _load_high_score() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(HIGHSCORE_PATH) == OK:
		high_score = int(cfg.get_value("game", "high_score", 0))


func _save_high_score() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("game", "high_score", high_score)
	cfg.save(HIGHSCORE_PATH)
