class_name CombatStats
extends RefCounted
## Health and stamina. Souls-style: any action is allowed while stamina > 0.

signal died

var max_health := 100
var health := 100
var max_stamina := 100.0
var stamina := 100.0
var regen_per_sec := 35.0
var regen_delay := 0.6
var damage_mult := 1.0

var _since_spend := 999.0
var _dead := false


func spend(cost: float) -> bool:
	if stamina <= 0.0:
		return false
	stamina = maxf(0.0, stamina - cost)
	_since_spend = 0.0
	return true


func tick(dt: float) -> void:
	_since_spend += dt
	if _since_spend >= regen_delay:
		stamina = minf(max_stamina, stamina + regen_per_sec * dt)


func take_damage(amount: int, invulnerable: bool) -> int:
	if invulnerable or _dead or amount <= 0:
		return 0
	var applied := mini(amount, health)
	health -= applied
	if health <= 0 and not _dead:
		_dead = true
		died.emit()
	return applied


func is_dead() -> bool:
	return _dead


func heal_full() -> void:
	health = max_health
	stamina = max_stamina
	_dead = false
