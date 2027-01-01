class_name SparkBurst
extends Node2D

var _particles: Array[Dictionary] = []
var _age := 0.0
var _duration := 0.35


static func spawn(parent: Node, pos: Vector2, color: Color, count: int = 10, speed: float = 160.0, size: float = 5.0, duration: float = 0.35) -> void:
	var burst := SparkBurst.new()
	burst.global_position = pos
	burst._duration = duration
	for i in range(count):
		var ang := randf() * TAU
		var spd := randf_range(speed * 0.35, speed)
		burst._particles.append({
			"pos": Vector2.ZERO,
			"vel": Vector2.from_angle(ang) * spd,
			"size": randf_range(size * 0.6, size * 1.3),
			"color": color.lightened(randf_range(0.0, 0.25))
		})
	parent.add_child(burst)


func _process(delta: float) -> void:
	_age += delta
	if _age >= _duration:
		queue_free()
		return
	for p in _particles:
		p["pos"] += p["vel"] * delta
		p["vel"] *= pow(0.08, delta)
	queue_redraw()


func _draw() -> void:
	var alpha := clampf(1.0 - (_age / _duration), 0.0, 1.0)
	for p in _particles:
		var c: Color = p["color"]
		c.a = alpha
		draw_circle(p["pos"], float(p["size"]) * (0.4 + 0.6 * alpha), c)
