class_name RaycastWheel
extends RayCast3D

@export var wheel_radius: float = 0.34
@export var suspension_rest_length: float = 0.35
@export var spring_strength: float = 42000.0
@export var damping_strength: float = 5200.0
@export var lateral_grip: float = 5.5
@export var longitudinal_grip: float = 1.0
@export var grip_coefficient: float = 1.15
@export var wheel_inertia: float = 1.2

var spin: float = 0.0
var steer_angle: float = 0.0
var normal_force: float = 0.0

var _drive_torque: float = 0.0
var _brake_torque: float = 0.0
var _body: RigidBody3D
var _visual: Node3D
var _visual_start_basis: Basis


func _ready() -> void:
	_body = get_parent() as RigidBody3D
	_visual = get_node_or_null("Visual") as Node3D
	if _visual:
		_visual_start_basis = _visual.basis
	enabled = true
	target_position = Vector3.DOWN * (suspension_rest_length + wheel_radius)


func steer(amount: float, max_steer: float) -> void:
	steer_angle = amount * max_steer
	rotation.y = steer_angle


func apply_torque(drive: float, drive_inertia: float, brake: float, delta: float) -> void:
	_drive_torque = drive
	_brake_torque = brake

	var inertia := wheel_inertia + maxf(drive_inertia, 0.0)
	spin += (_drive_torque / maxf(inertia, 0.001)) * delta
	spin = move_toward(spin, 0.0, absf(_brake_torque) * delta / maxf(inertia, 0.001))


func apply_forces(delta: float) -> void:
	if not _body or not is_colliding():
		normal_force = 0.0
		return

	var contact_point := get_collision_point()
	var contact_normal := get_collision_normal()
	var wheel_position := global_position
	var offset := wheel_position - _body.global_position
	var point_velocity := _body.linear_velocity + _body.angular_velocity.cross(offset)

	var ray_distance := wheel_position.distance_to(contact_point)
	var compression := suspension_rest_length + wheel_radius - ray_distance
	if compression <= 0.0:
		normal_force = 0.0
		return

	var spring_velocity := point_velocity.dot(contact_normal)
	var spring_force := (compression * spring_strength) - (spring_velocity * damping_strength)
	normal_force = maxf(spring_force, 0.0)
	_body.apply_force(contact_normal * normal_force, offset)

	var forward := -global_basis.z
	var right := global_basis.x
	var forward_velocity := point_velocity.dot(forward)
	var lateral_velocity := point_velocity.dot(right)

	var lateral_force := -right * lateral_velocity * lateral_grip * _body.mass
	var drive_force := forward * (_drive_torque / maxf(wheel_radius, 0.001)) * longitudinal_grip
	var brake_force := Vector3.ZERO
	if absf(forward_velocity) > 0.05 and _brake_torque > 0.0:
		brake_force = -forward * signf(forward_velocity) * _brake_torque

	var max_tire_force := normal_force * grip_coefficient
	var clamped_lateral_force := _clamp_force(lateral_force, max_tire_force)
	var remaining_longitudinal_grip := sqrt(maxf(pow(max_tire_force, 2.0) - pow(clamped_lateral_force.length(), 2.0), 0.0))
	var clamped_longitudinal_force := _clamp_force(drive_force + brake_force, remaining_longitudinal_grip)
	_body.apply_force(clamped_lateral_force + clamped_longitudinal_force, offset)

	var ground_spin := forward_velocity / maxf(wheel_radius, 0.001)
	spin = lerpf(spin, ground_spin, 1.0 - exp(-18.0 * delta))
	_update_visual()


func _update_visual() -> void:
	if not _visual:
		return
	_visual.basis = _visual_start_basis * Basis(Vector3.RIGHT, spin)


func _clamp_force(force: Vector3, max_force: float) -> Vector3:
	var force_length := force.length()
	if force_length <= max_force or force_length <= 0.001:
		return force
	return force * (max_force / force_length)
