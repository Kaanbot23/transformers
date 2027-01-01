extends Node2D

const ARENA_SIZE := Vector2(1560, 960)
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
var local_username := "Bumblebee"
var selected_character := "bumblebee"
var _pending_auth_mode := "login"
var _pending_username := ""
var _pending_password := ""
var _peer: ENetMultiplayerPeer

var score := 0
var high_score := 0
var wave := 1
var pvp_kills: Dictionary = {} # peer_id -> kills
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
var _pickups_layer: Node2D
var _enemies_layer: Node2D
var _projectiles_layer: Node2D
var _camera: Camera2D

# UI references
var _hud_layer: CanvasLayer
var _hud_root: Control
var _hp_bar: ProgressBar
var _hp_label: Label
var _dash_bar: ProgressBar
var _energon_label: Label
var _form_label: Label
var _ally_label: Label
var _net_label: Label
var _score_label: Label
var _wave_label: Label
var _best_label: Label
var _wave_banner: Label
var _wave_banner_timer := 0.0
var _spectate_label: Label
var _boss_panel: Panel
var _boss_bar: ProgressBar
var _boss_name_label: Label

var _menu_overlay: ColorRect
var _char_bee_btn: Button
var _char_opt_btn: Button
var _char_info_label: Label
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
var _pause_overlay: ColorRect
var _gameover_overlay: ColorRect
var _gameover_title: Label
var _gameover_stats: Label
var _retry_btn: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_load_high_score()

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
	_build_environment_props()

	_camera = Camera2D.new()
	_camera.position_smoothing_enabled = true
	_camera.position_smoothing_speed = 7.5
	var margin := 140
	_camera.limit_left = int(-ARENA_SIZE.x * 0.5 - margin)
	_camera.limit_right = int(ARENA_SIZE.x * 0.5 + margin)
	_camera.limit_top = int(-ARENA_SIZE.y * 0.5 - margin)
	_camera.limit_bottom = int(ARENA_SIZE.y * 0.5 + margin)
	_world_layer.add_child(_camera)

	_spawn_player(1, "Bumblebee", true, Vector2.ZERO, selected_character)


func _spawn_player(pid: int, display_name: String, is_local: bool, spawn_pos: Vector2, char_id: String = "bumblebee") -> Bumblebee:
	if _players.has(pid):
		var existing: Bumblebee = _players[pid]
		existing.set_display_name(display_name)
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
	p.display_name = display_name
	p.is_local = is_local
	p.is_server_sim = (net_mode != NetMode.CLIENT)
	p.pvp_mode = (match_mode == MatchMode.PVP)
	p.next_proj_id_cb = Callable(self, "_next_proj_id_fn")
	p.player_tint = Color.WHITE if pid == 1 else Color(0.86, 0.96, 1.0)
	p.global_position = spawn_pos
	p.setup(_projectiles_layer)
	if is_local:
		_local_player = p
		p.health_changed.connect(_on_local_health_changed)
		p.dash_changed.connect(_on_local_dash_changed)
		p.form_changed.connect(_on_local_form_changed)
		p.fired.connect(_on_local_player_fired)
		p.dashed.connect(_on_local_player_dashed)
		p.transformed.connect(_on_local_player_transformed)
		p.rammed.connect(_on_local_player_rammed)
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
	_update_ally_label()


func _clear_all_players() -> void:
	for pid in _players.keys():
		var p: Bumblebee = _players[pid]
		if is_instance_valid(p):
			p.queue_free()
	_players.clear()
	_local_player = null


func _build_boundaries() -> void:
	var half := ARENA_SIZE * 0.5
	var thickness := 40.0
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
		_obstacles_layer.add_child(body)


func _build_environment_props() -> void:
	var crate_positions := [
		Vector2(-260, -210), Vector2(260, -210),
		Vector2(-260, 210), Vector2(260, 210),
		Vector2(-520, -230), Vector2(520, 230),
		Vector2(-520, 230), Vector2(520, -230),
	]
	var crate_tex := load("res://assets/crate.svg")
	for pos in crate_positions:
		var body := StaticBody2D.new()
		body.position = pos
		body.collision_layer = 1 << 0
		body.collision_mask = 0
		var cs := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = Vector2(58, 54)
		cs.shape = rect
		body.add_child(cs)
		var sp := Sprite2D.new()
		sp.texture = crate_tex
		sp.scale = Vector2(0.78, 0.78)
		body.add_child(sp)
		body.z_index = 2
		_obstacles_layer.add_child(body)

	var rock_positions := [
		Vector2(-650, -370), Vector2(650, -370),
		Vector2(-650, 370), Vector2(650, 370),
		Vector2(-360, -385), Vector2(360, 385),
	]
	var rock_tex := load("res://assets/rock.svg")
	for pos in rock_positions:
		var body := StaticBody2D.new()
		body.position = pos
		body.collision_layer = 1 << 0
		body.collision_mask = 0
		var cs := CollisionShape2D.new()
		var circle := CircleShape2D.new()
		circle.radius = 28.0
		cs.shape = circle
		body.add_child(cs)
		var sp := Sprite2D.new()
		sp.texture = rock_tex
		sp.scale = Vector2(0.86, 0.86)
		body.add_child(sp)
		body.z_index = 2
		_obstacles_layer.add_child(body)

	var shrub_tex := load("res://assets/shrub.svg")
	var shrub_positions := [
		Vector2(-690, -240), Vector2(-600, -180), Vector2(-430, -350),
		Vector2(690, -250), Vector2(590, -170), Vector2(440, -355),
		Vector2(-690, 260), Vector2(-410, 360), Vector2(-180, -370),
		Vector2(680, 250), Vector2(450, 360), Vector2(180, 370),
		Vector2(-320, -155), Vector2(330, 155),
	]
	for pos in shrub_positions:
		var sp := Sprite2D.new()
		sp.texture = shrub_tex
		sp.position = pos
		var sc := _rng.randf_range(0.62, 0.92)
		sp.scale = Vector2(sc, sc)
		sp.z_index = -5
		_world_layer.add_child(sp)


