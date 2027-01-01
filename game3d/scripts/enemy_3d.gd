class_name Enemy3D
extends CharacterBody3D

signal defeated(enemy_type: String, pos: Vector3, boss_id: String, boss_tier: int, killer_peer_id: int)
signal shot_fired(dir: Vector3, pos: Vector3)
signal boss_transformed(is_alt: bool, pos: Vector3, boss_id: String)
signal summon_minion(pos: Vector3)

var enemy_id := 0
var enemy_type := "scout"
var boss_id := "megatron"
var boss_tier := 1
var max_hp := 56
var hp := 56
var speed := 5.8
var contact_damage := 15
var players_dict: Dictionary = {}
var projectiles_parent: Node
var is_remote_visual := false
var next_proj_id_cb: Callable

var is_alt_mode := false
var yaw := 0.0
var last_attacker_peer_id := 1

var _visual_root: Node3D
var _robot_rig: Node3D
var _alt_rig: Node3D
var _anim_player: AnimationPlayer
var _cur_anim := ""
var _shoot_anim_timer := 0.0
var _slow_timer := 0.0
var _slow_factor := 1.0
var _shoot_timer := 1.4
var _boss_pattern_timer := 2.8
var _boss_alt_timer := 0.0
var _boss_alt_dir := Vector3.FORWARD
var _boss_sweep_shots := 0
var _boss_sweep_timer := 0.0
var _boss_sweep_base_ang := 0.0
var _boss_spiral_angle := 0.0
var _boss_strafe_drop_timer := 0.0
var _boss_pattern_idx := 0
var _knockback := Vector3.ZERO
var _orbit_sign := 1.0
var _target_pos := Vector3.ZERO


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 0 if is_remote_visual else (1 << 2)
	collision_mask = 0 if is_remote_visual else ((1 << 0) | (1 << 1) | (1 << 2))
	_orbit_sign = 1.0 if randf() > 0.5 else -1.0
	_shoot_timer = randf_range(0.9, 1.8)
	_target_pos = global_position

	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 1.85 if enemy_type == "boss" else 0.9
	cap.height = 3.4 if enemy_type == "boss" else 2.0
	cs.shape = cap
	cs.position = Vector3(0, cap.height * 0.5, 0)
	add_child(cs)

	_visual_root = Node3D.new()
	add_child(_visual_root)

	if enemy_type == "boss":
		_robot_rig = ModelFactory3D.build_boss_robot(boss_id)
		_alt_rig = ModelFactory3D.build_boss_alt(boss_id)
		_alt_rig.visible = false
		_visual_root.add_child(_robot_rig)
		_visual_root.add_child(_alt_rig)
		_anim_player = _robot_rig.find_child("AnimationPlayer", true, false) as AnimationPlayer
		_play_anim("Wave", 0.1, 1.0)
	else:
		_robot_rig = ModelFactory3D.build_enemy_drone(enemy_type)
		_visual_root.add_child(_robot_rig)


func _play_anim(anim_name: String, blend: float = 0.12, speed_sc: float = 1.0) -> void:
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return
	if _cur_anim == anim_name and _anim_player.is_playing():
		return
	_cur_anim = anim_name
	_anim_player.play(anim_name, blend, speed_sc)


func _set_boss_alt_mode(alt: bool) -> void:
	if is_alt_mode == alt or enemy_type != "boss":
		return
	is_alt_mode = alt
	if _robot_rig != null:
		_robot_rig.visible = not is_alt_mode
	if _alt_rig != null:
		_alt_rig.visible = is_alt_mode
	if not is_remote_visual:
		var bcol := Color(str(GameData3D.get_boss(boss_id)["color"]))
		FX3D.spawn_burst(get_parent(), global_position + Vector3(0, 1.5, 0), bcol, 3.2, 0.4)
		boss_transformed.emit(is_alt_mode, global_position, boss_id)


func apply_slow(duration: float, factor: float = 0.45) -> void:
	_slow_timer = maxf(_slow_timer, duration)
	_slow_factor = minf(_slow_factor, factor)


