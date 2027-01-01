class_name Bumblebee
extends CharacterBody2D

signal health_changed(current: int, max_hp: int)
signal dash_changed(ratio: float)
signal special_changed(ratio: float)
signal form_changed(is_vehicle: bool, char_id: String)
signal fired(dir: Vector2, char_id: String)
signal special_used(dir: Vector2, char_id: String, bomb_kind: String)
signal bomb_detonated(pos: Vector2, color_hex: String, bomb_kind: String)
signal dashed()
signal transformed(is_vehicle: bool)
signal rammed(enemy_pos: Vector2)
signal damaged(amount: int, attacker_peer_id: int)
signal died(attacker_peer_id: int)
signal respawned()

var peer_id := 1
var character_id := "bumblebee"
var cosmetic_level := 1
var display_name := "Bumblebee"
var is_local := true
var is_server_sim := true
var pvp_mode := false
var player_tint := Color.WHITE
var is_downed := false
var is_vehicle := false
var energon_count := 0
var respawn_timer := 0.0
var next_proj_id_cb: Callable

# Dynamic character stats (loaded from GameData)
var max_health := 100
var health := 100
var robot_speed := 325.0
var vehicle_speed := 560.0
var dash_speed := 810.0
var dash_duration := 0.17
var dash_cooldown := 1.0
var shoot_cooldown := 0.15
var bolt_damage := 24
var bolt_speed := 770.0
var bolt_style := "plasma"
var bolt_piercing := false
var ram_damage := 30
var special_kind := "stinger"
var special_cooldown := 3.4
var special_damage := 72
var special_radius := 145.0
var special_color_hex := "#facc15"
var invuln_duration := 0.68
var active := false

var aim_dir := Vector2.RIGHT
var is_dashing := false
var _dash_timer := 0.0
var _dash_cd_timer := 0.0
var _special_cd_timer := 0.0
var _dash_dir := Vector2.RIGHT
var _shoot_timer := 0.0
var _invuln_timer := 0.0
var _transform_cd := 0.0
var _walk_time := 0.0
var _spark_accum := 0.0
var input_blocked := false # True while ESC menu is open online
var _ram_cooldowns: Dictionary = {}
var _target_pos := Vector2.ZERO

var _tex_robot: Texture2D
var _tex_vehicle: Texture2D
var _sprite: Sprite2D
var _aim_ring: Node2D
var _name_label: Label
var _projectiles_parent: Node


func setup(projectiles_parent: Node) -> void:
	_projectiles_parent = projectiles_parent


func _ready() -> void:
	add_to_group("player")
	collision_layer = 1 << 1
	collision_mask = (1 << 0) | (1 << 2) | (1 << 1)

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 23.0
	shape.shape = circle
	add_child(shape)

	_sprite = Sprite2D.new()
	add_child(_sprite)

	_aim_ring = _AimPointer.new()
	_aim_ring.z_index = -1
	add_child(_aim_ring)

	_name_label = Label.new()
	_name_label.text = display_name
	_name_label.add_theme_font_size_override("font_size", 13)
	_name_label.add_theme_color_override("font_outline_color", Color(0.04, 0.05, 0.1, 0.95))
	_name_label.add_theme_constant_override("outline_size", 4)
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.position = Vector2(-100, -62)
	_name_label.size = Vector2(200, 22)
	_name_label.z_index = 25
	add_child(_name_label)

	apply_character(character_id)
	_target_pos = global_position
	z_index = 10
	reset_player(global_position)


func apply_character(char_id: String) -> void:
	character_id = char_id if GameData.CHARACTERS.has(char_id) else "bumblebee"
	var cfg := GameData.get_char(character_id)
	max_health = int(cfg["max_health"])
	robot_speed = float(cfg["robot_speed"])
	vehicle_speed = float(cfg["vehicle_speed"])
	dash_speed = float(cfg["dash_speed"])
	dash_cooldown = float(cfg["dash_cooldown"])
	shoot_cooldown = float(cfg["shoot_cooldown"])
	bolt_damage = int(cfg["bolt_damage"])
	bolt_speed = float(cfg["bolt_speed"])
	bolt_style = str(cfg["bolt_style"])
	bolt_piercing = bool(cfg["bolt_piercing"])
	ram_damage = int(cfg["ram_damage"])
	special_kind = str(cfg["special_kind"])
	special_cooldown = float(cfg["special_cd"])
	special_damage = int(cfg["special_damage"])
	special_radius = float(cfg["special_radius"])
	special_color_hex = str(cfg["special_color"])

	_tex_robot = load(str(cfg["robot_tex"]))
	_tex_vehicle = load(str(cfg["vehicle_tex"]))
	if _name_label != null:
		_name_label.add_theme_color_override("font_color", Color(str(cfg["accent"])))
	if _sprite != null and not is_downed and _invuln_timer <= 0.0:
		_sprite.modulate = player_tint
	_update_form_visual()


