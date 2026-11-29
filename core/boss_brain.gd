class_name BossBrain
extends RefCounted
## Lord Quackington's attack picker. Pure: give it distance, hp ratio and the clock.

const BASE_COOLDOWN := 1.6
const PHASE2_MULT := 0.7
const SPIN_RANGE := 5.0
## Seconds each attack occupies (telegraph + action) before the cooldown starts.
const DURATION := {&"slam": 1.7, &"charge": 1.9, &"spin": 1.1, &"squeak_rain": 2.4}

var rng := RandomNumberGenerator.new()
var history: Array[StringName] = []
var next_time := 0.0
var phase2 := false


func _init(seed_value: int) -> void:
	rng.seed = seed_value


func choose(dist: float, hp_ratio: float, time: float) -> StringName:
	if hp_ratio < 0.5:
		phase2 = true
	if time < next_time:
		return &""
	var pick: StringName
	if dist < SPIN_RANGE and not _would_triple(&"spin"):
		pick = &"spin"
	else:
		pick = _weighted(dist)
	history.append(pick)
	if history.size() > 4:
		history.pop_front()
	var cd := BASE_COOLDOWN * (PHASE2_MULT if phase2 else 1.0)
	next_time = time + DURATION[pick] + cd
	return pick


func _weighted(dist: float) -> StringName:
	var table := {&"slam": 0.45, &"charge": 0.55}
	if phase2:
		table = {&"slam": 0.35, &"charge": 0.4, &"squeak_rain": 0.25}
	if dist < SPIN_RANGE:
		table[&"spin"] = 0.5
	for k in table.keys():
		if _would_triple(k):
			table.erase(k)
	var total := 0.0
	for k in table:
		total += table[k]
	var r := rng.randf() * total
	for k in table:
		r -= table[k]
		if r <= 0.0:
			return k
	return table.keys()[-1]


func _would_triple(a: StringName) -> bool:
	var n := history.size()
	return n >= 2 and history[n - 1] == a and history[n - 2] == a
