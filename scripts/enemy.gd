class_name EnemyDrone
extends CharacterBody2D

signal defeated(enemy_type: String, pos: Vector2, boss_id: String, boss_tier: int, killer_peer_id: int)
signal shot_fired(dir: Vector2, pos: Vector2)
signal boss_transformed(is_alt: bool, pos: Vector2, boss_id: String)
signal summon_minion(pos: Vector2)

var enemy_id := 0
var enemy_type := "scout" # "scout", "rammer", or "boss"
var boss_id := "megatron" # "barricade", "starscream", "soundwave", "shockwave", "megatron"
var boss_tier := 1
var max_hp := 56
var hp := 56
var speed := 135.0
var contact_damage := 15
var player_ref: Node2D
var players_dict: Dictionary = {}
var projectiles_parent: Node
var is_remote_visual := false
var next_proj_id_cb: Callable

var is_alt_mode := false
var alt_angle := 0.0
var last_attacker_peer_id := 1

var _sprite: Sprite2D
var _tex_robot: Texture2D
var _tex_alt: Texture2D
var _flash_timer := 0.0
var _slow_timer := 0.0
var _slow_factor := 1.0
var _shoot_timer := 1.4
var _boss_pattern_timer := 3.2
var _boss_alt_timer := 0.0
var _boss_alt_dir := Vector2.RIGHT
var _boss_sweep_shots := 0
var _boss_sweep_timer := 0.0
var _boss_sweep_base_ang := 0.0
var _boss_spiral_angle := 0.0
var _boss_strafe_drop_timer := 0.0
var _boss_pattern_idx := 0
var _knockback := Vector2.ZERO
var _orbit_sign := 1.0
var _spin := 0.0
var _target_pos := Vector2.ZERO


func _ready() -> void:
	add_to_group("enemies")
	collision_layer = 0 if is_remote_visual else (1 << 2)
	collision_mask = 0 if is_remote_visual else ((1 << 0) | (1 << 1) | (1 << 2))

	_orbit_sign = 1.0 if randf() > 0.5 else -1.0
	_shoot_timer = randf_range(0.9, 1.8)
	_boss_pattern_timer = 2.6
	_target_pos = global_position

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 44.0 if enemy_type == "boss" else 20.0
	shape.shape = circle
	add_child(shape)

	_sprite = Sprite2D.new()
	if enemy_type == "boss":
		var bcfg := GameData.get_boss(boss_id)
		_tex_robot = load(str(bcfg["robot_tex"]))
		_tex_alt = load(str(bcfg["alt_tex"]))
		_sprite.texture = _tex_robot
		_sprite.scale = Vector2(0.86, 0.86) if boss_id == "megatron" else Vector2(0.78, 0.78)
	elif enemy_type == "rammer":
		_sprite.texture = load("res://assets/drone_rammer.svg")
		_sprite.scale = Vector2(0.56, 0.56)
	else:
		_sprite.texture = load("res://assets/drone_scout.svg")
		_sprite.scale = Vector2(0.62, 0.62)
	add_child(_sprite)

	z_index = 11 if enemy_type == "boss" else 9


func _set_boss_alt_mode(alt: bool) -> void:
	if is_alt_mode == alt or enemy_type != "boss":
		return
	is_alt_mode = alt
	if _sprite != null:
		if is_alt_mode:
			_sprite.texture = _tex_alt
			_sprite.flip_h = false
			_sprite.scale = Vector2(0.92, 0.92) if boss_id == "megatron" else Vector2(0.84, 0.84)
		else:
			_sprite.texture = _tex_robot
			_sprite.rotation = 0.0
			_sprite.scale = Vector2(0.86, 0.86) if boss_id == "megatron" else Vector2(0.78, 0.78)
	if not is_remote_visual:
		var bcol := Color(str(GameData.get_boss(boss_id)["color"]))
		SparkBurst.spawn(get_parent(), global_position, bcol, 20, 230.0, 7.0, 0.42)
		boss_transformed.emit(is_alt_mode, global_position, boss_id)


func apply_slow(duration: float, factor: float = 0.45) -> void:
	_slow_timer = maxf(_slow_timer, duration)
	_slow_factor = minf(_slow_factor, factor)


