class_name Player3D
extends CharacterBody3D

signal health_changed(current: int, max_hp: int)
signal dash_changed(ratio: float)
signal special_changed(ratio: float)
signal form_changed(is_vehicle: bool, char_id: String)
signal fired(dir: Vector3, char_id: String)
signal special_used(dir: Vector3, char_id: String, bomb_kind: String)
signal bomb_detonated(pos: Vector3, color_hex: String, bomb_kind: String)
signal dashed()
signal transformed(is_vehicle: bool)
signal rammed(enemy_pos: Vector3)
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
var is_downed := false
var is_vehicle := false
var energon_count := 0
var respawn_timer := 0.0
var next_proj_id_cb: Callable
var camera_ref: Camera3D

var max_health := 100
var health := 100
var robot_speed := 11.5
var vehicle_speed := 21.5
var dash_speed := 29.0
var dash_duration := 0.19
var dash_cooldown := 1.0
var shoot_cooldown := 0.15
var bolt_damage := 24
var bolt_speed := 34.0
var bolt_style := "plasma"
var bolt_piercing := false
var ram_damage := 30
var special_kind := "stinger"
var special_cooldown := 3.4
var special_damage := 72
var special_radius := 5.5
var special_color_hex := "#facc15"
var invuln_duration := 0.68
var active := false
var input_blocked := false

var aim_dir := Vector3.FORWARD
var is_dashing := false
var _dash_timer := 0.0
var _dash_cd_timer := 0.0
var _special_cd_timer := 0.0
var _dash_dir := Vector3.FORWARD
var _shoot_timer := 0.0
var _invuln_timer := 0.0
var _transform_cd := 0.0
var _morph_scale := 1.0
var _ram_cooldowns: Dictionary = {}
var _target_pos := Vector3.ZERO

var _visual_root: Node3D
var _robot_rig: Node3D
var _vehicle_rig: Node3D
var _aim_laser: MeshInstance3D
var _name_label: Label3D
var _projectiles_parent: Node


func setup(projectiles_parent: Node, cam: Camera3D = null) -> void:
	_projectiles_parent = projectiles_parent
	camera_ref = cam


func _ready() -> void:
	add_to_group("player")
	collision_layer = 1 << 1
	collision_mask = (1 << 0) | (1 << 2) | (1 << 1)

	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.92
	cap.height = 2.2
	cs.shape = cap
	cs.position = Vector3(0, 1.1, 0)
	add_child(cs)

	_visual_root = Node3D.new()
	add_child(_visual_root)

	# 3D laser aiming guide in front of robot
	_aim_laser = MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(0.08, 0.04, 4.2)
	_aim_laser.mesh = lm
	_aim_laser.position = Vector3(0, 0.25, 2.8)
	var lmat := StandardMaterial3D.new()
	lmat.albedo_color = Color(0.24, 0.95, 1.0, 0.6)
	lmat.emission_enabled = true
	lmat.emission = Color("#3cf2ff")
	lmat.emission_energy_multiplier = 2.5
	lmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_aim_laser.material_override = lmat
	_visual_root.add_child(_aim_laser)

	_name_label = Label3D.new()
	_name_label.font_size = 42
	_name_label.outline_size = 10
	_name_label.outline_modulate = Color(0.04, 0.05, 0.1, 0.95)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.position = Vector3(0, 3.25, 0)
	add_child(_name_label)

	apply_character(character_id)
	_target_pos = global_position
	reset_player(global_position)


func apply_character(char_id: String) -> void:
	character_id = char_id if GameData3D.CHARACTERS.has(char_id) else "bumblebee"
	var cfg := GameData3D.get_char(character_id)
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

	if _name_label != null:
		_name_label.modulate = Color(str(cfg["accent"]))

	if _robot_rig != null:
		_robot_rig.queue_free()
	if _vehicle_rig != null:
		_vehicle_rig.queue_free()

	if _visual_root != null:
		_robot_rig = ModelFactory3D.build_autobot_robot(character_id)
		_vehicle_rig = ModelFactory3D.build_autobot_vehicle(character_id)
		_visual_root.add_child(_robot_rig)
		_visual_root.add_child(_vehicle_rig)
		_update_form_visual()


