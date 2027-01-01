class_name ModelFactory3D
extends RefCounted

static var _robot_glb_scene: PackedScene
static var _car_glb_scene: PackedScene


static func _make_mat(col: Color, metallic: float = 0.72, rough: float = 0.28, emit: Color = Color(0, 0, 0, 0), emit_energy: float = 2.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metallic
	m.roughness = rough
	if emit.a > 0.01:
		m.emission_enabled = true
		m.emission = emit
		m.emission_energy_multiplier = emit_energy
	return m


static func _add_box(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	return mi


static func _add_cyl(parent: Node3D, r: float, h: float, pos: Vector3, mat: Material, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	mi.mesh = cm
	mi.position = pos
	mi.rotation_degrees = rot_deg
	mi.material_override = mat
	parent.add_child(mi)
	return mi


static func _recolor_glb_meshes(node: Node, primary_mat: Material, accent_mat: Material) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var lname := mi.name.to_lower()
		if lname.contains("glass") or lname.contains("eye") or lname.contains("light") or lname.contains("visor"):
			mi.material_override = accent_mat
		elif not lname.contains("wheel") and not lname.contains("tire") and not lname.contains("rim"):
			mi.material_override = primary_mat
	for c in node.get_children():
		_recolor_glb_meshes(c, primary_mat, accent_mat)


static func build_autobot_robot(char_id: String) -> Node3D:
	var cfg := GameData3D.get_char(char_id)
	var p_col: Color = cfg["primary_col"]
	var s_col: Color = cfg["secondary_col"]
	var g_col: Color = cfg["glow_col"]
	var root := Node3D.new()
	var m_pri := _make_mat(p_col, 0.78, 0.24)
	var m_sec := _make_mat(s_col, 0.65, 0.35)
	var m_glow := _make_mat(g_col, 0.2, 0.1, g_col, 3.2)

	# Load real downloaded GLB humanoid robot for agile Autobots (Bumblebee, Jazz), stylized Cybertronian mech armor for heavy Autobots!
	if (char_id == "bumblebee" or char_id == "jazz") and ResourceLoader.exists("res://assets/models/robot_base.glb"):
		if _robot_glb_scene == null:
			_robot_glb_scene = load("res://assets/models/robot_base.glb")
		if _robot_glb_scene != null:
			var inst := _robot_glb_scene.instantiate()
			inst.scale = Vector3(0.55, 0.55, 0.55)
			_recolor_glb_meshes(inst, m_pri, m_glow)
			root.add_child(inst)
			# Add Cybertronian back wing fins & glowing shoulder blaster
			_add_box(root, Vector3(0.22, 0.85, 0.55), Vector3(-0.78, 1.45, -0.35), m_pri, Vector3(15, 0, 26))
			_add_box(root, Vector3(0.22, 0.85, 0.55), Vector3(0.78, 1.45, -0.35), m_pri, Vector3(15, 0, -26))
			_add_cyl(root, 0.14, 0.9, Vector3(0.72, 1.25, 0.55), m_sec, Vector3(90, 0, 0))
			_add_cyl(root, 0.11, 0.15, Vector3(0.72, 1.25, 1.02), m_glow, Vector3(90, 0, 0))
			return root

	# Detailed Cybertronian Articulated Mech Rig (Optimus, Ironhide, Ratchet, or fallback)
	var heavy := (char_id == "optimus" or char_id == "ironhide")
	var sc := 1.18 if heavy else 1.0
	root.scale = Vector3(sc, sc, sc)
	# Legs
	_add_box(root, Vector3(0.42, 0.95, 0.45), Vector3(-0.34, 0.48, 0), m_sec)
	_add_box(root, Vector3(0.42, 0.95, 0.45), Vector3(0.34, 0.48, 0), m_sec)
	# Armored Chest + Energon Core
	_add_box(root, Vector3(1.18, 0.92, 0.72), Vector3(0, 1.38, 0), m_pri)
	_add_box(root, Vector3(0.76, 0.32, 0.78), Vector3(0, 1.48, 0.04), m_glow)
	# Broad Shoulders + Arms + Heavy Cannon
	_add_box(root, Vector3(0.45, 0.52, 0.52), Vector3(-0.82, 1.56, 0), m_pri)
	_add_box(root, Vector3(0.45, 0.52, 0.52), Vector3(0.82, 1.56, 0), m_pri)
	_add_box(root, Vector3(0.32, 0.72, 0.34), Vector3(-0.82, 1.05, 0.18), m_sec)
	_add_cyl(root, 0.18, 1.15, Vector3(0.84, 1.18, 0.58), m_sec, Vector3(90, 0, 0))
	_add_cyl(root, 0.14, 0.18, Vector3(0.84, 1.18, 1.18), m_glow, Vector3(90, 0, 0))
	# Head + Crest + Glowing Optics
	_add_box(root, Vector3(0.56, 0.54, 0.54), Vector3(0, 2.08, 0), m_sec)
	_add_box(root, Vector3(0.14, 0.24, 0.62), Vector3(0, 2.40, 0), m_pri)
	_add_box(root, Vector3(0.44, 0.14, 0.10), Vector3(0, 2.12, 0.26), m_glow)
	return root


static func build_autobot_vehicle(char_id: String) -> Node3D:
	var cfg := GameData3D.get_char(char_id)
	var p_col: Color = cfg["primary_col"]
	var s_col: Color = cfg["secondary_col"]
	var g_col: Color = cfg["glow_col"]
	var vtype := str(cfg["vehicle_type"])
	var root := Node3D.new()
	var m_pri := _make_mat(p_col, 0.85, 0.18)
	var m_sec := _make_mat(s_col, 0.7, 0.3)
	var m_tire := _make_mat(Color("#0f172a"), 0.2, 0.85)
	var m_glow := _make_mat(g_col, 0.2, 0.1, g_col, 3.8)
	var m_tail := _make_mat(Color("#ff2a55"), 0.2, 0.1, Color("#ff2a55"), 3.2)

	# Use real downloaded 3D Sports Car GLB for Bumblebee & Jazz!
	if vtype == "sports_car" and ResourceLoader.exists("res://assets/models/sports_car.glb"):
		if _car_glb_scene == null:
			_car_glb_scene = load("res://assets/models/sports_car.glb")
		if _car_glb_scene != null:
			var inst := _car_glb_scene.instantiate()
			inst.scale = Vector3(0.68, 0.68, 0.68)
			inst.rotation_degrees = Vector3(0, 180, 0)
			_recolor_glb_meshes(inst, m_pri, m_glow)
			root.add_child(inst)
			# Galactic Trials neon underglow & rear boost thrusters
			_add_box(root, Vector3(1.4, 0.08, 2.8), Vector3(0, 0.12, 0), m_glow)
			_add_cyl(root, 0.18, 0.35, Vector3(-0.42, 0.45, -1.55), m_glow, Vector3(90, 0, 0))
			_add_cyl(root, 0.18, 0.35, Vector3(0.42, 0.45, -1.55), m_glow, Vector3(90, 0, 0))
			return root

	# Heavy Truck (Optimus), Pickup (Ironhide), Rescue Van (Ratchet)
	var body_len := 3.4 if vtype == "truck" else 2.9
	var body_h := 1.25 if vtype == "truck" else 0.95
	_add_box(root, Vector3(1.75, body_h, body_len), Vector3(0, body_h * 0.5 + 0.35, 0), m_pri)
	_add_box(root, Vector3(1.55, 0.65, 1.35), Vector3(0, body_h + 0.55, 0.35), m_sec)
	# Glowing windshield & headlights + rear boost jets
	_add_box(root, Vector3(1.46, 0.38, 0.14), Vector3(0, body_h + 0.55, 1.04), m_glow)
	_add_box(root, Vector3(0.40, 0.22, 0.12), Vector3(-0.58, 0.72, body_len * 0.5 + 0.04), m_glow)
	_add_box(root, Vector3(0.40, 0.22, 0.12), Vector3(0.58, 0.72, body_len * 0.5 + 0.04), m_glow)
	_add_cyl(root, 0.22, 0.38, Vector3(-0.48, 0.55, -body_len * 0.5 - 0.1), m_tail, Vector3(90, 0, 0))
	_add_cyl(root, 0.22, 0.38, Vector3(0.48, 0.55, -body_len * 0.5 - 0.1), m_tail, Vector3(90, 0, 0))
	# 4 Wheels
	for wx in [-0.92, 0.92]:
		for wz in [-1.05, 1.05]:
			_add_cyl(root, 0.42, 0.28, Vector3(wx, 0.42, wz), m_tire, Vector3(0, 0, 90))
	return root


static func build_enemy_drone(enemy_type: String) -> Node3D:
	var root := Node3D.new()
	if enemy_type == "rammer":
		var m_body := _make_mat(Color("#7f1d1d"), 0.8, 0.25)
		var m_glow := _make_mat(Color("#ff2a55"), 0.2, 0.1, Color("#ff2a55"), 3.5)
		_add_cyl(root, 0.85, 0.55, Vector3(0, 0.75, 0), m_body)
		for i in range(4):
			var a := i * 90.0
			_add_box(root, Vector3(0.24, 0.30, 1.95), Vector3(0, 0.75, 0), m_glow, Vector3(0, a, 0))
	else:
		var m_body := _make_mat(Color("#3b0764"), 0.78, 0.28)
		var m_glow := _make_mat(Color("#c084fc"), 0.2, 0.1, Color("#c084fc"), 3.2)
		_add_box(root, Vector3(1.05, 0.95, 0.85), Vector3(0, 1.15, 0), m_body)
		_add_box(root, Vector3(0.70, 0.22, 0.16), Vector3(0, 1.25, 0.44), m_glow)
		_add_box(root, Vector3(1.85, 0.18, 0.45), Vector3(0, 1.45, -0.20), m_body)
	return root


static func build_boss_robot(boss_id: String) -> Node3D:
	var cfg := GameData3D.get_boss(boss_id)
	var m_pri := _make_mat(cfg["primary_col"], 0.82, 0.24)
	var m_sec := _make_mat(cfg["secondary_col"], 0.72, 0.30)
	var g_col: Color = cfg["glow_col"]
	var m_glow := _make_mat(g_col, 0.2, 0.1, g_col, 4.0)

	var root := Node3D.new()
	var sc := 1.65 if boss_id == "megatron" else 1.42
	root.scale = Vector3(sc, sc, sc)

	# Heavy Decepticon legs, broad chest, spiked wings & massive fusion cannon
	_add_box(root, Vector3(0.50, 1.10, 0.52), Vector3(-0.44, 0.55, 0), m_sec)
	_add_box(root, Vector3(0.50, 1.10, 0.52), Vector3(0.44, 0.55, 0), m_sec)
	_add_box(root, Vector3(1.45, 1.15, 0.85), Vector3(0, 1.60, 0), m_pri)
	_add_box(root, Vector3(0.60, 0.45, 0.92), Vector3(0, 1.65, 0.04), m_glow)
	# Swept Decepticon Back Pylons / Wings
	_add_box(root, Vector3(0.24, 1.25, 0.65), Vector3(-1.05, 1.85, -0.42), m_sec, Vector3(12, 0, 28))
	_add_box(root, Vector3(0.24, 1.25, 0.65), Vector3(1.05, 1.85, -0.42), m_sec, Vector3(12, 0, -28))
	# Massive Fusion Cannon Arm
	_add_cyl(root, 0.28, 1.55, Vector3(1.02, 1.45, 0.68), m_sec, Vector3(90, 0, 0))
	_add_cyl(root, 0.22, 0.22, Vector3(1.02, 1.45, 1.48), m_glow, Vector3(90, 0, 0))
	# Decepticon Crowned Head
	_add_box(root, Vector3(0.68, 0.64, 0.62), Vector3(0, 2.42, 0), m_pri)
	_add_box(root, Vector3(0.56, 0.16, 0.12), Vector3(0, 2.46, 0.31), m_glow)
	return root


static func build_boss_alt(boss_id: String) -> Node3D:
	var cfg := GameData3D.get_boss(boss_id)
	var m_pri := _make_mat(cfg["primary_col"], 0.85, 0.22)
	var m_sec := _make_mat(cfg["secondary_col"], 0.72, 0.30)
	var g_col: Color = cfg["glow_col"]
	var m_glow := _make_mat(g_col, 0.2, 0.1, g_col, 4.2)
	var atype := str(cfg["alt_type"])

	var root := Node3D.new()
	if atype == "jet":
		# Starscream Cybertronian Fighter Jet!
		_add_box(root, Vector3(1.1, 0.65, 4.4), Vector3(0, 1.6, 0), m_pri)
		_add_box(root, Vector3(4.8, 0.18, 1.6), Vector3(0, 1.55, -0.3), m_sec)
		_add_box(root, Vector3(0.65, 0.35, 1.2), Vector3(0, 2.0, 0.8), _make_mat(Color("#facc15"), 0.4, 0.1, Color("#facc15"), 2.2))
		_add_cyl(root, 0.28, 0.6, Vector3(-0.35, 1.55, -2.3), m_glow, Vector3(90, 0, 0))
		_add_cyl(root, 0.28, 0.6, Vector3(0.35, 1.55, -2.3), m_glow, Vector3(90, 0, 0))
	elif atype == "police_car":
		# Barricade Police Interceptor
		_add_box(root, Vector3(2.2, 0.95, 4.0), Vector3(0, 0.85, 0), m_pri)
		_add_box(root, Vector3(1.8, 0.55, 1.8), Vector3(0, 1.5, -0.1), m_sec)
		_add_box(root, Vector3(0.75, 0.22, 0.25), Vector3(-0.4, 1.86, 0), _make_mat(Color("#ef4444"), 0.2, 0.1, Color("#ef4444"), 4.0))
		_add_box(root, Vector3(0.75, 0.22, 0.25), Vector3(0.4, 1.86, 0), _make_mat(Color("#3b82f6"), 0.2, 0.1, Color("#3b82f6"), 4.0))
		_add_box(root, Vector3(2.3, 0.3, 0.35), Vector3(0, 0.65, 2.1), m_glow)
	elif atype == "recon_drone":
		# Soundwave Stealth Sonic Drone
		_add_box(root, Vector3(3.4, 0.75, 2.6), Vector3(0, 1.5, 0), m_pri)
		_add_cyl(root, 0.75, 0.25, Vector3(-0.85, 1.92, 0), m_glow)
		_add_cyl(root, 0.75, 0.25, Vector3(0.85, 1.92, 0), m_glow)
		_add_box(root, Vector3(2.0, 0.25, 0.22), Vector3(0, 1.5, 1.35), _make_mat(Color("#ef4444"), 0.2, 0.1, Color("#ef4444"), 4.0))
	else:
		# Megatron / Shockwave Cybertronian Fusion Battle Tank!
		_add_box(root, Vector3(2.8, 1.05, 4.2), Vector3(0, 0.9, 0), m_pri)
		_add_box(root, Vector3(0.65, 0.85, 4.4), Vector3(-1.55, 0.55, 0), m_sec)
		_add_box(root, Vector3(0.65, 0.85, 4.4), Vector3(1.55, 0.55, 0), m_sec)
		_add_box(root, Vector3(1.65, 0.75, 1.85), Vector3(0, 1.7, -0.2), m_sec)
		_add_cyl(root, 0.28, 3.2, Vector3(0, 1.75, 1.85), m_sec, Vector3(90, 0, 0))
		_add_cyl(root, 0.24, 0.35, Vector3(0, 1.75, 3.55), m_glow, Vector3(90, 0, 0))
	return root