func apply_remote_state(pos: Vector3, new_hp: int, new_yaw: float, alt_mode: bool = false) -> void:
	_target_pos = pos
	hp = new_hp
	yaw = new_yaw
	if enemy_type == "boss" and alt_mode != is_alt_mode:
		_set_boss_alt_mode(alt_mode)
	if _visual_root != null:
		_visual_root.rotation.y = yaw


func _get_nearest_target() -> Node3D:
	var best: Node3D = null
	var best_d2 := INF
	for pid in players_dict:
		var p: Node3D = players_dict[pid]
		if p == null or not is_instance_valid(p) or p.get("is_downed"):
			continue
		var d2 := global_position.distance_squared_to(p.global_position)
		if d2 < best_d2:
			best_d2 = d2
			best = p
	return best


func _physics_process(delta: float) -> void:
	if is_remote_visual:
		global_position = global_position.lerp(_target_pos, clampf(15.0 * delta, 0.0, 1.0))
		if enemy_type == "rammer" and _visual_root != null:
			_visual_root.rotate_y(delta * 6.5)
		return

	if _slow_timer > 0.0:
		_slow_timer = maxf(0.0, _slow_timer - delta)
		if _slow_timer <= 0.0:
			_slow_factor = 1.0
	if _shoot_anim_timer > 0.0:
		_shoot_anim_timer = maxf(0.0, _shoot_anim_timer - delta)

	var target := _get_nearest_target()
	if target == null:
		return

	var to_p := Vector3(target.global_position.x - global_position.x, 0.0, target.global_position.z - global_position.z)
	var dist := to_p.length()
	var dir := to_p / maxf(dist, 0.001)
	var eff_spd := speed * _slow_factor

	if enemy_type == "boss":
		_boss_ai(delta, dist, dir, eff_spd)
	elif enemy_type == "rammer":
		if _visual_root != null:
			_visual_root.rotate_y(delta * 6.5)
		velocity = dir * eff_spd + _knockback
	else:
		var desired := Vector3.ZERO
		if dist > 11.5:
			desired = dir * eff_spd
		elif dist < 7.0:
			desired = -dir * eff_spd * 0.75
		else:
			desired = dir.rotated(Vector3.UP, PI * 0.5 * _orbit_sign) * eff_spd * 0.85
		velocity = desired + _knockback
		yaw = atan2(dir.x, dir.z)
		if _visual_root != null:
			_visual_root.rotation.y = yaw
		_shoot_timer -= delta
		if _shoot_timer <= 0.0 and projectiles_parent != null:
			_shoot_timer = randf_range(1.6, 2.4)
			_spawn_enemy_bolt(dir, 14.5, 14)

	_knockback = _knockback.lerp(Vector3.ZERO, (14.0 if enemy_type == "boss" else 10.0) * delta)
	velocity.y = 0.0
	move_and_slide()
	global_position.y = 0.0

	if enemy_type == "boss" and not is_alt_mode:
		if _shoot_anim_timer > 0.0:
			_play_anim("Punch", 0.06, 1.8)
		elif velocity.length() > 1.5:
			_play_anim("Running", 0.14, 1.05)
		else:
			_play_anim("Idle", 0.15, 1.0)

	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		var collider := col.get_collider() as Node3D
		if collider != null and collider.has_method("take_player_damage"):
			var dmg := int(contact_damage * 1.35) if (enemy_type == "boss" and is_alt_mode) else contact_damage
			collider.take_player_damage(dmg, 0)
			_knockback = -dir * (4.0 if enemy_type == "boss" else 8.5)