func _build_hud() -> void:
	_hud_layer = CanvasLayer.new()
	add_child(_hud_layer)

	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_layer.add_child(_hud_root)

	# Top-left status card
	var left_panel := _make_panel(Vector2(20, 18), Vector2(292, 168))
	_hud_root.add_child(left_panel)

	var lv := VBoxContainer.new()
	lv.position = Vector2(14, 10)
	lv.size = Vector2(264, 148)
	lv.add_theme_constant_override("separation", 5)
	left_panel.add_child(lv)

	var hp_row := HBoxContainer.new()
	lv.add_child(hp_row)
	var hp_title := _make_label("CAN", 13, Color("#fde047"))
	hp_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hp_row.add_child(hp_title)
	_hp_label = _make_label("100 / 100", 13, Color.WHITE)
	hp_row.add_child(_hp_label)

	_hp_bar = _make_bar(Color("#22c55e"), 16)
	_hp_bar.value = 100
	lv.add_child(_hp_bar)

	var dash_row := HBoxContainer.new()
	lv.add_child(dash_row)
	var dash_title := _make_label("DASH (SPACE)", 12, Color("#93c5fd"))
	dash_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dash_row.add_child(dash_title)
	_dash_bar = _make_bar(Color("#facc15"), 10)
	_dash_bar.value = 100
	lv.add_child(_dash_bar)

	_energon_label = _make_label("ENERGON: 0", 14, Color("#3cf2ff"))
	lv.add_child(_energon_label)

	_form_label = _make_label("MOD [E/T]: ROBOT", 12, Color("#fde047"))
	lv.add_child(_form_label)

	_ally_label = _make_label("TAKIM: Tek Kişilik", 12, Color("#cbd5e1"))
	lv.add_child(_ally_label)

	# Boss Health Bar (top-center, hidden unless boss alive)
	_boss_panel = _make_panel(Vector2(0, 18), Vector2(430, 56))
	_boss_panel.anchor_left = 0.5
	_boss_panel.anchor_right = 0.5
	_boss_panel.offset_left = -215
	_boss_panel.offset_right = 215
	_boss_panel.visible = false
	_hud_root.add_child(_boss_panel)
	var bv := VBoxContainer.new()
	bv.position = Vector2(14, 6)
	bv.size = Vector2(402, 44)
	bv.add_theme_constant_override("separation", 3)
	_boss_panel.add_child(bv)
	_boss_name_label = _make_label("MEGATRON KOMUTANI", 13, Color("#e879f9"))
	_boss_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bv.add_child(_boss_name_label)
	_boss_bar = _make_bar(Color("#c084fc"), 14)
	_boss_bar.value = 100
	bv.add_child(_boss_bar)

	# Top-right score card
	var right_panel := _make_panel(Vector2(0, 18), Vector2(246, 124))
	right_panel.anchor_left = 1.0
	right_panel.anchor_right = 1.0
	right_panel.offset_left = -266
	right_panel.offset_right = -20
	_hud_root.add_child(right_panel)

	var rv := VBoxContainer.new()
	rv.position = Vector2(14, 10)
	rv.size = Vector2(218, 104)
	rv.add_theme_constant_override("separation", 4)
	right_panel.add_child(rv)

	_score_label = _make_label("SKOR: 0", 22, Color("#fde047"))
	_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(_score_label)

	_wave_label = _make_label("DALGA: 1", 15, Color("#e2e8f0"))
	_wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(_wave_label)

	_best_label = _make_label("EN YÜKSEK: %d" % high_score, 12, Color("#94a3b8"))
	_best_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(_best_label)

	_net_label = _make_label("MOD: BEKLENİYOR", 11, Color("#38bdf8"))
	_net_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rv.add_child(_net_label)

	# Center wave / spectate banners
	_wave_banner = _make_label("", 36, Color("#fde047"))
	_wave_banner.anchor_left = 0.5
	_wave_banner.anchor_right = 0.5
	_wave_banner.anchor_top = 0.22
	_wave_banner.anchor_bottom = 0.22
	_wave_banner.offset_left = -290
	_wave_banner.offset_right = 290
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
	_spectate_label.anchor_top = 0.13
	_spectate_label.anchor_bottom = 0.13
	_spectate_label.offset_left = -280
	_spectate_label.offset_right = 280
	_spectate_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_spectate_label.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.08, 0.95))
	_spectate_label.add_theme_constant_override("outline_size", 5)
	_spectate_label.visible = false
	_hud_root.add_child(_spectate_label)

	# Bottom control hint
	var hint_lbl := _make_label("WASD/Oklar: Hareket  •  Sol Tık/F: Ateş  •  Space/Shift: Dash  •  E/T: Araba/Tır  •  Esc: Duraklat", 13, Color(1, 1, 1, 0.88))
	hint_lbl.anchor_left = 0.5
	hint_lbl.anchor_right = 0.5
	hint_lbl.anchor_top = 1.0
	hint_lbl.anchor_bottom = 1.0
	hint_lbl.offset_left = -460
	hint_lbl.offset_right = 460
	hint_lbl.offset_top = -34
	hint_lbl.offset_bottom = -10
	hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.1, 0.9))
	hint_lbl.add_theme_constant_override("outline_size", 4)
	_hud_root.add_child(hint_lbl)

	# Login / Mode / Character / Update Menu Overlay
	_menu_overlay = _make_overlay(Color(0.05, 0.07, 0.13, 0.85))
	var menu_card := _make_center_card(Vector2(620, 650))
	_menu_overlay.add_child(menu_card)
	var mv := _make_vbox_in_card(menu_card, 7)

	var title := _make_label("BUMBLEBEE & OPTIMUS", 28, Color("#facc15"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_outline_color", Color(0.08, 0.08, 0.12))
	title.add_theme_constant_override("outline_size", 6)
	mv.add_child(title)

	# Match mode selector (CO-OP vs 1v1 PvP)
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	mv.add_child(mode_row)
	_mode_coop_btn = _make_button("🤝 CO-OP + BOSS MODU", Color("#22c55e"), Color("#052e16"), Vector2(0, 36))
	_mode_coop_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_coop_btn.pressed.connect(func(): _select_match_mode(MatchMode.COOP))
	mode_row.add_child(_mode_coop_btn)
	_mode_pvp_btn = _make_button("⚔ SAVAŞ MODU (1v1 PvP)", Color("#1e293b"), Color("#cbd5e1"), Vector2(0, 36))
	_mode_pvp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_pvp_btn.pressed.connect(func(): _select_match_mode(MatchMode.PVP))
	mode_row.add_child(_mode_pvp_btn)

	# Character selection row
	var char_row := HBoxContainer.new()
	char_row.add_theme_constant_override("separation", 10)
	mv.add_child(char_row)
	_char_bee_btn = _make_button("⚡ BUMBLEBEE\n100 HP • Seri Plazma", Color("#facc15"), Color("#111827"), Vector2(0, 50))
	_char_bee_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_char_bee_btn.pressed.connect(func(): _select_character("bumblebee"))
	char_row.add_child(_char_bee_btn)
	_char_opt_btn = _make_button("🛡 OPTIMUS PRIME\n160 HP • İyon Topu", Color("#1e293b"), Color("#e2e8f0"), Vector2(0, 50))
	_char_opt_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_char_opt_btn.pressed.connect(func(): _select_character("optimus"))
	char_row.add_child(_char_opt_btn)

	_char_info_label = _make_label("", 12, Color("#fde047"))
	_char_info_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mv.add_child(_char_info_label)
	_select_character("bumblebee")
	_select_match_mode(MatchMode.COOP)

	# Server IP & Port row
	var net_row := HBoxContainer.new()
	net_row.add_theme_constant_override("separation", 10)
	mv.add_child(net_row)
	var ip_box := VBoxContainer.new()
	ip_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_box.add_child(_make_label("Sunucu IP Adresi", 12, Color("#cbd5e1")))
	_ip_input = _make_input(DEFAULT_IP, "127.0.0.1")
	ip_box.add_child(_ip_input)
	net_row.add_child(ip_box)
	var port_box := VBoxContainer.new()
	port_box.custom_minimum_size = Vector2(120, 0)
	port_box.add_child(_make_label("Port", 12, Color("#cbd5e1")))
	_port_input = _make_input(str(DEFAULT_PORT), "7777")
	port_box.add_child(_port_input)
	net_row.add_child(port_box)

	var user_box := VBoxContainer.new()
	user_box.add_child(_make_label("Kullanıcı Adı", 12, Color("#cbd5e1")))
	_user_input = _make_input("Bumblebee1", "Örn: Kaan")
	user_box.add_child(_user_input)
	mv.add_child(user_box)

	var pass_box := VBoxContainer.new()
	pass_box.add_child(_make_label("Şifre", 12, Color("#cbd5e1")))
	_pass_input = _make_input("", "En az 3 karakter")
	_pass_input.secret = true
	pass_box.add_child(_pass_input)
	mv.add_child(pass_box)

	_status_label = _make_label("Host olmak için 'SUNUCU KUR', katılmak için IP girip 'BAĞLAN' deyin.", 12, Color("#94a3b8"))
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mv.add_child(_status_label)

	var btn_row1 := HBoxContainer.new()
	btn_row1.add_theme_constant_override("separation", 10)
	mv.add_child(btn_row1)
	var host_btn := _make_button("SUNUCU KUR (HOST)", Color("#facc15"), Color("#111827"), Vector2(0, 40))
	host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_btn.pressed.connect(_on_host_pressed)
	btn_row1.add_child(host_btn)
	var join_btn := _make_button("BAĞLAN (GİRİŞ)", Color("#3cf2ff"), Color("#082f49"), Vector2(0, 40))
	join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_btn.pressed.connect(func(): _on_join_pressed("login"))
	btn_row1.add_child(join_btn)

	var btn_row2 := HBoxContainer.new()
	btn_row2.add_theme_constant_override("separation", 10)
	mv.add_child(btn_row2)
	var reg_btn := _make_button("KAYIT OL & BAĞLAN", Color("#22c55e"), Color("#052e16"), Vector2(0, 40))
	reg_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reg_btn.pressed.connect(func(): _on_join_pressed("register"))
	btn_row2.add_child(reg_btn)
	var solo_btn := _make_button("TEK KİŞİLİK OYNA", Color("#334155"), Color("#f8fafc"), Vector2(0, 40))
	solo_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	solo_btn.pressed.connect(_on_solo_pressed)
	btn_row2.add_child(solo_btn)

	# Auto-update footer
	var upd_row := HBoxContainer.new()
	upd_row.add_theme_constant_override("separation", 8)
	mv.add_child(upd_row)
	_update_label = _make_label("Sürüm: v%s" % AutoUpdater.APP_VERSION, 11, Color("#94a3b8"))
	_update_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upd_row.add_child(_update_label)
	_update_btn = _make_button("GÜNCELLE", Color("#4ade80"), Color("#052e16"), Vector2(120, 28))
	_update_btn.visible = false
	_update_btn.pressed.connect(func(): _updater.start_download_and_apply())
	upd_row.add_child(_update_btn)

	_update_bar = _make_bar(Color("#3cf2ff"), 6)
	_update_bar.visible = false
	mv.add_child(_update_bar)

	# Pause / ESC Menu Overlay (works in Solo AND Online!)
	_pause_overlay = _make_overlay(Color(0.05, 0.07, 0.12, 0.72))
	var pause_card := _make_center_card(Vector2(400, 310))
	_pause_overlay.add_child(pause_card)
	var pv := _make_vbox_in_card(pause_card, 12)
	var ptitle := _make_label("MENÜ", 30, Color("#facc15"))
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

	# Game Over / Victory Overlay
	_gameover_overlay = _make_overlay(Color(0.09, 0.04, 0.08, 0.80))
	var go_card := _make_center_card(Vector2(460, 320))
	_gameover_overlay.add_child(go_card)
	var gv := _make_vbox_in_card(go_card, 12)
	_gameover_title = _make_label("OYUN BİTTİ", 36, Color("#ff4d6d"))
	_gameover_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_gameover_title.add_theme_color_override("font_outline_color", Color(0.08, 0.04, 0.08))
	_gameover_title.add_theme_constant_override("outline_size", 6)
	gv.add_child(_gameover_title)
	_gameover_stats = _make_label("", 17, Color("#f8fafc"))
	_gameover_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gv.add_child(_gameover_stats)
	_retry_btn = _make_button("TEKRAR OYNA", Color("#facc15"), Color("#111827"))
	_retry_btn.pressed.connect(_on_retry_pressed)
	gv.add_child(_retry_btn)
	var go_menu_btn := _make_button("ANA MENÜ", Color("#334155"), Color("#f8fafc"), Vector2(200, 38))
	go_menu_btn.pressed.connect(_disconnect_to_menu)
	gv.add_child(go_menu_btn)
	_gameover_overlay.visible = false


func _make_input(default_text: String, placeholder: String) -> LineEdit:
	var le := LineEdit.new()
	le.text = default_text
	le.placeholder_text = placeholder
	le.custom_minimum_size = Vector2(0, 34)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.15, 0.24, 1.0)
	sb.border_color = Color(0.35, 0.45, 0.65, 0.8)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	le.add_theme_stylebox_override("normal", sb)
	le.add_theme_color_override("font_color", Color.WHITE)
	return le


func _make_panel(pos: Vector2, sz: Vector2) -> Panel:
	var p := Panel.new()
	p.position = pos
	p.size = sz
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.09, 0.15, 0.82)
	sb.border_color = Color(0.98, 0.80, 0.08, 0.55)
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


