extends TestCase
## Movement model tests. A tiny fake world: flat floor at y=0, no walls.

const FWD := Vector3(0, 0, -1)


func _input(wish := Vector3.ZERO, sprint := false, jump := false, dodge := false, crouch := false) -> MoveInput:
	var i := MoveInput.new()
	i.wish_dir = wish
	i.sprint = sprint
	i.jump_pressed = jump
	i.dodge_pressed = dodge
	i.crouch_pressed = crouch
	return i


## Runs the model for `seconds`. input_fn(t: float, s: MoveState) -> MoveInput.
func sim(seconds: float, dt: float, input_fn: Callable, s: MoveState = null) -> Dictionary:
	var model := MovementModel.new()
	if s == null:
		s = MoveState.new()
		s.on_floor = true
	var pos := Vector3.ZERO
	var events: Array = []
	var apex := 0.0
	var t := 0.0
	var steps := int(round(seconds / dt))
	for k in steps:
		var ev := model.step(s, input_fn.call(t, s), dt)
		for e in ev:
			events.append([t, e])
		pos += s.velocity * dt
		if pos.y <= 0.0 and s.velocity.y <= 0.0:
			pos.y = 0.0
			s.velocity.y = 0.0
			s.on_floor = true
		else:
			s.on_floor = false
		apex = maxf(apex, pos.y)
		t += dt
	return {"state": s, "pos": pos, "events": events, "apex": apex}


func _has(events: Array, name: StringName) -> bool:
	for e in events:
		if e[1] == name:
			return true
	return false


func _count(events: Array, name: StringName) -> int:
	var n := 0
	for e in events:
		if e[1] == name:
			n += 1
	return n


func _hspeed(s: MoveState) -> float:
	return Vector2(s.velocity.x, s.velocity.z).length()


func test_reaches_walk_speed() -> void:
	var r := sim(1.0, 1.0 / 60.0, func(_t, _s): return _input(FWD))
	assert_near(_hspeed(r.state), 6.0, 0.05)


func test_sprint_reaches_sprint_speed() -> void:
	var r := sim(1.0, 1.0 / 60.0, func(_t, _s): return _input(FWD, true))
	assert_near(_hspeed(r.state), 9.5, 0.05)


func test_jump_from_ground() -> void:
	var model := MovementModel.new()
	var s := MoveState.new()
	s.on_floor = true
	var ev := model.step(s, _input(Vector3.ZERO, false, true), 1.0 / 60.0)
	assert_true(&"jumped" in ev, "jumped event")
	assert_near(s.velocity.y, 9.0, 0.5, "jump velocity (one frame of gravity allowed)")


func test_double_jump_once() -> void:
	# Press jump at t=0 (ground), t=0.2 (air: double), t=0.4 (air: nothing).
	var r := sim(0.5, 1.0 / 60.0, func(t, _s):
		var press: bool = absf(t - 0.0) < 0.001 or absf(t - 0.2) < 0.008 or absf(t - 0.4) < 0.008
		return _input(Vector3.ZERO, false, press))
	assert_eq(_count(r.events, &"jumped"), 1)
	assert_eq(_count(r.events, &"double_jumped"), 1)


func test_coyote_jump() -> void:
	var model := MovementModel.new()
	var s := MoveState.new()
	s.on_floor = true
	model.step(s, _input(), 1.0 / 60.0)
	s.on_floor = false
	for k in 6: # 0.1 s after leaving the floor
		model.step(s, _input(), 1.0 / 60.0)
	var ev := model.step(s, _input(Vector3.ZERO, false, true), 1.0 / 60.0)
	assert_true(&"jumped" in ev, "coyote press counts as a ground jump")

	var s2 := MoveState.new()
	s2.on_floor = true
	model.step(s2, _input(), 1.0 / 60.0)
	s2.on_floor = false
	for k in 12: # 0.2 s: too late for coyote
		model.step(s2, _input(), 1.0 / 60.0)
	var ev2 := model.step(s2, _input(Vector3.ZERO, false, true), 1.0 / 60.0)
	assert_true(&"double_jumped" in ev2, "late press becomes the double jump")


