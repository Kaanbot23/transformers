extends Node3D

const DEFAULT_IP := "127.0.0.1"
const DEFAULT_PORT := 7777
const MAX_PLAYERS := 2
const PVP_WIN_KILLS := 5
const HIGHSCORE_PATH := "user://highscore_3d.cfg"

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
var pvp_kills: Dictionary = {}
var player_kills: Dictionary = {}
var player_scores: Dictionary = {}
var _peer_usernames: Dictionary = {}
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

# Third-Person Camera state (behind the character's back!)
var _cam_yaw := PI
var _cam_pitch := -0.16
const MOUSE_SENS := 0.0032

var _players: Dictionary = {}
var _local_player: Player3D
var _remote_enemies: Dictionary = {}
var _remote_pickups: Dictionary = {}
var _remote_projectiles: Dictionary = {}

var _sfx: SoundFX3D
var _updater: AutoUpdater3D
var _arena: Arena3D
var _world_layer: Node3D
var _pickups_layer: Node3D
var _enemies_layer: Node3D
var _projectiles_layer: Node3D
var _camera: Camera3D

# SVG Icons
var _tex_autobot: Texture2D
var _tex_decepticon: Texture2D
var _tex_trophy: Texture2D
var _tex_coop: Texture2D
var _tex_pvp: Texture2D
var _tex_skull: Texture2D
var _tex_check: Texture2D
var _tex_energon: Texture2D

# Galactic Trials Modern HUD UI
var _hud_layer: CanvasLayer
var _hud_root: Control
var _speed_lines: _SpeedLinesOverlay
var _crosshair: _CrosshairHUD
var _speed_label: Label
var _speed_bar: ProgressBar
var _hp_bar: ProgressBar
var _hp_label: Label
var _dash_bar: ProgressBar
var _special_bar: ProgressBar
var _special_title: Label
var _energon_bar: ProgressBar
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

var _boss_order_panel: Panel
var _boss_order_hbox: HBoxContainer
var _boss_panel: Panel
var _boss_bar: ProgressBar
var _boss_name_label: Label
var _kill_feed_box: VBoxContainer

var _menu_overlay: ColorRect
var _char_buttons: Dictionary = {}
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
	local_profile = AuthStore3D.get_or_create_local_profile(local_username)

	_tex_autobot = load("res://assets/icon_autobot.svg")
	_tex_decepticon = load("res://assets/icon_decepticon.svg")
	_tex_trophy = load("res://assets/icon_trophy.svg")
	_tex_coop = load("res://assets/icon_coop.svg")
	_tex_pvp = load("res://assets/icon_pvp.svg")
	_tex_skull = load("res://assets/icon_skull.svg")
	_tex_check = load("res://assets/icon_check.svg")
	_tex_energon = load("res://assets/energon_cube.svg")

	_sfx = SoundFX3D.new()
	add_child(_sfx)

	_updater = AutoUpdater3D.new()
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
	_arena = Arena3D.new()
	_arena.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_arena)

	_world_layer = Node3D.new()
	_world_layer.name = "World3D"
	_world_layer.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_world_layer)

	_pickups_layer = Node3D.new()
	_world_layer.add_child(_pickups_layer)
	_enemies_layer = Node3D.new()
	_world_layer.add_child(_enemies_layer)
	_projectiles_layer = Node3D.new()
	_world_layer.add_child(_projectiles_layer)

	_camera = Camera3D.new()
	_camera.fov = 68.0
	_camera.far = 280.0
	_camera.position = Vector3(0, 3.2, 6.5)
	add_child(_camera)
	_camera.look_at(Vector3(0, 1.5, -6.0), Vector3.UP)

	var lv := int(local_profile["char_levels"].get(selected_character, 1))
	_spawn_player(1, local_username, true, Vector3.ZERO, selected_character, lv)


func _spawn_player(pid: int, display_name: String, is_local: bool, spawn_pos: Vector3, char_id: String = "bumblebee", cosmetic_lv: int = 1) -> Player3D:
	if _players.has(pid):
		var existing: Player3D = _players[pid]
		existing.set_display_name(display_name)
		existing.set_cosmetic_level(cosmetic_lv)
		existing.apply_character(char_id)
		existing.is_local = is_local
		existing.is_server_sim = (net_mode != NetMode.CLIENT)
		existing.pvp_mode = (match_mode == MatchMode.PVP)
		existing.camera_ref = _camera
		existing.next_proj_id_cb = Callable(self, "_next_proj_id_fn")
		existing.reset_player(spawn_pos)
		if is_local:
			_local_player = existing
		return existing

	var p := Player3D.new()
	p.name = "Player3D_%d" % pid
	p.peer_id = pid
	p.character_id = char_id
	p.cosmetic_level = maxi(1, cosmetic_lv)
	p.display_name = display_name
	p.is_local = is_local
	p.is_server_sim = (net_mode != NetMode.CLIENT)
	p.pvp_mode = (match_mode == MatchMode.PVP)
	p.next_proj_id_cb = Callable(self, "_next_proj_id_fn")
	p.position = spawn_pos
	p.setup(_projectiles_layer, _camera)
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
		var p: Player3D = _players[pid]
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
		var p: Player3D = _players[pid]
		if is_instance_valid(p):
			p.queue_free()
	_players.clear()
	_local_player = null


# ========================
# GALACTIC TRIALS MODERN HUD & MENU
# ========================

func _make_icon_rect(tex: Texture2D, sz: Vector2) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = tex
	tr.custom_minimum_size = sz
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	return tr


func _make_sharp_panel(pos: Vector2, sz: Vector2, accent_col: Color, left_bar_w: int = 4) -> Panel:
	# Sleek angular Galactic Trials dark-carbon panel (sharp corners, razor accent stripe)
	var p := Panel.new()
	p.position = pos
	p.size = sz
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.06, 0.10, 0.84)
	sb.border_color = accent_col
	sb.border_width_left = left_bar_w
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(2)
	p.add_theme_stylebox_override("panel", sb)
	return p


