class_name ArenaBG
extends Node2D

var arena_size := Vector2(2360, 1480)
var theme_wave := 1
var _theme: Dictionary = {}
var _time := 0.0
var _pebbles: Array[Dictionary] = []
var _dust_motes: Array[Dictionary] = []


func _ready() -> void:
	z_index = -20
	_theme = GameData.get_map_theme(theme_wave)
	_rebuild_decor()


func set_theme_for_wave(wave_num: int) -> void:
	var new_w := maxi(1, wave_num)
	if new_w == theme_wave and not _theme.is_empty():
		return
	theme_wave = new_w
	_theme = GameData.get_map_theme(theme_wave)
	_rebuild_decor()
	queue_redraw()


func _rebuild_decor() -> void:
	_pebbles.clear()
	_dust_motes.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 42027 + theme_wave * 97
	var half := arena_size * 0.5
	var tid := str(_theme.get("id", "desert"))
	for i in range(140):
		var col := Color(0.68, 0.42, 0.24, rng.randf_range(0.25, 0.48))
		if tid == "cybertron":
			col = Color(0.22, 0.74, 0.97, rng.randf_range(0.16, 0.35))
		elif tid == "volcanic":
			col = Color(0.95, 0.35, 0.12, rng.randf_range(0.20, 0.45))
		elif tid == "arctic":
			col = Color(0.58, 0.78, 0.98, rng.randf_range(0.28, 0.52))
		elif tid == "citadel":
			col = Color(0.66, 0.33, 0.97, rng.randf_range(0.20, 0.42))
		_pebbles.append({
			"pos": Vector2(rng.randf_range(-half.x + 24, half.x - 24), rng.randf_range(-half.y + 24, half.y - 24)),
			"r": rng.randf_range(3.5, 11.0),
			"col": col,
		})
	for i in range(56):
		_dust_motes.append({
			"pos": Vector2(rng.randf_range(-half.x, half.x), rng.randf_range(-half.y, half.y)),
			"speed": rng.randf_range(18.0, 48.0),
			"r": rng.randf_range(2.0, 4.8),
			"alpha": rng.randf_range(0.15, 0.38),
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
	if _theme.is_empty():
		_theme = GameData.get_map_theme(theme_wave)
	var half := arena_size * 0.5
	var tid := str(_theme.get("id", "desert"))
	var outer_col: Color = _theme["outer"]
	var ground_col: Color = _theme["ground"]
	var band_col: Color = _theme["band"]
	var road_edge_col: Color = _theme["road_edge"]
	var road_col: Color = _theme["road"]
	var lane_col: Color = _theme["lane"]
	var stripe_col: Color = _theme["stripe"]
	var accent_col: Color = _theme["accent"]
	var mote_col: Color = _theme["mote"]

	# Outer backdrop
	draw_rect(Rect2(-half - Vector2(600, 480), arena_size + Vector2(1200, 960)), outer_col)

	# Main arena ground
	draw_rect(Rect2(-half, arena_size), ground_col)

	# Biome-specific floor pattern
	if tid == "cybertron" or tid == "citadel":
		# Cybertronian hexagonal/tech grid lines
		var gx := -half.x
		while gx <= half.x:
			draw_line(Vector2(gx, -half.y), Vector2(gx, half.y), band_col, 2.0)
			gx += 120.0
		var gy := -half.y
		while gy <= half.y:
			draw_line(Vector2(-half.x, gy), Vector2(half.x, gy), band_col, 2.0)
			gy += 120.0
	else:
		# Soft terrain bands / dunes / lava veins / ice ridges
		for i in range(-6, 7):
			var y := i * 115.0
			var pts := PackedVector2Array()
			var steps := 22
			for s in range(steps + 1):
				var x := lerpf(-half.x, half.x, float(s) / float(steps))
				var wave_y := sin(x * 0.005 + i * 1.3) * 22.0
				pts.append(Vector2(x, y + wave_y))
			draw_polyline(pts, band_col, 26.0, true)

	# Scattered biome pebbles / energy nodes
	for p in _pebbles:
		var pos: Vector2 = p["pos"]
		if absf(pos.y) < 120.0 or absf(pos.x) < 115.0:
			continue
		draw_circle(pos, float(p["r"]), p["col"])

	# Horizontal main highway / energy bridge
	var road_h := 210.0
	draw_rect(Rect2(-half.x, -road_h * 0.5 - 12, arena_size.x, road_h + 24), road_edge_col)
	draw_rect(Rect2(-half.x, -road_h * 0.5, arena_size.x, road_h), road_col)
	draw_line(Vector2(-half.x, -road_h * 0.5 + 10), Vector2(half.x, -road_h * 0.5 + 10), Color(0.92, 0.94, 0.96, 0.6), 4.0)
	draw_line(Vector2(-half.x, road_h * 0.5 - 10), Vector2(half.x, road_h * 0.5 - 10), Color(0.92, 0.94, 0.96, 0.6), 4.0)
	var dx := -half.x + 20.0
	while dx < half.x - 20.0:
		if absf(dx + 32.0) > 145.0:
			draw_line(Vector2(dx, 0), Vector2(dx + 60.0, 0), stripe_col, 6.0)
		dx += 106.0

	# Vertical service lane
	var lane_w := 160.0
	draw_rect(Rect2(-lane_w * 0.5, -half.y, lane_w, arena_size.y), lane_col)
	draw_line(Vector2(-lane_w * 0.5 + 8, -half.y), Vector2(-lane_w * 0.5 + 8, half.y), Color(0.92, 0.94, 0.96, 0.4), 3.0)
	draw_line(Vector2(lane_w * 0.5 - 8, -half.y), Vector2(lane_w * 0.5 - 8, half.y), Color(0.92, 0.94, 0.96, 0.4), 3.0)

	# Central Autobot outpost landing pad
	var pad_r := 132.0
	var oct_outer := _octagon(pad_r + 14.0)
	var oct_inner := _octagon(pad_r)
	draw_colored_polygon(oct_outer, Color("#1f2430"))
	draw_colored_polygon(oct_inner, Color("#303747"))
	var oct_loop := oct_outer.duplicate()
	oct_loop.append(oct_outer[0])
	draw_polyline(oct_loop, stripe_col, 6.0, true)

	# Pulsing Energon core rings
	var pulse := 0.5 + 0.5 * sin(_time * 2.8)
	draw_arc(Vector2.ZERO, 76.0 + pulse * 7.0, 0.0, TAU, 44, Color(accent_col.r, accent_col.g, accent_col.b, 0.28 + pulse * 0.2), 4.0, true)
	draw_arc(Vector2.ZERO, 46.0, _time * 0.8, _time * 0.8 + PI * 1.4, 28, accent_col, 4.0, true)
	draw_arc(Vector2.ZERO, 30.0, -_time * 1.1, -_time * 1.1 + PI * 1.2, 24, stripe_col, 3.5, true)
	draw_circle(Vector2.ZERO, 13.0, Color(accent_col.r, accent_col.g, accent_col.b, 0.35 + pulse * 0.25))
	draw_circle(Vector2.ZERO, 6.0, Color("#e0fcff"))

	# Arena perimeter guardrails
	var border_rect := Rect2(-half, arena_size)
	draw_rect(border_rect, Color("#1e2430"), false, 16.0)
	var step := 68.0
	var x := -half.x
	while x < half.x:
		var sc := stripe_col if int((x + half.x) / step) % 2 == 0 else Color("#2d3444")
		draw_line(Vector2(x, -half.y), Vector2(minf(x + step, half.x), -half.y), sc, 8.0)
		draw_line(Vector2(x, half.y), Vector2(minf(x + step, half.x), half.y), sc, 8.0)
		x += step
	var yy := -half.y
	while yy < half.y:
		var sc2 := stripe_col if int((yy + half.y) / step) % 2 == 0 else Color("#2d3444")
		draw_line(Vector2(-half.x, yy), Vector2(-half.x, minf(yy + step, half.y)), sc2, 8.0)
		draw_line(Vector2(half.x, yy), Vector2(half.x, minf(yy + step, half.y)), sc2, 8.0)
		yy += step

	# Subtle drifting biome motes (dust, sparks, snow, energon)
	for m in _dust_motes:
		draw_circle(m["pos"], float(m["r"]), Color(mote_col.r, mote_col.g, mote_col.b, float(m["alpha"])))


func _octagon(radius: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in range(8):
		var ang := i * (TAU / 8.0) + PI / 8.0
		pts.append(Vector2.from_angle(ang) * radius)
	return pts