func _make_center_card(sz: Vector2) -> Panel:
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
	sb.bg_color = Color(0.08, 0.10, 0.17, 0.96)
	sb.border_color = Color("#facc15")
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
	selected_character = char_id
	if _char_bee_btn != null and _char_opt_btn != null:
		_style_button(_char_bee_btn, Color("#facc15") if char_id == "bumblebee" else Color("#1e293b"), Color("#111827") if char_id == "bumblebee" else Color("#cbd5e1"))
		_style_button(_char_opt_btn, Color("#2563eb") if char_id == "optimus" else Color("#1e293b"), Color.WHITE if char_id == "optimus" else Color("#cbd5e1"))
	if _char_info_label != null:
		if char_id == "optimus":
			_char_info_label.text = "Optimus: 160 HP, delen İyon Topu, Dash şok dalgası • [E/T]: Zırhlı Tır"
			_char_info_label.add_theme_color_override("font_color", Color("#60a5fa"))
		else:
			_char_info_label.text = "Bumblebee: Çok hızlı, seri plazma atışı, çevik Dash • [E/T]: Spor Araba"
			_char_info_label.add_theme_color_override("font_color", Color("#fde047"))
	if _local_player != null and state == GameState.MENU:
		_local_player.apply_character(char_id)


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
	local_username = uname if not uname.is_empty() else ("Optimus" if selected_character == "optimus" else "Bumblebee")
	_net_label.text = "MOD: TEK KİŞİLİK"
	_clear_all_players()
	_spawn_player(1, local_username, true, Vector2.ZERO, selected_character)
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
	high_score = maxi(high_score, AuthStore.get_high_score(local_username))
	var m_str := "PvP" if match_mode == MatchMode.PVP else "CO-OP"
	_net_label.text = "HOST (%s): %d" % [m_str, port]
	_clear_all_players()
	_spawn_player(1, local_username, true, Vector2(-220 if match_mode == MatchMode.PVP else -60, 0), selected_character)
	start_game()
	_show_wave_banner("%s HAZIR • PORT %d" % [m_str, port])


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
	_close_network()
	net_mode = NetMode.SOLO
	_clear_dynamic_entities()
	_clear_all_players()
	_spawn_player(1, "Bumblebee", true, Vector2.ZERO, selected_character)
	_show_menu()
	_set_status("Bağlantı kapatıldı. Yeniden bağlanabilirsiniz.", Color("#94a3b8"))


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
		rpc_id(sender_id, "rpc_auth_result", false, str(res["msg"]), "", sender_id)
		return

	var disp := str(res["display_name"])
	rpc_id(sender_id, "rpc_auth_result", true, str(res["msg"]), disp, sender_id)

	var spawn_pos := Vector2(220 if match_mode == MatchMode.PVP else 70, 0)
	var p := _spawn_player(sender_id, disp, false, spawn_pos, char_id)
	p.active = (state == GameState.PLAYING)
	pvp_kills[sender_id] = 0
	if not pvp_kills.has(1):
		pvp_kills[1] = 0
	_update_ally_label()

	var players_info := []
	for pid in _players:
		var pl: Bumblebee = _players[pid]
		players_info.append({
			"id": pid,
			"name": pl.display_name,
			"char_id": pl.character_id,
			"pos": pl.global_position
		})
	rpc("rpc_start_match", players_info, int(match_mode))


