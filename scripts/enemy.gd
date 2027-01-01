class_name EnemyDrone
extends CharacterBody2D

signal defeated(enemy_type: String, pos: Vector2)
signal shot_fired(dir: Vector2, pos: Vector2)

var enemy_id := 0
var enemy_type := "scout" # "scout", "rammer", or "boss"
var max_hp := 56
var hp := 56
var speed := 135.0
var contact_damage := 15
var player_ref: Node2D
var players_dict: Dictionary = {}
var projectiles_parent: Node
var is_remote_visual := false
var next_proj_id_cb: Callable

var _sprite: Sprite2D
var _flash_timer := 0.0
var _shoot_timer := 1.4
var _boss_special_timer := 4.5
var _boss_charge_timer := 0.0
var _boss_charge_dir := Vector2.RIGHT
var _knockback := Vector2.ZERO
var _orbit_sign := 1.0
var _spin := 0.0
var _target_pos := Vector2.ZERO


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 0 if is_remote_visual else (1 << 2)
	collision_mask = 0 if is_remote_visual else ((1 << 0) | (1 << 1) | (1 << 2))

	_orbit_sign = 1.0 if randf() > 0.5 else -1.0
	_shoot_timer = randf_range(0.9, 1.9)
	_target_pos = global_position

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 42.0 if enemy_type == "boss" else 20.0
	shape.shape = circle
	add_child(shape)

	_sprite = Sprite2D.new()
	if enemy_type == "boss":
		_sprite.texture = load("res://assets/megatron_boss.svg")
		_sprite.scale = Vector2(0.84, 0.84)
	elif enemy_type == "rammer":
		_sprite.texture = load("res://assets/drone_rammer.svg")
		_sprite.scale = Vector2(0.56, 0.56)
	else:
		_sprite.texture = load("res://assets/drone_scout.svg")
		_sprite.scale = Vector2(0.62, 0.62)
	add_child(_sprite)

	z_index = 11 if enemy_type == "boss" else 9


func apply_remote_state(pos: Vector2, new_hp: int, flip_h: bool) -> void:
	_target_pos = pos
	hp = new_hp
	if _sprite != null:
		_sprite.flip_h = flip_h


func _get_nearest_target() -> Node2D:
	var best: Node2D = null
	var best_d2 := INF
	if not players_dict.is_empty():
		for pid in players_dict:
			var p: Node2D = players_dict[pid]
			if p == null or not is_instance_valid(p):
				continue
			if p.get("is_downed"):
				continue
			var d2 := global_position.distance_squared_to(p.global_position)
			if d2 < best_d2:
				best_d2 = d2
				best = p
	if best != null:
		return best
	if player_ref != null and is_instance_valid(player_ref) and not player_ref.get("is_downed"):
		return player_ref
	return null


func _physics_process(delta: float) -> void:
	if is_remote_visual:
		global_position = global_position.lerp(_target_pos, clampf(15.0 * delta, 0.0, 1.0))
		if enemy_type == "rammer":
			_spin += delta * 6.5
			_sprite.rotation = _spin
		return

	if _flash_timer > 0.0:
		_flash_timer -= delta
		_sprite.modulate = Color(2.5, 2.5, 2.5) if _flash_timer > 0.0 else Color.WHITE

	var target := _get_nearest_target()
	if target == null:
		return

	var to_player: Vector2 = target.global_position - global_position
	var dist := to_player.length()
	var dir := to_player / maxf(dist, 0.001)

	if enemy_type == "boss":
		_boss_ai(delta, dist, dir)
	elif enemy_type == "rammer":
		_spin += delta * 6.5
		_sprite.rotation = _spin
		velocity = dir * speed + _knockback
	else:
		var desired := Vector2.ZERO
		if dist > 260.0:
			desired = dir * speed
		elif dist < 170.0:
			desired = -dir * speed * 0.75
		else:
			desired = dir.rotated(PI * 0.5 * _orbit_sign) * speed * 0.85
		velocity = desired + _knockback
		_sprite.flip_h = dir.x < 0.0

		_shoot_timer -= delta
		if _shoot_timer <= 0.25 and _flash_timer <= 0.0:
			_sprite.modulate = Color(1.4, 0.85, 0.95)
		if _shoot_timer <= 0.0 and projectiles_parent != null:
			_shoot_timer = randf_range(1.6, 2.4)
			_spawn_enemy_bolt(dir, 320.0, 14)
			if _flash_timer <= 0.0:
				_sprite.modulate = Color.WHITE

	_knockback = _knockback.lerp(Vector2.ZERO, (14.0 if enemy_type == "boss" else 10.0) * delta)
	move_and_slide()

	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		var collider := col.get_collider()
		if collider != null and collider.has_method("take_player_damage"):
			collider.take_player_damage(contact_damage, 0)
			_knockback = -dir * (100.0 if enemy_type == "boss" else 220.0)