func _update_form_visual() -> void:
	if _robot_rig != null:
		_robot_rig.visible = not is_vehicle
	if _vehicle_rig != null:
		_vehicle_rig.visible = is_vehicle
	if _aim_laser != null:
		_aim_laser.visible = active and not is_vehicle and not is_downed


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
		_name_label.text = "%s (%.0fs)" % [display_name, ceilf(respawn_timer)] if respawn_timer > 0.0 else "%s [DEVRE DIŞI]" % display_name
	else:
		_name_label.text = "Lv.%d %s" % [cosmetic_level, display_name]


func set_vehicle_mode(vehicle: bool, emit_fx: bool = false) -> void:
	if is_vehicle == vehicle:
		return
	is_vehicle = vehicle
	_morph_scale = 0.45
	_update_form_visual()
	if emit_fx:
		FX3D.spawn_burst(get_parent(), global_position + Vector3(0, 1.1, 0), Color(special_color_hex), 2.4, 0.35)
		transformed.emit(is_vehicle)
	form_changed.emit(is_vehicle, character_id)


func reset_player(spawn_pos: Vector3 = Vector3.ZERO) -> void:
	health = max_health
	is_downed = false
	is_vehicle = false
	respawn_timer = 0.0
	energon_count = 0
	global_position = Vector3(spawn_pos.x, 0.0, spawn_pos.z)
	_target_pos = global_position
	velocity = Vector3.ZERO
	is_dashing = false
	_dash_timer = 0.0
	_dash_cd_timer = 0.0
	_special_cd_timer = 0.0
	_shoot_timer = 0.0
	_invuln_timer = 0.5
	_transform_cd = 0.0
	_ram_cooldowns.clear()
	_update_form_visual()
	if _visual_root != null:
		_visual_root.visible = true
	collision_layer = 1 << 1
	_refresh_label()
	health_changed.emit(health, max_health)
	dash_changed.emit(1.0)
	special_changed.emit(1.0)
	form_changed.emit(is_vehicle, character_id)


func revive(hp_amount: int = 100, spawn_pos: Variant = null) -> void:
	if spawn_pos is Vector3:
		global_position = Vector3(spawn_pos.x, 0.0, spawn_pos.z)
		_target_pos = global_position
	is_downed = false
	respawn_timer = 0.0
	health = clampi(hp_amount, 1, max_health)
	_invuln_timer = 1.6
	collision_layer = 1 << 1
	if _visual_root != null:
		_visual_root.visible = true
	_update_form_visual()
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


func get_dash_ratio() -> float:
	return clampf(1.0 - _dash_cd_timer / dash_cooldown, 0.0, 1.0)


func get_special_ratio() -> float:
	return clampf(1.0 - _special_cd_timer / special_cooldown, 0.0, 1.0)


func get_speed_boost_ratio() -> float:
	if is_downed or not active:
		return 0.0
	if is_dashing:
		return 1.0
	if is_vehicle:
		return clampf((velocity.length() - 6.0) / maxf(1.0, vehicle_speed - 6.0), 0.0, 1.0)
	return 0.0


func apply_network_state(pos: Vector3, yaw: float, hp: int, downed: bool, dash_ratio: float, dashing: bool, new_name: String, char_id: String, vehicle: bool, r_timer: float = 0.0, lv: int = 1) -> void:
	_target_pos = pos
	aim_dir = Vector3(sin(yaw), 0.0, cos(yaw))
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


