class_name Attacks
extends RefCounted
## The shared moveset. Weapons get scaled variants of it (see Weapons and variant()).

static var _defs := {}


static func get_def(id: StringName) -> AttackDef:
	if _defs.is_empty():
		_build_base()
	if not _defs.has(id) and String(id).contains("@"):
		_add_variant(id)
	return _defs.get(id)


## Attack id for a weapon: "light1@spoon". The baguette uses the base attacks.
static func variant(base: StringName, weapon: StringName) -> StringName:
	if weapon == &"baguette" or weapon == &"" or not Weapons.STATS.has(weapon):
		return base
	return StringName("%s@%s" % [base, weapon])


static func base_id(id: StringName) -> StringName:
	var s := String(id)
	var at := s.find("@")
	return StringName(s.left(at)) if at >= 0 else id


static func _add_variant(id: StringName) -> void:
	var parts := String(id).split("@")
	var base: AttackDef = _defs.get(StringName(parts[0]))
	if base == null or not Weapons.STATS.has(StringName(parts[1])):
		return
	var weapon := StringName(parts[1])
	var w := Weapons.get_stats(weapon)
	var d := AttackDef.make(id, int(round(base.damage * w.damage)), base.stamina_cost,
		base.windup / w.speed, base.active / w.speed, base.recovery / w.speed,
		base.knockback * w.knockback, base.hitstop,
		variant(base.next_light, weapon) if base.next_light != &"" else &"", base.heavy)
	_add(d)


static func _build_base() -> void:
	_add(AttackDef.make(&"light1", 10, 12.0, 0.12, 0.10, 0.22, 3.0, 0.05, &"light2"))
	_add(AttackDef.make(&"light2", 10, 12.0, 0.10, 0.10, 0.22, 3.0, 0.05, &"light3"))
	_add(AttackDef.make(&"light3", 16, 12.0, 0.16, 0.12, 0.35, 8.0, 0.08))
	_add(AttackDef.make(&"heavy", 25, 25.0, 0.40, 0.15, 0.45, 10.0, 0.12, &"", true))
	# Minion poke: weaker and slower so goblins are readable.
	_add(AttackDef.make(&"minion_poke", 8, 10.0, 0.35, 0.10, 0.4, 2.5, 0.04))
	# Boss and environment damage (never started by an AttackRunner).
	_add(AttackDef.make(&"boss_slam", 30, 0.0, 0, 0, 0, 12.0, 0.1, &"", true))
	_add(AttackDef.make(&"boss_charge", 25, 0.0, 0, 0, 0, 14.0, 0.1, &"", true))
	_add(AttackDef.make(&"boss_spin", 20, 0.0, 0, 0, 0, 10.0, 0.08))
	_add(AttackDef.make(&"boss_duckling", 15, 0.0, 0, 0, 0, 5.0, 0.05))
	_add(AttackDef.make(&"fall", 9999, 0.0, 0, 0, 0, 0.0, 0.0))
	_add(AttackDef.make(&"ring", 8, 0.0, 0, 0, 0, 0.0, 0.0))
	_add(AttackDef.make(&"hammer", 10, 0.0, 0, 0, 0, 15.0, 0.08))
	_add(AttackDef.make(&"arrow", 12, 0.0, 0, 0, 0, 5.0, 0.05))


static func _add(d: AttackDef) -> void:
	_defs[d.id] = d
