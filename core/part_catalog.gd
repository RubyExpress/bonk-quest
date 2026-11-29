class_name PartCatalog
extends RefCounted
## Every cosmetic part id, with display names.

const HATS := {
	&"none": "No Hat", &"cone": "Party Cone", &"viking": "Viking Horns", &"propeller": "Propeller Cap",
	&"traffic_cone": "Traffic Cone", &"crown": "Tiny Crown", &"chef": "Chef Hat",
}
const FACES := {
	&"googly": "Googly Eyes", &"derp": "Derp", &"angry": "Angry Brows", &"sleepy": "Sleepy", &"shades": "Cool Shades",
}
const WEAPONS := {
	&"baguette": "Baguette", &"fish": "Rubber Fish", &"spoon": "Giant Spoon", &"pool_noodle": "Pool Noodle",
}


static func table(kind: StringName) -> Dictionary:
	match kind:
		&"hat":
			return HATS
		&"face":
			return FACES
		&"weapon":
			return WEAPONS
	return {}


static func ids(kind: StringName) -> Array:
	return table(kind).keys()


static func is_valid(kind: StringName, id: StringName) -> bool:
	return table(kind).has(id)


static func display_name(kind: StringName, id: StringName) -> String:
	return table(kind).get(id, String(id))