func _make_sharp_bar(fill_color: Color, min_h: int) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, min_h)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.09, 0.12, 0.18, 0.92)
	bg.set_corner_radius_all(1)
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.set_corner_radius_all(1)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	return bar


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	add_child(_hud_layer)

	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(_hud_root)

	# Radial Speed-Lines Overlay
	_speed_lines = _SpeedLinesOverlay.new()
	_speed_lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	_speed_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_speed_lines)

	# Center 3rd-Person Cybertronian Aiming Crosshair
	_crosshair = _CrosshairHUD.new()
	_crosshair.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_crosshair)

	# --- TOP-LEFT: Galactic Trials Brand Badge & Ally Status ---
	var tl_panel := _make_sharp_panel(Vector2(20, 16), Vector2(256, 56), Color("#dc2626"), 5)
	_hud_root.add_child(tl_panel)
	var tl_row := HBoxContainer.new()
	tl_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	tl_row.offset_left = 10
	tl_row.offset_right = -10
	tl_row.add_theme_constant_override("separation", 10)
	tl_panel.add_child(tl_row)
	tl_row.add_child(_make_icon_rect(_tex_autobot, Vector2(32, 32)))
	var tl_v := VBoxContainer.new()
	tl_v.alignment = BoxContainer.ALIGNMENT_CENTER
	tl_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl_row.add_child(tl_v)
	tl_v.add_child(_make_label("GALACTIC TRIALS 3D", 12, Color("#f8fafc")))
	_ally_label = _make_label("TAKIM: Tek Kişilik", 11, Color("#3cf2ff"))
	tl_v.add_child(_ally_label)

	# --- BOTTOM-LEFT: Speedometer (KM/H) + Dash + Health Cluster (Galactic Trials Style!) ---
	var bl_panel := _make_sharp_panel(Vector2(20, 0), Vector2(320, 146), Color("#3cf2ff"), 5)
	bl_panel.anchor_top = 1.0
	bl_panel.anchor_bottom = 1.0
	bl_panel.offset_top = -168
	bl_panel.offset_bottom = -22
	_hud_root.add_child(bl_panel)

	var bl_v := VBoxContainer.new()
	bl_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	bl_v.offset_left = 14
	bl_v.offset_right = -14
	bl_v.offset_top = 10
	bl_v.offset_bottom = -10
	bl_v.add_theme_constant_override("separation", 6)
	bl_panel.add_child(bl_v)

	var spd_row := HBoxContainer.new()
	bl_v.add_child(spd_row)
	_speed_bar = _make_sharp_bar(Color("#3cf2ff"), 10)
	_speed_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_speed_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	spd_row.add_child(_speed_bar)
	_speed_label = _make_label("0 KM/H", 16, Color("#e2e8f0"))
	_speed_label.custom_minimum_size = Vector2(90, 0)
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	spd_row.add_child(_speed_label)

	var dash_row := HBoxContainer.new()
	bl_v.add_child(dash_row)
	var dash_t := _make_label("BOOST / DASH", 10, Color("#38bdf8"))
	dash_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dash_row.add_child(dash_t)
	dash_row.add_child(_make_label("[SPACE]", 10, Color("#94a3b8")))
	_dash_bar = _make_sharp_bar(Color("#0ea5e9"), 7)
	_dash_bar.value = 100
	bl_v.add_child(_dash_bar)

	var hp_row := HBoxContainer.new()
	bl_v.add_child(hp_row)
	var hp_t := _make_label("ZIRH / CAN", 11, Color("#4ade80"))
	hp_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_row.add_child(hp_t)
	_hp_label = _make_label("100 / 100", 12, Color.WHITE)
	hp_row.add_child(_hp_label)
	_hp_bar = _make_sharp_bar(Color("#22c55e"), 14)
	_hp_bar.value = 100
	bl_v.add_child(_hp_bar)

	_form_label = _make_label("FORM [E/T]: ROBOT", 11, Color("#facc15"))
	bl_v.add_child(_form_label)

	# --- BOTTOM-RIGHT: Energon Magenta Charge + Special Bomb Cluster (Galactic Trials Style!) ---
	var br_panel := _make_sharp_panel(Vector2(0, 0), Vector2(310, 114), Color("#e879f9"), 5)
	br_panel.anchor_left = 1.0
	br_panel.anchor_right = 1.0
	br_panel.anchor_top = 1.0
	br_panel.anchor_bottom = 1.0
	br_panel.offset_left = -330
	br_panel.offset_right = -20
	br_panel.offset_top = -136
	br_panel.offset_bottom = -22
	_hud_root.add_child(br_panel)

	var br_v := VBoxContainer.new()
	br_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	br_v.offset_left = 14
	br_v.offset_right = -14
	br_v.offset_top = 10
	br_v.offset_bottom = -10
	br_v.add_theme_constant_override("separation", 6)
	br_panel.add_child(br_v)

	var sp_row := HBoxContainer.new()
	br_v.add_child(sp_row)
	_special_title = _make_label("ÖZEL YETENEK", 11, Color("#facc15"))
	_special_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp_row.add_child(_special_title)
	sp_row.add_child(_make_label("[SAĞ TIK / Q]", 10, Color("#cbd5e1")))
	_special_bar = _make_sharp_bar(Color("#f97316"), 10)
	_special_bar.value = 100
	br_v.add_child(_special_bar)

	var en_row := HBoxContainer.new()
	en_row.add_theme_constant_override("separation", 6)
	br_v.add_child(en_row)
	en_row.add_child(_make_icon_rect(_tex_energon, Vector2(16, 16)))
	_energon_label = _make_label("ENERGON: 0", 12, Color("#e879f9"))
	_energon_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	en_row.add_child(_energon_label)
	_energon_bar = _make_sharp_bar(Color("#d946ef"), 8)
	_energon_bar.value = 0
	br_v.add_child(_energon_bar)

	# --- TOP-CENTER: Sharp Minimal Boss Progression & Boss HP ---
	_boss_order_panel = _make_sharp_panel(Vector2(0, 14), Vector2(560, 38), Color("#a855f7"), 4)
	_boss_order_panel.anchor_left = 0.5
	_boss_order_panel.anchor_right = 0.5
	_boss_order_panel.offset_left = -280
	_boss_order_panel.offset_right = 280
	_hud_root.add_child(_boss_order_panel)

	_boss_order_hbox = HBoxContainer.new()
	_boss_order_hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	_boss_order_hbox.offset_left = 10
	_boss_order_hbox.offset_right = -10
	_boss_order_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	_boss_order_hbox.add_theme_constant_override("separation", 6)
	_boss_order_panel.add_child(_boss_order_hbox)
	_refresh_boss_progression_ui()

	_boss_panel = _make_sharp_panel(Vector2(0, 58), Vector2(460, 52), Color("#dc2626"), 5)
	_boss_panel.anchor_left = 0.5
	_boss_panel.anchor_right = 0.5
	_boss_panel.offset_left = -230
	_boss_panel.offset_right = 230
	_boss_panel.visible = false
	_hud_root.add_child(_boss_panel)

	var bv := VBoxContainer.new()
	bv.set_anchors_preset(Control.PRESET_FULL_RECT)
	bv.offset_left = 12
	bv.offset_right = -12
	bv.offset_top = 6
	bv.offset_bottom = -6
	bv.add_theme_constant_override("separation", 4)
	_boss_panel.add_child(bv)
	var boss_hdr := HBoxContainer.new()
	boss_hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	boss_hdr.add_theme_constant_override("separation", 6)
	bv.add_child(boss_hdr)
	boss_hdr.add_child(_make_icon_rect(_tex_decepticon, Vector2(16, 16)))
	_boss_name_label = _make_label("DECEPTICON BOSS", 12, Color("#f8fafc"))
	boss_hdr.add_child(_boss_name_label)
	_boss_bar = _make_sharp_bar(Color("#dc2626"), 12)
	_boss_bar.value = 100
	bv.add_child(_boss_bar)

	# --- TOP-RIGHT: Galactic Trials Mission / Wave & Scoreboard ---
	var right_panel := _make_sharp_panel(Vector2(0, 16), Vector2(292, 138), Color("#3cf2ff"), 4)
	right_panel.anchor_left = 1.0
	right_panel.anchor_right = 1.0
	right_panel.offset_left = -312
	right_panel.offset_right = -20
	_hud_root.add_child(right_panel)

	var rv := VBoxContainer.new()
	rv.set_anchors_preset(Control.PRESET_FULL_RECT)
	rv.offset_left = 12
	rv.offset_right = -12
	rv.offset_top = 8
	rv.offset_bottom = -8
	rv.add_theme_constant_override("separation", 3)
	right_panel.add_child(rv)

	_wave_label = _make_label("DALGA 1  |  GALACTIC TRIALS", 12, Color("#3cf2ff"))
	_wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(_wave_label)

	_score_label = _make_label("SKOR: 0", 20, Color("#f8fafc"))
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(_score_label)

	_scoreboard_label = _make_label("", 11, Color("#cbd5e1"))
	_scoreboard_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(_scoreboard_label)

	_best_label = _make_label("REKOR: %d" % high_score, 10, Color("#64748b"))
	_best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(_best_label)

	_net_label = _make_label("3D ONLINE", 10, Color("#38bdf8"))
	_net_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(_net_label)

	# PvP Kill Feed
	_kill_feed_box = VBoxContainer.new()
	_kill_feed_box.anchor_left = 1.0
	_kill_feed_box.anchor_right = 1.0
	_kill_feed_box.offset_left = -320
	_kill_feed_box.offset_right = -20
	_kill_feed_box.offset_top = 166
	_kill_feed_box.offset_bottom = 390
	_kill_feed_box.add_theme_constant_override("separation", 5)
	_kill_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(_kill_feed_box)

	# Center Banners
	_wave_banner = _make_label("", 30, Color("#f8fafc"))
	_wave_banner.anchor_left = 0.5
	_wave_banner.anchor_right = 0.5
	_wave_banner.anchor_top = 0.22
	_wave_banner.anchor_bottom = 0.22
	_wave_banner.offset_left = -380
	_wave_banner.offset_right = 380
	_wave_banner.offset_top = -22
	_wave_banner.offset_bottom = 26
	_wave_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wave_banner.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.10, 0.95))
	_wave_banner.add_theme_constant_override("outline_size", 6)
	_wave_banner.modulate.a = 0.0
	_hud_root.add_child(_wave_banner)

	_spectate_label = _make_label("", 16, Color("#ef4444"))
	_spectate_label.anchor_left = 0.5
	_spectate_label.anchor_right = 0.5
	_spectate_label.anchor_top = 0.16
	_spectate_label.anchor_bottom = 0.16
	_spectate_label.offset_left = -280
	_spectate_label.offset_right = 280
	_spectate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spectate_label.visible = false
	_hud_root.add_child(_spectate_label)

	# Minimal bottom-center control bar
	var hint_lbl := _make_label("WASD: Hareket  |  Fare: Kamera & Nişan  |  Sol Tık: Ateş  |  Sağ Tık/Q: Özel  |  Space: Dash  |  E: Dönüşüm  |  C: Konuş/Selam  |  Esc: Menü", 11, Color(0.85, 0.92, 1.0, 0.75))
	hint_lbl.anchor_left = 0.5
	hint_lbl.anchor_right = 0.5
	hint_lbl.anchor_top = 1.0
	hint_lbl.anchor_bottom = 1.0
	hint_lbl.offset_left = -460
	hint_lbl.offset_right = 460
	hint_lbl.offset_top = -20
	hint_lbl.offset_bottom = -4
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_root.add_child(hint_lbl)

	_build_galactic_menu()
	_build_vitrin_overlay()
	_build_pause_and_gameover()