@rpc("authority", "reliable")
func rpc_auth_result(ok: bool, message: String, assigned_name: String, peer_id: int) -> void:
	if not ok:
		_close_network()
		net_mode = NetMode.SOLO
		_set_status(message, Color("#f87171"))
		return
	local_peer_id = peer_id
	local_username = assigned_name
	_set_status(message + " Oyuna giriliyor...", Color("#4ade80"))


@rpc("authority", "reliable")
func rpc_start_match(players_info: Array, mode_int: int = 0) -> void:
	if net_mode != NetMode.CLIENT:
		return
	match_mode = mode_int as MatchMode
	_clear_dynamic_entities()
	_clear_all_players()
	pvp_kills.clear()
	for info in players_info:
		var pid := int(info["id"])
		var dname := str(info["name"])
		var cid := str(info.get("char_id", "bumblebee"))
		var pos: Vector2 = info["pos"]
		var p := _spawn_player(pid, dname, pid == local_peer_id, pos, cid)
		p.active = true
		pvp_kills[pid] = 0
	state = GameState.PLAYING
	_menu_overlay.visible = false
	_pause_overlay.visible = false
	_gameover_overlay.visible = false
	var m_str := "1v1 PvP" if match_mode == MatchMode.PVP else "CO-OP"
	_net_label.text = "BAĞLI (%s): %s" % [m_str, _ip_input.text.strip_edges()]
	_update_ally_label()
	_show_wave_banner("SAVAŞ BAŞLADI!" if match_mode == MatchMode.PVP else "CO-OP BAŞLADI!")


