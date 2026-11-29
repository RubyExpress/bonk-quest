class_name AttackRunner
extends RefCounted
## Runs one attack at a time through windup → active → recovery, with light-combo buffering.

enum Phase { IDLE, WINDUP, ACTIVE, RECOVERY }

var current: AttackDef
var phase: int = Phase.IDLE
var phase_time := 0.0
var swing_id := 0 ## increments per swing; hitboxes use it to hit each target once
var _buffered := false


func try_start(id: StringName, stats: CombatStats) -> bool:
	if phase != Phase.IDLE:
		return false
	var d := Attacks.get_def(id)
	if d == null or not stats.spend(d.stamina_cost):
		return false
	_begin(d)
	return true


func buffer_light() -> void:
	if phase == Phase.RECOVERY or phase == Phase.ACTIVE:
		_buffered = true


func cancel() -> void:
	phase = Phase.IDLE
	current = null
	_buffered = false


## Fraction 0..1 through the current phase.
func phase_progress() -> float:
	if current == null:
		return 0.0
	var plen := _phase_len()
	return clampf(phase_time / plen, 0.0, 1.0) if plen > 0.0 else 1.0


func tick(dt: float, stats: CombatStats = null) -> int:
	if phase == Phase.IDLE:
		return phase
	phase_time += dt
	while phase != Phase.IDLE and phase_time >= _phase_len():
		phase_time -= _phase_len()
		match phase:
			Phase.WINDUP:
				phase = Phase.ACTIVE
			Phase.ACTIVE:
				phase = Phase.RECOVERY
			Phase.RECOVERY:
				var nxt := current.next_light
				var chained := false
				if _buffered and nxt != &"" and stats != null:
					var d := Attacks.get_def(nxt)
					if stats.spend(d.stamina_cost):
						_begin(d)
						chained = true
				if not chained:
					cancel()
				break
	return phase


func _begin(d: AttackDef) -> void:
	current = d
	phase = Phase.WINDUP
	phase_time = 0.0
	swing_id += 1
	_buffered = false


func _phase_len() -> float:
	match phase:
		Phase.WINDUP:
			return current.windup
		Phase.ACTIVE:
			return current.active
		Phase.RECOVERY:
			return current.recovery
	return 0.0
