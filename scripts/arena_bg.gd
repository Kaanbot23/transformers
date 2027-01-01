class_name ArenaBG
extends Node2D

var arena_size := Vector2(1560, 960)
var _time := 0.0
var _pebbles: Array[Dictionary] = []
var _dust_motes: Array[Dictionary] = []


func _ready() -> void:
	z_index = -20
	var rng := RandomNumberGenerator.new()
	rng.seed = 42027
	var half := arena_size * 0.5
	for i in range(95):
		_pebbles.append({
			"pos": Vector2(rng.randf_range(-half.x + 20, half.x - 20), rng.randf_range(-half.y + 20, half.y - 20)),
			"r": rng.randf_range(3.0, 9.0),
			"col": Color(0.68, 0.42, 0.24, rng.randf_range(0.28, 0.5))
		})
	for i in range(36):
		_dust_motes.append({
			"pos": Vector2(rng.randf_range(-half.x, half.x), rng.randf_range(-half.y, half.y)),
			"speed": rng.randf_range(18.0, 44.0),
			"r": rng.randf_range(1.8, 4.2),
			"alpha": rng.randf_range(0.14, 0.34)
		})


func _process(delta: float) -> void:
	_time += delta
	var half := arena_size * 0.5
	for m in _dust_motes:
		var p: Vector2 = m["pos"]
		p.x += float(m["speed"]) * delta
		p.y += sin(_time * 0.9 + p.x * 0.01) * 8.0 * delta
		if p.x > half.x + 40:
			p.x = -half.x - 40
		m["pos"] = p
	queue_redraw()


func _draw() -> void:
	var half := arena_size * 0.5
	# Outer desert canyon backdrop
	draw_rect(Rect2(-half - Vector2(500, 400), arena_size + Vector2(1000, 800)), Color("#8a4f2d"))

	# Main sunlit desert sand arena
	draw_rect(Rect2(-half, arena_size), Color("#d99a5b"))

	# Soft warm sand bands / dune ripples
	for i in range(-4, 5):
		var y := i * 115.0
		var pts := PackedVector2Array()
		var steps := 18
		for s in range(steps + 1):
			var x := lerpf(-half.x, half.x, float(s) / float(steps))
			var wave := sin(x * 0.006 + i * 1.3) * 18.0
			pts.append(Vector2(x, y + wave))
		draw_polyline(pts, Color(0.95, 0.76, 0.48, 0.25), 26.0, true)

	# Scattered desert pebbles (outside road)
	for p in _pebbles:
		var pos: Vector2 = p["pos"]
		if absf(pos.y) < 115.0 or absf(pos.x) < 110.0:
			continue
		draw_circle(pos, float(p["r"]), p["col"])

	# Horizontal desert highway
	var road_h := 196.0
	draw_rect(Rect2(-half.x, -road_h * 0.5 - 12, arena_size.x, road_h + 24), Color("#c27e43"))
	draw_rect(Rect2(-half.x, -road_h * 0.5, arena_size.x, road_h), Color("#363b47"))
	# Road shoulder lines
	draw_line(Vector2(-half.x, -road_h * 0.5 + 10), Vector2(half.x, -road_h * 0.5 + 10), Color(0.92, 0.94, 0.96, 0.65), 4.0)
	draw_line(Vector2(-half.x, road_h * 0.5 - 10), Vector2(half.x, road_h * 0.5 - 10), Color(0.92, 0.94, 0.96, 0.65), 4.0)
	# Dashed yellow center line
	var dx := -half.x + 20.0
	while dx < half.x - 20.0:
		if absf(dx + 32.0) > 130.0:
			draw_line(Vector2(dx, 0), Vector2(dx + 56.0, 0), Color("#facc15"), 6.0)
		dx += 98.0

	# Vertical service lane to outpost
	var lane_w := 148.0
	draw_rect(Rect2(-lane_w * 0.5, -half.y, lane_w, arena_size.y), Color("#3d4352"))
	draw_line(Vector2(-lane_w * 0.5 + 8, -half.y), Vector2(-lane_w * 0.5 + 8, half.y), Color(0.92, 0.94, 0.96, 0.4), 3.0)
	draw_line(Vector2(lane_w * 0.5 - 8, -half.y), Vector2(lane_w * 0.5 - 8, half.y), Color(0.92, 0.94, 0.96, 0.4), 3.0)

	# Central Autobot outpost landing pad
	var pad_r := 118.0
	var oct_outer := _octagon(pad_r + 12.0)
	var oct_inner := _octagon(pad_r)
	draw_colored_polygon(oct_outer, Color("#1f2430"))
	draw_colored_polygon(oct_inner, Color("#303747"))
	# Hazard ring outline
	var oct_loop := oct_outer.duplicate()
	oct_loop.append(oct_outer[0])
	draw_polyline(oct_loop, Color("#f7c924"), 6.0, true)

	# Pulsing cyan Energon core rings
	var pulse := 0.5 + 0.5 * sin(_time * 2.8)
	draw_arc(Vector2.ZERO, 66.0 + pulse * 6.0, 0.0, TAU, 40, Color(0.24, 0.95, 1.0, 0.28 + pulse * 0.18), 4.0, true)
	draw_arc(Vector2.ZERO, 40.0, _time * 0.8, _time * 0.8 + PI * 1.4, 28, Color("#3cf2ff"), 4.0, true)
	draw_arc(Vector2.ZERO, 26.0, -_time * 1.1, -_time * 1.1 + PI * 1.2, 24, Color("#f7c924"), 3.5, true)
	draw_circle(Vector2.ZERO, 12.0, Color(0.24, 0.95, 1.0, 0.35 + pulse * 0.25))
	draw_circle(Vector2.ZERO, 6.0, Color("#e0fcff"))

	# Arena perimeter guardrails
	var border_rect := Rect2(-half, arena_size)
	draw_rect(border_rect, Color("#1e2430"), false, 16.0)
	# Yellow/black safety stripes around perimeter
	var step := 64.0
	var x := -half.x
	while x < half.x:
		var stripe_col := Color("#f7c924") if int((x + half.x) / step) % 2 == 0 else Color("#2d3444")
		draw_line(Vector2(x, -half.y), Vector2(minf(x + step, half.x), -half.y), stripe_col, 8.0)
		draw_line(Vector2(x, half.y), Vector2(minf(x + step, half.x), half.y), stripe_col, 8.0)
		x += step
	var yy := -half.y
	while yy < half.y:
		var stripe_col2 := Color("#f7c924") if int((yy + half.y) / step) % 2 == 0 else Color("#2d3444")
		draw_line(Vector2(-half.x, yy), Vector2(-half.x, minf(yy + step, half.y)), stripe_col2, 8.0)
		draw_line(Vector2(half.x, yy), Vector2(half.x, minf(yy + step, half.y)), stripe_col2, 8.0)
		yy += step

	# Subtle warm drifting dust motes
	for m in _dust_motes:
		draw_circle(m["pos"], float(m["r"]), Color(1.0, 0.92, 0.72, float(m["alpha"])))


func _octagon(radius: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(8):
		var ang := i * (TAU / 8.0) + PI / 8.0
		pts.append(Vector2.from_angle(ang) * radius)
	return pts
