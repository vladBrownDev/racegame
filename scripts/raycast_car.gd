class_name RaycastCar
extends RigidBody3D

@export var max_steer: float = 0.5
@export var steer_speed: float = 5.0
@export var max_brake_force: float = 2500.0

@export_group("Engine")
@export var max_torque: float = 250.0
@export var max_engine_rpm: float = 6500.0
@export var rpm_idle: float = 900.0
@export var torque_curve: Curve
@export var engine_drag: float = 0.004
@export var engine_brake: float = 2.0
@export var engine_moment: float = 1.2
@export var low_rpm_torque_factor: float = 0.55
@export var redline_torque_factor: float = 1.12
@export var engine_sound: AudioStream

@export_group("Drivetrain")
@export var gear_ratios: Array[float] = [3.794, 2.324, 1.624, 1.271, 1.0, 0.794]
@export var final_drive: float = 3.77
@export var reverse_ratio: float = 3.9

@export_group("Grip")
@export var constant_grip: float = 1.15
@export var centripetal_force_scale: float = 1.0
@export var min_centripetal_speed: float = 1.0

const AV_2_RPM: float = 60.0 / TAU

var throttle_input: float = 0.0
var steering_input: float = 0.0
var brake_input: float = 0.0
var steering_amount: float = 0.0
var selected_gear: int = 1
var drag_torque: float = 0.0
var torque_out: float = 0.0
var net_engine_torque: float = 0.0
var engine_angular_acceleration: float = 0.0
var brake_force: float = 0.0
var rpm: float = 900.0
var speedo: int = 0
var speed_kmh: float = 0.0
var speed_mph: float = 0.0
var transmission_rpm: float = 0.0
var drive_inertia: float = 0.0
var wheel_radius: float = 0.34
var wheel_base: float = 2.5
var avg_rear_spin: float = 0.0
var avg_front_spin: float = 0.0
var turn_radius: float = 0.0
var centripetal_force: float = 0.0
var grip_force_limit: float = 0.0

@onready var wheel_fl = $WheelFL
@onready var wheel_fr = $WheelFR
@onready var wheel_bl = $WheelBL
@onready var wheel_br = $WheelBR
@onready var audioplayer: AudioStreamPlayer3D = $EngineSound


func _ready() -> void:
	rpm = rpm_idle
	wheel_radius = wheel_fl.wheel_radius
	wheel_base = absf(wheel_fl.position.z - wheel_bl.position.z)
	can_sleep = false


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("shift_up"):
		shift_up()
	if event.is_action_pressed("shift_down"):
		shift_down()


func _process(_delta: float) -> void:
	brake_input = Input.get_action_strength("brake")
	steering_input = Input.get_action_strength("steer_left") - Input.get_action_strength("steer_right")
	throttle_input = Input.get_action_strength("accelerate")
	brake_force = max_brake_force * brake_input * 0.25
	_update_speed_values()
	_update_engine_sound()


func _physics_process(delta: float) -> void:
	steering_amount = move_toward(steering_amount, steering_input, steer_speed * delta)
	wheel_fl.steer(steering_amount, max_steer)
	wheel_fr.steer(steering_amount, max_steer)

	wheel_bl.apply_forces(delta)
	wheel_br.apply_forces(delta)
	wheel_fl.apply_forces(delta)
	wheel_fr.apply_forces(delta)
	_apply_centripetal_grip()
	_update_speed_values()

	if selected_gear == 0:
		_update_engine_rotation(delta)
		if rpm >= max_engine_rpm:
			torque_out = 0.0
			rpm = max_engine_rpm
		_freewheel(delta)
	else:
		_sync_engine_to_transmission()
		_update_engine_torque()
		_engage(delta)

	rpm = clampf(rpm, rpm_idle, max_engine_rpm)


func _engine_torque(r_p_m: float) -> float:
	var rpm_factor := clampf(r_p_m / max_engine_rpm, 0.0, 1.0)
	var torque_factor := 1.0
	if torque_curve:
		torque_factor = torque_curve.sample_baked(rpm_factor)
	else:
		torque_factor = _default_torque_factor(rpm_factor)
	return torque_factor * max_torque


func _default_torque_factor(rpm_factor: float) -> float:
	var climb := smoothstep(0.12, 0.92, rpm_factor)
	return lerpf(low_rpm_torque_factor, redline_torque_factor, climb)


func _update_engine_torque() -> void:
	drag_torque = engine_brake + rpm * engine_drag
	torque_out = _engine_torque(rpm) * throttle_input
	net_engine_torque = torque_out - drag_torque
	engine_angular_acceleration = net_engine_torque / maxf(engine_moment, 0.001)


func _update_engine_rotation(delta: float) -> void:
	_update_engine_torque()
	rpm += engine_angular_acceleration * delta * AV_2_RPM


