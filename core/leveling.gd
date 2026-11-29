class_name Leveling
extends RefCounted
## XP, levels and stat points. Stats are re-applied from base values each time.

const BASE_HEALTH := 100
const BASE_STAMINA := 100.0
const PER_VIGOR := 10
const PER_ENDURANCE := 8.0
const PER_STRENGTH := 0.08
const STATS := [&"vigor", &"endurance", &"strength"]

var level := 1
var xp := 0
var unspent := 0
var points := {&"vigor": 0, &"endurance": 0, &"strength": 0}


static func xp_to_next(lvl: int) -> int:
	return 50 + 25 * (lvl - 1)


func add_xp(n: int) -> int:
	if n <= 0:
		return 0
	xp += n
	var gained := 0
	while xp >= xp_to_next(level):
		xp -= xp_to_next(level)
		level += 1
		unspent += 1
		gained += 1
	return gained


func spend(stat: StringName) -> bool:
	if unspent <= 0 or not points.has(stat):
		return false
	points[stat] += 1
	unspent -= 1
	return true


func apply_to(s: CombatStats) -> void:
	var hp_ratio := float(s.health) / float(maxi(s.max_health, 1))
	s.max_health = BASE_HEALTH + PER_VIGOR * points[&"vigor"]
	s.max_stamina = BASE_STAMINA + PER_ENDURANCE * points[&"endurance"]
	s.damage_mult = 1.0 + PER_STRENGTH * points[&"strength"]
	if not s.is_dead():
		s.health = clampi(int(round(hp_ratio * s.max_health)), 1, s.max_health)


func to_dict() -> Dictionary:
	return {"level": level, "xp": xp, "unspent": unspent, "points": points.duplicate()}


func load_dict(d: Dictionary) -> void:
	level = maxi(1, int(d.get("level", 1)))
	xp = maxi(0, int(d.get("xp", 0)))
	unspent = maxi(0, int(d.get("unspent", 0)))
	var p: Variant = d.get("points", {})
	if p is Dictionary:
		for k in points.keys():
			points[k] = maxi(0, int(p.get(k, p.get(String(k), 0))))