func _boss_ai(delta: float, dist: float, dir: Vector3, eff_spd: float) -> void:
	var enraged := hp < int(max_hp * 0.5)
	var rate_mult := 1.32 if enraged else 1.0
	var tier_mult := 1.0 + float(maxi(0, boss_tier - 1)) * 0.14

	if _boss_sweep_shots > 0:
		_boss_sweep_timer -= delta
		if _boss_sweep_timer <= 0.0 and projectiles_parent != null:
			_boss_sweep_timer = 0.085
			var ang := _boss_sweep_base_ang + lerpf(-0.75, 0.75, float(_boss_sweep_shots) / 9.0)
			_spawn_enemy_bolt(Vector3(sin(ang), 0, cos(ang)), 18.5 * tier_mult, 16, "boss_heavy")
			_boss_sweep_shots -= 1

	if _boss_alt_timer > 0.0:
		_boss_alt_timer -= delta
		if not is_alt_mode:
			_set_boss_alt_mode(true)
		match boss_id:
			"barricade":
				yaw = lerp_angle(yaw, atan2(dir.x, dir.z), clampf(2.4 * delta, 0.0, 1.0))
				_boss_alt_dir = Vector3(sin(yaw), 0, cos(yaw))
				velocity = _boss_alt_dir * (eff_spd * 2.95) + _knockback
				_boss_strafe_drop_timer -= delta
				if _boss_strafe_drop_timer <= 0.0 and projectiles_parent != null:
					_boss_strafe_drop_timer = 0.28 / rate_mult
					_spawn_enemy_bolt(_boss_alt_dir.rotated(Vector3.UP, PI * 0.5), 11.0, 14)
					_spawn_enemy_bolt(_boss_alt_dir.rotated(Vector3.UP, -PI * 0.5), 11.0, 14)
			"starscream":
				velocity = _boss_alt_dir * (eff_spd * 3.3) + _knockback
				yaw = atan2(_boss_alt_dir.x, _boss_alt_dir.z)
				_boss_strafe_drop_timer -= delta
				if _boss_strafe_drop_timer <= 0.0 and projectiles_parent != null:
					_boss_strafe_drop_timer = 0.20 / rate_mult
					_spawn_enemy_bolt(dir, 16.5, 15, "boss_heavy")
			"soundwave":
				velocity = dir.rotated(Vector3.UP, PI * 0.5 * _orbit_sign) * (eff_spd * 1.9) + _knockback
				yaw = atan2(dir.x, dir.z)
				_boss_strafe_drop_timer -= delta
				if _boss_strafe_drop_timer <= 0.0 and projectiles_parent != null:
					_boss_strafe_drop_timer = 0.72 / rate_mult
					var cnt := 12 if enraged else 9
					for i in range(cnt):
						var a := i * TAU / float(cnt) + _boss_spiral_angle
						_spawn_enemy_bolt(Vector3(sin(a), 0, cos(a)), 12.5, 14)
					_boss_spiral_angle += 0.28
			"shockwave":
				velocity = dir * (eff_spd * 0.55) + _knockback
				yaw = lerp_angle(yaw, atan2(dir.x, dir.z), clampf(6.0 * delta, 0.0, 1.0))
			"megatron":
				yaw = lerp_angle(yaw, atan2(dir.x, dir.z), clampf(3.0 * delta, 0.0, 1.0))
				_boss_alt_dir = Vector3(sin(yaw), 0, cos(yaw))
				velocity = _boss_alt_dir * (eff_spd * 2.55) + _knockback
				_boss_strafe_drop_timer -= delta
				if _boss_strafe_drop_timer <= 0.0 and projectiles_parent != null:
					_boss_strafe_drop_timer = 0.34 / rate_mult
					_spawn_enemy_bolt(_boss_alt_dir.rotated(Vector3.UP, -0.14), 18.0 * tier_mult, 18, "boss_heavy")
					_spawn_enemy_bolt(_boss_alt_dir.rotated(Vector3.UP, 0.14), 18.0 * tier_mult, 18, "boss_heavy")
		if _visual_root != null:
			_visual_root.rotation.y = yaw
		if _boss_alt_timer <= 0.0:
			_set_boss_alt_mode(false)
		return

	yaw = atan2(dir.x, dir.z)
	if _visual_root != null:
		_visual_root.rotation.y = yaw
	velocity = (dir * eff_spd if dist > 11.0 else dir.rotated(Vector3.UP, PI * 0.5 * _orbit_sign) * eff_spd * 0.95) + _knockback

	_shoot_timer -= delta * rate_mult
	if _shoot_timer <= 0.0 and projectiles_parent != null:
		_shoot_timer = 1.25
		var fan := [-0.28, -0.14, 0.0, 0.14, 0.28] if (boss_id == "megatron" or boss_id == "barricade") else [-0.18, 0.0, 0.18]
		for ang in fan:
			_spawn_enemy_bolt(dir.rotated(Vector3.UP, ang), 17.0 * tier_mult, 16, "boss_heavy")

	_boss_pattern_timer -= delta * rate_mult
	if _boss_pattern_timer <= 0.0 and projectiles_parent != null:
		_boss_pattern_idx = (_boss_pattern_idx + 1) % 3
		_boss_pattern_timer = 3.4
		if _boss_pattern_idx == 0:
			_boss_alt_dir = dir
			_boss_alt_timer = 1.85
			_boss_strafe_drop_timer = 0.15
			if boss_id == "shockwave":
				_boss_sweep_base_ang = atan2(dir.x, dir.z)
				_boss_sweep_shots = 9 if enraged else 7
				_boss_sweep_timer = 0.2
		elif _boss_pattern_idx == 1:
			if boss_id == "soundwave":
				summon_minion.emit(global_position + Vector3(3.0, 0, 0))
			elif boss_id == "shockwave":
				FX3D.spawn_burst(get_parent(), global_position + Vector3(0, 1.5, 0), Color("#e879f9"), 3.2, 0.4)
				var blink_a := randf() * TAU
				global_position = Vector3(clampf(global_position.x + cos(blink_a) * 14.0, -32.0, 32.0), 0.0, clampf(global_position.z + sin(blink_a) * 14.0, -20.0, 20.0))
				FX3D.spawn_burst(get_parent(), global_position + Vector3(0, 1.5, 0), Color("#e879f9"), 3.2, 0.4)
			elif boss_id == "megatron":
				_boss_sweep_base_ang = atan2(dir.x, dir.z)
				_boss_sweep_shots = 9 + mini(boss_tier * 2, 6)
				_boss_sweep_timer = 0.08
			for i in range(10):
				var a := i * TAU / 10.0
				_spawn_enemy_bolt(Vector3(sin(a), 0, cos(a)), 13.5 * tier_mult, 15)
		else:
			var arms := 12 if boss_id == "megatron" else 9
			for i in range(arms):
				var a := i * TAU / float(arms) + _boss_spiral_angle
				_spawn_enemy_bolt(Vector3(sin(a), 0, cos(a)), 14.5 * tier_mult, 16, "boss_heavy")
			_boss_spiral_angle += 0.42