func _effective_tint() -> Color:
	return player_tint


func _update_form_visual() -> void:
	if _sprite == null:
		return
	var is_heavy := (character_id == "optimus" or character_id == "ironhide")
	if is_vehicle:
		_sprite.texture = _tex_vehicle
		_sprite.scale = Vector2(0.72, 0.72) if is_heavy else Vector2(0.68, 0.68)
		_sprite.flip_h = false
	else:
		_sprite.texture = _tex_robot
		_sprite.scale = Vector2(0.65, 0.65) if is_heavy else Vector2(0.62, 0.62)
		_sprite.rotation = 0.0


func set_display_name(new_name: String) -> void:
	display_name = new_name
	_refresh_label()


func set_cosmetic_level(lv: int) -> void:
	cosmetic_level = maxi(1, lv)
	_refresh_label()


func _refresh_label() -> void:
	if _name_label == null:
		return
	if is_downed:
		if respawn_timer > 0.0:
			_name_label.text = "%s (%.0fs)" % [display_name, ceilf(respawn_timer)]
		else:
			_name_label.text = "%s [DEVRE DIŞI]" % display_name
	else:
		_name_label.text = "Lv.%d %s" % [cosmetic_level, display_name]


func set_vehicle_mode(vehicle: bool, emit_fx: bool = false) -> void:
	if is_vehicle == vehicle:
		return
	is_vehicle = vehicle
	_update_form_visual()
	if emit_fx:
		var col := Color(special_color_hex)
		SparkBurst.spawn(get_parent(), global_position, col, 14, 190.0, 5.5, 0.34)
		transformed.emit(is_vehicle)
	form_changed.emit(is_vehicle, character_id)


func reset_player(spawn_pos: Vector2 = Vector2.ZERO) -> void:
	health = max_health
	is_downed = false
	is_vehicle = false
	respawn_timer = 0.0
	energon_count = 0
	global_position = spawn_pos
	_target_pos = spawn_pos
	velocity = Vector2.ZERO
	is_dashing = false
	_dash_timer = 0.0
	_dash_cd_timer = 0.0
	_special_cd_timer = 0.0
	_shoot_timer = 0.0
	_invuln_timer = 0.5
	_transform_cd = 0.0
	_ram_cooldowns.clear()
	_update_form_visual()
	if _sprite != null:
		_sprite.modulate = _effective_tint()
		_sprite.visible = true
	if _aim_ring != null:
		_aim_ring.visible = true
	collision_layer = 1 << 1
	_refresh_label()
	health_changed.emit(health, max_health)
	dash_changed.emit(1.0)
	special_changed.emit(1.0)
	form_changed.emit(is_vehicle, character_id)


func revive(hp_amount: int = 100, spawn_pos: Variant = null) -> void:
	if spawn_pos is Vector2:
		global_position = spawn_pos
		_target_pos = spawn_pos
	is_downed = false
	respawn_timer = 0.0
	health = clampi(hp_amount, 1, max_health)
	_invuln_timer = 1.6
	collision_layer = 1 << 1
	if _sprite != null:
		_sprite.modulate = _effective_tint()
		_sprite.visible = true
	if _aim_ring != null:
		_aim_ring.visible = true
	_refresh_label()
	health_changed.emit(health, max_health)
	respawned.emit()


func heal(amount: int) -> void:
	if is_downed:
		return
	health = mini(health + amount, max_health)
	health_changed.emit(health, max_health)


func refund_dash(fraction: float) -> void:
	_dash_cd_timer = maxf(0.0, _dash_cd_timer - dash_cooldown * fraction)
	dash_changed.emit(get_dash_ratio())