func apply_remote_state(pos: Vector2, new_hp: int, flip_h: bool, alt_mode: bool = false, alt_ang: float = 0.0) -> void:
	_target_pos = pos
	hp = new_hp
	alt_angle = alt_ang
	if enemy_type == "boss" and alt_mode != is_alt_mode:
		_set_boss_alt_mode(alt_mode)
	if _sprite != null:
		if enemy_type == "boss" and is_alt_mode:
			_sprite.rotation = alt_angle
			_sprite.flip_h = false
		else:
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

	if _slow_timer > 0.0:
		_slow_timer = maxf(0.0, _slow_timer - delta)
		if _slow_timer <= 0.0:
			_slow_factor = 1.0

	var base_mod := Color("#a78bfa") if _slow_timer > 0.0 else Color.WHITE
	if enemy_type == "boss" and hp < int(max_hp * 0.5) and _slow_timer <= 0.0:
		# Enraged subtle glow tint
		base_mod = Color(1.18, 0.92, 1.18)

	if _flash_timer > 0.0:
		_flash_timer -= delta
		_sprite.modulate = Color(2.5, 2.5, 2.5) if _flash_timer > 0.0 else base_mod
	else:
		_sprite.modulate = base_mod

	var target := _get_nearest_target()
	if target == null:
		return

	var to_player: Vector2 = target.global_position - global_position
	var dist := to_player.length()
	var dir := to_player / maxf(dist, 0.001)
	var eff_speed := speed * _slow_factor

	if enemy_type == "boss":
		_boss_ai(delta, dist, dir, eff_speed)
	elif enemy_type == "rammer":
		_spin += delta * 6.5
		_sprite.rotation = _spin
		velocity = dir * eff_speed + _knockback
	else:
		var desired := Vector2.ZERO
		if dist > 260.0:
			desired = dir * eff_speed
		elif dist < 170.0:
			desired = -dir * eff_speed * 0.75
		else:
			desired = dir.rotated(PI * 0.5 * _orbit_sign) * eff_speed * 0.85
		velocity = desired + _knockback
		_sprite.flip_h = dir.x < 0.0

		_shoot_timer -= delta
		if _shoot_timer <= 0.25 and _flash_timer <= 0.0:
			_sprite.modulate = Color(1.4, 0.85, 0.95)
		if _shoot_timer <= 0.0 and projectiles_parent != null:
			_shoot_timer = randf_range(1.6, 2.4)
			_spawn_enemy_bolt(dir, 330.0, 14)
			if _flash_timer <= 0.0:
				_sprite.modulate = base_mod

	_knockback = _knockback.lerp(Vector2.ZERO, (14.0 if enemy_type == "boss" else 10.0) * delta)
	move_and_slide()

	for i in range(get_slide_collision_count()):
		var col := get_slide_collision(i)
		var collider := col.get_collider()
		if collider != null and collider.has_method("take_player_damage"):
			var dmg := int(contact_damage * 1.35) if (enemy_type == "boss" and is_alt_mode) else contact_damage
			collider.take_player_damage(dmg, 0)
			_knockback = -dir * (100.0 if enemy_type == "boss" else 220.0)


