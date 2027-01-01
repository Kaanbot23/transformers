class_name ModelFactory3D
extends RefCounted

static var _robot_glb_scene: PackedScene
static var _car_glb_scene: PackedScene


static func _make_mat(col: Color, metallic: float = 0.78, rough: float = 0.24, emit: Color = Color(0, 0, 0, 0), emit_energy: float = 2.0) -> StandardMaterial3D:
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


static func _recolor_glb_meshes(node: Node, primary_mat: Material, secondary_mat: Material, glow_mat: Material) -> void:
	if node is MeshInstance3D:
		var mi := node as MeshInstance3D
		var lname := mi.name.to_lower()
		if lname.contains("glass") or lname.contains("eye") or lname.contains("light") or lname.contains("visor") or lname.contains("window"):
			mi.material_override = glow_mat
		elif lname.contains("grey") or lname.contains("gray") or lname.contains("dark") or lname.contains("black") or lname.contains("joint") or lname.contains("inner"):
			mi.material_override = secondary_mat
		elif not lname.contains("wheel") and not lname.contains("tire") and not lname.contains("rim"):
			mi.material_override = primary_mat
	for c in node.get_children():
		_recolor_glb_meshes(c, primary_mat, secondary_mat, glow_mat)


static func _set_glb_animations_looping(inst: Node) -> void:
	var ap := inst.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if ap == null:
		return
	for aname in ["Idle", "Walking", "Running", "Dance"]:
		if ap.has_animation(aname):
			var anim := ap.get_animation(aname)
			if anim != null:
				anim.loop_mode = Animation.LOOP_LINEAR


static func build_autobot_robot(char_id: String) -> Node3D:
	var cfg := GameData3D.get_char(char_id)
	var p_col: Color = cfg["primary_col"]
	var s_col: Color = cfg["secondary_col"]
	var g_col: Color = cfg["glow_col"]
	var root := Node3D.new()
	var m_pri := _make_mat(p_col, 0.80, 0.22)
	var m_sec := _make_mat(s_col, 0.68, 0.32)
	var m_glow := _make_mat(g_col, 0.2, 0.1, g_col, 2.8)

	# Use real rigged & animated GLB humanoid robot for ALL 5 Autobots!
	if ResourceLoader.exists("res://assets/models/robot_base.glb"):
		if _robot_glb_scene == null:
			_robot_glb_scene = load("res://assets/models/robot_base.glb")
		if _robot_glb_scene != null:
			var inst := _robot_glb_scene.instantiate()
			var sc := 0.72 if (char_id == "optimus" or char_id == "ironhide") else (0.64 if char_id == "ratchet" else 0.58)
			inst.scale = Vector3(sc, sc, sc)
			_recolor_glb_meshes(inst, m_pri, m_sec, m_glow)
			_set_glb_animations_looping(inst)
			root.add_child(inst)

			# Signature Transformers Armor & Weapon Attachments per Autobot!
			if char_id == "optimus":
				# Twin chrome exhaust smokestacks + heavy Ion Cannon
				_add_cyl(root, 0.08, 1.35, Vector3(-0.78, 2.05, -0.22), _make_mat(Color("#cbd5e1"), 0.95, 0.12))
				_add_cyl(root, 0.08, 1.35, Vector3(0.78, 2.05, -0.22), _make_mat(Color("#cbd5e1"), 0.95, 0.12))
				_add_cyl(root, 0.16, 1.15, Vector3(0.82, 1.65, 0.55), m_sec, Vector3(90, 0, 0))
				_add_cyl(root, 0.12, 0.18, Vector3(0.82, 1.65, 1.15), m_glow, Vector3(90, 0, 0))
			elif char_id == "ironhide":
				# Twin heavy shoulder cannons
				_add_cyl(root, 0.18, 1.1, Vector3(-0.85, 1.95, 0.35), m_sec, Vector3(90, 0, 0))
				_add_cyl(root, 0.18, 1.1, Vector3(0.85, 1.95, 0.35), m_sec, Vector3(90, 0, 0))
				_add_cyl(root, 0.13, 0.16, Vector3(-0.85, 1.95, 0.92), m_glow, Vector3(90, 0, 0))
				_add_cyl(root, 0.13, 0.16, Vector3(0.85, 1.95, 0.92), m_glow, Vector3(90, 0, 0))
			elif char_id == "ratchet":
				# Medic crest + glowing green nano-emitter backpack
				_add_box(root, Vector3(0.75, 0.65, 0.35), Vector3(0, 1.65, -0.45), m_sec)
				_add_box(root, Vector3(0.45, 0.14, 0.40), Vector3(0, 1.68, -0.46), _make_mat(Color("#ef4444"), 0.3, 0.2, Color("#ef4444"), 1.6))
				_add_box(root, Vector3(0.14, 0.45, 0.40), Vector3(0, 1.68, -0.46), _make_mat(Color("#ef4444"), 0.3, 0.2, Color("#ef4444"), 1.6))
			else:
				# Bumblebee & Jazz sleek swept door-wings + arm plasma blaster
				_add_box(root, Vector3(0.16, 0.85, 0.52), Vector3(-0.68, 1.55, -0.34), m_pri, Vector3(16, 0, 26))
				_add_box(root, Vector3(0.16, 0.85, 0.52), Vector3(0.68, 1.55, -0.34), m_pri, Vector3(16, 0, -26))
				_add_cyl(root, 0.13, 0.82, Vector3(0.68, 1.38, 0.48), m_sec, Vector3(90, 0, 0))
				_add_cyl(root, 0.10, 0.15, Vector3(0.68, 1.38, 0.92), m_glow, Vector3(90, 0, 0))
			return root

	# Fallback procedural mech
	_add_box(root, Vector3(1.1, 1.0, 0.7), Vector3(0, 1.35, 0), m_pri)
	_add_box(root, Vector3(0.55, 0.55, 0.55), Vector3(0, 2.1, 0), m_sec)
	return root