func _build_galactic_menu() -> void:
	_menu_overlay = _make_overlay(Color(0.02, 0.03, 0.07, 0.90))
	var menu_card := _make_center_card(Vector2(1080, 648), Color("#dc2626"))
	_menu_overlay.add_child(menu_card)

	var root_v := VBoxContainer.new()
	root_v.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_v.offset_left = 26
	root_v.offset_right = -26
	root_v.offset_top = 18
	root_v.offset_bottom = -16
	root_v.add_theme_constant_override("separation", 12)
	menu_card.add_child(root_v)

	# --- Sleek Metallic TRANSFORMERS: GALACTIC TRIALS Header Plaque ---
	var header_panel := _make_sharp_panel(Vector2.ZERO, Vector2(0, 64), Color("#e2e8f0"), 6)
	header_panel.custom_minimum_size = Vector2(0, 64)
	root_v.add_child(header_panel)

	var header_bar := HBoxContainer.new()
	header_bar.set_anchors_preset(Control.PRESET_FULL_RECT)
	header_bar.offset_left = 14
	header_bar.offset_right = -14
	header_bar.add_theme_constant_override("separation", 14)
	header_panel.add_child(header_bar)
	header_bar.add_child(_make_icon_rect(_tex_autobot, Vector2(44, 44)))

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	header_bar.add_child(title_box)

	var title := _make_label("TRANSFORMERS  //  GALACTIC TRIALS", 24, Color("#ef4444"))
	title.add_theme_color_override("font_outline_color", Color(0.92, 0.94, 0.98, 0.35))
	title.add_theme_constant_override("outline_size", 2)
	title_box.add_child(title)
	title_box.add_child(_make_label("CYBERTRON 3D THIRD-PERSON ARENA  |  CO-OP BOSS SEFERİ & 1v1 PvP", 11, Color("#94a3b8")))

	var vitrin_btn := _make_button("VİTRİN & PROFİL", Color("#1e293b"), Color("#f8fafc"), Vector2(184, 38), Color("#3cf2ff"))
	vitrin_btn.icon = _tex_trophy
	vitrin_btn.expand_icon = true
	vitrin_btn.pressed.connect(_open_vitrin)
	header_bar.add_child(vitrin_btn)

	# --- Mode Tabs (Sharp Tactical Bars) ---
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	root_v.add_child(mode_row)
	_mode_coop_btn = _make_button("CO-OP + DECEPTICON BOSS SEFERİ", Color("#0f172a"), Color("#f8fafc"), Vector2(0, 38), Color("#3cf2ff"))
	_mode_coop_btn.icon = _tex_coop
	_mode_coop_btn.expand_icon = true
	_mode_coop_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_coop_btn.pressed.connect(func(): _select_match_mode(MatchMode.COOP))
	mode_row.add_child(_mode_coop_btn)

	_mode_pvp_btn = _make_button("1v1 SAVAŞ MODU (PvP + KILL FEED)", Color("#0f172a"), Color("#94a3b8"), Vector2(0, 38), Color("#334155"))
	_mode_pvp_btn.icon = _tex_pvp
	_mode_pvp_btn.expand_icon = true
	_mode_pvp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_pvp_btn.pressed.connect(func(): _select_match_mode(MatchMode.PVP))
	mode_row.add_child(_mode_pvp_btn)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	root_v.add_child(cols)

	# LEFT COLUMN: Autobot Hangar
	var left_box := _make_sharp_panel(Vector2.ZERO, Vector2.ZERO, Color("#334155"), 3)
	left_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_box.size_flags_stretch_ratio = 1.48
	cols.add_child(left_box)

	var lv := VBoxContainer.new()
	lv.set_anchors_preset(Control.PRESET_FULL_RECT)
	lv.offset_left = 14
	lv.offset_right = -14
	lv.offset_top = 12
	lv.offset_bottom = -12
	lv.add_theme_constant_override("separation", 10)
	left_box.add_child(lv)

	var hangar_hdr := HBoxContainer.new()
	hangar_hdr.add_theme_constant_override("separation", 8)
	lv.add_child(hangar_hdr)
	hangar_hdr.add_child(_make_icon_rect(_tex_autobot, Vector2(18, 18)))
	var h_lbl := _make_label("AUTOBOT SEÇİMİ", 13, Color("#e2e8f0"))
	h_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hangar_hdr.add_child(h_lbl)
	hangar_hdr.add_child(_make_icon_rect(_tex_energon, Vector2(16, 16)))
	_wallet_label = _make_label("ENERGON: 0", 12, Color("#e879f9"))
	hangar_hdr.add_child(_wallet_label)

	var char_grid := HBoxContainer.new()
	char_grid.add_theme_constant_override("separation", 8)
	lv.add_child(char_grid)

	_char_buttons.clear()
	for cid in GameData3D.CHARACTER_ORDER:
		var cdata := GameData3D.get_char(cid)
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0, 120)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.icon = load(str(cdata["robot_tex"]))
		btn.expand_icon = true
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		btn.add_theme_font_size_override("font_size", 11)
		btn.pressed.connect(func(): _select_character(cid))
		char_grid.add_child(btn)
		_char_buttons[cid] = btn

	var det_panel := _make_sharp_panel(Vector2.ZERO, Vector2.ZERO, Color("#3cf2ff"), 4)
	det_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lv.add_child(det_panel)

	var det_hbox := HBoxContainer.new()
	det_hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	det_hbox.offset_left = 14
	det_hbox.offset_right = -14
	det_hbox.offset_top = 10
	det_hbox.offset_bottom = -10
	det_hbox.add_theme_constant_override("separation", 14)
	det_panel.add_child(det_hbox)

	var preview_col := VBoxContainer.new()
	preview_col.custom_minimum_size = Vector2(176, 0)
	preview_col.alignment = BoxContainer.ALIGNMENT_CENTER
	preview_col.add_theme_constant_override("separation", 6)
	det_hbox.add_child(preview_col)

	var prev_row := HBoxContainer.new()
	prev_row.alignment = BoxContainer.ALIGNMENT_CENTER
	prev_row.add_theme_constant_override("separation", 8)
	preview_col.add_child(prev_row)
	_preview_robot_tex = _make_icon_rect(load("res://assets/bumblebee.svg"), Vector2(78, 78))
	_preview_vehicle_tex = _make_icon_rect(load("res://assets/bumblebee_car.svg"), Vector2(82, 64))
	prev_row.add_child(_preview_robot_tex)
	prev_row.add_child(_preview_vehicle_tex)
	var prev_cap := _make_label("ROBOT  //  ARAÇ [E/T]", 10, Color("#64748b"))
	prev_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	preview_col.add_child(prev_cap)

	var spec_col := VBoxContainer.new()
	spec_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spec_col.add_theme_constant_override("separation", 6)
	det_hbox.add_child(spec_col)

	_char_detail_label = _make_label("", 12, Color("#e2e8f0"))
	_char_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	spec_col.add_child(_char_detail_label)

	var hp_r := HBoxContainer.new()
	hp_r.add_theme_constant_override("separation", 8)
	spec_col.add_child(hp_r)
	var hl := _make_label("ZIRH", 10, Color("#4ade80"))
	hl.custom_minimum_size = Vector2(68, 0)
	hp_r.add_child(hl)
	_stat_hp_bar = _make_sharp_bar(Color("#22c55e"), 8)
	_stat_hp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_r.add_child(_stat_hp_bar)

	var spd_r := HBoxContainer.new()
	spd_r.add_theme_constant_override("separation", 8)
	spec_col.add_child(spd_r)
	var sl := _make_label("HIZ", 10, Color("#3cf2ff"))
	sl.custom_minimum_size = Vector2(68, 0)
	spd_r.add_child(sl)
	_stat_spd_bar = _make_sharp_bar(Color("#3cf2ff"), 8)
	_stat_spd_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spd_r.add_child(_stat_spd_bar)

	var atk_r := HBoxContainer.new()
	atk_r.add_theme_constant_override("separation", 8)
	spec_col.add_child(atk_r)
	var al := _make_label("ATEŞ GÜCÜ", 10, Color("#facc15"))
	al.custom_minimum_size = Vector2(68, 0)
	atk_r.add_child(al)
	_stat_atk_bar = _make_sharp_bar(Color("#facc15"), 8)
	_stat_atk_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	atk_r.add_child(_stat_atk_bar)

	# RIGHT COLUMN: Tactical Connection & Account
	var right_box := _make_sharp_panel(Vector2.ZERO, Vector2.ZERO, Color("#334155"), 3)
	right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_box.size_flags_stretch_ratio = 1.0
	cols.add_child(right_box)

	var rv := VBoxContainer.new()
	rv.set_anchors_preset(Control.PRESET_FULL_RECT)
	rv.offset_left = 14
	rv.offset_right = -14
	rv.offset_top = 12
	rv.offset_bottom = -12
	rv.add_theme_constant_override("separation", 8)
	right_box.add_child(rv)

	rv.add_child(_make_label("OTURUM & AĞ BAĞLANTISI", 13, Color("#3cf2ff")))

	var net_row := HBoxContainer.new()
	net_row.add_theme_constant_override("separation", 8)
	rv.add_child(net_row)
	var ip_box := VBoxContainer.new()
	ip_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_box.add_child(_make_label("SUNUCU IP", 10, Color("#94a3b8")))
	_ip_input = _make_input(DEFAULT_IP, "127.0.0.1")
	ip_box.add_child(_ip_input)
	net_row.add_child(ip_box)
	var port_box := VBoxContainer.new()
	port_box.custom_minimum_size = Vector2(92, 0)
	port_box.add_child(_make_label("PORT", 10, Color("#94a3b8")))
	_port_input = _make_input(str(DEFAULT_PORT), "7777")
	port_box.add_child(_port_input)
	net_row.add_child(port_box)

	var user_row := HBoxContainer.new()
	user_row.add_theme_constant_override("separation", 8)
	rv.add_child(user_row)
	var user_box := VBoxContainer.new()
	user_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	user_box.add_child(_make_label("KULLANICI ADI", 10, Color("#94a3b8")))
	_user_input = _make_input(local_username, "Örn: Kaan")
	user_box.add_child(_user_input)
	user_row.add_child(user_box)
	var load_prof_btn := _make_button("YÜKLE", Color("#1e293b"), Color("#3cf2ff"), Vector2(86, 34), Color("#3cf2ff"))
	load_prof_btn.size_flags_vertical = Control.SIZE_SHRINK_END
	load_prof_btn.add_theme_font_size_override("font_size", 11)
	load_prof_btn.pressed.connect(_on_load_local_profile_pressed)
	user_row.add_child(load_prof_btn)

	var pass_box := VBoxContainer.new()
	pass_box.add_child(_make_label("ŞİFRE", 10, Color("#94a3b8")))
	_pass_input = _make_input("", "En az 3 karakter")
	_pass_input.secret = true
	pass_box.add_child(_pass_input)
	rv.add_child(pass_box)

	_status_label = _make_label("Tek Kişilik oyna veya Sunucu Kur / Bağlan.", 11, Color("#94a3b8"))
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rv.add_child(_status_label)

	var solo_btn := _make_button("TEK KİŞİLİK BAŞLAT", Color("#dc2626"), Color.WHITE, Vector2(0, 44), Color("#f87171"))
	solo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	solo_btn.pressed.connect(_on_solo_pressed)
	rv.add_child(solo_btn)

	var btn_row1 := HBoxContainer.new()
	btn_row1.add_theme_constant_override("separation", 8)
	rv.add_child(btn_row1)
	var host_btn := _make_button("SUNUCU KUR", Color("#1e293b"), Color("#facc15"), Vector2(0, 38), Color("#facc15"))
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_btn.pressed.connect(_on_host_pressed)
	btn_row1.add_child(host_btn)
	var join_btn := _make_button("BAĞLAN", Color("#1e293b"), Color("#3cf2ff"), Vector2(0, 38), Color("#3cf2ff"))
	join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_btn.pressed.connect(func(): _on_join_pressed("login"))
	btn_row1.add_child(join_btn)

	var reg_btn := _make_button("KAYIT OL & BAĞLAN", Color("#14241c"), Color("#4ade80"), Vector2(0, 36), Color("#22c55e"))
	reg_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reg_btn.pressed.connect(func(): _on_join_pressed("register"))
	rv.add_child(reg_btn)

	var upd_row := HBoxContainer.new()
	upd_row.add_theme_constant_override("separation", 8)
	root_v.add_child(upd_row)
	_update_label = _make_label("3D SÜRÜM v%s" % AutoUpdater3D.APP_VERSION, 11, Color("#64748b"))
	_update_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upd_row.add_child(_update_label)
	_update_btn = _make_button("GÜNCELLE", Color("#166534"), Color("#4ade80"), Vector2(140, 28), Color("#4ade80"))
	_update_btn.visible = false
	_update_btn.pressed.connect(func(): _updater.start_download_and_apply())
	upd_row.add_child(_update_btn)

	_update_bar = _make_sharp_bar(Color("#3cf2ff"), 5)
	_update_bar.visible = false
	root_v.add_child(_update_bar)

	_select_match_mode(MatchMode.COOP)
	_select_character(selected_character)
	_refresh_menu_profile_ui()


func _build_vitrin_overlay() -> void:
	_vitrin_overlay = _make_overlay(Color(0.02, 0.03, 0.07, 0.94))
	var card := _make_center_card(Vector2(980, 560), Color("#3cf2ff"))
	_vitrin_overlay.add_child(card)
	var v := _make_vbox_in_card(card, 12)
	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr.add_theme_constant_override("separation", 10)
	v.add_child(hdr)
	hdr.add_child(_make_icon_rect(_tex_trophy, Vector2(30, 30)))
	hdr.add_child(_make_label("AUTOBOT VİTRİNİ  //  OYUNCU PROFİLİ", 22, Color("#f8fafc")))
	_vitrin_header_stats = _make_label("", 13, Color("#3cf2ff"))
	_vitrin_header_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_vitrin_header_stats)
	_vitrin_grid = HBoxContainer.new()
	_vitrin_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_vitrin_grid.add_theme_constant_override("separation", 10)
	v.add_child(_vitrin_grid)
	var note := _make_label("Karakter seviyeleri oynadıkça artar (yalnızca kozmetiktir, güç artışı vermez).", 11, Color("#64748b"))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)
	var close_btn := _make_button("MENÜYE DÖN", Color("#dc2626"), Color.WHITE, Vector2(200, 38), Color("#f87171"))
	close_btn.pressed.connect(func(): _vitrin_overlay.visible = false)
	v.add_child(close_btn)
	_vitrin_overlay.visible = false


