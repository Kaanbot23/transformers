class_name FX3D
extends Node3D


static func spawn_burst(parent: Node, pos: Vector3, color: Color, radius: float = 1.6, duration: float = 0.36) -> void:
	if parent == null:
		return
	var fx := _BurstNode3D.new()
	fx.global_position = pos
	fx.color = color
	fx.max_radius = radius
	fx.duration = duration
	parent.add_child(fx)


static func spawn_floating_text(parent: Node, pos: Vector3, text: String, color: Color = Color("#fde047"), font_size: int = 44) -> void:
	if parent == null:
		return
	var ft := _FloatText3D.new()
	ft.global_position = pos
	ft.label_text = text
	ft.label_color = color
	ft.label_size = font_size
	parent.add_child(ft)


class _BurstNode3D extends Node3D:
	var color := Color("#3cf2ff")
	var max_radius := 1.6
	var duration := 0.36
	var _t := 0.0
	var _sphere: MeshInstance3D
	var _mat: StandardMaterial3D

	func _ready() -> void:
		_sphere = MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 1.0
		_sphere.mesh = sm
		_mat = StandardMaterial3D.new()
		_mat.albedo_color = Color(color.r, color.g, color.b, 0.72)
		_mat.emission_enabled = true
		_mat.emission = color
		_mat.emission_energy_multiplier = 3.0
		_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_sphere.material_override = _mat
		add_child(_sphere)

	func _process(delta: float) -> void:
		_t += delta
		var r := clampf(_t / duration, 0.0, 1.0)
		var sc := lerpf(0.25, max_radius, 1.0 - pow(1.0 - r, 2.5))
		_sphere.scale = Vector3(sc, sc, sc)
		_mat.albedo_color.a = (1.0 - r) * 0.72
		if _t >= duration:
			queue_free()


class _FloatText3D extends Node3D:
	var label_text := ""
	var label_color := Color("#fde047")
	var label_size := 44
	var _t := 0.0
	var _lbl: Label3D

	func _ready() -> void:
		_lbl = Label3D.new()
		_lbl.text = label_text
		_lbl.font_size = label_size
		_lbl.modulate = label_color
		_lbl.outline_modulate = Color(0.03, 0.04, 0.08, 0.95)
		_lbl.outline_size = 12
		_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_lbl.no_depth_test = true
		add_child(_lbl)

	func _process(delta: float) -> void:
		_t += delta
		position.y += 2.2 * delta
		_lbl.modulate.a = clampf(1.0 - _t / 0.85, 0.0, 1.0)
		if _t >= 0.85:
			queue_free()
