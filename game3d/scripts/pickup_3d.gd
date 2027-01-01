class_name Pickup3D
extends Area3D

signal collected(pickup_type: String, pos: Vector3, collector: Node3D)

var pickup_id := 0
var pickup_type := "energon" # "energon" or "repair"
var is_remote_visual := false
var _t := 0.0
var _mesh: MeshInstance3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0 if is_remote_visual else (1 << 1)

	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 1.25
	cs.shape = sp
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)

	_mesh = MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.95, 0.95, 0.95)
	_mesh.mesh = bm
	_mesh.position = Vector3(0, 1.0, 0)
	var col := Color("#4ade80") if pickup_type == "repair" else Color("#3cf2ff")
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.metallic = 0.35
	mat.roughness = 0.15
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 3.5
	_mesh.material_override = mat
	add_child(_mesh)

	if not is_remote_visual:
		body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
	_t += delta
	if _mesh != null:
		_mesh.rotation.y = _t * 2.4
		_mesh.rotation.x = sin(_t * 1.8) * 0.35
		_mesh.position.y = 1.0 + sin(_t * 3.5) * 0.22


func _on_body_entered(body: Node3D) -> void:
	if body.is_in_group("player"):
		collected.emit(pickup_type, global_position, body)
		queue_free()