@rpc("any_peer", "unreliable_ordered")
func rpc_send_player_input(pos: Vector2, angle: float, dashing: bool, firing: bool, vehicle: bool) -> void:
	if net_mode != NetMode.HOST:
		return
	var sender_id := multiplayer.get_remote_sender_id()
	if not _players.has(sender_id):
		return
	var p: Bumblebee = _players[sender_id]
	if p.is_downed:
		return
	# Server stays strictly authoritative for HP, invuln, downed & respawn_timer
	p.aim_dir = Vector2.from_angle(angle)
	p.is_dashing = dashing
	if vehicle != p.is_vehicle:
		p.set_vehicle_mode(vehicle, true)
	p._target_pos = pos
	p.global_position = pos
	if not vehicle and firing and p._shoot_timer <= 0.0:
		p._shoot_timer = p.shoot_cooldown
		p._fire_bolt()
		var sfx := "ion_shoot" if p.character_id == "optimus" else "shoot"
		rpc("rpc_play_fx", sfx, pos, "#38bdf8" if p.character_id == "optimus" else "#3cf2ff", "")


@rpc("authority", "unreliable_ordered")
func rpc_sync_world(snapshot: Dictionary) -> void:
	if net_mode != NetMode.CLIENT:
		return
	score = int(snapshot["score"])
	wave = int(snapshot["wave"])
	match_mode = int(snapshot.get("mode", 0)) as MatchMode
	pvp_kills = snapshot.get("pvp_kills", {})
	_pvp_winner_name = str(snapshot.get("winner", ""))

	var remote_state := int(snapshot["state"])
	if remote_state == GameState.GAMEOVER and state != GameState.GAMEOVER:
		state = GameState.GAMEOVER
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
		var p: Bumblebee
		if _players.has(pid):
			p = _players[pid]
		else:
			p = _spawn_player(pid, str(pdata["name"]), pid == local_peer_id, pdata["pos"], cid)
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
			if was_downed and not downed:
				p.global_position = pdata["pos"]
			p.set_display_name(str(pdata["name"]))
			_on_local_health_changed(p.health, p.max_health)
			_energon_label.text = "ENERGON: %d" % p.energon_count
		else:
			p.apply_network_state(pdata["pos"], float(pdata["aim"]), int(pdata["hp"]), downed, float(pdata["dash"]), bool(pdata["dashing"]), str(pdata["name"]), cid, bool(pdata.get("vehicle", false)), rtimer)

	for pid in _players.keys():
		if not seen_players.has(pid):
			_remove_player(pid)

	# Sync enemies & Boss bar
	var seen_enemies := {}
	var boss_hp := 0
	var boss_max := 0
	for edata in snapshot["enemies"]:
		var eid := int(edata["id"])
		seen_enemies[eid] = true
		var etype := str(edata["type"])
		var e: EnemyDrone
		if _remote_enemies.has(eid) and is_instance_valid(_remote_enemies[eid]):
			e = _remote_enemies[eid]
		else:
			e = EnemyDrone.new()
			e.enemy_id = eid
			e.enemy_type = etype
			e.is_remote_visual = true
			e.global_position = edata["pos"]
			_enemies_layer.add_child(e)
			_remote_enemies[eid] = e
		e.apply_remote_state(edata["pos"], int(edata["hp"]), bool(edata["flip"]))
		if etype == "boss":
			boss_hp = int(edata["hp"])
			boss_max = int(edata.get("max_hp", 750))

	_update_boss_bar(boss_hp, boss_max)

	for eid in _remote_enemies.keys():
		if not seen_enemies.has(eid):
			var old_e = _remote_enemies[eid]
			if is_instance_valid(old_e):
				old_e.queue_free()
			_remote_enemies.erase(eid)

	# Sync ALL projectiles so BOTH players see every shot!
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
			pr.is_remote_visual = true
			pr.global_position = prdata["pos"]
			_projectiles_layer.add_child(pr)
			_remote_projectiles[prid] = pr
		pr.apply_remote_state(prdata["pos"], float(prdata["ang"]))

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