func _open_vitrin() -> void:
	var uname := _user_input.text.strip_edges()
	if not uname.is_empty() and net_mode != NetMode.CLIENT:
		local_username = uname
		local_profile = AuthStore3D.get_or_create_local_profile(local_username)
	_refresh_vitrin_ui()
	_vitrin_overlay.visible = true


func _refresh_vitrin_ui() -> void:
	if _vitrin_grid == null:
		return
	for c in _vitrin_grid.get_children():
		c.queue_free()
	var disp := str(local_profile.get("display_name", local_username))
	_vitrin_header_stats.text = "KOMUTAN: %s  |  ENERGON: %d  |  ÖLDÜRME: %d  |  BOSS: %d  |  EN İYİ DALGA: %d  |  PvP ZAFER: %d" % [
		disp.to_upper(), int(local_profile.get("total_energon", 0)), int(local_profile.get("total_kills", 0)),
		int(local_profile.get("bosses_defeated", 0)), int(local_profile.get("best_wave", 1)), int(local_profile.get("pvp_wins", 0))
	]
	var char_xp: Dictionary = local_profile.get("char_xp", {})
	var char_levels: Dictionary = local_profile.get("char_levels", {})
	for cid in GameData3D.CHARACTER_ORDER:
		var cdata := GameData3D.get_char(cid)
		var lv := int(char_levels.get(cid, 1))
		var xp := int(char_xp.get(cid, 0))
		var card := _make_sharp_panel(Vector2.ZERO, Vector2.ZERO, Color(str(cdata["accent"])), 4)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
		var lv_b := _make_label("SEVİYE %d" % lv, 14, Color("#facc15"))
		lv_b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(lv_b)
		var tr := _make_icon_rect(load(str(cdata["robot_tex"])), Vector2(92, 92))
		tr.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		cv.add_child(tr)
		var cn := _make_label(str(cdata["name"]).to_upper(), 14, Color(str(cdata["accent"])))
		cn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(cn)
		var xp_bar := _make_sharp_bar(Color(str(cdata["accent"])), 7)
		xp_bar.value = GameData3D.xp_progress_in_level(xp) * 100.0
		cv.add_child(xp_bar)
		var xp_l := _make_label("XP %d / 100" % (xp % 100), 11, Color("#94a3b8"))
		xp_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(xp_l)


func _build_pause_and_gameover() -> void:
	_pause_overlay = _make_overlay(Color(0.03, 0.04, 0.08, 0.78))
	var pause_card := _make_center_card(Vector2(380, 290), Color("#3cf2ff"))
	_pause_overlay.add_child(pause_card)
	var pv := _make_vbox_in_card(pause_card, 12)
	var ptitle := _make_label("DURAKLATILDI", 24, Color("#f8fafc"))
	ptitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(ptitle)
	var resume_btn := _make_button("DEVAM ET", Color("#0ea5e9"), Color("#04111c"), Vector2(220, 40), Color("#3cf2ff"))
	resume_btn.pressed.connect(toggle_pause)
	pv.add_child(resume_btn)
	var restart_p_btn := _make_button("YENİDEN BAŞLAT", Color("#1e293b"), Color("#4ade80"), Vector2(220, 40), Color("#22c55e"))
	restart_p_btn.pressed.connect(func():
		if net_mode != NetMode.CLIENT:
			start_game()
	)
	pv.add_child(restart_p_btn)
	var menu_p_btn := _make_button("ANA MENÜ", Color("#1e293b"), Color("#f87171"), Vector2(220, 40), Color("#dc2626"))
	menu_p_btn.pressed.connect(_disconnect_to_menu)
	pv.add_child(menu_p_btn)
	_pause_overlay.visible = false

	_gameover_overlay = _make_overlay(Color(0.06, 0.02, 0.04, 0.85))
	var go_card := _make_center_card(Vector2(460, 320), Color("#dc2626"))
	_gameover_overlay.add_child(go_card)
	var gv := _make_vbox_in_card(go_card, 12)
	_gameover_title = _make_label("GÖREV SONA ERDİ", 28, Color("#ef4444"))
	_gameover_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gv.add_child(_gameover_title)
	_gameover_stats = _make_label("", 15, Color("#e2e8f0"))
	_gameover_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gv.add_child(_gameover_stats)
	_retry_btn = _make_button("TEKRAR OYNA", Color("#dc2626"), Color.WHITE, Vector2(220, 40), Color("#f87171"))
	_retry_btn.pressed.connect(func():
		if net_mode != NetMode.CLIENT:
			start_game()
	)
	gv.add_child(_retry_btn)
	var go_menu_btn := _make_button("ANA MENÜ", Color("#1e293b"), Color("#cbd5e1"), Vector2(220, 38), Color("#475569"))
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
	for idx in range(GameData3D.BOSS_ORDER.size()):
		var bid: String = GameData3D.BOSS_ORDER[idx]
		var bcfg := GameData3D.get_boss(bid)
		var is_done: bool = idx <= _highest_boss_step_defeated
		var is_active: bool = (_active_boss_step == idx and _active_boss_id != "")
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 4)
		_boss_order_hbox.add_child(item)
		if is_done:
			item.add_child(_make_icon_rect(_tex_check, Vector2(13, 13)))
		elif is_active:
			item.add_child(_make_icon_rect(_tex_decepticon, Vector2(15, 15)))
		var col := Color("#4ade80") if is_done else (Color("#facc15") if is_active else Color("#64748b"))
		item.add_child(_make_label(str(bcfg["short_name"]).to_upper(), 11 if not is_active else 12, col))
		if idx < GameData3D.BOSS_ORDER.size() - 1:
			_boss_order_hbox.add_child(_make_label("//", 10, Color("#334155")))


func _add_kill_feed_entry(killer_name: String, victim_name: String) -> void:
	if _kill_feed_box == null:
		return
	var entry := _make_sharp_panel(Vector2.ZERO, Vector2(300, 32), Color("#dc2626"), 4)
	entry.custom_minimum_size = Vector2(300, 32)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -10
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	entry.add_child(row)
	row.add_child(_make_label(killer_name, 12, Color("#f8fafc")))
	row.add_child(_make_icon_rect(_tex_skull, Vector2(16, 16)))
	row.add_child(_make_label(victim_name, 12, Color("#f87171")))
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
		_set_status("En az 2 karakterlik kullanıcı adı girin.", Color("#f87171"))
		return
	local_username = uname
	local_profile = AuthStore3D.get_or_create_local_profile(local_username)
	high_score = maxi(high_score, int(local_profile.get("high_score", 0)))
	_refresh_menu_profile_ui()
	_set_status("'%s' profili yüklendi." % local_username, Color("#4ade80"))


func _refresh_menu_profile_ui() -> void:
	if _wallet_label != null:
		_wallet_label.text = "ENERGON: %d" % int(local_profile.get("total_energon", 0))
	var char_levels: Dictionary = local_profile.get("char_levels", {})
	for cid in _char_buttons:
		var cid_str := str(cid)
		var btn: Button = _char_buttons[cid]
		var cdata := GameData3D.get_char(cid_str)
		var lv := int(char_levels.get(cid_str, 1))
		btn.text = "%s\nLv.%d | %d HP" % [str(cdata["name"]).to_upper(), lv, int(cdata["max_health"])]
		var is_sel: bool = (cid_str == selected_character)
		var acc := Color(str(cdata["accent"]))
		_style_button(btn, Color(0.12, 0.16, 0.24) if is_sel else Color(0.06, 0.08, 0.13), Color.WHITE if is_sel else Color("#94a3b8"), acc if is_sel else Color("#1e293b"))


func _select_match_mode(mode: MatchMode) -> void:
	match_mode = mode
	if _mode_coop_btn != null and _mode_pvp_btn != null:
		_style_button(_mode_coop_btn, Color("#0d261b") if mode == MatchMode.COOP else Color("#0b101b"), Color("#4ade80") if mode == MatchMode.COOP else Color("#64748b"), Color("#22c55e") if mode == MatchMode.COOP else Color("#1e293b"))
		_style_button(_mode_pvp_btn, Color("#2a0e12") if mode == MatchMode.PVP else Color("#0b101b"), Color("#f87171") if mode == MatchMode.PVP else Color("#64748b"), Color("#ef4444") if mode == MatchMode.PVP else Color("#1e293b"))


func _select_character(char_id: String) -> void:
	selected_character = char_id if GameData3D.CHARACTERS.has(char_id) else "bumblebee"
	var cdata := GameData3D.get_char(selected_character)
	var lv := int(local_profile.get("char_levels", {}).get(selected_character, 1))
	if _preview_robot_tex != null:
		_preview_robot_tex.texture = load(str(cdata["robot_tex"]))
	if _preview_vehicle_tex != null:
		_preview_vehicle_tex.texture = load(str(cdata["vehicle_tex"]))
	if _stat_hp_bar != null:
		_stat_hp_bar.value = clampf(float(cdata["max_health"]) / 180.0 * 100.0, 20.0, 100.0)
	if _stat_spd_bar != null:
		_stat_spd_bar.value = clampf(float(cdata["robot_speed"]) / 13.0 * 100.0, 20.0, 100.0)
	if _stat_atk_bar != null:
		var dps := float(cdata["bolt_damage"]) / maxf(0.1, float(cdata["shoot_cooldown"]))
		_stat_atk_bar.value = clampf(dps / 180.0 * 100.0, 25.0, 100.0)
	if _char_detail_label != null:
		_char_detail_label.text = "%s  //  %s  (Lv.%d)\nTemel [Sol Tık]: %d Hasar  |  Özel [Sağ Tık]: %s\n%s" % [
			str(cdata["name"]).to_upper(), str(cdata["role"]), lv,
			int(cdata["bolt_damage"]), str(cdata["special_name"]), str(cdata["special_desc"])
		]
	_refresh_menu_profile_ui()
	if _local_player != null and state == GameState.MENU:
		_local_player.set_cosmetic_level(lv)
		_local_player.apply_character(selected_character)


# ========================
# UI HELPERS (SHARP MODERN TRANSFORMERS STYLE)
# ========================

func _make_input(default_text: String, placeholder: String) -> LineEdit:
	var le := LineEdit.new()
	le.text = default_text
	le.placeholder_text = placeholder
	le.custom_minimum_size = Vector2(0, 34)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.08, 0.14, 1.0)
	sb.border_color = Color(0.22, 0.30, 0.44, 0.9)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(2)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	le.add_theme_stylebox_override("normal", sb)
	le.add_theme_color_override("font_color", Color.WHITE)
	return le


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


