class_name AttackDef
extends Resource
## One swing: damage and timings in seconds.

@export var id: StringName
@export var damage := 10
@export var stamina_cost := 12.0
@export var windup := 0.12
@export var active := 0.1
@export var recovery := 0.22
@export var knockback := 3.0
@export var hitstop := 0.05
@export var next_light: StringName = &""
@export var heavy := false


static func make(p_id: StringName, dmg: int, cost: float, w: float, a: float, r: float, kb: float,
		stop := 0.05, nxt: StringName = &"", is_heavy := false) -> AttackDef:
	var d := AttackDef.new()
	d.id = p_id
	d.damage = dmg
	d.stamina_cost = cost
	d.windup = w
	d.active = a
	d.recovery = r
	d.knockback = kb
	d.hitstop = stop
	d.next_light = nxt
	d.heavy = is_heavy
	return d
