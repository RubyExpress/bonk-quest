class_name RingSchedule
extends RefCounted
## Battle-royale ring: hold, then shrink linearly, stage by stage.

const DAMAGE_PER_SEC := 8
const DEFAULT_STAGES := [
	{"hold": 20.0, "shrink": 15.0, "to": 40.0},
	{"hold": 20.0, "shrink": 15.0, "to": 22.0},
	{"hold": 15.0, "shrink": 12.0, "to": 8.0},
	{"hold": 10.0, "shrink": 10.0, "to": 0.0},
]
## The big Brawl arena (starts at 90 m): about 2.5 minutes from first shrink to closed.
const BRAWL_STAGES := [
	{"hold": 25.0, "shrink": 20.0, "to": 62.0},
	{"hold": 20.0, "shrink": 18.0, "to": 38.0},
	{"hold": 18.0, "shrink": 15.0, "to": 18.0},
	{"hold": 12.0, "shrink": 12.0, "to": 0.0},
]

var start_radius := 60.0
var stages: Array


func _init(p_stages: Array = DEFAULT_STAGES, p_start := 60.0) -> void:
	stages = p_stages
	start_radius = p_start


func radius_at(t: float) -> float:
	var t0 := 0.0
	var r := start_radius
	for st in stages:
		if t < t0 + st.hold:
			return r
		t0 += st.hold
		if t < t0 + st.shrink:
			return lerpf(r, st.to, (t - t0) / st.shrink)
		t0 += st.shrink
		r = st.to
	return r


func total_time() -> float:
	var t := 0.0
	for st in stages:
		t += st.hold + st.shrink
	return t


func is_outside(p: Vector3, center: Vector3, t: float) -> bool:
	return Vector2(p.x - center.x, p.z - center.z).length() > radius_at(t)