func _boss_ai(delta: float, dist: float, dir: Vector2) -> void:
	_sprite.flip_h = dir.x < 0.0
	if _boss_charge_timer > 0.0:
		_boss_charge_timer -= delta
		velocity = _boss_charge_dir * (speed * 2.8) + _knockback
		_sprite.modulate = Color(1.4, 0.6, 1.8)
		return
	elif _flash_timer <= 0.0:
		_sprite.modulate = Color.WHITE

	var desired := dir * speed if dist > 230.0 else dir.rotated(PI * 0.5 * _orbit_sign) * speed * 0.9
	velocity = desired + _knockback

	# Regular 3-way fusion volley
	_shoot_timer -= delta
	if _shoot_timer <= 0.0 and projectiles_parent != null:
		_shoot_timer = 1.65
		for ang in [-0.22, 0.0, 0.22]:
			_spawn_enemy_bolt(dir.rotated(ang), 340.0, 16)

	# Special attack: alternating radial ring & charge lunge
	_boss_special_timer -= delta
	if _boss_special_timer <= 0.0 and projectiles_parent != null:
		_boss_special_timer = 4.2
		if randf() < 0.55:
			for i in range(8):
				_spawn_enemy_bolt(Vector2.from_angle(i * TAU / 8.0), 270.0, 15)
			SparkBurst.spawn(get_parent(), global_position, Color("#c084fc"), 18, 220.0, 7.0, 0.4)
		else:
			_boss_charge_dir = dir
			_boss_charge_timer = 0.55


func _spawn_enemy_bolt(dir: Vector2, bolt_speed: float, dmg: int) -> void:
	var bolt := Projectile.new()
	if next_proj_id_cb.is_valid():
		bolt.proj_id = int(next_proj_id_cb.call())
	bolt.is_player = false
	bolt.direction = dir
	bolt.speed = bolt_speed
	bolt.damage = dmg
	bolt.lifetime = 2.8
	bolt.global_position = global_position + dir * (36.0 if enemy_type == "boss" else 24.0)
	projectiles_parent.add_child(bolt)
	shot_fired.emit(dir, bolt.global_position)


func take_damage(amount: int, impulse: Vector2 = Vector2.ZERO) -> void:
	if is_remote_visual:
		return
	hp -= amount
	_flash_timer = 0.08
	_knockback += impulse * (0.25 if enemy_type == "boss" else 1.0)
	if hp <= 0:
		var boom_col := Color("#c084fc") if enemy_type == "boss" else (Color("#ff3b5c") if enemy_type == "rammer" else Color("#a855f7"))
		SparkBurst.spawn(get_parent(), global_position, boom_col, 36 if enemy_type == "boss" else 16, 280.0 if enemy_type == "boss" else 210.0, 8.0 if enemy_type == "boss" else 6.0, 0.6 if enemy_type == "boss" else 0.42)
		defeated.emit(enemy_type, global_position)
		queue_free()