func _make_center_card(sz: Vector2, border_col: Color) -> Panel:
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
	sb.bg_color = Color(0.04, 0.06, 0.11, 0.97)
	sb.border_color = border_col
	sb.border_width_top = 3
	sb.border_width_bottom = 2
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.set_corner_radius_all(3)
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


func _make_button(text: String, bg_col: Color, fg_col: Color, min_sz: Vector2 = Vector2(200, 40), border_col: Color = Color("#334155")) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_sz
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 13)
	_style_button(b, bg_col, fg_col, border_col)
	return b


func _style_button(b: Button, bg_col: Color, fg_col: Color, border_col: Color = Color("#334155")) -> void:
	b.add_theme_color_override("font_color", fg_col)
	b.add_theme_color_override("font_hover_color", fg_col)
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg_col
	sb.border_color = border_col
	sb.border_width_left = 3
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(2)
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = bg_col.lightened(0.12)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb)


func _set_status(msg: String, color: Color = Color("#94a3b8")) -> void:
	if _status_label != null:
		_status_label.text = msg
		_status_label.add_theme_color_override("font_color", color)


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


# ========================
# NETWORK & AUTH
# ========================

func _on_solo_pressed() -> void:
	_close_network()
	net_mode = NetMode.SOLO
	match_mode = MatchMode.COOP
	local_peer_id = 1
	var uname := _user_input.text.strip_edges()
	local_username = uname if not uname.is_empty() else str(GameData3D.get_char(selected_character)["name"])
	local_profile = AuthStore3D.get_or_create_local_profile(local_username)
	var lv := int(local_profile["char_levels"].get(selected_character, 1))
	_peer_usernames = {1: local_username}
	_net_label.text = "TEK KİŞİLİK 3D"
	_clear_all_players()
	_spawn_player(1, local_username, true, Vector3.ZERO, selected_character, lv)
	start_game()


func _on_host_pressed() -> void:
	var port := int(_port_input.text.strip_edges())
	var uname := _user_input.text.strip_edges()
	var pw := _pass_input.text
	if port <= 0 or port > 65535 or uname.length() < 2 or pw.length() < 3:
		_set_status("Geçerli Port, Kullanıcı adı (min 2) ve Şifre (min 3) girin.", Color("#f87171"))
		return
	var res := AuthStore3D.login(uname, pw)
	if not bool(res["ok"]):
		if str(res["msg"]).contains("Şifre"):
			_set_status(str(res["msg"]), Color("#f87171"))
			return
		res = AuthStore3D.register(uname, pw)
		if not bool(res["ok"]):
			_set_status(str(res["msg"]), Color("#f87171"))
			return
	_close_network()
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_server(port, MAX_PLAYERS) != OK:
		_set_status("3D Sunucu açılamadı (Port meşgul olabilir).", Color("#f87171"))
		return
	multiplayer.multiplayer_peer = _peer
	net_mode = NetMode.HOST
	local_peer_id = 1
	local_username = str(res["display_name"])
	local_profile = res.get("profile", AuthStore3D.get_profile(local_username))
	var lv := int(local_profile["char_levels"].get(selected_character, 1))
	_peer_usernames = {1: local_username}
	var m_str := "PvP" if match_mode == MatchMode.PVP else "CO-OP"
	_net_label.text = "HOST (%s) :%d" % [m_str, port]
	_clear_all_players()
	_spawn_player(1, local_username, true, Vector3(-12.0 if match_mode == MatchMode.PVP else -3.0, 0, 0), selected_character, lv)
	start_game()


func _on_join_pressed(mode: String) -> void:
	var ip := _ip_input.text.strip_edges()
	var port := int(_port_input.text.strip_edges())
	var uname := _user_input.text.strip_edges()
	var pw := _pass_input.text
	if ip.is_empty() or port <= 0 or uname.length() < 2 or pw.length() < 3:
		_set_status("IP, Port, Kullanıcı adı ve Şifre eksiksiz girilmeli.", Color("#f87171"))
		return
	_close_network()
	_pending_auth_mode = mode
	_pending_username = uname
	_pending_password = pw
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_client(ip, port) != OK:
		_set_status("Sunucuya bağlanılamadı.", Color("#f87171"))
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
	local_profile = AuthStore3D.get_or_create_local_profile(local_username)
	var lv := int(local_profile["char_levels"].get(selected_character, 1))
	_spawn_player(1, local_username, true, Vector3.ZERO, selected_character, lv)
	_show_menu()


func _on_connected_to_server() -> void:
	rpc_id(1, "rpc_request_auth", _pending_auth_mode, _pending_username, _pending_password, selected_character)


func _on_connection_failed() -> void:
	_close_network()
	net_mode = NetMode.SOLO
	_set_status("Sunucuya bağlanılamadı!", Color("#f87171"))


func _on_server_disconnected() -> void:
	_disconnect_to_menu()
	_set_status("Sunucu bağlantısı kesildi.", Color("#f87171"))


func _on_peer_connected(_id: int) -> void:
	if net_mode == NetMode.HOST:
		_show_wave_banner("2. OYUNCU BAĞLANIYOR...")


func _on_peer_disconnected(id: int) -> void:
	if net_mode == NetMode.HOST:
		_remove_player(id)


@rpc("any_peer", "reliable")
func rpc_request_auth(mode: String, username: String, password: String, char_id: String = "bumblebee") -> void:
	if net_mode != NetMode.HOST:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	var res := AuthStore3D.register(username, password) if mode == "register" else AuthStore3D.login(username, password)
	if not bool(res["ok"]):
		rpc_id(sender_id, "rpc_auth_result", false, str(res["msg"]), "", sender_id, {})
		return
	var disp := str(res["display_name"])
	var prof: Dictionary = res.get("profile", AuthStore3D.get_profile(disp))
	_peer_usernames[sender_id] = disp
	var valid_char := char_id if GameData3D.CHARACTERS.has(char_id) else "bumblebee"
	var lv := int(prof.get("char_levels", {}).get(valid_char, 1))
	rpc_id(sender_id, "rpc_auth_result", true, str(res["msg"]), disp, sender_id, prof)
	var spawn_pos := Vector3(12.0 if match_mode == MatchMode.PVP else 3.5, 0, 0)
	var p := _spawn_player(sender_id, disp, false, spawn_pos, valid_char, lv)
	p.active = (state == GameState.PLAYING)
	pvp_kills[sender_id] = 0
	player_kills[sender_id] = 0
	player_scores[sender_id] = 0
	var players_info := []
	for pid in _players:
		var pl: Player3D = _players[pid]
		players_info.append({"id": pid, "name": pl.display_name, "char_id": pl.character_id, "lv": pl.cosmetic_level, "pos": pl.global_position})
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
	_set_status(message + " 3D Arena'ya giriliyor...", Color("#4ade80"))


@rpc("authority", "reliable")
func rpc_profile_sync(profile: Dictionary) -> void:
	if net_mode == NetMode.CLIENT and not profile.is_empty():
		local_profile = profile


@rpc("authority", "reliable")
func rpc_start_match(players_info: Array, mode_int: int = 0, current_wave: int = 1) -> void:
	if net_mode != NetMode.CLIENT:
		return
	match_mode = mode_int as MatchMode
	wave = maxi(1, current_wave)
	_arena.apply_wave_theme(wave)
	_clear_dynamic_entities()
	_clear_all_players()
	pvp_kills.clear()
	player_kills.clear()
	player_scores.clear()
	for info in players_info:
		var pid := int(info["id"])
		var p := _spawn_player(pid, str(info["name"]), pid == local_peer_id, info["pos"], str(info.get("char_id", "bumblebee")), int(info.get("lv", 1)))
		p.active = true
		pvp_kills[pid] = 0
		player_kills[pid] = 0
		player_scores[pid] = 0
	state = GameState.PLAYING
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_sfx.set_paused(false)
	_menu_overlay.visible = false
	_vitrin_overlay.visible = false
	_pause_overlay.visible = false
	_gameover_overlay.visible = false
	_update_hud_labels()
	_update_scoreboard_label()
	_refresh_boss_progression_ui()


@rpc("any_peer", "unreliable_ordered")
func rpc_send_player_input(pos: Vector3, yaw: float, dashing: bool, firing: bool, special_firing: bool, vehicle: bool) -> void:
	if net_mode != NetMode.HOST:
		return
	var sid := multiplayer.get_remote_sender_id()
	if not _players.has(sid):
		return
	var p: Player3D = _players[sid]
	if p.is_downed:
		return
	p.aim_dir = Vector3(sin(yaw), 0.0, cos(yaw))
	p.is_dashing = dashing
	if vehicle != p.is_vehicle:
		p.set_vehicle_mode(vehicle, true)
	p._target_pos = pos
	p.global_position = pos
	if not vehicle and firing and p._shoot_timer <= 0.0:
		p._shoot_timer = p.shoot_cooldown
		p._fire_bolt()
	if not vehicle and special_firing and p._special_cd_timer <= 0.0:
		p._special_cd_timer = p.special_cooldown
		p.fire_special_bomb()


@rpc("authority", "reliable")
func rpc_kill_feed(killer_name: String, victim_name: String) -> void:
	if net_mode == NetMode.CLIENT:
		_add_kill_feed_entry(killer_name, victim_name)