@rpc("authority", "reliable")
func rpc_play_fx(fx_name: String, pos: Vector2, color_hex: String, text: String) -> void:
	if net_mode != NetMode.CLIENT:
		return
	if fx_name != "":
		_sfx.play(fx_name, 0.06, -6.0)
	if color_hex != "":
		SparkBurst.spawn(_world_layer, pos, Color(color_hex), 10, 150.0, 4.5, 0.3)
	if text != "":
		FloatingText.spawn(_world_layer, pos + Vector2(0, -18), text, Color(color_hex if color_hex != "" else "#fde047"), 19)


# ========================
# GAME LOOP
# ========================

func _show_menu() -> void:
	state = GameState.MENU
	if _local_player != null:
		_local_player.active = false
	_menu_overlay.visible = true
	_pause_overlay.visible = false
	_gameover_overlay.visible = false
	_boss_panel.visible = false
	_spectate_label.visible = false
	_net_label.text = "MOD: MENÜ"


func start_game() -> void:
	get_tree().paused = false
	_clear_dynamic_entities()
	score = 0
	wave = 1
	_boss_spawned_for_wave = 0
	_pvp_winner_name = ""
	pvp_kills.clear()
	_retry_btn.text = "TEKRAR OYNA"
	_retry_btn.disabled = false
	_boss_panel.visible = false
	_spectate_label.visible = false

	var idx := 0
	for pid in _players:
		var p: Bumblebee = _players[pid]
		p.pvp_mode = (match_mode == MatchMode.PVP)
		pvp_kills[pid] = 0
		var offset: Vector2
		if match_mode == MatchMode.PVP:
			offset = Vector2(-240 if idx == 0 else 240, 0)
		else:
			offset = Vector2.ZERO if _players.size() == 1 else Vector2(-60 + idx * 120, 0)
		p.reset_player(offset)
		p.active = true
		idx += 1

	state = GameState.PLAYING
	_menu_overlay.visible = false
	_pause_overlay.visible = false
	_gameover_overlay.visible = false

	for i in range(4):
		_spawn_pickup("energon")
	if match_mode == MatchMode.COOP:
		_start_wave(1)
	else:
		_enemies_to_spawn = 0
		_show_wave_banner("SAVAŞ MODU • İLK %d SKOR KAZANIR!" % PVP_WIN_KILLS)

	_update_hud_labels()
	_update_ally_label()

	if net_mode == NetMode.HOST:
		var players_info := []
		for pid in _players:
			var pl: Bumblebee = _players[pid]
			players_info.append({"id": pid, "name": pl.display_name, "char_id": pl.character_id, "pos": pl.global_position})
		rpc("rpc_start_match", players_info, int(match_mode))


func _on_retry_pressed() -> void:
	if net_mode == NetMode.CLIENT:
		return
	start_game()


func toggle_pause() -> void:
	if state == GameState.PLAYING:
		state = GameState.PAUSED
		_pause_overlay.visible = true
		if _local_player != null:
			_local_player.input_blocked = true
		if net_mode == NetMode.SOLO:
			get_tree().paused = true
	elif state == GameState.PAUSED:
		state = GameState.PLAYING
		_pause_overlay.visible = false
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
			rpc_id(1, "rpc_send_player_input",
				_local_player.global_position,
				_local_player.aim_dir.angle(),
				_local_player.is_dashing,
				firing_now,
				_local_player.is_vehicle
			)
		return

	# Server / Solo simulation
	_energon_timer -= delta
	if _energon_timer <= 0.0:
		_energon_timer = 3.2
		if _pickups_layer.get_child_count() < 6:
			_spawn_pickup("energon" if match_mode == MatchMode.COOP else ("repair" if _rng.randf() < 0.45 else "energon"))

	if match_mode == MatchMode.COOP:
		# Check live Boss health bar on Host
		var b_hp := 0
		var b_max := 0
		for child in _enemies_layer.get_children():
			if child is EnemyDrone and child.enemy_type == "boss":
				b_hp = child.hp
				b_max = child.max_hp
				break
		_update_boss_bar(b_hp, b_max)

		if _enemies_to_spawn > 0:
			_spawn_timer -= delta
			if _spawn_timer <= 0.0:
				_spawn_enemy()
				_enemies_to_spawn -= 1
				_spawn_timer = maxf(0.45, 1.15 - wave * 0.06)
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

	# Local player is dead/downed -> spectate surviving player!
	if state == GameState.PLAYING:
		for pid in _players:
			if pid == local_peer_id:
				continue
			var other: Bumblebee = _players[pid]
			if is_instance_valid(other) and not other.is_downed:
				_camera.global_position = other.global_position
				var rt := _local_player.respawn_timer if _local_player != null else 0.0
				_spectate_label.text = "İZLENİYOR: %s  •  Yeniden Doğuş: %.0fs" % [other.display_name, ceilf(rt)]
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
		_boss_name_label.text = "MEGATRON KOMUTANI (%d / %d)" % [hp, max_hp]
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
				"pos": child.global_position,
				"hp": child.hp,
				"max_hp": child.max_hp,
				"flip": sp.flip_h if sp != null else false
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
			})

	var k_list := []
	for child in _pickups_layer.get_children():
		if child is Pickup:
			k_list.append({
				"id": child.pickup_id,
				"type": child.pickup_type,
				"pos": child.global_position
			})

	rpc("rpc_sync_world", {
		"score": score,
		"wave": wave,
		"state": GameState.PLAYING if (state == GameState.PAUSED and net_mode == NetMode.HOST) else state,
		"mode": int(match_mode),
		"pvp_kills": pvp_kills,
		"winner": _pvp_winner_name,
		"players": p_list,
		"enemies": e_list,
		"projectiles": pr_list,
		"pickups": k_list,
	})