static func build_autobot_vehicle(char_id: String) -> Node3D:
	var cfg := GameData3D.get_char(char_id)
	var p_col: Color = cfg["primary_col"]
	var s_col: Color = cfg["secondary_col"]
	var g_col: Color = cfg["glow_col"]
	var vtype := str(cfg["vehicle_type"])
	var root := Node3D.new()
	var m_pri := _make_mat(p_col, 0.86, 0.18)
	var m_sec := _make_mat(s_col, 0.72, 0.28)
	var m_glow := _make_mat(g_col, 0.2, 0.1, g_col, 2.6)
	var m_tail := _make_mat(Color("#ff2a55"), 0.2, 0.1, Color("#ff2a55"), 2.4)

	# Real downloaded CarConcept.glb for Bumblebee & Jazz (Z-up -> rotated -90° on X so wheels sit flat on Y=0 & nose faces +Z!)
	if vtype == "sports_car" and ResourceLoader.exists("res://assets/models/car_concept.glb"):
		if _car_glb_scene == null:
			_car_glb_scene = load("res://assets/models/car_concept.glb")
		if _car_glb_scene != null:
			var inst := _car_glb_scene.instantiate()
			inst.scale = Vector3(0.76, 0.76, 0.76)
			inst.rotation_degrees = Vector3(-90, 0, 0)
			inst.position = Vector3(0, 0.36, 0)
			_recolor_glb_meshes(inst, m_pri, m_sec, m_glow)
			root.add_child(inst)
			# Dual Galactic Trials rear boost thrusters
			_add_cyl(root, 0.14, 0.30, Vector3(-0.42, 0.38, -1.72), m_tail, Vector3(90, 0, 0))
			_add_cyl(root, 0.14, 0.30, Vector3(0.42, 0.38, -1.72), m_tail, Vector3(90, 0, 0))
			return root

	# Crisp, grounded, forward-facing (+Z) Cybertronian Heavy Vehicles (Optimus Semi-Truck, Ironhide Pickup, Ratchet Rescue Van)
	var m_tire := _make_mat(Color("#0f172a"), 0.2, 0.85)
	var m_chrome := _make_mat(Color("#cbd5e1"), 0.95, 0.12)
	if vtype == "truck":
		# Optimus Prime Heavy Semi-Truck (Red Cab + Blue Chassis + Chrome Smokestacks + Front Grille)
		_add_box(root, Vector3(1.82, 0.55, 3.65), Vector3(0, 0.62, -0.05), m_sec)
		_add_box(root, Vector3(1.76, 1.15, 1.65), Vector3(0, 1.38, 0.85), m_pri)
		_add_box(root, Vector3(1.62, 0.45, 0.12), Vector3(0, 1.56, 1.68), m_glow)
		_add_box(root, Vector3(1.42, 0.55, 0.14), Vector3(0, 0.95, 1.72), m_chrome)
		_add_box(root, Vector3(0.32, 0.18, 0.12), Vector3(-0.62, 0.72, 1.78), m_glow)
		_add_box(root, Vector3(0.32, 0.18, 0.12), Vector3(0.62, 0.72, 1.78), m_glow)
		_add_cyl(root, 0.09, 1.75, Vector3(-0.92, 1.72, 0.10), m_chrome)
		_add_cyl(root, 0.09, 1.75, Vector3(0.92, 1.72, 0.10), m_chrome)
		_add_cyl(root, 0.20, 0.36, Vector3(-0.50, 0.58, -1.92), m_tail, Vector3(90, 0, 0))
		_add_cyl(root, 0.20, 0.36, Vector3(0.50, 0.58, -1.92), m_tail, Vector3(90, 0, 0))
		for wx in [-0.94, 0.94]:
			for wz in [-1.25, -0.35, 1.15]:
				_add_cyl(root, 0.42, 0.28, Vector3(wx, 0.42, wz), m_tire, Vector3(0, 0, 90))
	elif vtype == "pickup":
		# Ironhide Heavy Armored Pickup with Twin Bed Cannons
		_add_box(root, Vector3(1.85, 0.78, 3.35), Vector3(0, 0.74, 0), m_pri)
		_add_box(root, Vector3(1.68, 0.62, 1.35), Vector3(0, 1.38, 0.35), m_sec)
		_add_box(root, Vector3(1.56, 0.42, 0.12), Vector3(0, 1.38, 1.04), m_glow)
		_add_box(root, Vector3(1.90, 0.36, 0.22), Vector3(0, 0.64, 1.72), m_chrome)
		_add_cyl(root, 0.16, 1.35, Vector3(-0.52, 1.35, -0.78), m_sec, Vector3(90, 0, 0))
		_add_cyl(root, 0.16, 1.35, Vector3(0.52, 1.35, -0.78), m_sec, Vector3(90, 0, 0))
		_add_cyl(root, 0.18, 0.32, Vector3(-0.48, 0.56, -1.74), m_tail, Vector3(90, 0, 0))
		_add_cyl(root, 0.18, 0.32, Vector3(0.48, 0.56, -1.74), m_tail, Vector3(90, 0, 0))
		for wx in [-0.95, 0.95]:
			for wz in [-1.08, 1.08]:
				_add_cyl(root, 0.44, 0.30, Vector3(wx, 0.44, wz), m_tire, Vector3(0, 0, 90))
	else:
		# Ratchet Rescue Ambulance Van with Medic Cross & Emergency Lightbar
		_add_box(root, Vector3(1.80, 1.12, 3.30), Vector3(0, 0.92, 0), m_pri)
		_add_box(root, Vector3(1.84, 0.20, 3.32), Vector3(0, 0.68, 0), m_sec)
		_add_box(root, Vector3(1.56, 0.46, 0.12), Vector3(0, 1.20, 1.66), m_glow)
		_add_box(root, Vector3(0.55, 0.20, 0.24), Vector3(-0.32, 1.58, 0.85), _make_mat(Color("#ef4444"), 0.2, 0.1, Color("#ef4444"), 2.6))
		_add_box(root, Vector3(0.55, 0.20, 0.24), Vector3(0.32, 1.58, 0.85), m_glow)
		_add_cyl(root, 0.18, 0.32, Vector3(-0.48, 0.56, -1.70), m_tail, Vector3(90, 0, 0))
		_add_cyl(root, 0.18, 0.32, Vector3(0.48, 0.56, -1.70), m_tail, Vector3(90, 0, 0))
		for wx in [-0.92, 0.92]:
			for wz in [-1.08, 1.08]:
				_add_cyl(root, 0.40, 0.28, Vector3(wx, 0.40, wz), m_tire, Vector3(0, 0, 90))
	return root


