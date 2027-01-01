class_name FloatingText
extends Node2D

var _text := ""
var _color := Color.WHITE
var _age := 0.0
var _duration := 0.75
var _label: Label


static func spawn(parent: Node, pos: Vector2, text: String, color: Color = Color.WHITE, font_size: int = 20) -> void:
	var node := FloatingText.new()
	node.global_position = pos
	node._text = text
	node._color = color
	node.z_index = 40
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.1, 0.9))
	lbl.add_theme_constant_override("outline_size", 5)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.position = Vector2(-60, -16)
	lbl.size = Vector2(120, 32)
	node._label = lbl
	node.add_child(lbl)
	parent.add_child(node)


func _process(delta: float) -> void:
	_age += delta
	if _age >= _duration:
		queue_free()
		return
	position.y -= 48.0 * delta
	var t := _age / _duration
	modulate.a = clampf(1.0 - t * t, 0.0, 1.0)
