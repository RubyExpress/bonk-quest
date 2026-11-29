class_name MovementTuning
extends Resource
## All movement numbers in one place (meters, seconds).

@export var walk_speed := 6.0
@export var sprint_speed := 9.5
@export var ground_accel := 60.0
@export var air_accel := 20.0
@export var jump_velocity := 9.0
@export var double_jump_velocity := 8.0
@export var gravity := 25.0
@export var fall_gravity_mult := 1.6
@export var coyote_time := 0.12
@export var jump_buffer_time := 0.12

@export var dodge_speed := 13.0
@export var dodge_time := 0.35
@export var dodge_iframes := 0.25
@export var dodge_cooldown := 0.15

@export var dash_speed := 16.0
@export var dash_time := 0.18

@export var slide_min_speed := 8.0
@export var slide_start_speed := 11.0
@export var slide_friction := 8.0
@export var slide_max_time := 0.7
@export var slide_end_speed := 4.0
