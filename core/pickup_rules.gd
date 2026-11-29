class_name PickupRules
extends RefCounted
## What each pickup does and who may take it. The host applies these; nobody else decides.

const HEAL_AMOUNT := 50
const BUFF_TIME := 10.0
const RESPAWN_TIME := 25.0
const LIFE_RESPAWN_TIME := 45.0
const MALLET_DELAY := 30.0
const DROP_LIFETIME := 30.0
const TAKE_RADIUS := 1.3
const REGULAR_WEAPONS := [&"baguette", &"fish", &"spoon", &"pool_noodle"]


static func can_take(kind: StringName, a: Actor, weapon := &"") -> bool:
	if a == null or a.is_dead():
		return false
	match kind:
		&"heal":
			return a.stats.health < a.stats.max_health
		&"life":
			return not a.has_life
		&"weapon", &"mallet":
			return weapon != a.weapon
	return true


## What a spot of this category holds when it (re)stocks: {kind, weapon}.
static func roll(cat: StringName, rng: RandomNumberGenerator) -> Dictionary:
	match cat:
		&"power":
			return {"kind": &"speed" if rng.randf() < 0.5 else &"bonk", "weapon": &""}
		&"weapon":
			return {"kind": &"weapon", "weapon": REGULAR_WEAPONS[rng.randi() % REGULAR_WEAPONS.size()]}
		&"mallet":
			return {"kind": &"mallet", "weapon": &"mega_mallet"}
	return {"kind": cat, "weapon": &""}


static func respawn_time(kind: StringName) -> float:
	return LIFE_RESPAWN_TIME if kind == &"life" else RESPAWN_TIME


static func label(kind: StringName, weapon: StringName) -> String:
	match kind:
		&"heal":
			return "Heal"
		&"speed":
			return "Speed"
		&"bonk":
			return "Big Bonk"
		&"life":
			return "Extra Life"
	return PartCatalog.weapon_name(weapon)