@rpc("authority", "unreliable_ordered")
func rpc_sync_world(snapshot: Dictionary) -> void:
	if net_mode != NetMode.CLIENT:
		return
	score = int(snapshot["score"])
	var nw := int(snapshot["wave"])
	if nw != wave:
		wave = nw
		_arena.apply_wave_theme(wave)
	match_mode = int(snapshot.get("mode", 0)) as MatchMode
	pvp_kills = snapshot.get("pvp_kills", {})
	player_kills = snapshot.get("player_kills", {})
	player_scores = snapshot.get("player_scores", {})
	_highest_boss_step_defeated = int(snapshot.get("boss_done", -1))
	_active_boss_step = int(snapshot.get("boss_step", -1))
	_active_boss_id = str(snapshot.get("boss_id", ""))
	_active_boss_tier = int(snapshot.get("boss_tier", 1))
	_active_boss_alt = bool(snapshot.get("boss_alt", false))

	for pdata in snapshot["players"]:
		var pid := int(pdata["id"])
		var p: Player3D = _players[pid] if _players.has(pid) else _spawn_player(pid, str(pdata["name"]), pid == local_peer_id, pdata["pos"], str(pdata.get("char_id", "bumblebee")), int(pdata.get("lv", 1)))
		p.energon_count = int(pdata["energon"])
		if pid == local_peer_id:
			p.health = int(pdata["hp"])
			p.is_downed = bool(pdata["downed"])
			p.respawn_timer = float(pdata.get("rtimer", 0.0))
			_on_local_health_changed(p.health, p.max_health)
		else:
			p.apply_network_state(pdata["pos"], float(pdata["yaw"]), int(pdata["hp"]), bool(pdata["downed"]), float(pdata["dash"]), bool(pdata["dashing"]), str(pdata["name"]), str(pdata.get("char_id", "bumblebee")), bool(pdata.get("vehicle", false)), float(pdata.get("rtimer", 0.0)), int(pdata.get("lv", 1)))

	var seen_e := {}
	var boss_hp := 0
	var boss_max := 0
	var boss_alive := false
	for edata in snapshot["enemies"]:
		var eid := int(edata["id"])
		seen_e[eid] = true
		var e: Enemy3D
		if _remote_enemies.has(eid) and is_instance_valid(_remote_enemies[eid]):
			e = _remote_enemies[eid]
		else:
			e = Enemy3D.new()
			e.enemy_id = eid
			e.enemy_type = str(edata["type"])
			e.boss_id = str(edata.get("boss_id", "megatron"))
			e.is_remote_visual = true
			e.position = edata["pos"]
			_enemies_layer.add_child(e)
			_remote_enemies[eid] = e
		e.apply_remote_state(edata["pos"], int(edata["hp"]), float(edata.get("yaw", 0.0)), bool(edata.get("alt", false)))
		if e.enemy_type == "boss":
			boss_alive = true
			boss_hp = int(edata["hp"])
			boss_max = int(edata.get("max_hp", 750))
	_update_boss_bar(boss_hp, boss_max)
	if boss_alive and state == GameState.PLAYING:
		_sfx.start_boss_music()
	else:
		_sfx.stop_boss_music()
	for eid in _remote_enemies.keys():
		if not seen_e.has(eid):
			if is_instance_valid(_remote_enemies[eid]):
				_remote_enemies[eid].queue_free()
			_remote_enemies.erase(eid)

	var seen_pr := {}
	for prdata in snapshot.get("projectiles", []):
		var prid := int(prdata["id"])
		seen_pr[prid] = true
		var pr: Projectile3D
		if _remote_projectiles.has(prid) and is_instance_valid(_remote_projectiles[prid]):
			pr = _remote_projectiles[prid]
		else:
			pr = Projectile3D.new()
			pr.proj_id = prid
			pr.is_player = bool(prdata["isp"])
			pr.bolt_style = str(prdata["style"])
			pr.bomb_color_hex = str(prdata.get("col", "#facc15"))
			pr.is_remote_visual = true
			pr.position = prdata["pos"]
			_projectiles_layer.add_child(pr)
			_remote_projectiles[prid] = pr
		pr.apply_remote_state(prdata["pos"], float(prdata.get("yaw", 0.0)))
	for prid in _remote_projectiles.keys():
		if not seen_pr.has(prid):
			if is_instance_valid(_remote_projectiles[prid]):
				_remote_projectiles[prid].queue_free()
			_remote_projectiles.erase(prid)

	var seen_pk := {}
	for kdata in snapshot.get("pickups", []):
		var kid := int(kdata["id"])
		seen_pk[kid] = true
		if not _remote_pickups.has(kid) or not is_instance_valid(_remote_pickups[kid]):
			var pk := Pickup3D.new()
			pk.pickup_id = kid
			pk.pickup_type = str(kdata["type"])
			pk.is_remote_visual = true
			pk.position = kdata["pos"]
			_pickups_layer.add_child(pk)
			_remote_pickups[kid] = pk
	for kid in _remote_pickups.keys():
		if not seen_pk.has(kid):
			if is_instance_valid(_remote_pickups[kid]):
				_remote_pickups[kid].queue_free()
			_remote_pickups.erase(kid)

	_update_hud_labels()
	_update_scoreboard_label()
	_refresh_boss_progression_ui()


# ========================
# GAME LOOP & TRUE THIRD-PERSON BEHIND-THE-BACK CAMERA
# ========================

func _show_menu() -> void:
	state = GameState.MENU
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_sfx.set_paused(false)
	_sfx.stop_boss_music()
	_sfx.stop_vehicle_engine()
	if _local_player != null:
		_local_player.active = false
	_crosshair.visible = false
	_speed_lines.intensity = 0.0
	_menu_overlay.visible = true
	_vitrin_overlay.visible = false
	_pause_overlay.visible = false
	_gameover_overlay.visible = false
	_boss_panel.visible = false
	_boss_order_panel.visible = false
	_refresh_menu_profile_ui()


func start_game() -> void:
	get_tree().paused = false
	_sfx.set_paused(false)
	_sfx.stop_boss_music()
	_sfx.stop_vehicle_engine()
	_clear_dynamic_entities()
	score = 0
	wave = 1
	_cam_yaw = PI
	_cam_pitch = -0.16
	_arena.apply_wave_theme(1)
	_boss_spawned_for_wave = 0
	_highest_boss_step_defeated = -1
	_active_boss_step = -1
	_active_boss_id = ""
	_active_boss_tier = 1
	pvp_kills.clear()
	player_kills.clear()
	player_scores.clear()
	for c in _kill_feed_box.get_children():
		c.queue_free()

	var idx := 0
	for pid in _players:
		var p: Player3D = _players[pid]
		p.pvp_mode = (match_mode == MatchMode.PVP)
		pvp_kills[pid] = 0
		player_kills[pid] = 0
		player_scores[pid] = 0
		var pos := Vector3(-12.0 if idx == 0 else 12.0, 0, 0) if match_mode == MatchMode.PVP else (Vector3.ZERO if _players.size() == 1 else Vector3(-3.0 + idx * 6.0, 0, 0))
		p.reset_player(pos)
		p.active = true
		idx += 1

	state = GameState.PLAYING
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_menu_overlay.visible = false
	_vitrin_overlay.visible = false
	_pause_overlay.visible = false
	_gameover_overlay.visible = false
	if _local_player != null:
		var cdata := GameData3D.get_char(_local_player.character_id)
		_special_title.text = str(cdata["special_name"]).to_upper()
	for _i in range(6):
		_spawn_pickup("energon")
	if match_mode == MatchMode.COOP:
		_start_wave(1)
	else:
		_enemies_to_spawn = 0
		_show_wave_banner("1v1 SAVAŞ  //  İLK %d SKOR KAZANIR" % PVP_WIN_KILLS)
	_update_hud_labels()
	_update_scoreboard_label()
	_refresh_boss_progression_ui()


func toggle_pause() -> void:
	if state == GameState.PLAYING:
		state = GameState.PAUSED
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_pause_overlay.visible = true
		_crosshair.visible = false
		_sfx.set_paused(true)
		if _local_player != null:
			_local_player.input_blocked = true
		if net_mode == NetMode.SOLO:
			get_tree().paused = true
	elif state == GameState.PAUSED:
		state = GameState.PLAYING
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		_pause_overlay.visible = false
		_sfx.set_paused(false)
		if _local_player != null:
			_local_player.input_blocked = false
		get_tree().paused = false


func _input(event: InputEvent) -> void:
	if state == GameState.PLAYING and event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_cam_yaw -= mm.relative.x * MOUSE_SENS
		_cam_pitch = clampf(_cam_pitch - mm.relative.y * MOUSE_SENS * 0.75, -0.42, 0.20)
		return
	if event.is_action_pressed("restart") and net_mode != NetMode.CLIENT and (state == GameState.PLAYING or state == GameState.GAMEOVER):
		start_game()
		return
	if event.is_action_pressed("ui_cancel") and (state == GameState.PLAYING or state == GameState.PAUSED):
		toggle_pause()


func _process(delta: float) -> void:
	_update_third_person_camera(delta)

	if state == GameState.PLAYING and _local_player != null and is_instance_valid(_local_player) and not _local_player.is_downed:
		var kmh := _local_player.get_speed_kmh()
		_speed_label.text = "%d KM/H" % kmh
		_speed_bar.value = clampf(float(kmh) / 260.0 * 100.0, 0.0, 100.0)
		if _local_player.is_vehicle:
			var spd_ratio := _local_player.velocity.length() / maxf(1.0, _local_player.vehicle_speed)
			_sfx.update_vehicle_engine(true, _local_player.character_id, spd_ratio)
		else:
			_sfx.stop_vehicle_engine()
	else:
		_sfx.stop_vehicle_engine()

	if _wave_banner_timer > 0.0:
		_wave_banner_timer -= delta
		_wave_banner.modulate.a = clampf(_wave_banner_timer * 1.3, 0.0, 1.0)

	if state != GameState.PLAYING and not (state == GameState.PAUSED and net_mode != NetMode.SOLO):
		return

	if net_mode == NetMode.CLIENT:
		_sync_timer -= delta
		if _sync_timer <= 0.0 and _local_player != null:
			_sync_timer = 0.03
			var yaw := atan2(_local_player.aim_dir.x, _local_player.aim_dir.z)
			rpc_id(1, "rpc_send_player_input", _local_player.global_position, yaw, _local_player.is_dashing, Input.is_action_pressed("shoot") and not _local_player.input_blocked, Input.is_action_pressed("special") and not _local_player.input_blocked, _local_player.is_vehicle)
		return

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
			if child is Enemy3D and child.enemy_type == "boss":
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


func _update_third_person_camera(delta: float) -> void:
	var focus_pos := Vector3.ZERO
	var boost := 0.0
	var is_veh := false

	if _local_player != null and is_instance_valid(_local_player) and not _local_player.is_downed:
		_local_player.cam_yaw = _cam_yaw
		focus_pos = _local_player.global_position
		boost = _local_player.get_speed_boost_ratio()
		is_veh = _local_player.is_vehicle
	else:
		for pid in _players:
			var pl: Player3D = _players[pid]
			if is_instance_valid(pl) and not pl.is_downed:
				focus_pos = pl.global_position
				break

	# Dynamic Galactic Trials Speed-Boost FOV & Radial Speed-Lines
	var target_fov := lerpf(68.0, 86.0, boost)
	_camera.fov = lerpf(_camera.fov, target_fov, clampf(7.5 * delta, 0.0, 1.0))
	_speed_lines.intensity = lerpf(_speed_lines.intensity, boost if state == GameState.PLAYING else 0.0, clampf(8.0 * delta, 0.0, 1.0))
	_crosshair.visible = (state == GameState.PLAYING and not is_veh and _local_player != null and not _local_player.is_downed)

	var shake_vec := Vector3.ZERO
	if _shake_amount > 0.0:
		_shake_amount = maxf(0.0, _shake_amount - 22.0 * delta)
		shake_vec = Vector3(_rng.randf_range(-_shake_amount, _shake_amount) * 0.05, _rng.randf_range(-_shake_amount, _shake_amount) * 0.04, 0)

	# True Third-Person Behind-the-Back Positioning (exactly like Galactic Trials!)
	var fwd := Vector3(sin(_cam_yaw), 0.0, cos(_cam_yaw)).normalized()
	var back_dist := (6.4 + boost * 1.1) if is_veh else 5.8
	var height := (2.65 - _cam_pitch * 3.2) if is_veh else (2.95 - _cam_pitch * 3.5)
	var desired_cam_pos := focus_pos - fwd * back_dist + Vector3(0, clampf(height, 1.8, 5.2), 0) + shake_vec
	# Keep camera inside arena bounds slightly so it never clips behind perimeter wall
	desired_cam_pos.x = clampf(desired_cam_pos.x, -35.5, 35.5)
	desired_cam_pos.z = clampf(desired_cam_pos.z, -22.5, 22.5)

	_camera.global_position = _camera.global_position.lerp(desired_cam_pos, clampf(14.0 * delta, 0.0, 1.0))
	var look_target := focus_pos + fwd * 12.0 + Vector3(0, 1.65 + _cam_pitch * 5.0, 0)
	_camera.look_at(look_target, Vector3.UP)


