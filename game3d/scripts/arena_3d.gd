class_name Arena3D
extends Node3D

const ARENA_SIZE := Vector2(74.0, 48.0)

var _world_env: WorldEnvironment
var _sun: DirectionalLight3D
var _ground_mesh: MeshInstance3D
var _road_h_mesh: MeshInstance3D
var _road_v_mesh: MeshInstance3D
var _neon_ring: MeshInstance3D
var _obstacles_node: Node3D
var _decor_node: Node3D
var _current_wave := 0
var _time := 0.0


func _ready() -> void:
	_build_environment()
	_build_static_floor_and_walls()
	_obstacles_node = Node3D.new()
	_obstacles_node.name = "Obstacles3D"
	add_child(_obstacles_node)
	_decor_node = Node3D.new()
	_decor_node.name = "Decor3D"
	add_child(_decor_node)
	apply_wave_theme(1)


func _process(delta: float) -> void:
	_time += delta
	if _neon_ring != null:
		_neon_ring.rotation.y = _time * 0.9


func _build_environment() -> void:
	_world_env = WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("#070b1a")
	sky_mat.sky_horizon_color = Color("#132a4a")
	sky_mat.ground_bottom_color = Color("#050814")
	sky_mat.ground_horizon_color = Color("#132a4a")
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.10
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 1.05
	_world_env.environment = env
	add_child(_world_env)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-52, 32, 0)
	_sun.light_energy = 1.65
	_sun.shadow_enabled = true
	add_child(_sun)


func _build_static_floor_and_walls() -> void:
	# Main floor visual + collision
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1 << 0
	floor_body.collision_mask = 0
	var fcs := CollisionShape3D.new()
	var fbox := BoxShape3D.new()
	fbox.size = Vector3(ARENA_SIZE.x + 12.0, 1.0, ARENA_SIZE.y + 12.0)
	fcs.shape = fbox
	fcs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(fcs)
	add_child(floor_body)

	_ground_mesh = MeshInstance3D.new()
	var gm := PlaneMesh.new()
	gm.size = ARENA_SIZE
	_ground_mesh.mesh = gm
	add_child(_ground_mesh)

	# Galactic Trials cross-highway tracks
	_road_h_mesh = MeshInstance3D.new()
	var rhm := BoxMesh.new()
	rhm.size = Vector3(ARENA_SIZE.x, 0.06, 9.0)
	_road_h_mesh.mesh = rhm
	_road_h_mesh.position = Vector3(0, 0.02, 0)
	add_child(_road_h_mesh)

	_road_v_mesh = MeshInstance3D.new()
	var rvm := BoxMesh.new()
	rvm.size = Vector3(7.5, 0.06, ARENA_SIZE.y)
	_road_v_mesh.mesh = rvm
	_road_v_mesh.position = Vector3(0, 0.025, 0)
	add_child(_road_v_mesh)

	# Central Autobot Galactic Trials Neon Pad
	_neon_ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 4.2
	tm.outer_radius = 4.65
	_neon_ring.mesh = tm
	_neon_ring.position = Vector3(0, 0.12, 0)
	add_child(_neon_ring)

	# Perimeter walls
	var hx := ARENA_SIZE.x * 0.5
	var hz := ARENA_SIZE.y * 0.5
	var walls := [
		[Vector3(0, 1.5, -hz - 0.6), Vector3(ARENA_SIZE.x + 2.0, 3.0, 1.2)],
		[Vector3(0, 1.5, hz + 0.6), Vector3(ARENA_SIZE.x + 2.0, 3.0, 1.2)],
		[Vector3(-hx - 0.6, 1.5, 0), Vector3(1.2, 3.0, ARENA_SIZE.y)],
		[Vector3(hx + 0.6, 1.5, 0), Vector3(1.2, 3.0, ARENA_SIZE.y)],
	]
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color("#1e293b")
	wmat.metallic = 0.8
	wmat.roughness = 0.25
	wmat.emission_enabled = true
	wmat.emission = Color("#3cf2ff")
	wmat.emission_energy_multiplier = 0.8
	for w in walls:
		var b := StaticBody3D.new()
		b.position = w[0]
		b.collision_layer = 1 << 0
		b.collision_mask = 0
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = w[1]
		cs.shape = bs
		b.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = w[1]
		mi.mesh = bm
		mi.material_override = wmat
		b.add_child(mi)
		add_child(b)