func _boss_ai(delta: float, dist: float, dir: Vector2, eff_speed: float) -> void:
	var enraged := hp < int(max_hp * 0.5)
	var rate_mult := 1.32 if enraged else 1.0
	var tier_mult := 1.0 + float(maxi(0, boss_tier - 1)) * 0.14

	# Active sweeping beam/volley (Shockwave / Megatron)
	if _boss_sweep_shots > 0:
		_boss_sweep_timer -= delta
		if _boss_sweep_timer <= 0.0 and projectiles_parent != null:
			_boss_sweep_timer = 0.085
			var progress := float(_boss_sweep_shots) / 9.0
			var ang := _boss_sweep_base_ang + lerpf(-0.75, 0.75, progress)
			_spawn_enemy_bolt(Vector2.from_angle(ang), 420.0 * tier_mult, 16, "boss_heavy")
			_boss_sweep_shots -= 1

	# Active Alt-Mode phase (Vehicle / Jet / Tank / Recon Drone!)
	if _boss_alt_timer > 0.0:
		_boss_alt_timer -= delta
		if not is_alt_mode:
			_set_boss_alt_mode(true)

		match boss_id:
			"barricade":
				# Police Interceptor high-speed drift ram + side spikes!
				alt_angle = lerp_angle(alt_angle, dir.angle(), clampf(2.4 * delta, 0.0, 1.0))
				_boss_alt_dir = Vector2.from_angle(alt_angle)
				velocity = _boss_alt_dir * (eff_speed * 2.95) + _knockback
				_boss_strafe_drop_timer -= delta
				if _boss_strafe_drop_timer <= 0.0 and projectiles_parent != null:
					_boss_strafe_drop_timer = 0.28 / rate_mult
					_spawn_enemy_bolt(_boss_alt_dir.rotated(PI * 0.5), 240.0, 14)
					_spawn_enemy_bolt(_boss_alt_dir.rotated(-PI * 0.5), 240.0, 14)
			"starscream":
				# Fighter Jet supersonic strafing run dropping plasma barrage!
				velocity = _boss_alt_dir * (eff_speed * 3.35) + _knockback
				alt_angle = _boss_alt_dir.angle()
				_boss_strafe_drop_timer -= delta
				if _boss_strafe_drop_timer <= 0.0 and projectiles_parent != null:
					_boss_strafe_drop_timer = 0.19 / rate_mult
					_spawn_enemy_bolt(dir, 370.0, 15, "boss_heavy")
					_spawn_enemy_bolt(_boss_alt_dir.rotated(PI * 0.65), 260.0, 13)
					_spawn_enemy_bolt(_boss_alt_dir.rotated(-PI * 0.65), 260.0, 13)
			"soundwave":
				# Stealth Sonic Recon Drone orbiting & pulsing expanding sonic rings!
				var orbit_dir := dir.rotated(PI * 0.5 * _orbit_sign)
				velocity = orbit_dir * (eff_speed * 1.95) + _knockback
				alt_angle = dir.angle()
				_boss_strafe_drop_timer -= delta
				if _boss_strafe_drop_timer <= 0.0 and projectiles_parent != null:
					_boss_strafe_drop_timer = 0.72 / rate_mult
					var cnt := 12 if enraged else 9
					for i in range(cnt):
						_spawn_enemy_bolt(Vector2.from_angle(i * TAU / float(cnt) + _boss_spiral_angle), 280.0, 14)
					_boss_spiral_angle += 0.28
			"shockwave":
				# Laser Tank: locks turret on player & fires sweeping laser cannon fan!
				velocity = dir * (eff_speed * 0.55) + _knockback
				alt_angle = lerp_angle(alt_angle, dir.angle(), clampf(6.0 * delta, 0.0, 1.0))
			"megatron":
				# Fusion Battle Tank: armored blitz charge firing twin fusion shells!
				alt_angle = lerp_angle(alt_angle, dir.angle(), clampf(3.0 * delta, 0.0, 1.0))
				_boss_alt_dir = Vector2.from_angle(alt_angle)
				velocity = _boss_alt_dir * (eff_speed * 2.55) + _knockback
				_boss_strafe_drop_timer -= delta
				if _boss_strafe_drop_timer <= 0.0 and projectiles_parent != null:
					_boss_strafe_drop_timer = 0.34 / rate_mult
					_spawn_enemy_bolt(_boss_alt_dir.rotated(-0.14), 410.0 * tier_mult, 18, "boss_heavy")
					_spawn_enemy_bolt(_boss_alt_dir.rotated(0.14), 410.0 * tier_mult, 18, "boss_heavy")

		if _sprite != null:
			_sprite.rotation = alt_angle
			_sprite.flip_h = false

		if _boss_alt_timer <= 0.0:
			_set_boss_alt_mode(false)
		return

	# Robot Mode movement
	_sprite.flip_h = dir.x < 0.0
	var desired := dir * eff_speed if dist > 260.0 else dir.rotated(PI * 0.5 * _orbit_sign) * eff_speed * 0.95
	velocity = desired + _knockback

	# Primary Robot Mode volley (different per boss!)
	_shoot_timer -= delta * rate_mult
	if _shoot_timer <= 0.0 and projectiles_parent != null:
		match boss_id:
			"barricade":
				_shoot_timer = 1.45
				for ang in [-0.30, -0.15, 0.0, 0.15, 0.30]:
					_spawn_enemy_bolt(dir.rotated(ang), 350.0, 14)
			"starscream":
				_shoot_timer = 1.15
				# Twin Null-Ray fast sniper bursts
				for ang in [-0.08, 0.08]:
					_spawn_enemy_bolt(dir.rotated(ang), 450.0, 16, "boss_heavy")
			"soundwave":
				_shoot_timer = 1.35
				for ang in [-0.24, 0.0, 0.24]:
					_spawn_enemy_bolt(dir.rotated(ang), 360.0, 15)
			"shockwave":
				_shoot_timer = 1.25
				for ang in [-0.18, 0.0, 0.18]:
					_spawn_enemy_bolt(dir.rotated(ang), 430.0, 17, "boss_heavy")
			"megatron":
				_shoot_timer = 1.20
				var fan := [-0.32, -0.16, 0.0, 0.16, 0.32] if enraged or boss_tier >= 2 else [-0.24, 0.0, 0.24]
				for ang in fan:
					_spawn_enemy_bolt(dir.rotated(ang), 390.0 * tier_mult, 18, "boss_heavy")

	# Boss Special Pattern Cycle (Alt-mode transforms, summons, spirals, sweeps, teleports!)
	_boss_pattern_timer -= delta * rate_mult
	if _boss_pattern_timer <= 0.0 and projectiles_parent != null:
		_boss_pattern_idx = (_boss_pattern_idx + 1) % 3
		match boss_id:
			"barricade":
				_boss_pattern_timer = 3.6
				if _boss_pattern_idx == 0:
					# Transform to Police Interceptor & ram charge!
					_boss_alt_dir = dir
					alt_angle = dir.angle()
					_boss_alt_timer = 1.55
					_boss_strafe_drop_timer = 0.15
				elif _boss_pattern_idx == 1:
					# 8-way radial burst
					for i in range(8):
						_spawn_enemy_bolt(Vector2.from_angle(i * TAU / 8.0), 290.0, 14)
				else:
					# Double-tap fast dash lunge
					_boss_alt_dir = dir
					alt_angle = dir.angle()
					_boss_alt_timer = 1.0
					_boss_strafe_drop_timer = 0.22

			"starscream":
				_boss_pattern_timer = 3.4
				if _boss_pattern_idx == 0 or _boss_pattern_idx == 2:
					# Transform to Fighter Jet & supersonic strafe across player!
					_boss_alt_dir = dir
					alt_angle = dir.angle()
					_boss_alt_timer = 1.35
					_boss_strafe_drop_timer = 0.12
				else:
					# 10-way missile fan
					for i in range(10):
						_spawn_enemy_bolt(Vector2.from_angle(i * TAU / 10.0), 320.0, 15)

			"soundwave":
				_boss_pattern_timer = 3.8
				if _boss_pattern_idx == 0:
					# Transform to Stealth Sonic Recon Drone & emit sonic rings!
					alt_angle = dir.angle()
					_boss_alt_timer = 2.2
					_boss_strafe_drop_timer = 0.15
				elif _boss_pattern_idx == 1:
					# Summon mini Decepticon drones (Laserbeak / Rumble scouts)
					var count := 2 if enraged else 1
					for k in range(count):
						var offset := Vector2.from_angle(randf() * TAU) * 75.0
						summon_minion.emit(global_position + offset)
					SparkBurst.spawn(get_parent(), global_position, Color("#38bdf8"), 18, 200.0, 6.0, 0.4)
				else:
					# Expanding 12-way acoustic ring
					for i in range(12):
						_spawn_enemy_bolt(Vector2.from_angle(i * TAU / 12.0), 270.0, 14)

			"shockwave":
				_boss_pattern_timer = 3.5
				if _boss_pattern_idx == 0:
					# Transform to Laser Tank & sweeping laser beam fan!
					alt_angle = dir.angle()
					_boss_alt_timer = 1.9
					_boss_sweep_base_ang = dir.angle()
					_boss_sweep_shots = 9 if enraged else 7
					_boss_sweep_timer = 0.25
				elif _boss_pattern_idx == 1:
					# Phase-blink teleport around player & fire spiral!
					SparkBurst.spawn(get_parent(), global_position, Color("#e879f9"), 22, 240.0, 7.0, 0.4)
					var blink_ang := randf() * TAU
					var target_pos := (global_position + dir * dist) + Vector2.from_angle(blink_ang) * 340.0
					global_position = target_pos.clamp(Vector2(-1040, -620), Vector2(1040, 620))
					SparkBurst.spawn(get_parent(), global_position, Color("#e879f9"), 22, 240.0, 7.0, 0.4)
					for i in range(10):
						_spawn_enemy_bolt(Vector2.from_angle(i * TAU / 10.0), 310.0, 16)
				else:
					# Double-ring plasma nova
					for i in range(8):
						_spawn_enemy_bolt(Vector2.from_angle(i * TAU / 8.0), 340.0, 16, "boss_heavy")
						_spawn_enemy_bolt(Vector2.from_angle(i * TAU / 8.0 + 0.39), 240.0, 14)

			"megatron":
				_boss_pattern_timer = 3.2
				if _boss_pattern_idx == 0:
					# Transform to Cybertronian Fusion Tank & armored blitz!
					_boss_alt_dir = dir
					alt_angle = dir.angle()
					_boss_alt_timer = 2.0
					_boss_strafe_drop_timer = 0.18
				elif _boss_pattern_idx == 1:
					# Sweeping Fusion Cannon barrage + radial shockwave
					_boss_sweep_base_ang = dir.angle()
					_boss_sweep_shots = 9 + mini(boss_tier * 2, 6)
					_boss_sweep_timer = 0.08
					for i in range(10):
						_spawn_enemy_bolt(Vector2.from_angle(i * TAU / 10.0), 280.0 * tier_mult, 16)
					SparkBurst.spawn(get_parent(), global_position, Color("#c084fc"), 24, 260.0, 8.0, 0.45)
				else:
					# Double-spiral Dark Energon storm!
					var arms := 12 + mini(boss_tier * 2, 8)
					for i in range(arms):
						var a := i * TAU / float(arms) + _boss_spiral_angle
						_spawn_enemy_bolt(Vector2.from_angle(a), 320.0 * tier_mult, 17, "boss_heavy")
					_boss_spiral_angle += 0.42
					if enraged or boss_tier >= 2:
						summon_minion.emit(global_position + Vector2(85, 0))


