class_name Hazards
extends RefCounted
## Where moving hazards are at a given course time. Every peer calls these with the shared
## course clock, so platforms and hammers line up on both computers.

const HAMMER_SWING := deg_to_rad(70.0)


## Smooth back-and-forth between a and b: at a when t = 0, at b at half the period.
static func platform_pos(a: Vector3, b: Vector3, period: float, t: float) -> Vector3:
	var w := 0.5 - 0.5 * cos(TAU * t / period)
	return a.lerp(b, w)


## Pendulum angle in radians (±70°), zero at the bottom of the swing.
static func hammer_angle(period: float, phase: float, t: float) -> float:
	return HAMMER_SWING * sin(TAU * (t / period + phase))


static func hammer_basis(h: Dictionary, t: float) -> Basis:
	return Basis(h.axis, hammer_angle(h.period, h.phase, t))


static func hammer_head(h: Dictionary, t: float) -> Vector3:
	return h.pivot + hammer_basis(h, t) * Vector3(0, -h.length, 0)
