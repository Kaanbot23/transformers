class_name Projectile
extends Area2D

signal bomb_exploded(pos: Vector2, color_hex: String, bomb_kind: String)

var proj_id := 0
var owner_peer_id := 0
var is_pvp := false
var is_remote_visual := false
var direction := Vector2.RIGHT
var speed := 680.0
var damage := 25
var is_player := true
var bolt_style := "plasma" # "plasma", "ion", "bomb", "enemy", "boss_heavy"
var piercing := false
var pierce_left := 1
var lifetime := 1.6

# Special bomb properties
var is_bomb := false
var bomb_kind := "" # "stinger", "ion_nova", "cluster", "sonic", "nano_heal"
var explosion_radius := 145.0
var bomb_color_hex := "#facc15"

var _age := 0.0
var _exploded := false
var _hit_ids: Dictionary = {}
var _target_pos := Vector2.ZERO
var _sprite: Sprite2D


func _ready() -> void:
	pierce_left = 2 if piercing else 1
	_target_pos = global_position

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	if is_bomb:
		circle.radius = 13.0
	elif is_player:
		circle.radius = 10.0 if bolt_style == "ion" else 7.0
	else:
		circle.radius = 12.0 if bolt_style == "boss_heavy" else 9.0
	shape.shape = circle
	add_child(shape)

	_sprite = Sprite2D.new()
	if is_bomb or bolt_style == "bomb":
		_sprite.texture = load("res://assets/bolt_bomb.svg")
		_sprite.scale = Vector2(0.95, 0.95)
		_sprite.modulate = Color(bomb_color_hex)
		collision_layer = 0 if is_remote_visual else (1 << 3)
		collision_mask = 0 if is_remote_visual else ((1 << 0) | (1 << 2) | ((1 << 1) if is_pvp else 0))
	elif is_player:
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
		if bolt_style == "boss_heavy":
			_sprite.scale = Vector2(1.38, 1.38)
			_sprite.modulate = Color("#e879f9")
		else:
			_sprite.scale = Vector2(0.92, 0.92)
		collision_layer = 0 if is_remote_visual else (1 << 4)
		collision_mask = 0 if is_remote_visual else ((1 << 0) | (1 << 1))
	add_child(_sprite)

	rotation = direction.angle()
	z_index = 16 if is_bomb else 15
	if not is_remote_visual:
		body_entered.connect(_on_body_entered)


func apply_remote_state(pos: Vector2, angle: float, tint_hex: String = "") -> void:
	_target_pos = pos
	rotation = angle
	direction = Vector2.from_angle(angle)
	if tint_hex != "" and _sprite != null and bolt_style == "bomb":
		_sprite.modulate = Color(tint_hex)


func _physics_process(delta: float) -> void:
	if is_remote_visual:
		global_position = global_position.lerp(_target_pos, clampf(22.0 * delta, 0.0, 1.0))
		if bolt_style == "bomb" and _sprite != null:
			_sprite.rotation += delta * 8.0
		return
	_age += delta
	if is_bomb and _sprite != null:
		_sprite.rotation += delta * 8.0
	if _age >= lifetime:
		if is_bomb:
			_detonate_bomb()
		else:
			queue_free()
		return
	global_position += direction * speed * delta


func _detonate_bomb() -> void:
	if _exploded:
		return
	_exploded = true
	var col := Color(bomb_color_hex)
	var parent_node := get_parent()
	if parent_node != null:
		SparkBurst.spawn(parent_node, global_position, col, 26, 260.0, 7.5, 0.48)

	# Damage enemies in AoE
	for e in get_tree().get_nodes_in_group("enemies"):
		if not (e is Node2D) or not is_instance_valid(e):
			continue
		var dist := global_position.distance_to(e.global_position)
		if dist <= explosion_radius:
			var push_dir: Vector2 = (e.global_position - global_position).normalized()
			var falloff := clampf(1.0 - (dist / (explosion_radius * 1.45)), 0.45, 1.0)
			var final_dmg := int(round(float(damage) * falloff))
			if e.has_method("take_damage"):
				e.take_damage(final_dmg, push_dir * 360.0, owner_peer_id)
			if bomb_kind == "sonic" and e.has_method("apply_slow"):
				e.apply_slow(2.5, 0.45)

	# PvP AoE damage to rival player OR Co-op heal for Ratchet's nano_heal bomb
	for p in get_tree().get_nodes_in_group("player"):
		if not (p is Node2D) or not is_instance_valid(p):
			continue
		var dist_p := global_position.distance_to(p.global_position)
		if dist_p > explosion_radius:
			continue
		var target_pid = p.get("peer_id")
		if is_pvp:
			if target_pid != null and int(target_pid) != owner_peer_id and p.has_method("take_player_damage"):
				var falloff_p := clampf(1.0 - (dist_p / (explosion_radius * 1.45)), 0.45, 1.0)
				p.take_player_damage(int(round(float(damage) * 0.72 * falloff_p)), owner_peer_id)
		elif bomb_kind == "nano_heal":
			if p.has_method("heal"):
				p.heal(32)
				if parent_node != null:
					FloatingText.spawn(parent_node, p.global_position + Vector2(0, -24), "+32 NANO TAMİR", Color("#4ade80"), 18)

	bomb_exploded.emit(global_position, bomb_color_hex, bomb_kind)
	queue_free()


func _on_body_entered(body: Node2D) -> void:
	if is_bomb:
		if body.is_in_group("player"):
			var target_pid = body.get("peer_id")
			if target_pid != null and int(target_pid) == owner_peer_id:
				return
			if not is_pvp:
				return
		_detonate_bomb()
		return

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
			body.take_damage(damage, direction * kb, owner_peer_id)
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