static func build_enemy_drone(enemy_type: String) -> Node3D:
	var root := Node3D.new()
	if enemy_type == "rammer":
		var m_body := _make_mat(Color("#7f1d1d"), 0.82, 0.24)
		var m_glow := _make_mat(Color("#ff2a55"), 0.2, 0.1, Color("#ff2a55"), 2.4)
		_add_cyl(root, 0.88, 0.55, Vector3(0, 0.85, 0), m_body)
		for i in range(4):
			_add_box(root, Vector3(0.24, 0.28, 1.95), Vector3(0, 0.85, 0), m_glow, Vector3(0, i * 90.0, 0))
	else:
		var m_body := _make_mat(Color("#3b0764"), 0.80, 0.26)
		var m_glow := _make_mat(Color("#c084fc"), 0.2, 0.1, Color("#c084fc"), 2.4)
		_add_box(root, Vector3(1.05, 0.95, 0.85), Vector3(0, 1.2, 0), m_body)
		_add_box(root, Vector3(0.72, 0.22, 0.16), Vector3(0, 1.3, 0.44), m_glow)
		_add_box(root, Vector3(1.90, 0.18, 0.45), Vector3(0, 1.5, -0.20), m_body)
	return root


static func build_boss_robot(boss_id: String) -> Node3D:
	var cfg := GameData3D.get_boss(boss_id)
	var m_pri := _make_mat(cfg["primary_col"], 0.84, 0.22)
	var m_sec := _make_mat(cfg["secondary_col"], 0.72, 0.28)
	var g_col: Color = cfg["glow_col"]
	var m_glow := _make_mat(g_col, 0.2, 0.1, g_col, 2.8)
	var root := Node3D.new()

	# Animated skeletal GLB boss with massive Decepticon armor & fusion cannon!
	if ResourceLoader.exists("res://assets/models/robot_base.glb"):
		if _robot_glb_scene == null:
			_robot_glb_scene = load("res://assets/models/robot_base.glb")
		if _robot_glb_scene != null:
			var inst := _robot_glb_scene.instantiate()
			var sc := 1.24 if boss_id == "megatron" else 1.04
			inst.scale = Vector3(sc, sc, sc)
			_recolor_glb_meshes(inst, m_pri, m_sec, m_glow)
			_set_glb_animations_looping(inst)
			root.add_child(inst)
			# Swept Decepticon Pylon Wings + Massive Right-Arm Fusion Cannon
			_add_box(root, Vector3(0.28, 1.85, 0.90), Vector3(-1.45, 2.75, -0.58), m_sec, Vector3(14, 0, 28))
			_add_box(root, Vector3(0.28, 1.85, 0.90), Vector3(1.45, 2.75, -0.58), m_sec, Vector3(14, 0, -28))
			_add_cyl(root, 0.32, 2.2, Vector3(1.38, 2.45, 0.95), m_sec, Vector3(90, 0, 0))
			_add_cyl(root, 0.25, 0.28, Vector3(1.38, 2.45, 2.08), m_glow, Vector3(90, 0, 0))
			return root

	_add_box(root, Vector3(1.6, 1.4, 1.0), Vector3(0, 1.8, 0), m_pri)
	return root


