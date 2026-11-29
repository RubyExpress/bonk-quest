class_name Toon
extends RefCounted
## Material factory for the game's toon look.

const TOON_SHADER := preload("res://fx/toon.gdshader")
const OUTLINE_SHADER := preload("res://fx/outline.gdshader")
const OUTLINE_COLOR := Color(0.09, 0.06, 0.14)


static func material(color: Color, outline := false, thickness := 0.03) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = TOON_SHADER
	m.set_shader_parameter("albedo", color)
	if outline:
		var o := ShaderMaterial.new()
		o.shader = OUTLINE_SHADER
		o.set_shader_parameter("thickness", thickness)
		o.set_shader_parameter("outline_color", OUTLINE_COLOR)
		m.next_pass = o
	return m


static func checker(color: Color, tile := 2.0) -> ShaderMaterial:
	var m := material(color)
	m.set_shader_parameter("checker_scale", tile)
	return m


## Palette: bright, saturated, slightly candy.
const PALETTE := {
	"grass": Color(0.42, 0.78, 0.38),
	"sand": Color(0.98, 0.86, 0.6),
	"stone": Color(0.72, 0.7, 0.82),
	"pink": Color(1.0, 0.55, 0.7),
	"orange": Color(1.0, 0.62, 0.25),
	"teal": Color(0.25, 0.8, 0.78),
	"purple": Color(0.6, 0.45, 0.95),
	"yellow": Color(1.0, 0.86, 0.25),
	"red": Color(0.95, 0.3, 0.3),
	"wood": Color(0.78, 0.55, 0.35),
}