func _physics_process(delta: float) -> void:
	for k in _ram_cooldowns.keys():
		_ram_cooldowns[k] = float(_ram_cooldowns[k]) - delta
		if float(_ram_cooldowns[k]) <= 0.0:
			_ram_cooldowns.erase(k)

	if _morph_scale < 1.0:
		_morph_scale = minf(1.0, _morph_scale + delta * 3.8)
		if _visual_root != null:
			_visual_root.scale = Vector3(_morph_scale, _morph_scale, _morph_scale)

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

	if is_downed:
		velocity = Vector3.ZERO
		collision_layer = 0
		if _visual_root != null:
			_visual_root.visible = false
		if is_server_sim and respawn_timer > 0.0:
			respawn_timer = maxf(0.0, respawn_timer - delta)
			if respawn_timer <= 0.0:
				var rpos := Vector3(-12.0 if peer_id == 1 else 12.0, 0.0, 0.0) if pvp_mode else Vector3.ZERO
				revive(max_health if pvp_mode else int(max_health * 0.7), rpos)
		_refresh_label()
		return

	collision_layer = 1 << 1
	_refresh_label()

	if _visual_root != null:
		if _invuln_timer > 0.0:
			_visual_root.visible = (int(_invuln_timer * 18.0) % 2 == 0)
		else:
			_visual_root.visible = true

	if not is_local:
		global_position = global_position.lerp(_target_pos, clampf(18.0 * delta, 0.0, 1.0))
		if _visual_root != null and aim_dir.length_squared() > 0.001:
			_visual_root.rotation.y = atan2(aim_dir.x, aim_dir.z)
		_update_form_visual()
		return

	if not active or input_blocked:
		velocity = Vector3.ZERO
		return

	if Input.is_action_just_pressed("transform") and _transform_cd <= 0.0:
		_transform_cd = 0.28
		set_vehicle_mode(not is_vehicle, true)

	var in2 := Input.get_vector("left", "right", "up", "down")
	var move_dir := Vector3(in2.x, 0.0, in2.y)

	# 3D Mouse Raycast Aiming onto Arena Plane (y = 0)
	if is_vehicle:
		if move_dir.length_squared() > 0.01:
			var target_yaw := atan2(move_dir.x, move_dir.z)
			var cur_yaw := atan2(aim_dir.x, aim_dir.z)
			var ny := lerp_angle(cur_yaw, target_yaw, clampf(10.0 * delta, 0.0, 1.0))
			aim_dir = Vector3(sin(ny), 0.0, cos(ny))
	else:
		var aimed := false
		if camera_ref != null and is_instance_valid(camera_ref):
			var mpos := get_viewport().get_mouse_position()
			var ro := camera_ref.project_ray_origin(mpos)
			var rd := camera_ref.project_ray_normal(mpos)
			if absf(rd.y) > 0.001:
				var t_hit := (1.0 - ro.y) / rd.y
				if t_hit > 0.0:
					var hit_pt := ro + rd * t_hit
					var to_hit := Vector3(hit_pt.x - global_position.x, 0.0, hit_pt.z - global_position.z)
					if to_hit.length_squared() > 0.15:
						aim_dir = to_hit.normalized()
						aimed = true
		if not aimed and move_dir.length_squared() > 0.01:
			aim_dir = move_dir.normalized()

	if _visual_root != null and aim_dir.length_squared() > 0.001:
		_visual_root.rotation.y = atan2(aim_dir.x, aim_dir.z)
	_update_form_visual()

	if Input.is_action_just_pressed("dash") and _dash_cd_timer <= 0.0 and _dash_timer <= 0.0:
		_dash_dir = move_dir.normalized() if move_dir.length_squared() > 0.01 else aim_dir
		_dash_timer = dash_duration
		_dash_cd_timer = dash_cooldown
		_invuln_timer = maxf(_invuln_timer, dash_duration + 0.08)
		is_dashing = true
		FX3D.spawn_burst(get_parent(), global_position + Vector3(0, 1.0, 0), Color(special_color_hex), 2.2, 0.30)
		if is_server_sim and character_id == "optimus":
			_trigger_optimus_shockwave()
		dash_changed.emit(0.0)
		dashed.emit()

	var base_spd := vehicle_speed if is_vehicle else robot_speed
	if _dash_timer > 0.0:
		_dash_timer -= delta
		is_dashing = _dash_timer > 0.0
		velocity = _dash_dir * (dash_speed * (1.18 if is_vehicle else 1.0))
	else:
		is_dashing = false
		var target_vel := move_dir * base_spd
		var accel := 0.02 if is_vehicle else 0.0008
		velocity = velocity.lerp(target_vel, 1.0 - pow(accel, delta))

	velocity.y = 0.0
	move_and_slide()
	global_position.y = 0.0

	# Vehicle / Dash ramming in 3D
	if is_server_sim and (is_vehicle or is_dashing) and velocity.length() > 7.0:
		for i in range(get_slide_collision_count()):
			var col := get_slide_collision(i)
			var collider := col.get_collider() as Node3D
			if collider == null:
				continue
			var cid := collider.get_instance_id()
			if _ram_cooldowns.has(cid):
				continue
			if collider.has_method("take_damage"):
				_ram_cooldowns[cid] = 0.28
				var push_dir := (collider.global_position - global_position)
				push_dir.y = 0.0
				collider.take_damage(ram_damage, push_dir.normalized() * 14.0, peer_id)
				FX3D.spawn_burst(get_parent(), collider.global_position + Vector3(0, 1.0, 0), Color(special_color_hex), 1.8, 0.28)
				rammed.emit(collider.global_position)
			elif pvp_mode and collider.has_method("take_player_damage") and collider != self:
				_ram_cooldowns[cid] = 0.45
				collider.take_player_damage(int(ram_damage * 0.8), peer_id)
				rammed.emit(collider.global_position)

	# LEFT CLICK (shoot) = Continuous Basic Fire
	if not is_vehicle and Input.is_action_pressed("shoot") and _shoot_timer <= 0.0:
		_shoot_timer = shoot_cooldown
		if is_server_sim and _projectiles_parent != null:
			_fire_bolt()
		fired.emit(aim_dir, character_id)

	# RIGHT CLICK (special / Q) = Character-specific Special Bomb
	if not is_vehicle and Input.is_action_pressed("special") and _special_cd_timer <= 0.0:
		_special_cd_timer = special_cooldown
		special_changed.emit(0.0)
		if is_server_sim and _projectiles_parent != null:
			fire_special_bomb()
		special_used.emit(aim_dir, character_id, special_kind)


