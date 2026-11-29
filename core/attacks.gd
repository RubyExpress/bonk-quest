class_name Attacks
extends RefCounted
## The shared moveset (all weapons use it for now).

static var _defs := {}


static func get_def(id: StringName) -> AttackDef:
	if _defs.is_empty():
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
	return _defs.get(id)


static func _add(d: AttackDef) -> void:
	_defs[d.id] = d
