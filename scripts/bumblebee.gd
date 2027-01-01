class_name Bumblebee
extends CharacterBody2D

signal health_changed(current: int, max_hp: int)
signal dash_changed(ratio: float)
signal form_changed(is_vehicle: bool, char_id: String)
signal fired(dir: Vector2, char_id: String)
signal dashed()
signal transformed(is_vehicle: bool)
signal rammed(enemy_pos: Vector2)
signal damaged(amount: int, attacker_peer_id: int)
signal died(attacker_peer_id: int)
signal respawned()

var peer_id := 1
var character_id := "bumblebee" # "bumblebee" or "optimus"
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

# Dynamic character stats
var max_health := 100
var health := 100
var robot_speed := 315.0
var vehicle_speed := 545.0
var dash_speed := 790.0
var dash_duration := 0.17
var dash_cooldown := 1.05
var shoot_cooldown := 0.15
var bolt_damage := 24
var bolt_speed := 760.0
var bolt_style := "plasma"
var bolt_piercing := false
var ram_damage := 30
var invuln_duration := 0.68
var active := false

var aim_dir := Vector2.RIGHT
var is_dashing := false
var _dash_timer := 0.0
var _dash_cd_timer := 0.0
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
	_sprite.modulate = player_tint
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
	_name_label.position = Vector2(-80, -60)
	_name_label.size = Vector2(160, 22)
	_name_label.z_index = 25
	add_child(_name_label)

	apply_character(character_id)
	_target_pos = global_position
	z_index = 10
	reset_player(global_position)


func apply_character(char_id: String) -> void:
	character_id = char_id if char_id == "optimus" else "bumblebee"
	if character_id == "optimus":
		max_health = 160
		robot_speed = 245.0
		vehicle_speed = 435.0
		dash_speed = 660.0
		dash_cooldown = 1.35
		shoot_cooldown = 0.34
		bolt_damage = 54
		bolt_speed = 680.0
		bolt_style = "ion"
		bolt_piercing = true
		ram_damage = 52
		_tex_robot = load("res://assets/optimus_robot.svg")
		_tex_vehicle = load("res://assets/optimus_truck.svg")
		if _name_label != null:
			_name_label.add_theme_color_override("font_color", Color("#60a5fa"))
	else:
		max_health = 100
		robot_speed = 315.0
		vehicle_speed = 545.0
		dash_speed = 790.0
		dash_cooldown = 1.05
		shoot_cooldown = 0.15
		bolt_damage = 24
		bolt_speed = 760.0
		bolt_style = "plasma"
		bolt_piercing = false
		ram_damage = 30
		_tex_robot = load("res://assets/bumblebee.svg")
		_tex_vehicle = load("res://assets/bumblebee_car.svg")
		if _name_label != null:
			_name_label.add_theme_color_override("font_color", Color("#fde047"))
	_update_form_visual()


func _update_form_visual() -> void:
	if _sprite == null:
		return
	if is_vehicle:
		_sprite.texture = _tex_vehicle
		_sprite.scale = Vector2(0.72, 0.72) if character_id == "optimus" else Vector2(0.68, 0.68)
		_sprite.flip_h = false
	else:
		_sprite.texture = _tex_robot
		_sprite.scale = Vector2(0.64, 0.64) if character_id == "optimus" else Vector2(0.62, 0.62)
		_sprite.rotation = 0.0


func set_display_name(new_name: String) -> void:
	display_name = new_name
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
		_name_label.text = display_name


func set_vehicle_mode(vehicle: bool, emit_fx: bool = false) -> void:
	if is_vehicle == vehicle:
		return
	is_vehicle = vehicle
	_update_form_visual()
	if emit_fx:
		var col := Color("#38bdf8") if character_id == "optimus" else Color("#facc15")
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
	_shoot_timer = 0.0
	_invuln_timer = 0.5
	_transform_cd = 0.0
	_ram_cooldowns.clear()
	_update_form_visual()
	if _sprite != null:
		_sprite.modulate = player_tint
		_sprite.visible = true
	if _aim_ring != null:
		_aim_ring.visible = true
	collision_layer = 1 << 1
	_refresh_label()
	health_changed.emit(health, max_health)
	dash_changed.emit(1.0)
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
		_sprite.modulate = player_tint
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


func apply_network_state(pos: Vector2, angle: float, hp: int, downed: bool, dash_ratio: float, dashing: bool, new_name: String, char_id: String, vehicle: bool, r_timer: float = 0.0) -> void:
	_target_pos = pos
	aim_dir = Vector2.from_angle(angle)
	is_dashing = dashing
	respawn_timer = r_timer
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


func _physics_process(delta: float) -> void:
	# Always tick cooldowns & invulnerability on BOTH local and remote players
	# (Crucial: Host needs these ticking for remote Clients so they can shoot and take damage!)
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
				var rpos := Vector2(-240 if peer_id == 1 else 240, 0) if pvp_mode else Vector2.ZERO
				revive(max_health if pvp_mode else int(max_health * 0.7), rpos)
		_refresh_label()
		return

	collision_layer = 1 << 1
	_refresh_label()

	# Visual hit-invulnerability blink for both local and remote
	if _sprite != null:
		if _invuln_timer > 0.0:
			var blink := int(_invuln_timer * 18.0) % 2 == 0
			_sprite.modulate = Color(1.0, 0.50, 0.50, 0.75) if blink else player_tint
		else:
			_sprite.modulate = player_tint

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
		var dcol := Color("#38bdf8") if character_id == "optimus" else Color("#facc15")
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
			var scol := Color("#38bdf8") if character_id == "optimus" else Color("#fde047")
			SparkBurst.spawn(get_parent(), global_position, scol, 3, 70.0, 4.0, 0.2)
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

	# Vehicle / Dash ramming against enemies OR rival player in PvP!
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
				col_node.take_damage(ram_damage, push_dir * (420.0 if character_id == "optimus" else 310.0))
				var rcol := Color("#38bdf8") if character_id == "optimus" else Color("#facc15")
				SparkBurst.spawn(get_parent(), col_node.global_position, rcol, 10, 180.0, 5.0, 0.28)
				rammed.emit(col_node.global_position)
			elif pvp_mode and col_node.has_method("take_player_damage") and col_node != self:
				_ram_cooldowns[cid] = 0.45
				col_node.take_player_damage(int(ram_damage * 0.8), peer_id)
				rammed.emit(col_node.global_position)

	if not is_vehicle and Input.is_action_pressed("shoot") and _shoot_timer <= 0.0:
		_shoot_timer = shoot_cooldown
		if is_server_sim and _projectiles_parent != null:
			_fire_bolt()
		fired.emit(aim_dir, character_id)


func _trigger_optimus_shockwave() -> void:
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Node2D and global_position.distance_to(e.global_position) < 135.0:
			var e_node := e as Node2D
			var push: Vector2 = (e_node.global_position - global_position).normalized()
			if e_node.has_method("take_damage"):
				e_node.take_damage(26, push * 380.0)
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