func _trigger_optimus_shockwave() -> void:
	FX3D.spawn_burst(get_parent(), global_position + Vector3(0, 1.0, 0), Color("#38bdf8"), 5.2, 0.38)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e is Node3D and global_position.distance_to(e.global_position) < 5.2:
			var push := (e.global_position - global_position)
			push.y = 0.0
			if e.has_method("take_damage"):
				e.take_damage(26, push.normalized() * 14.0, peer_id)
	if pvp_mode:
		for p in get_tree().get_nodes_in_group("player"):
			if p is Node3D and p != self and global_position.distance_to(p.global_position) < 4.8:
				if p.has_method("take_player_damage"):
					p.take_player_damage(22, peer_id)


func _fire_bolt() -> void:
	var bolt := Projectile3D.new()
	if next_proj_id_cb.is_valid():
		bolt.proj_id = int(next_proj_id_cb.call())
	bolt.owner_peer_id = peer_id
	bolt.is_pvp = pvp_mode
	bolt.is_player = true
	bolt.direction = aim_dir.normalized()
	bolt.speed = bolt_speed
	bolt.damage = bolt_damage
	bolt.bolt_style = bolt_style
	bolt.piercing = bolt_piercing
	bolt.global_position = global_position + Vector3(0, 1.25, 0) + aim_dir.normalized() * 1.4
	_projectiles_parent.add_child(bolt)


func fire_special_bomb() -> void:
	if _projectiles_parent == null:
		return
	var angles: Array[float] = [0.0]
	var spd := 21.0
	var life := 0.85
	if special_kind == "cluster":
		angles = [-0.24, 0.0, 0.24]
		spd = 23.0
		life = 0.78
	elif special_kind == "ion_nova":
		spd = 19.0
		life = 0.95
	elif special_kind == "sonic":
		spd = 22.0
		life = 0.72

	for ang in angles:
		var bomb := Projectile3D.new()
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
		bomb.direction = aim_dir.normalized().rotated(Vector3.UP, ang)
		bomb.speed = spd
		bomb.damage = special_damage
		bomb.lifetime = life
		bomb.global_position = global_position + Vector3(0, 1.25, 0) + bomb.direction * 1.5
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
		FX3D.spawn_burst(get_parent(), global_position + Vector3(0, 1.2, 0), Color("#facc15"), 3.2, 0.5)
		died.emit(attacker_peer_id)