func test_jump_buffer() -> void:
	var model := MovementModel.new()
	var s := MoveState.new()
	s.on_floor = false
	s.jumps_used = 2 # no air jumps left
	s.velocity = Vector3(0, -5, 0)
	model.step(s, _input(Vector3.ZERO, false, true), 1.0 / 60.0) # press in the air
	for k in 5:
		model.step(s, _input(), 1.0 / 60.0) # ~0.1 s before landing
	s.on_floor = true
	var ev := model.step(s, _input(), 1.0 / 60.0)
	assert_true(&"jumped" in ev, "buffered press jumps on landing frame")


func test_dodge_iframes() -> void:
	var model := MovementModel.new()
	var s := MoveState.new()
	s.on_floor = true
	var ev := model.step(s, _input(FWD, false, false, true), 1.0 / 60.0)
	assert_true(&"dodged" in ev)
	for k in 5: # ~0.1 s
		model.step(s, _input(), 1.0 / 60.0)
	assert_true(s.is_invulnerable(), "invulnerable at 0.1 s")
	assert_near(_hspeed(s), 13.0, 0.3)
	for k in 12: # ~0.3 s
		model.step(s, _input(), 1.0 / 60.0)
	assert_true(not s.is_invulnerable(), "vulnerable again at 0.3 s")

	var s2 := MoveState.new()
	s2.on_floor = true
	var blocked := _input(FWD, false, false, true)
	blocked.can_dodge = false
	var ev2 := model.step(s2, blocked, 1.0 / 60.0)
	assert_true(not (&"dodged" in ev2), "can_dodge=false blocks the dodge")


func test_dodge_without_input_goes_backwards() -> void:
	var model := MovementModel.new()
	var s := MoveState.new()
	s.on_floor = true
	s.facing = FWD
	model.step(s, _input(Vector3.ZERO, false, false, true), 1.0 / 60.0)
	assert_true(s.velocity.z > 5.0, "backstep moves opposite facing")


func test_air_dash_once_per_airtime() -> void:
	var r := sim(1.2, 1.0 / 60.0, func(t, _s):
		var jump: bool = t < 0.001
		var dash: bool = absf(t - 0.15) < 0.008 or absf(t - 0.4) < 0.008
		return _input(FWD, false, jump, dash))
	assert_eq(_count(r.events, &"dashed"), 1, "only one dash per airtime")
	assert_true(_has(r.events, &"landed"))
	# After landing the dash is available again.
	assert_true(r.state.dash_available, "dash restored on landing")


func test_dash_ignores_gravity() -> void:
	var model := MovementModel.new()
	var s := MoveState.new()
	s.on_floor = false
	s.velocity = Vector3(0, 2, 0)
	model.step(s, _input(FWD, false, false, true), 1.0 / 60.0)
	for k in 5:
		model.step(s, _input(FWD), 1.0 / 60.0)
	assert_eq(s.mode, MoveState.Mode.DASH)
	assert_near(s.velocity.y, 0.0, 0.001)
	assert_near(_hspeed(s), 16.0, 0.3)


func test_slide_needs_speed() -> void:
	var walk := sim(1.2, 1.0 / 60.0, func(t, _s): return _input(FWD, false, false, false, t > 1.0 and t < 1.02))
	assert_true(not _has(walk.events, &"slid"), "no slide from a walk")
	var r := sim(2.0, 1.0 / 60.0, func(t, _s): return _input(FWD, true, false, false, t > 1.0 and t < 1.02))
	assert_true(_has(r.events, &"slid"), "sprint + crouch slides")
	assert_true(r.state.mode != MoveState.Mode.SLIDE, "slide over by 0.7 s")


func test_framerate_independence() -> void:
	var run: Callable = func(_t, _s): return _input(FWD)
	var a := sim(1.0, 1.0 / 60.0, run)
	var b := sim(1.0, 1.0 / 144.0, run)
	var da := Vector2(a.pos.x, a.pos.z).length()
	var db := Vector2(b.pos.x, b.pos.z).length()
	assert_near(da / db, 1.0, 0.02, "distance 60 vs 144 Hz")
	var jump: Callable = func(t, _s): return _input(Vector3.ZERO, false, t < 0.0001)
	var ja := sim(1.0, 1.0 / 60.0, jump)
	var jb := sim(1.0, 1.0 / 144.0, jump)
	assert_near(ja.apex / jb.apex, 1.0, 0.03, "apex 60 vs 144 Hz")