func apply_network_state(pos: Vector2, angle: float, hp: int, downed: bool, dash_ratio: float, dashing: bool, new_name: String, char_id: String, vehicle: bool, r_timer: float = 0.0, lv: int = 1) -> void:
	_target_pos = pos
	aim_dir = Vector2.from_angle(angle)
	is_dashing = dashing
	respawn_timer = r_timer
	cosmetic_level = maxi(1, lv)
	if char_id != character_id:
		apply_character(char_id)
	if vehicle != is_vehicle:
		set_vehicle_mode(vehicle, false)
	if new_name != display_name:
		display_name = new_name
	if hp != health or downed != is_downed:
		health = hp
		is_downed = downed
		collision_layer = 0 if is_downed else (1 << 1)
		health_changed.emit(health, max_health)
	_refresh_label()
	dash_changed.emit(dash_ratio)


func get_dash_ratio() -> float:
	return clampf(1.0 - _dash_cd_timer / dash_cooldown, 0.0, 1.0)


func get_special_ratio() -> float:
	return clampf(1.0 - _special_cd_timer / special_cooldown, 0.0, 1.0)


func _physics_process(delta: float) -> void:
	# Always tick cooldowns & invulnerability on BOTH local and remote players
	for k in _ram_cooldowns.keys():
		_ram_cooldowns[k] = float(_ram_cooldowns[k]) - delta
		if float(_ram_cooldowns[k]) <= 0.0:
			_ram_cooldowns.erase(k)

	if _transform_cd > 0.0:
		_transform_cd = maxf(0.0, _transform_cd - delta)
	if _dash_cd_timer > 0.0:
		_dash_cd_timer = maxf(0.0, _dash_cd_timer - delta)
		if is_local:
			dash_changed.emit(get_dash_ratio())
	if _special_cd_timer > 0.0:
		_special_cd_timer = maxf(0.0, _special_cd_timer - delta)
		if is_local:
			special_changed.emit(get_special_ratio())
	if _shoot_timer > 0.0:
		_shoot_timer = maxf(0.0, _shoot_timer - delta)
	if _invuln_timer > 0.0:
		_invuln_timer = maxf(0.0, _invuln_timer - delta)

	# Handle downed & auto-respawn countdown
	if is_downed:
		velocity = Vector2.ZERO
		collision_layer = 0
		if _sprite != null:
			_sprite.modulate = Color(0.7, 0.2, 0.2, 0.4)
		if _aim_ring != null:
			_aim_ring.visible = false
		if is_server_sim and respawn_timer > 0.0:
			respawn_timer = maxf(0.0, respawn_timer - delta)
			if respawn_timer <= 0.0:
				var rpos := Vector2(-360 if peer_id == 1 else 360, 0) if pvp_mode else Vector2.ZERO
				revive(max_health if pvp_mode else int(max_health * 0.7), rpos)
		_refresh_label()
		return

	collision_layer = 1 << 1
	_refresh_label()

	# Visual hit-invulnerability blink
	if _sprite != null:
		if _invuln_timer > 0.0:
			var blink := int(_invuln_timer * 18.0) % 2 == 0
			_sprite.modulate = Color(1.0, 0.50, 0.50, 0.75) if blink else _effective_tint()
		else:
			_sprite.modulate = _effective_tint()

	if not is_local:
		var prev := global_position
		global_position = global_position.lerp(_target_pos, clampf(18.0 * delta, 0.0, 1.0))
		if is_vehicle:
			_sprite.rotation = aim_dir.angle()
			_sprite.flip_h = false
		else:
			_sprite.flip_h = aim_dir.x < -0.05
			if global_position.distance_squared_to(prev) > 0.8:
				_walk_time += delta * 13.0
				_sprite.rotation = sin(_walk_time) * 0.09
			else:
				_sprite.rotation = lerpf(_sprite.rotation, 0.0, 10.0 * delta)
		_aim_ring.rotation = aim_dir.angle()
		_aim_ring.visible = active and not is_vehicle
		return

	if not active or input_blocked:
		velocity = Vector2.ZERO
		return

	# Transform toggle (E or T)
	if Input.is_action_just_pressed("transform") and _transform_cd <= 0.0:
		_transform_cd = 0.28
		set_vehicle_mode(not is_vehicle, true)

	var input_vec := Input.get_vector("left", "right", "up", "down")

	if is_vehicle:
		if input_vec.length_squared() > 0.01:
			var target_ang := input_vec.angle()
			aim_dir = Vector2.from_angle(lerp_angle(aim_dir.angle(), target_ang, clampf(12.0 * delta, 0.0, 1.0)))
		_sprite.rotation = aim_dir.angle()
		_sprite.flip_h = false
		_aim_ring.visible = false
	else:
		var to_mouse := get_global_mouse_position() - global_position
		if to_mouse.length_squared() > 16.0:
			aim_dir = to_mouse.normalized()
		elif input_vec.length_squared() > 0.01:
			aim_dir = input_vec.normalized()
		_aim_ring.visible = true
		_aim_ring.rotation = aim_dir.angle()
		_sprite.flip_h = aim_dir.x < -0.05

	if Input.is_action_just_pressed("dash") and _dash_cd_timer <= 0.0 and _dash_timer <= 0.0:
		_dash_dir = input_vec.normalized() if input_vec.length_squared() > 0.01 else aim_dir
		_dash_timer = dash_duration
		_dash_cd_timer = dash_cooldown
		_invuln_timer = maxf(_invuln_timer, dash_duration + 0.08)
		is_dashing = true
		var dcol := Color(special_color_hex)
		SparkBurst.spawn(get_parent(), global_position, dcol, 14 if character_id == "optimus" else 10, 200.0, 5.5, 0.3)
		if is_server_sim and character_id == "optimus":
			_trigger_optimus_shockwave()
		dash_changed.emit(0.0)
		dashed.emit()

	var base_speed := vehicle_speed if is_vehicle else robot_speed
	if _dash_timer > 0.0:
		_dash_timer -= delta
		is_dashing = _dash_timer > 0.0
		velocity = _dash_dir * (dash_speed * (1.18 if is_vehicle else 1.0))
		_spark_accum += delta
		if _spark_accum >= 0.025:
			_spark_accum = 0.0
			SparkBurst.spawn(get_parent(), global_position, Color(special_color_hex), 3, 70.0, 4.0, 0.2)
	else:
		is_dashing = false
		var target_vel := input_vec * base_speed
		var accel := 0.015 if is_vehicle else 0.0005
		velocity = velocity.lerp(target_vel, 1.0 - pow(accel, delta))
		if is_vehicle:
			if velocity.length() > 140.0:
				_spark_accum += delta
				if _spark_accum >= 0.055:
					_spark_accum = 0.0
					SparkBurst.spawn(get_parent(), global_position - aim_dir * 26.0, Color("#e2e8f0"), 2, 45.0, 3.2, 0.22)
		else:
			if input_vec.length_squared() > 0.01:
				_walk_time += delta * 13.0
				_sprite.rotation = sin(_walk_time) * 0.09
			else:
				_sprite.rotation = lerpf(_sprite.rotation, 0.0, 12.0 * delta)

	move_and_slide()

	# Vehicle / Dash ramming against enemies OR rival player in PvP
	if is_server_sim and (is_vehicle or is_dashing) and velocity.length() > 180.0:
		for i in range(get_slide_collision_count()):
			var col := get_slide_collision(i)
			var collider := col.get_collider()
			var col_node := collider as Node2D
			if col_node == null:
				continue
			var cid := col_node.get_instance_id()
			if _ram_cooldowns.has(cid):
				continue
			if col_node.has_method("take_damage"):
				_ram_cooldowns[cid] = 0.28
				var push_dir: Vector2 = (col_node.global_position - global_position).normalized()
				col_node.take_damage(ram_damage, push_dir * (420.0 if character_id == "optimus" or character_id == "ironhide" else 310.0), peer_id)
				SparkBurst.spawn(get_parent(), col_node.global_position, Color(special_color_hex), 10, 180.0, 5.0, 0.28)
				rammed.emit(col_node.global_position)
			elif pvp_mode and col_node.has_method("take_player_damage") and col_node != self:
				_ram_cooldowns[cid] = 0.45
				col_node.take_player_damage(int(ram_damage * 0.8), peer_id)
				rammed.emit(col_node.global_position)

	# LEFT CLICK (shoot / F / J) = Normal basic primary weapon fire
	if not is_vehicle and Input.is_action_pressed("shoot") and _shoot_timer <= 0.0:
		_shoot_timer = shoot_cooldown
		if is_server_sim and _projectiles_parent != null:
			_fire_bolt()
		fired.emit(aim_dir, character_id)

	# RIGHT CLICK (special / Q) = Character-specific special bomb ability!
	if not is_vehicle and Input.is_action_pressed("special") and _special_cd_timer <= 0.0:
		_special_cd_timer = special_cooldown
		special_changed.emit(0.0)
		if is_server_sim and _projectiles_parent != null:
			fire_special_bomb()
		special_used.emit(aim_dir, character_id, special_kind)


