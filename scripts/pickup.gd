class_name Pickup
extends Area2D

signal collected(pickup_type: String, pos: Vector2, collector: Node2D)

var pickup_id := 0
var pickup_type := "energon" # "energon" or "repair"
var is_remote_visual := false
var _time := 0.0
var _sprite: Sprite2D


func _ready() -> void:
	_time = randf() * TAU

	collision_layer = 0 if is_remote_visual else (1 << 5)
	collision_mask = 0 if is_remote_visual else (1 << 1)

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 22.0
	shape.shape = circle
	add_child(shape)

	_sprite = Sprite2D.new()
	if pickup_type == "repair":
		_sprite.texture = load("res://assets/repair_can.svg")
		_sprite.scale = Vector2(0.72, 0.72)
	else:
		_sprite.texture = load("res://assets/energon_cube.svg")
		_sprite.scale = Vector2(0.75, 0.75)
	add_child(_sprite)

	z_index = 5
	if not is_remote_visual:
		body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_time += delta
	_sprite.position.y = sin(_time * 4.2) * 5.0
	var s := 1.0 + sin(_time * 3.5) * 0.07
	var base_scale := 0.72 if pickup_type == "repair" else 0.75
	_sprite.scale = Vector2(base_scale * s, base_scale * s)


func _on_body_entered(body: Node2D) -> void:
	if body.is_in_group("player") and not body.get("is_downed"):
		var col := Color("#4ade80") if pickup_type == "repair" else Color("#3cf2ff")
		SparkBurst.spawn(get_parent(), global_position, col, 12, 160.0, 4.5, 0.35)
		collected.emit(pickup_type, global_position, body)
		queue_free()
