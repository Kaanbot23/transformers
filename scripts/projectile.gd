class_name Projectile
extends Area2D

var proj_id := 0
var owner_peer_id := 0
var is_pvp := false
var is_remote_visual := false
var direction := Vector2.RIGHT
var speed := 680.0
var damage := 25
var is_player := true
var bolt_style := "plasma" # "plasma", "ion", "enemy"
var piercing := false
var pierce_left := 1
var lifetime := 1.6

var _age := 0.0
var _hit_ids: Dictionary = {}
var _target_pos := Vector2.ZERO
var _sprite: Sprite2D


func _ready() -> void:
	pierce_left = 2 if piercing else 1
	_target_pos = global_position

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	if is_player:
		circle.radius = 10.0 if bolt_style == "ion" else 7.0
	else:
		circle.radius = 9.0
	shape.shape = circle
	add_child(shape)

	_sprite = Sprite2D.new()
	if is_player:
		if bolt_style == "ion":
			_sprite.texture = load("res://assets/bolt_ion.svg")
			_sprite.scale = Vector2(0.95, 0.95)
		else:
			_sprite.texture = load("res://assets/bolt_player.svg")
			_sprite.scale = Vector2(0.85, 0.85)
		collision_layer = 0 if is_remote_visual else (1 << 3)
		if is_remote_visual:
			collision_mask = 0
		else:
			collision_mask = (1 << 0) | (1 << 2) | ((1 << 1) if is_pvp else 0)
	else:
		_sprite.texture = load("res://assets/bolt_enemy.svg")
		_sprite.scale = Vector2(0.92, 0.92)
		collision_layer = 0 if is_remote_visual else (1 << 4)
		collision_mask = 0 if is_remote_visual else ((1 << 0) | (1 << 1))
	add_child(_sprite)

	rotation = direction.angle()
	z_index = 15
	if not is_remote_visual:
		body_entered.connect(_on_body_entered)


func apply_remote_state(pos: Vector2, angle: float) -> void:
	_target_pos = pos
	rotation = angle
	direction = Vector2.from_angle(angle)


func _physics_process(delta: float) -> void:
	if is_remote_visual:
		global_position = global_position.lerp(_target_pos, clampf(22.0 * delta, 0.0, 1.0))
		return
	_age += delta
	if _age >= lifetime:
		queue_free()
		return
	global_position += direction * speed * delta


func _on_body_entered(body: Node2D) -> void:
	var spark_col := Color("#38bdf8") if bolt_style == "ion" else (Color("#3cf2ff") if is_player else Color("#ff2a55"))
	if is_player:
		# PvP hit rival player (never hit self)
		if is_pvp and body.has_method("take_player_damage"):
			var target_pid = body.get("peer_id")
			if target_pid != null and int(target_pid) == owner_peer_id:
				return
			var bid := body.get_instance_id()
			if _hit_ids.has(bid):
				return
			_hit_ids[bid] = true
			body.take_player_damage(damage, owner_peer_id)
			SparkBurst.spawn(get_parent(), global_position, spark_col, 9, 145.0, 4.5, 0.25)
			queue_free()
			return

		if body.has_method("take_damage"):
			var eid := body.get_instance_id()
			if _hit_ids.has(eid):
				return
			_hit_ids[eid] = true
			var kb := 280.0 if bolt_style == "ion" else 180.0
			body.take_damage(damage, direction * kb)
			SparkBurst.spawn(get_parent(), global_position, spark_col, 9 if bolt_style == "ion" else 7, 145.0, 4.5, 0.25)
			pierce_left -= 1
			if pierce_left <= 0:
				queue_free()
		elif not body.is_in_group("player"):
			SparkBurst.spawn(get_parent(), global_position, spark_col, 5, 90.0, 3.0, 0.2)
			queue_free()
	else:
		if body.has_method("take_player_damage"):
			body.take_player_damage(damage, 0)
			SparkBurst.spawn(get_parent(), global_position, Color("#ff2a55"), 8, 130.0, 4.5, 0.25)
			queue_free()
		else:
			SparkBurst.spawn(get_parent(), global_position, Color("#ff2a55"), 5, 90.0, 3.0, 0.2)
			queue_free()
