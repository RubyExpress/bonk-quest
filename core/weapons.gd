class_name Weapons
extends RefCounted
## How each weapon changes the shared moveset. Multipliers on the base attacks:
## damage, speed (higher = faster swings), reach (hitbox size and distance), knockback.

const STATS := {
	&"baguette": {"damage": 1.0, "speed": 1.0, "reach": 1.0, "knockback": 1.0},
	&"fish": {"damage": 0.75, "speed": 1.35, "reach": 0.9, "knockback": 0.8},
	&"spoon": {"damage": 1.3, "speed": 0.75, "reach": 1.0, "knockback": 1.6},
	&"pool_noodle": {"damage": 0.9, "speed": 1.0, "reach": 1.45, "knockback": 0.9},
	&"mega_mallet": {"damage": 1.6, "speed": 0.95, "reach": 1.2, "knockback": 1.8},
}


static func get_stats(id: StringName) -> Dictionary:
	return STATS.get(id, STATS[&"baguette"])


## Extra distance the host allows for a weapon's longer reach (hitbox offset and radius both grow).
static func extra_reach(id: StringName) -> float:
	return maxf(0.0, (float(get_stats(id).reach) - 1.0) * 2.0)