func _spawn_enemy_bolt(dir: Vector2, bolt_speed: float, dmg: int, style: String = "enemy") -> void:
	var bolt := Projectile.new()
	if next_proj_id_cb.is_valid():
		bolt.proj_id = int(next_proj_id_cb.call())
	bolt.is_player = false
	bolt.bolt_style = style
	bolt.direction = dir
	bolt.speed = bolt_speed
	bolt.damage = dmg
	bolt.lifetime = 3.2 if enemy_type == "boss" else 2.8
	bolt.global_position = global_position + dir * (40.0 if enemy_type == "boss" else 24.0)
	projectiles_parent.add_child(bolt)
	shot_fired.emit(dir, bolt.global_position)


func take_damage(amount: int, impulse: Vector2 = Vector2.ZERO, attacker_peer_id: int = 1) -> void:
	if is_remote_visual:
		return
	if attacker_peer_id > 0:
		last_attacker_peer_id = attacker_peer_id
	var final_dmg := int(ceil(float(amount) * 0.8)) if (enemy_type == "boss" and is_alt_mode) else amount
	hp -= final_dmg
	_flash_timer = 0.08
	_knockback += impulse * (0.20 if enemy_type == "boss" else 1.0)
	if hp <= 0:
		var boom_col := Color(str(GameData.get_boss(boss_id)["color"])) if enemy_type == "boss" else (Color("#ff3b5c") if enemy_type == "rammer" else Color("#a855f7"))
		SparkBurst.spawn(get_parent(), global_position, boom_col, 42 if enemy_type == "boss" else 16, 300.0 if enemy_type == "boss" else 210.0, 8.5 if enemy_type == "boss" else 6.0, 0.65 if enemy_type == "boss" else 0.42)
		defeated.emit(enemy_type, global_position, boss_id, boss_tier, last_attacker_peer_id)
		queue_free()