func _broadcast_snapshot() -> void:
	var p_list := []
	for pid in _players:
		var p: Player3D = _players[pid]
		p_list.append({
			"id": pid, "name": p.display_name, "char_id": p.character_id, "lv": p.cosmetic_level,
			"vehicle": p.is_vehicle, "pos": p.global_position, "yaw": atan2(p.aim_dir.x, p.aim_dir.z),
			"hp": p.health, "downed": p.is_downed, "rtimer": p.respawn_timer,
			"dash": p.get_dash_ratio(), "dashing": p.is_dashing, "energon": p.energon_count,
		})
	var e_list := []
	for child in _enemies_layer.get_children():
		if child is Enemy3D:
			e_list.append({
				"id": child.enemy_id, "type": child.enemy_type, "boss_id": child.boss_id,
				"tier": child.boss_tier, "alt": child.is_alt_mode, "yaw": child.yaw,
				"pos": child.global_position, "hp": child.hp, "max_hp": child.max_hp,
			})
	var pr_list := []
	for child in _projectiles_layer.get_children():
		if child is Projectile3D:
			pr_list.append({
				"id": child.proj_id, "pos": child.global_position, "yaw": child.rotation.y,
				"isp": child.is_player, "style": child.bolt_style, "col": child.bomb_color_hex,
			})
	var k_list := []
	for child in _pickups_layer.get_children():
		if child is Pickup3D:
			k_list.append({"id": child.pickup_id, "type": child.pickup_type, "pos": child.global_position})
	rpc("rpc_sync_world", {
		"score": score, "wave": wave, "state": state, "mode": int(match_mode),
		"pvp_kills": pvp_kills, "player_kills": player_kills, "player_scores": player_scores,
		"boss_done": _highest_boss_step_defeated, "boss_step": _active_boss_step,
		"boss_id": _active_boss_id, "boss_tier": _active_boss_tier, "boss_alt": _active_boss_alt,
		"players": p_list, "enemies": e_list, "projectiles": pr_list, "pickups": k_list,
	})


func _start_wave(new_wave: int) -> void:
	wave = new_wave
	_arena.apply_wave_theme(wave)
	_enemies_to_spawn = 5 + wave * 2 + maxi(0, _players.size() - 1) * 2
	_spawn_timer = 0.6
	_wave_break_timer = 2.2
	for pid in _players:
		var p: Player3D = _players[pid]
		if p.is_downed:
			p.revive(int(p.max_health * 0.65))
		_grant_player_progress(pid, 15 if wave > 1 else 0, 0, 0, 0, wave, 0)
	var map_name := str(GameData3D.get_map_theme(wave)["name"])
	var boss_info := GameData3D.get_boss_for_wave(wave)
	if not boss_info.is_empty() and _boss_spawned_for_wave != wave:
		_boss_spawned_for_wave = wave
		var bid := str(boss_info["boss_id"])
		var btier := int(boss_info["tier"])
		_active_boss_step = int(boss_info["step"])
		_active_boss_id = bid
		_active_boss_tier = btier
		_spawn_boss(bid, btier)
		var btitle := GameData3D.get_megatron_tier_name(btier) if bid == "megatron" else str(GameData3D.get_boss(bid)["name"])
		_show_wave_banner("BOSS: %s  //  %s" % [btitle, map_name.to_upper()])
	else:
		_active_boss_step = -1
		_active_boss_id = ""
		_show_wave_banner("DALGA %d  //  %s" % [wave, map_name.to_upper()])
	_update_hud_labels()
	_refresh_boss_progression_ui()
	_sfx.play("wave", 0.03, -5.0)


func _spawn_boss(bid: String, btier: int = 1) -> void:
	var bcfg := GameData3D.get_boss(bid)
	var boss := Enemy3D.new()
	boss.enemy_id = _next_enemy_id
	_next_enemy_id += 1
	boss.enemy_type = "boss"
	boss.boss_id = bid
	boss.boss_tier = btier
	boss.max_hp = int((int(bcfg["base_hp"]) + wave * 65 + maxi(0, btier - 1) * 420) * (1.0 + float(maxi(0, _players.size() - 1)) * 0.35))
	boss.hp = boss.max_hp
	boss.speed = float(bcfg["speed"]) + minf(float(btier - 1) * 0.6, 2.4)
	boss.contact_damage = int(bcfg["contact_damage"]) + (btier - 1) * 4
	boss.position = Vector3(0, 0, -20.0)
	boss.players_dict = _players
	boss.projectiles_parent = _projectiles_layer
	boss.next_proj_id_cb = Callable(self, "_next_proj_id_fn")
	boss.defeated.connect(_on_enemy_defeated)
	boss.shot_fired.connect(func(_d, _p): _sfx.play("enemy_shoot", 0.06, -9.0))
	boss.boss_transformed.connect(func(_a, pos, _b): _sfx.play("boss_transform", 0.03, -2.5); FX3D.spawn_floating_text(_world_layer, pos + Vector3(0, 4.0, 0), "DÖNÜŞÜM!", Color("#c084fc"), 48))
	boss.summon_minion.connect(func(pos): _spawn_enemy(pos))
	_enemies_layer.add_child(boss)
	_sfx.start_boss_music()


func _spawn_enemy(custom_pos: Variant = null) -> void:
	if _enemies_layer.get_child_count() >= 15:
		return
	var pos := Vector3.ZERO
	if custom_pos is Vector3:
		pos = custom_pos
	else:
		var edge := _rng.randi_range(0, 3)
		match edge:
			0: pos = Vector3(_rng.randf_range(-32, 32), 0, -21)
			1: pos = Vector3(_rng.randf_range(-32, 32), 0, 21)
			2: pos = Vector3(-33, 0, _rng.randf_range(-20, 20))
			3: pos = Vector3(33, 0, _rng.randf_range(-20, 20))
	var enemy := Enemy3D.new()
	enemy.enemy_id = _next_enemy_id
	_next_enemy_id += 1
	var use_rammer := wave >= 2 and _rng.randf() < 0.35
	enemy.enemy_type = "rammer" if use_rammer else "scout"
	enemy.max_hp = (38 + wave * 6) if use_rammer else (52 + wave * 8)
	enemy.hp = enemy.max_hp
	enemy.speed = (8.5 + minf(wave * 0.4, 3.2)) if use_rammer else (5.8 + minf(wave * 0.25, 2.5))
	enemy.contact_damage = 18 if use_rammer else 12
	enemy.position = pos
	enemy.players_dict = _players
	enemy.projectiles_parent = _projectiles_layer
	enemy.next_proj_id_cb = Callable(self, "_next_proj_id_fn")
	enemy.defeated.connect(_on_enemy_defeated)
	enemy.shot_fired.connect(func(_d, _p): _sfx.play("enemy_shoot", 0.08, -11.0))
	_enemies_layer.add_child(enemy)


func _spawn_pickup(pickup_type: String, custom_pos: Variant = null) -> void:
	var pos := Vector3(_rng.randf_range(-28, 28), 0, _rng.randf_range(-18, 18))
	if custom_pos is Vector3:
		pos = custom_pos
	var p := Pickup3D.new()
	p.pickup_id = _next_pickup_id
	_next_pickup_id += 1
	p.pickup_type = pickup_type
	p.position = pos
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
	var uname := str(_peer_usernames.get(pid, local_username))
	var cid := (_players[pid] as Player3D).character_id if _players.has(pid) else "bumblebee"
	var res := AuthStore3D.record_progress(uname, cid, add_xp, add_energon, add_kills, add_bosses, wave_reached, add_pvp_win, score)
	if res.is_empty():
		return
	var prof: Dictionary = res["profile"]
	if pid == local_peer_id:
		local_profile = prof
	elif net_mode == NetMode.HOST:
		rpc_id(pid, "rpc_profile_sync", prof)
	if bool(res.get("leveled_up", false)) and _players.has(pid):
		var p: Player3D = _players[pid]
		p.set_cosmetic_level(int(res["new_level"]))
		FX3D.spawn_floating_text(_world_layer, p.global_position + Vector3(0, 3.6, 0), "SEVİYE ATLADI! Lv.%d" % int(res["new_level"]), Color("#facc15"), 50)
		_sfx.play("level_up", 0.03, -4.0)


func _show_wave_banner(text: String) -> void:
	_wave_banner.text = text
	_wave_banner_timer = 2.4
	_wave_banner.modulate.a = 1.0


func _update_boss_bar(hp: int, max_hp: int) -> void:
	if max_hp > 0 and hp > 0 and match_mode == MatchMode.COOP:
		_boss_panel.visible = true
		_boss_bar.max_value = max_hp
		_boss_bar.value = hp
		var bcfg := GameData3D.get_boss(_active_boss_id)
		var bname := GameData3D.get_megatron_tier_name(_active_boss_tier) if _active_boss_id == "megatron" else str(bcfg["name"])
		_boss_name_label.text = "%s [%s]  //  %d / %d" % [bname, str(bcfg["alt_label"]) if _active_boss_alt else "ROBOT", hp, max_hp]
	else:
		_boss_panel.visible = false


func _update_hud_labels() -> void:
	if match_mode == MatchMode.PVP:
		_score_label.text = "PvP %d / %d" % [int(pvp_kills.get(local_peer_id, 0)), PVP_WIN_KILLS]
		_wave_label.text = "1v1 SAVAŞ  |  %s" % str(GameData3D.get_map_theme(wave)["name"]).to_upper()
	else:
		_score_label.text = "SKOR: %d" % score
		_wave_label.text = "DALGA %d  |  %s" % [wave, str(GameData3D.get_map_theme(wave)["name"]).to_upper()]
	_best_label.text = "REKOR: %d" % high_score
	if _local_player != null:
		_energon_label.text = "ENERGON: %d (TOPLAM %d)" % [_local_player.energon_count, int(local_profile.get("total_energon", 0))]
		_energon_bar.value = clampf(float(_local_player.energon_count % 10) * 10.0, 0.0, 100.0)