func _trigger_optimus_shockwave() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Node2D and global_position.distance_to(e.global_position) < 135.0:
			var e_node := e as Node2D
			var push: Vector2 = (e_node.global_position - global_position).normalized()
			if e_node.has_method("take_damage"):
				e_node.take_damage(26, push * 380.0, peer_id)
	if pvp_mode:
		for p in get_tree().get_nodes_in_group("player"):
			if p is Node2D and p != self and global_position.distance_to(p.global_position) < 125.0:
				if p.has_method("take_player_damage"):
					p.take_player_damage(22, peer_id)


func _fire_bolt() -> void:
	var bolt := Projectile.new()
	if next_proj_id_cb.is_valid():
		bolt.proj_id = int(next_proj_id_cb.call())
	bolt.owner_peer_id = peer_id
	bolt.is_pvp = pvp_mode
	bolt.is_player = true
	bolt.direction = aim_dir
	bolt.speed = bolt_speed
	bolt.damage = bolt_damage
	bolt.bolt_style = bolt_style
	bolt.piercing = bolt_piercing
	bolt.global_position = global_position + aim_dir * 28.0
	_projectiles_parent.add_child(bolt)


func fire_special_bomb() -> void:
	if _projectiles_parent == null:
		return
	var angles: Array[float] = [0.0]
	var spd := 460.0
	var life := 0.85
	if special_kind == "cluster":
		angles = [-0.24, 0.0, 0.24]
		spd = 520.0
		life = 0.78
	elif special_kind == "ion_nova":
		spd = 420.0
		life = 0.95
	elif special_kind == "sonic":
		spd = 490.0
		life = 0.72
	elif special_kind == "nano_heal":
		spd = 430.0
		life = 0.75

	for ang in angles:
		var bomb := Projectile.new()
		if next_proj_id_cb.is_valid():
			bomb.proj_id = int(next_proj_id_cb.call())
		bomb.owner_peer_id = peer_id
		bomb.is_pvp = pvp_mode
		bomb.is_player = true
		bomb.is_bomb = true
		bomb.bolt_style = "bomb"
		bomb.bomb_kind = special_kind
		bomb.explosion_radius = special_radius
		bomb.bomb_color_hex = special_color_hex
		bomb.direction = aim_dir.rotated(ang)
		bomb.speed = spd
		bomb.damage = special_damage
		bomb.lifetime = life
		bomb.global_position = global_position + bomb.direction * 30.0
		bomb.bomb_exploded.connect(func(pos, col_hex, bkind): bomb_detonated.emit(pos, col_hex, bkind))
		_projectiles_parent.add_child(bomb)


func take_player_damage(amount: int, attacker_peer_id: int = 0) -> void:
	if _invuln_timer > 0.0 or not active or is_downed or not is_server_sim:
		return
	var final_dmg := int(ceil(amount * 0.7)) if is_vehicle else amount
	health = maxi(0, health - final_dmg)
	_invuln_timer = invuln_duration
	health_changed.emit(health, max_health)
	damaged.emit(final_dmg, attacker_peer_id)
	if health <= 0:
		is_downed = true
		collision_layer = 0
		SparkBurst.spawn(get_parent(), global_position, Color("#facc15"), 22, 240.0, 7.0, 0.55)
		died.emit(attacker_peer_id)


class _AimPointer extends Node2D:
	func _draw() -> void:
		draw_arc(Vector2.ZERO, 34.0, -0.42, 0.42, 12, Color(0.24, 0.95, 1.0, 0.8), 3.0, true)
		var tip := Vector2(42.0, 0.0)
		var p1 := Vector2(35.0, -5.0)
		var p2 := Vector2(35.0, 5.0)
		draw_colored_polygon(PackedVector2Array([tip, p1, p2]), Color("#3cf2ff"))
