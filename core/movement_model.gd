class_name MovementModel
extends RefCounted
## Pure movement rules. The caller sets state.on_floor before step() and applies
## state.velocity with move_and_slide() after, writing the result back.

const M := MoveState.Mode

var tuning: MovementTuning


func _init(t: MovementTuning = null) -> void:
	tuning = t if t != null else MovementTuning.new()


func step(s: MoveState, i: MoveInput, dt: float) -> Array[StringName]:
	var T := tuning
	var ev: Array[StringName] = []
	s.mode_time += dt
	s.invuln_left = maxf(0.0, s.invuln_left - dt)
	s.dodge_cooldown_left = maxf(0.0, s.dodge_cooldown_left - dt)
	s.jump_buffer = maxf(0.0, s.jump_buffer - dt)
	if i.jump_pressed:
		s.jump_buffer = T.jump_buffer_time

	# Floor bookkeeping and landing.
	if s.on_floor:
		if s.mode == M.AIR or s.mode == M.DASH:
			_set_mode(s, M.GROUND)
			ev.append(&"landed")
		s.time_since_floor = 0.0
		s.jumps_used = 0
		s.dash_available = true
	else:
		s.time_since_floor += dt
		if s.mode == M.GROUND or s.mode == M.SLIDE:
			_set_mode(s, M.AIR)

	var wish := i.wish_dir
	wish.y = 0.0
	if wish.length() > 1.0:
		wish = wish.normalized()
	if wish.length() > 0.01 and s.mode != M.DODGE and s.mode != M.DASH:
		s.facing = wish.normalized()

	# Start dodge (ground) or air dash.
	if i.dodge_pressed and i.can_dodge:
		var grounded := s.on_floor and (s.mode == M.GROUND or s.mode == M.SLIDE)
		if grounded and s.dodge_cooldown_left <= 0.0:
			s.dodge_dir = wish.normalized() if wish.length() > 0.01 else -s.facing
			_set_mode(s, M.DODGE)
			s.invuln_left = T.dodge_iframes
			s.facing = s.dodge_dir if wish.length() > 0.01 else s.facing
			ev.append(&"dodged")
		elif not s.on_floor and s.mode == M.AIR and s.dash_available:
			s.dodge_dir = wish.normalized() if wish.length() > 0.01 else s.facing
			s.dash_available = false
			s.facing = s.dodge_dir
			_set_mode(s, M.DASH)
			ev.append(&"dashed")

	# Start slide.
	var hspeed := Vector2(s.velocity.x, s.velocity.z).length()
	if i.crouch_pressed and s.mode == M.GROUND and s.on_floor and i.sprint and hspeed >= T.slide_min_speed:
		var dir := Vector3(s.velocity.x, 0, s.velocity.z).normalized()
		var sp := maxf(hspeed, T.slide_start_speed)
		s.velocity.x = dir.x * sp
		s.velocity.z = dir.z * sp
		_set_mode(s, M.SLIDE)
		ev.append(&"slid")

	match s.mode:
		M.GROUND, M.AIR:
			var sprinting := i.sprint and i.can_sprint and wish.length() > 0.01
			var target := wish * (T.sprint_speed if sprinting else T.walk_speed)
			var h := Vector2(s.velocity.x, s.velocity.z)
			if s.mode == M.GROUND:
				h = h.move_toward(Vector2(target.x, target.z), T.ground_accel * dt)
			elif wish.length() > 0.01:
				h = h.move_toward(Vector2(target.x, target.z), T.air_accel * dt)
			s.velocity.x = h.x
			s.velocity.z = h.y
		M.DODGE:
			s.velocity.x = s.dodge_dir.x * T.dodge_speed
			s.velocity.z = s.dodge_dir.z * T.dodge_speed
			if s.mode_time >= T.dodge_time:
				s.velocity.x = s.dodge_dir.x * T.walk_speed
				s.velocity.z = s.dodge_dir.z * T.walk_speed
				s.dodge_cooldown_left = T.dodge_cooldown
				_set_mode(s, M.GROUND if s.on_floor else M.AIR)
		M.DASH:
			s.velocity = s.dodge_dir * T.dash_speed
			s.velocity.y = 0.0
			if s.mode_time >= T.dash_time:
				var keep := maxf(T.walk_speed, 9.0)
				s.velocity.x = s.dodge_dir.x * keep
				s.velocity.z = s.dodge_dir.z * keep
				_set_mode(s, M.AIR)
		M.SLIDE:
			var hv := Vector2(s.velocity.x, s.velocity.z)
			var sp := maxf(0.0, hv.length() - T.slide_friction * dt)
			hv = hv.normalized() * sp
			s.velocity.x = hv.x
			s.velocity.z = hv.y
			if s.mode_time >= T.slide_max_time or sp < T.slide_end_speed:
				_set_mode(s, M.GROUND)

	# Gravity (dash floats).
	if s.mode != M.DASH:
		var g := T.gravity * (T.fall_gravity_mult if s.velocity.y < 0.0 else 1.0)
		s.velocity.y -= g * dt

	# Jumps: ground (incl. coyote) or one air jump. Not while dodging/dashing.
	if s.jump_buffer > 0.0 and s.mode != M.DODGE and s.mode != M.DASH:
		var can_ground_jump := s.jumps_used == 0 and (s.on_floor or s.time_since_floor <= T.coyote_time)
		if can_ground_jump:
			_jump(s, T.jump_velocity, dt)
			s.jumps_used = 1
			ev.append(&"jumped")
		elif s.jumps_used < 2:
			_jump(s, T.double_jump_velocity, dt)
			s.jumps_used = 2
			ev.append(&"double_jumped")
	return ev


func _jump(s: MoveState, v: float, dt: float) -> void:
	# Half a step of gravity keeps apex height identical at any tick rate.
	s.velocity.y = v - 0.5 * tuning.gravity * dt
	s.jump_buffer = 0.0
	s.on_floor = false
	s.time_since_floor = tuning.coyote_time + 1.0
	_set_mode(s, M.AIR)


func _set_mode(s: MoveState, m: int) -> void:
	s.mode = m
	s.mode_time = 0.0