static func build_boss_alt(boss_id: String) -> Node3D:
	var cfg := GameData3D.get_boss(boss_id)
	var m_pri := _make_mat(cfg["primary_col"], 0.85, 0.22)
	var m_sec := _make_mat(cfg["secondary_col"], 0.72, 0.28)
	var g_col: Color = cfg["glow_col"]
	var m_glow := _make_mat(g_col, 0.2, 0.1, g_col, 2.8)
	var atype := str(cfg["alt_type"])

	var root := Node3D.new()
	if atype == "jet":
		_add_box(root, Vector3(1.1, 0.65, 4.6), Vector3(0, 1.8, 0), m_pri)
		_add_box(root, Vector3(5.2, 0.18, 1.7), Vector3(0, 1.75, -0.3), m_sec)
		_add_box(root, Vector3(0.65, 0.35, 1.2), Vector3(0, 2.2, 0.8), _make_mat(Color("#facc15"), 0.4, 0.1, Color("#facc15"), 1.8))
		_add_cyl(root, 0.28, 0.6, Vector3(-0.35, 1.75, -2.4), m_glow, Vector3(90, 0, 0))
		_add_cyl(root, 0.28, 0.6, Vector3(0.35, 1.75, -2.4), m_glow, Vector3(90, 0, 0))
	elif atype == "police_car":
		_add_box(root, Vector3(2.2, 0.95, 4.2), Vector3(0, 0.85, 0), m_pri)
		_add_box(root, Vector3(1.8, 0.55, 1.8), Vector3(0, 1.5, -0.1), m_sec)
		_add_box(root, Vector3(0.75, 0.22, 0.25), Vector3(-0.4, 1.86, 0), _make_mat(Color("#ef4444"), 0.2, 0.1, Color("#ef4444"), 2.8))
		_add_box(root, Vector3(0.75, 0.22, 0.25), Vector3(0.4, 1.86, 0), _make_mat(Color("#3b82f6"), 0.2, 0.1, Color("#3b82f6"), 2.8))
		_add_box(root, Vector3(2.3, 0.3, 0.35), Vector3(0, 0.65, 2.2), m_glow)
	elif atype == "recon_drone":
		_add_box(root, Vector3(3.4, 0.75, 2.6), Vector3(0, 1.6, 0), m_pri)
		_add_cyl(root, 0.75, 0.25, Vector3(-0.85, 2.02, 0), m_glow)
		_add_cyl(root, 0.75, 0.25, Vector3(0.85, 2.02, 0), m_glow)
		_add_box(root, Vector3(2.0, 0.25, 0.22), Vector3(0, 1.6, 1.35), _make_mat(Color("#ef4444"), 0.2, 0.1, Color("#ef4444"), 2.8))
	else:
		_add_box(root, Vector3(2.8, 1.05, 4.4), Vector3(0, 0.9, 0), m_pri)
		_add_box(root, Vector3(0.65, 0.85, 4.6), Vector3(-1.55, 0.55, 0), m_sec)
		_add_box(root, Vector3(0.65, 0.85, 4.6), Vector3(1.55, 0.55, 0), m_sec)
		_add_box(root, Vector3(1.65, 0.75, 1.85), Vector3(0, 1.7, -0.2), m_sec)
		_add_cyl(root, 0.28, 3.4, Vector3(0, 1.75, 1.9), m_sec, Vector3(90, 0, 0))
		_add_cyl(root, 0.24, 0.35, Vector3(0, 1.75, 3.65), m_glow, Vector3(90, 0, 0))
	return root