func _start_wave(new_wave: int) -> void:
	wave = new_wave
	_enemies_to_spawn = 4 + wave * 2 + maxi(0, _players.size() - 1) * 2
	_spawn_timer = 0.6
	_wave_break_timer = 2.0

	for pid in _players:
		var p: Bumblebee = _players[pid]
		if p.is_downed:
			p.revive(int(p.max_health * 0.65))
			FloatingText.spawn(_world_layer, p.global_position + Vector2(0, -30), "CANLANDI!", Color("#4ade80"), 20)

	# Spawn Megatron Boss every 3rd wave!
	if wave % 3 == 0 and _boss_spawned_for_wave != wave:
		_boss_spawned_for_wave = wave
		_spawn_boss()
		_show_wave_banner("BOSS GELDİ: MEGATRON!")
	else:
		_show_wave_banner("DALGA %d" % wave)

	_update_hud_labels()
	_sfx.play("wave", 0.03, -5.0)
	if wave > 1:
		_spawn_pickup("energon")
		if _local_player != null and _local_player.health < 75:
			_spawn_pickup("repair")


func _spawn_boss() -> void:
	var boss := EnemyDrone.new()
	boss.enemy_id = _next_enemy_id
	_next_enemy_id += 1
	boss.enemy_type = "boss"
	boss.max_hp = 680 + wave * 120
	boss.hp = boss.max_hp
	boss.speed = 112.0 + minf(wave * 5.0, 40.0)
	boss.contact_damage = 26
	boss.global_position = Vector2(0, -ARENA_SIZE.y * 0.5 + 85)
	boss.players_dict = _players
	boss.projectiles_parent = _projectiles_layer
	boss.next_proj_id_cb = Callable(self, "_next_proj_id_fn")
	boss.defeated.connect(_on_enemy_defeated)
	boss.shot_fired.connect(func(_d, _p): _sfx.play("enemy_shoot", 0.06, -9.0))
	_enemies_layer.add_child(boss)
	SparkBurst.spawn(_world_layer, boss.global_position, Color("#c084fc"), 26, 260.0, 8.0, 0.55)


func _show_wave_banner(text: String) -> void:
	_wave_banner.text = text
	_wave_banner_timer = 2.0
	_wave_banner.modulate.a = 1.0


func _spawn_enemy() -> void:
	var half := ARENA_SIZE * 0.5 - Vector2(60, 60)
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
		enemy.speed = 190.0 + minf(wave * 10.0, 90.0)
		enemy.contact_damage = 18
	else:
		enemy.max_hp = 52 + wave * 8
		enemy.speed = 128.0 + minf(wave * 6.0, 60.0)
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
		var half := ARENA_SIZE * 0.5 - Vector2(110, 110)
		for _attempt in range(12):
			var cand := Vector2(_rng.randf_range(-half.x, half.x), _rng.randf_range(-half.y, half.y))
			if cand.length() < 90.0:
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


func _add_score(points: int) -> void:
	score += points
	if score > high_score:
		high_score = score
		_save_high_score()
		AuthStore.update_high_score(local_username, high_score)
	_update_hud_labels()


func _update_hud_labels() -> void:
	if match_mode == MatchMode.PVP:
		var my_k := int(pvp_kills.get(local_peer_id, 0))
		_score_label.text = "SKOR: %d / %d" % [my_k, PVP_WIN_KILLS]
		_wave_label.text = "1v1 SAVAŞ MODU"
	else:
		_score_label.text = "SKOR: %d" % score
		_wave_label.text = "DALGA: %d" % wave
	_best_label.text = "EN YÜKSEK: %d" % high_score
	if _local_player != null:
		_energon_label.text = "ENERGON: %d" % _local_player.energon_count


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
			allies.append("%s (%d skor): %s" % [p.display_name, k, st])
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
		if current <= 30:
			fill.bg_color = Color("#ef4444")
		elif current <= 60:
			fill.bg_color = Color("#f59e0b")
		else:
			fill.bg_color = Color("#22c55e")


