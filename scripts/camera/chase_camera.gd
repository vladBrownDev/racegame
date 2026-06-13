extends Camera3D

@export var target_path: NodePath
@export var offset: Vector3 = Vector3(0.0, 2, 5)
@export var look_offset: Vector3 = Vector3(0.0, 1.0, -1.2)
@export var follow_smoothing: float = 6.0
@export var mouse_sensitivity: float = 0.003
@export var min_pitch: float = -0.35
@export var max_pitch: float = 0.45
@export var recenter_delay: float = 1.4
@export var recenter_speed: float = 2.0
@export var require_right_mouse_button: bool = false

var _target: Node3D
var _yaw: float = 0.0
var _pitch: float = 0.0
var _time_since_mouse: float = 0.0
var _right_mouse_down: bool = false


func _ready() -> void:
	_target = get_node_or_null(target_path) as Node3D
	current = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_right_mouse_down = event.pressed
		if event.pressed:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	if event is InputEventMouseMotion:
		if require_right_mouse_button and not _right_mouse_down:
			return
		_yaw -= event.relative.x * mouse_sensitivity
		_pitch = clampf(_pitch - event.relative.y * mouse_sensitivity, min_pitch, max_pitch)
		_time_since_mouse = 0.0

	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	if not _target:
		return

	_time_since_mouse += delta
	if _time_since_mouse > recenter_delay:
		_yaw = lerpf(_yaw, 0.0, 1.0 - exp(-recenter_speed * delta))
		_pitch = lerpf(_pitch, 0.0, 1.0 - exp(-recenter_speed * delta))

	var orbit_basis := _target.global_basis * Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
	var desired_position := _target.global_position + (orbit_basis * offset)
	var t := 1.0 - exp(-follow_smoothing * delta)
	global_position = global_position.lerp(desired_position, t)
	look_at(_target.global_position + (_target.global_basis * look_offset), Vector3.UP)
