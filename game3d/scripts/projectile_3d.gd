class_name Projectile3D
extends Area3D

signal bomb_exploded(pos: Vector3, color_hex: String, bomb_kind: String)

var proj_id := 0
var owner_peer_id := 0
var is_pvp := false
var is_remote_visual := false
var direction := Vector3.FORWARD
var speed := 32.0
var damage := 25
var is_player := true
var bolt_style := "plasma" # "plasma", "ion", "bomb", "enemy", "boss_heavy"
var piercing := false
var pierce_left := 1
var lifetime := 1.8

var is_bomb := false
var bomb_kind := ""
var explosion_radius := 5.5
var bomb_color_hex := "#facc15"

var _age := 0.0
var _exploded := false
var _hit_ids: Dictionary = {}
var _target_pos := Vector3.ZERO
var _mesh: MeshInstance3D


func _ready() -> void:
	pierce_left = 2 if piercing else 1
	_target_pos = global_position

	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = 0.55 if is_bomb else (0.45 if bolt_style == "ion" or bolt_style == "boss_heavy" else 0.30)
	cs.shape = sp
	add_child(cs)

	_mesh = MeshInstance3D.new()
	var col := Color(bomb_color_hex) if is_bomb else (Color("#38bdf8") if bolt_style == "ion" else (Color("#3cf2ff") if is_player else (Color("#e879f9") if bolt_style == "boss_heavy" else Color("#ff2a55"))))
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 4.2
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	if is_bomb or bolt_style == "bomb":
		var sm := SphereMesh.new()
		sm.radius = 0.42
		sm.height = 0.84
		_mesh.mesh = sm
	else:
		var bm := BoxMesh.new()
		bm.size = Vector3(0.28, 0.28, 1.35) if (bolt_style == "ion" or bolt_style == "boss_heavy") else Vector3(0.18, 0.18, 0.95)
		_mesh.mesh = bm
	_mesh.material_override = mat
	add_child(_mesh)

	if direction.length_squared() > 0.001:
		look_at(global_position + direction, Vector3.UP)

	if is_player:
		collision_layer = 0 if is_remote_visual else (1 << 3)
		collision_mask = 0 if is_remote_visual else ((1 << 0) | (1 << 2) | ((1 << 1) if is_pvp else 0))
	else:
		collision_layer = 0 if is_remote_visual else (1 << 4)
		collision_mask = 0 if is_remote_visual else ((1 << 0) | (1 << 1))

	if not is_remote_visual:
		body_entered.connect(_on_body_entered)


func apply_remote_state(pos: Vector3, yaw: float) -> void:
	_target_pos = pos
	rotation.y = yaw


func _physics_process(delta: float) -> void:
	if is_remote_visual:
		global_position = global_position.lerp(_target_pos, clampf(22.0 * delta, 0.0, 1.0))
		return
	_age += delta
	if is_bomb and _mesh != null:
		_mesh.rotate_y(delta * 8.0)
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
	FX3D.spawn_burst(get_parent(), global_position, col, explosion_radius * 1.15, 0.45)

	for e in get_tree().get_nodes_in_group("enemies"):
		if not (e is Node3D) or not is_instance_valid(e):
			continue
		var e3d := e as Node3D
		var dist := global_position.distance_to(e3d.global_position)
		if dist <= explosion_radius:
			var push_dir: Vector3 = e3d.global_position - global_position
			push_dir.y = 0.0
			push_dir = push_dir.normalized()
			var falloff := clampf(1.0 - (dist / (explosion_radius * 1.45)), 0.45, 1.0)
			var final_dmg := int(round(float(damage) * falloff))
			if e.has_method("take_damage"):
				e.take_damage(final_dmg, push_dir * 14.0, owner_peer_id)
			if bomb_kind == "sonic" and e.has_method("apply_slow"):
				e.apply_slow(2.5, 0.45)

	for p in get_tree().get_nodes_in_group("player"):
		if not (p is Node3D) or not is_instance_valid(p):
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
				FX3D.spawn_floating_text(get_parent(), p.global_position + Vector3(0, 2.8, 0), "+32 NANO TAMİR", Color("#4ade80"), 42)

	bomb_exploded.emit(global_position, bomb_color_hex, bomb_kind)
	queue_free()


func _on_body_entered(body: Node3D) -> void:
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
		if is_pvp and body.has_method("take_player_damage"):
			var target_pid = body.get("peer_id")
			if target_pid != null and int(target_pid) == owner_peer_id:
				return
			var bid := body.get_instance_id()
			if _hit_ids.has(bid):
				return
			_hit_ids[bid] = true
			body.take_player_damage(damage, owner_peer_id)
			FX3D.spawn_burst(get_parent(), global_position, spark_col, 1.4, 0.25)
			queue_free()
			return

		if body.has_method("take_damage"):
			var eid := body.get_instance_id()
			if _hit_ids.has(eid):
				return
			_hit_ids[eid] = true
			var kb := 10.0 if bolt_style == "ion" else 6.5
			body.take_damage(damage, direction * kb, owner_peer_id)
			FX3D.spawn_burst(get_parent(), global_position, spark_col, 1.5, 0.25)
			pierce_left -= 1
			if pierce_left <= 0:
				queue_free()
		elif not body.is_in_group("player"):
			FX3D.spawn_burst(get_parent(), global_position, spark_col, 1.0, 0.2)
			queue_free()
	else:
		if body.has_method("take_player_damage"):
			body.take_player_damage(damage, 0)
			FX3D.spawn_burst(get_parent(), global_position, Color("#ff2a55"), 1.4, 0.25)
			queue_free()
		else:
			FX3D.spawn_burst(get_parent(), global_position, Color("#ff2a55"), 0.9, 0.2)
			queue_free()
