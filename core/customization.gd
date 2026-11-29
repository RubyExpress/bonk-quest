class_name Customization
extends RefCounted
## A player's look. Serializable to a plain Dictionary for disk and network.
## from_dict() never trusts its input: bad types and ranges fall back or clamp.

const NAME_MAX := 16
const HEAD_RANGE := Vector2(0.6, 2.0)
const HEIGHT_RANGE := Vector2(0.6, 1.6)
const BELLY_RANGE := Vector2(0.6, 1.6)
const COLORS := [
	Color("ff8fb1"), Color("ffb84d"), Color("ffe14d"), Color("7ddc6a"), Color("4dd8cf"),
	Color("5aa9ff"), Color("9b7bff"), Color("ff5c5c"), Color("f2f2f2"), Color("3b3355"),
]

var display_name := "Bean"
var body_color := Color("ff8fb1")
var head_scale := 1.0
var height := 1.0
var belly := 1.0
var hat: StringName = &"none"
var face: StringName = &"googly"
var weapon: StringName = &"baguette"


func to_dict() -> Dictionary:
	return {
		"display_name": display_name,
		"body_color": body_color.to_html(false),
		"head_scale": head_scale,
		"height": height,
		"belly": belly,
		"hat": String(hat),
		"face": String(face),
		"weapon": String(weapon),
	}


static func from_dict(d: Dictionary) -> Customization:
	var c := Customization.new()
	var n: Variant = d.get("display_name")
	if n is String:
		var s: String = n.strip_edges().left(NAME_MAX).strip_edges()
		if s != "":
			c.display_name = s
	var col: Variant = d.get("body_color")
	if col is String and Color.html_is_valid(col):
		c.body_color = Color.html(col)
	c.head_scale = _num(d.get("head_scale"), c.head_scale, HEAD_RANGE)
	c.height = _num(d.get("height"), c.height, HEIGHT_RANGE)
	c.belly = _num(d.get("belly"), c.belly, BELLY_RANGE)
	c.hat = _part(&"hat", d.get("hat"), c.hat)
	c.face = _part(&"face", d.get("face"), c.face)
	c.weapon = _part(&"weapon", d.get("weapon"), c.weapon)
	return c


static func random(rng: RandomNumberGenerator) -> Customization:
	var c := Customization.new()
	c.body_color = COLORS[rng.randi() % COLORS.size()]
	c.head_scale = rng.randf_range(0.7, 1.9)
	c.height = rng.randf_range(0.7, 1.5)
	c.belly = rng.randf_range(0.7, 1.5)
	c.hat = _pick(rng, PartCatalog.ids(&"hat"))
	c.face = _pick(rng, PartCatalog.ids(&"face"))
	c.weapon = _pick(rng, PartCatalog.ids(&"weapon"))
	return c


static func _num(v: Variant, fallback: float, r: Vector2) -> float:
	if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
		var f := float(v)
		if is_nan(f) or is_inf(f):
			return fallback
		return clampf(f, r.x, r.y)
	return fallback


static func _part(kind: StringName, v: Variant, fallback: StringName) -> StringName:
	if v is String or v is StringName:
		var id := StringName(v)
		if PartCatalog.is_valid(kind, id):
			return id
		return &"none" if kind == &"hat" else fallback
	return fallback


static func _pick(rng: RandomNumberGenerator, arr: Array) -> StringName:
	return arr[rng.randi() % arr.size()]