func _update_scoreboard_label() -> void:
	var lines: Array[String] = []
	for pid in _players:
		var p: Player3D = _players[pid]
		var k := int(pvp_kills.get(pid, 0)) if match_mode == MatchMode.PVP else int(player_kills.get(pid, 0))
		lines.append("%s  |  %d Öldürme  |  %d" % [p.display_name, k, int(player_scores.get(pid, 0))])
	_scoreboard_label.text = "\n".join(lines) if not lines.is_empty() else ""


func _update_ally_label() -> void:
	var allies := []
	for pid in _players:
		if pid != local_peer_id:
			var p: Player3D = _players[pid]
			allies.append("%s: %d HP" % [p.display_name, p.health])
	_ally_label.text = "TEK KİŞİLİK SEFER" if allies.is_empty() else ", ".join(allies)


func _on_local_health_changed(current: int, max_hp: int) -> void:
	_hp_bar.max_value = max_hp
	_hp_bar.value = current
	_hp_label.text = "%d / %d" % [current, max_hp]


func _on_local_dash_changed(ratio: float) -> void:
	_dash_bar.value = ratio * 100.0


func _on_local_special_changed(ratio: float) -> void:
	_special_bar.value = ratio * 100.0


func _on_local_player_fired(_d: Vector3, char_id: String) -> void:
	_sfx.play("ion_shoot" if str(GameData3D.get_char(char_id)["bolt_style"]) == "ion" else "shoot", 0.06, -6.0)
	_shake_amount = maxf(_shake_amount, 2.0)


func _on_local_player_special_used(_d: Vector3, _c: String, _b: String) -> void:
	_sfx.play("bomb_launch", 0.05, -4.0)
	_shake_amount = maxf(_shake_amount, 4.5)


func _on_any_bomb_detonated(_pos: Vector3, _col: String, bkind: String) -> void:
	_sfx.play("sonic_blast" if bkind == "sonic" else "bomb_explode", 0.06, -4.0)
	_shake_amount = maxf(_shake_amount, 7.0)


func _on_local_form_changed(is_vehicle: bool, char_id: String) -> void:
	var cdata := GameData3D.get_char(char_id)
	_form_label.text = "FORM [E/T]: %s" % (str(cdata["vehicle_label"]) if is_vehicle else (str(cdata["name"]).to_upper() + " ROBOT"))


func _on_local_player_transformed(_v: bool) -> void:
	_sfx.play("transform", 0.03, -2.5)
	_shake_amount = maxf(_shake_amount, 4.5)


func _on_local_player_rammed(_pos: Vector3) -> void:
	_sfx.play("ram", 0.08, -5.0)
	_shake_amount = maxf(_shake_amount, 6.0)


func _on_local_player_dashed() -> void:
	_sfx.play("dash", 0.06, -5.0)
	_shake_amount = maxf(_shake_amount, 3.5)


func _on_any_player_damaged(pid: int, amount: int, _att: int) -> void:
	if not _players.has(pid):
		return
	var p: Player3D = _players[pid]
	if pid == local_peer_id:
		_sfx.play("hit", 0.06, -3.0)
		_shake_amount = maxf(_shake_amount, 8.0)
	FX3D.spawn_floating_text(_world_layer, p.global_position + Vector3(0, 2.8, 0), "-%d" % amount, Color("#ff4d6d"), 46)


func _on_any_player_respawned(pid: int) -> void:
	if _players.has(pid):
		FX3D.spawn_floating_text(_world_layer, (_players[pid] as Player3D).global_position + Vector3(0, 3.0, 0), "YENİDEN DOĞDU!", Color("#4ade80"), 46)


func _on_any_player_died(pid: int, attacker_peer_id: int) -> void:
	if not _players.has(pid):
		return
	var victim: Player3D = _players[pid]
	if match_mode == MatchMode.PVP:
		if attacker_peer_id > 0 and attacker_peer_id != pid:
			pvp_kills[attacker_peer_id] = int(pvp_kills.get(attacker_peer_id, 0)) + 1
			player_kills[attacker_peer_id] = int(player_kills.get(attacker_peer_id, 0)) + 1
			var aname := (_players[attacker_peer_id] as Player3D).display_name if _players.has(attacker_peer_id) else "Oyuncu"
			_add_kill_feed_entry(aname, victim.display_name)
			if net_mode == NetMode.HOST:
				rpc("rpc_kill_feed", aname, victim.display_name)
			_grant_player_progress(attacker_peer_id, 30, 1, 1, 0, wave, 0)
			if int(pvp_kills[attacker_peer_id]) >= PVP_WIN_KILLS:
				_pvp_winner_name = aname
				_grant_player_progress(attacker_peer_id, 60, 5, 0, 0, wave, 1)
				state = GameState.GAMEOVER
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
				_sfx.stop_boss_music()
				_sfx.stop_vehicle_engine()
				_gameover_title.text = "KAZANAN: %s" % _pvp_winner_name.to_upper()
				_gameover_stats.text = "1v1 3D Savaş Tamamlandı!"
				_gameover_overlay.visible = true
				return
		victim.respawn_timer = 3.0
		_update_hud_labels()
		_update_scoreboard_label()
		return

	for id in _players:
		if not (_players[id] as Player3D).is_downed:
			victim.respawn_timer = 5.0
			return
	state = GameState.GAMEOVER
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_sfx.stop_boss_music()
	_sfx.stop_vehicle_engine()
	_sfx.play("gameover", 0.0, -3.0)
	_save_high_score()
	_gameover_title.text = "GÖREV SONA ERDİ"
	_gameover_stats.text = "Takım Skoru: %d\nUlaşılan Dalga: %d\nRekor: %d" % [score, wave, high_score]
	_gameover_overlay.visible = true


func _on_enemy_defeated(enemy_type: String, pos: Vector3, bid: String, btier: int, killer_peer_id: int) -> void:
	var is_boss := (enemy_type == "boss")
	_sfx.play("explosion", 0.1, -3.0 if is_boss else -6.0)
	_shake_amount = maxf(_shake_amount, 12.0 if is_boss else 4.5)
	var kpid := killer_peer_id if _players.has(killer_peer_id) else 1
	player_kills[kpid] = int(player_kills.get(kpid, 0)) + 1
	var pts := 120 if enemy_type == "rammer" else 80
	var xp_gain := 14 if enemy_type == "rammer" else 10
	if is_boss:
		var bcfg := GameData3D.get_boss(bid)
		pts = int(bcfg["score"]) + maxi(0, btier - 1) * 500
		xp_gain = int(bcfg["xp"]) + maxi(0, btier - 1) * 40
		_highest_boss_step_defeated = maxi(_highest_boss_step_defeated, _active_boss_step)
		_active_boss_step = -1
		_active_boss_id = ""
		_sfx.stop_boss_music()
		_refresh_boss_progression_ui()
		_spawn_pickup("repair", pos + Vector3(-2.0, 0, 0))
		_spawn_pickup("energon", pos + Vector3(2.0, 0, 0))
		_spawn_pickup("energon", pos + Vector3(0, 0, 2.0))
		if _local_player != null and is_instance_valid(_local_player):
			_local_player.play_talk_emote("AUTOBOTLAR KAZANDI!")
	elif _rng.randf() < 0.35:
		_spawn_pickup("repair" if _rng.randf() < 0.4 else "energon", pos)
	score += pts
	player_scores[kpid] = int(player_scores.get(kpid, 0)) + pts
	if score > high_score:
		high_score = score
		_save_high_score()
	_grant_player_progress(kpid, xp_gain, 0, 1, 1 if is_boss else 0, wave, 0)
	FX3D.spawn_floating_text(_world_layer, pos + Vector3(0, 2.4, 0), "+%d" % pts, Color("#c084fc" if is_boss else "#fde047"), 52 if is_boss else 42)
	_update_hud_labels()
	_update_scoreboard_label()


func _on_pickup_collected(pickup_type: String, pos: Vector3, collector: Node3D) -> void:
	var p := collector as Player3D
	if pickup_type == "repair":
		_sfx.play("heal", 0.04, -4.0)
		if p != null:
			p.heal(28)
		FX3D.spawn_floating_text(_world_layer, pos + Vector3(0, 2.0, 0), "+28 CAN", Color("#4ade80"), 44)
	else:
		_sfx.play("energon", 0.06, -5.0)
		if p != null:
			p.energon_count += 1
			p.refund_dash(0.35)
			_grant_player_progress(p.peer_id, 6, 1, 0, 0, wave, 0)
		if match_mode == MatchMode.COOP:
			score += 100
		FX3D.spawn_floating_text(_world_layer, pos + Vector3(0, 2.0, 0), "+1 ENERGON", Color("#e879f9"), 44)
	_update_hud_labels()


func _load_high_score() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(HIGHSCORE_PATH) == OK:
		high_score = int(cfg.get_value("game", "high_score", 0))


func _save_high_score() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("game", "high_score", high_score)
	cfg.save(HIGHSCORE_PATH)


class _CrosshairHUD extends Control:
	func _draw() -> void:
		var c := size * 0.5
		var col := Color(0.24, 0.95, 1.0, 0.88)
		var gap := 8.0
		var ln := 10.0
		draw_line(c + Vector2(-gap - ln, 0), c + Vector2(-gap, 0), col, 2.0)
		draw_line(c + Vector2(gap, 0), c + Vector2(gap + ln, 0), col, 2.0)
		draw_line(c + Vector2(0, -gap - ln), c + Vector2(0, -gap), col, 2.0)
		draw_line(c + Vector2(0, gap), c + Vector2(0, gap + ln), col, 2.0)
		draw_circle(c, 2.2, Color("#facc15"))


class _SpeedLinesOverlay extends Control:
	var intensity := 0.0
	var _t := 0.0

	func _process(delta: float) -> void:
		if intensity > 0.02:
			_t += delta
			queue_redraw()
		elif visible:
			queue_redraw()

	func _draw() -> void:
		if intensity <= 0.02:
			return
		var center := size * 0.5
		var max_r := center.length()
		var line_count := 32
		for i in range(line_count):
			var ang := float(i) * TAU / float(line_count) + sin(_t * 14.0 + float(i)) * 0.03
			var pulse := fmod(_t * 3.8 + float(i) * 0.27, 1.0)
			var r0 := max_r * lerpf(0.52, 0.75, pulse)
			var r1 := max_r * 1.05
			var col := Color(0.24, 0.95, 1.0, intensity * 0.38 * (1.0 - pulse * 0.5))
			draw_line(center + Vector2.from_angle(ang) * r0, center + Vector2.from_angle(ang) * r1, col, 2.2 + intensity * 2.2)