func _freewheel(delta: float) -> void:
	avg_front_spin = (wheel_fl.spin + wheel_fr.spin) * 0.5
	wheel_bl.apply_torque(0.0, 0.0, brake_force, delta)
	wheel_br.apply_torque(0.0, 0.0, brake_force, delta)
	wheel_fl.apply_torque(0.0, 0.0, brake_force, delta)
	wheel_fr.apply_torque(0.0, 0.0, brake_force, delta)


func _engage(delta: float) -> void:
	avg_rear_spin = (wheel_bl.spin + wheel_br.spin) * 0.5
	avg_front_spin = (wheel_fl.spin + wheel_fr.spin) * 0.5
	var ratio := _gear_ratio()
	transmission_rpm = _transmission_rpm_from_speed(ratio)
	var engine_braking := drag_torque * (1.0 - throttle_input)
	var net_drive := (torque_out - engine_braking) * ratio

	if avg_rear_spin * signf(ratio) < 0.0:
		net_drive += drag_torque * ratio

	_apply_rwd(net_drive, delta)


func _gear_ratio() -> float:
	if selected_gear > 0:
		return gear_ratios[selected_gear - 1] * final_drive
	if selected_gear == -1:
		return -reverse_ratio * final_drive
	return 0.0


func _update_speed_values() -> void:
	var forward_speed := linear_velocity.dot(-global_basis.z)
	var speed_mps := absf(forward_speed)
	speed_kmh = speed_mps * 3.6
	speed_mph = speed_mps * 2.236936
	speedo = roundi(speed_kmh)


func _transmission_rpm_from_speed(ratio: float) -> float:
	var forward_speed := absf(linear_velocity.dot(-global_basis.z))
	var wheel_angular_velocity := forward_speed / maxf(wheel_radius, 0.001)
	return absf(wheel_angular_velocity * ratio * AV_2_RPM)


func _sync_engine_to_transmission() -> void:
	transmission_rpm = _transmission_rpm_from_speed(_gear_ratio())
	rpm = clampf(maxf(transmission_rpm, rpm_idle), rpm_idle, max_engine_rpm)


func _apply_rwd(drive: float, delta: float) -> void:
	drive_inertia = engine_moment + pow(absf(_gear_ratio()), 2.0) * 0.3
	wheel_bl.apply_torque(drive * 0.5, drive_inertia, brake_force, delta)
	wheel_br.apply_torque(drive * 0.5, drive_inertia, brake_force, delta)
	wheel_fl.apply_torque(0.0, 0.0, brake_force, delta)
	wheel_fr.apply_torque(0.0, 0.0, brake_force, delta)


func _apply_centripetal_grip() -> void:
	centripetal_force = 0.0
	grip_force_limit = 0.0
	turn_radius = 0.0

	var steer_angle := steering_amount * max_steer
	var forward_speed := linear_velocity.dot(-global_basis.z)
	if absf(steer_angle) < 0.001 or absf(forward_speed) < min_centripetal_speed:
		return

	var tan_steer := tan(absf(steer_angle))
	if absf(tan_steer) < 0.001:
		return

	turn_radius = wheel_base / tan_steer
	var requested_force := mass * pow(forward_speed, 2.0) / turn_radius
	requested_force *= centripetal_force_scale

	var grounded_normal_force := _grounded_normal_force()
	if grounded_normal_force <= 0.0:
		return

	grip_force_limit = grounded_normal_force * constant_grip
	centripetal_force = minf(requested_force, grip_force_limit)

	var turn_direction := -signf(steer_angle) * signf(forward_speed)
	var force_direction := global_basis.x * turn_direction
	apply_central_force(force_direction.normalized() * centripetal_force)


func _grounded_normal_force() -> float:
	return (
		wheel_fl.normal_force
		+ wheel_fr.normal_force
		+ wheel_bl.normal_force
		+ wheel_br.normal_force
	)


func _update_engine_sound() -> void:
	if not engine_sound or not audioplayer:
		return

	var pitch_scaler := rpm / 1000.0
	if rpm >= rpm_idle and rpm < max_engine_rpm:
		if audioplayer.stream != engine_sound:
			audioplayer.stream = engine_sound
		if not audioplayer.playing:
			audioplayer.play()

	if pitch_scaler > 0.1:
		audioplayer.pitch_scale = pitch_scaler


func shift_up() -> void:
	if selected_gear < gear_ratios.size():
		_shift_to_gear(selected_gear + 1)


func shift_down() -> void:
	if selected_gear > -1:
		_shift_to_gear(selected_gear - 1)


func _shift_to_gear(new_gear: int) -> void:
	var old_ratio := absf(_gear_ratio())
	selected_gear = clampi(new_gear, -1, gear_ratios.size())
	var new_ratio := absf(_gear_ratio())

	if old_ratio > 0.001 and new_ratio > 0.001:
		rpm = clampf(rpm * (new_ratio / old_ratio), rpm_idle, max_engine_rpm)
	elif new_ratio > 0.001:
		rpm = clampf(_transmission_rpm_from_speed(new_ratio), rpm_idle, max_engine_rpm)