func _on_local_dash_changed(ratio: float) -> void:
	if _dash_bar == null:
		return
	_dash_bar.value = ratio * 100.0


func _on_local_player_fired(_dir: Vector2, char_id: String) -> void:
	if char_id == "optimus":
		_sfx.play("ion_shoot", 0.05, -5.0)
		_add_shake(4.0)
	else:
		_sfx.play("shoot", 0.08, -7.0)
		_add_shake(2.0)


func _on_local_form_changed(is_vehicle: bool, char_id: String) -> void:
	if _form_label == null:
		return
	if is_vehicle:
		var vname := "TIR MODU (ÇARPMA + TURBO)" if char_id == "optimus" else "ARABA MODU (TURBO + ÇARPMA)"
		_form_label.text = "MOD [E/T]: " + vname
		_form_label.add_theme_color_override("font_color", Color("#38bdf8"))
	else:
		var rname := "OPTIMUS ROBOT" if char_id == "optimus" else "BUMBLEBEE ROBOT"
		_form_label.text = "MOD [E/T]: " + rname
		_form_label.add_theme_color_override("font_color", Color("#fde047"))


func _on_local_player_transformed(_is_vehicle: bool) -> void:
	_sfx.play("transform", 0.04, -4.0)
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

	# 1v1 PvP mode: award kill & auto-respawn
	if match_mode == MatchMode.PVP:
		if attacker_peer_id > 0 and attacker_peer_id != pid:
			pvp_kills[attacker_peer_id] = int(pvp_kills.get(attacker_peer_id, 0)) + 1
			var attacker_name := "Oyuncu"
			if _players.has(attacker_peer_id):
				attacker_name = (_players[attacker_peer_id] as Bumblebee).display_name
			_show_wave_banner("%s SKOR ALDI!" % attacker_name)
			if int(pvp_kills[attacker_peer_id]) >= PVP_WIN_KILLS:
				_pvp_winner_name = attacker_name
				state = GameState.GAMEOVER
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
		return

	# Co-op mode: check if anyone is still alive
	var any_alive := false
	for id in _players:
		var p: Bumblebee = _players[id]
		if not p.is_downed:
			any_alive = true
			break
	if any_alive:
		victim.respawn_timer = 5.0
		_show_wave_banner("%s DÜŞTÜ • 5s SONRA DOĞACAK" % victim.display_name)
		_update_ally_label()
		return

	state = GameState.GAMEOVER
	_sfx.play("gameover", 0.0, -3.0)
	_add_shake(12.0)
	_save_high_score()
	_gameover_title.text = "OYUN BİTTİ"
	_gameover_title.add_theme_color_override("font_color", Color("#ff4d6d"))
	_gameover_stats.text = "Skor: %d\nUlaşılan Dalga: %d\nEn Yüksek Skor: %d" % [score, wave, high_score]
	_gameover_overlay.visible = true
	if net_mode == NetMode.HOST:
		_broadcast_snapshot()


func _on_enemy_defeated(enemy_type: String, pos: Vector2) -> void:
	_sfx.play("explosion", 0.1, -4.0 if enemy_type == "boss" else -6.0)
	_add_shake(12.0 if enemy_type == "boss" else 5.0)
	var pts := 1000 if enemy_type == "boss" else (120 if enemy_type == "rammer" else 80)
	_add_score(pts)
	var txt := "BOSS YOK EDİLDİ! +1000" if enemy_type == "boss" else ("+%d" % pts)
	FloatingText.spawn(_world_layer, pos + Vector2(0, -16), txt, Color("#c084fc" if enemy_type == "boss" else "#fde047"), 22 if enemy_type == "boss" else 19)
	if net_mode == NetMode.HOST:
		rpc("rpc_play_fx", "explosion", pos, "#c084fc" if enemy_type == "boss" else "#fde047", txt)

	if enemy_type == "boss":
		_spawn_pickup("repair", pos + Vector2(-36, 0))
		_spawn_pickup("energon", pos + Vector2(36, 0))
		_spawn_pickup("energon", pos + Vector2(0, 36))
		return

	var roll := _rng.randf()
	if roll < 0.22:
		_spawn_pickup("repair", pos)
	elif roll < 0.44:
		_spawn_pickup("energon", pos)


func _on_pickup_collected(pickup_type: String, pos: Vector2, collector: Node2D) -> void:
	var p := collector as Bumblebee
	if pickup_type == "repair":
		_sfx.play("heal", 0.04, -4.0)
		if p != null:
			p.heal(25)
		FloatingText.spawn(_world_layer, pos + Vector2(0, -18), "+25 CAN", Color("#4ade80"), 20)
		if net_mode == NetMode.HOST:
			rpc("rpc_play_fx", "heal", pos, "#4ade80", "+25 CAN")
	else:
		_sfx.play("energon", 0.06, -5.0)
		if p != null:
			p.energon_count += 1
			p.refund_dash(0.35)
		if match_mode == MatchMode.COOP:
			_add_score(100)
		FloatingText.spawn(_world_layer, pos + Vector2(0, -18), "+100" if match_mode == MatchMode.COOP else "DASH!", Color("#3cf2ff"), 20)
		if net_mode == NetMode.HOST:
			rpc("rpc_play_fx", "energon", pos, "#3cf2ff", "+100" if match_mode == MatchMode.COOP else "DASH!")


func _load_high_score() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(HIGHSCORE_PATH) == OK:
		high_score = int(cfg.get_value("game", "high_score", 0))


func _save_high_score() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("game", "high_score", high_score)
	cfg.save(HIGHSCORE_PATH)