func _spawn_enemy_bolt(dir: Vector3, bolt_speed: float, dmg: int, style: String = "enemy") -> void:
	var bolt := Projectile3D.new()
	if next_proj_id_cb.is_valid():
		bolt.proj_id = int(next_proj_id_cb.call())
	bolt.is_player = false
	bolt.bolt_style = style
	bolt.direction = dir.normalized()
	bolt.speed = bolt_speed
	bolt.damage = dmg
	bolt.lifetime = 3.2 if enemy_type == "boss" else 2.8
	bolt.position = global_position + Vector3(0, 1.4, 0) + dir.normalized() * (2.2 if enemy_type == "boss" else 1.2)
	projectiles_parent.add_child(bolt)
	if enemy_type == "boss" and not is_alt_mode:
		_shoot_anim_timer = 0.28
		_cur_anim = ""
		_play_anim("Punch", 0.05, 1.8)
	shot_fired.emit(dir, bolt.global_position)


func take_damage(amount: int, impulse: Vector3 = Vector3.ZERO, attacker_peer_id: int = 1) -> void:
	if is_remote_visual:
		return
	if attacker_peer_id > 0:
		last_attacker_peer_id = attacker_peer_id
	var final_dmg := int(ceil(float(amount) * 0.8)) if (enemy_type == "boss" and is_alt_mode) else amount
	hp -= final_dmg
	_knockback += impulse * (0.20 if enemy_type == "boss" else 1.0)
	if hp <= 0:
		var boom_col := Color(str(GameData3D.get_boss(boss_id)["color"])) if enemy_type == "boss" else Color("#ff2a55")
		FX3D.spawn_burst(get_parent(), global_position + Vector3(0, 1.4, 0), boom_col, 4.5 if enemy_type == "boss" else 2.0, 0.55)
		defeated.emit(enemy_type, global_position, boss_id, boss_tier, last_attacker_peer_id)
		queue_free()