func apply_wave_theme(wave_num: int) -> void:
	var w := maxi(1, wave_num)
	if w == _current_wave:
		return
	_current_wave = w
	var theme := GameData3D.get_map_theme(w)

	var sky_mat := _world_env.environment.sky.sky_material as ProceduralSkyMaterial
	if sky_mat != null:
		sky_mat.sky_top_color = theme["sky_top"]
		sky_mat.sky_horizon_color = theme["sky_horizon"]
		sky_mat.ground_horizon_color = theme["sky_horizon"]

	var gmat := StandardMaterial3D.new()
	gmat.albedo_color = theme["ground"]
	gmat.metallic = 0.45
	gmat.roughness = 0.55
	_ground_mesh.material_override = gmat

	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = theme["road"]
	rmat.metallic = 0.6
	rmat.roughness = 0.35
	_road_h_mesh.material_override = rmat
	_road_v_mesh.material_override = rmat

	var nmat := StandardMaterial3D.new()
	var ncol: Color = theme["neon"]
	nmat.albedo_color = ncol
	nmat.emission_enabled = true
	nmat.emission = ncol
	nmat.emission_energy_multiplier = 1.35
	_neon_ring.material_override = nmat

	_rebuild_obstacles(w, theme)


func _rebuild_obstacles(wave_num: int, theme: Dictionary) -> void:
	for c in _obstacles_node.get_children():
		c.queue_free()
	for c in _decor_node.get_children():
		c.queue_free()

	var obs_mat := StandardMaterial3D.new()
	obs_mat.albedo_color = theme["obstacle"]
	obs_mat.metallic = 0.72
	obs_mat.roughness = 0.32
	var trim_mat := StandardMaterial3D.new()
	var ncol: Color = theme["neon"]
	trim_mat.albedo_color = ncol
	trim_mat.emission_enabled = true
	trim_mat.emission = ncol
	trim_mat.emission_energy_multiplier = 1.25

	var layout_idx := (wave_num - 1) % 5
	var positions: Array[Vector3] = []
	match layout_idx:
		0:
			positions = [
				Vector3(-13, 0, -10), Vector3(13, 0, -10), Vector3(-13, 0, 10), Vector3(13, 0, 10),
				Vector3(-25, 0, -12), Vector3(25, 0, 12), Vector3(-25, 0, 12), Vector3(25, 0, -12),
			]
		1:
			positions = [
				Vector3(-16, 0, -8), Vector3(16, 0, -8), Vector3(-16, 0, 8), Vector3(16, 0, 8),
				Vector3(0, 0, -16), Vector3(0, 0, 16), Vector3(-26, 0, 0), Vector3(26, 0, 0),
			]
		2:
			positions = [
				Vector3(-11, 0, -13), Vector3(11, 0, -13), Vector3(-11, 0, 13), Vector3(11, 0, 13),
				Vector3(-22, 0, -6), Vector3(22, 0, -6), Vector3(-22, 0, 6), Vector3(22, 0, 6),
			]
		3:
			positions = [
				Vector3(-18, 0, -12), Vector3(18, 0, -12), Vector3(-18, 0, 12), Vector3(18, 0, 12),
				Vector3(-28, 0, 0), Vector3(28, 0, 0), Vector3(-9, 0, -16), Vector3(9, 0, 16),
			]
		_:
			for i in range(8):
				var a := i * TAU / 8.0 + 0.39
				positions.append(Vector3(cos(a) * 16.0, 0, sin(a) * 13.0))

	for p in positions:
		var body := StaticBody3D.new()
		body.position = p
		body.collision_layer = 1 << 0
		body.collision_mask = 0
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(2.8, 2.6, 2.8)
		cs.shape = bs
		cs.position = Vector3(0, 1.3, 0)
		body.add_child(cs)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(2.8, 2.6, 2.8)
		mi.mesh = bm
		mi.position = Vector3(0, 1.3, 0)
		mi.material_override = obs_mat
		body.add_child(mi)
		# Glowing Galactic Trials neon cap strip
		var cap := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(2.9, 0.22, 2.9)
		cap.mesh = cm
		cap.position = Vector3(0, 2.65, 0)
		cap.material_override = trim_mat
		body.add_child(cap)
		_obstacles_node.add_child(body)

	# Galactic Trials neon speed-gate arches along the main track
	for ax in [-20.0, 20.0]:
		var arch := Node3D.new()
		arch.position = Vector3(ax, 0, 0)
		var p1 := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.7, 6.2, 0.7)
		p1.mesh = pm
		p1.position = Vector3(0, 3.1, -5.2)
		p1.material_override = obs_mat
		arch.add_child(p1)
		var p2 := p1.duplicate()
		p2.position = Vector3(0, 3.1, 5.2)
		arch.add_child(p2)
		var top_bar := MeshInstance3D.new()
		var tbm := BoxMesh.new()
		tbm.size = Vector3(0.8, 0.55, 11.2)
		top_bar.mesh = tbm
		top_bar.position = Vector3(0, 6.3, 0)
		top_bar.material_override = trim_mat
		arch.add_child(top_bar)
		_decor_node.add_child(arch)
