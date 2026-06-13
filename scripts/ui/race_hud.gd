extends CanvasLayer

@export var target_path: NodePath

@onready var _root: Control = $Root
@onready var _gear_value: Label = %GearValue
@onready var _rpm_value: Label = %RpmValue
@onready var _speed_value: Label = %SpeedValue
@onready var _rpm_bar: ProgressBar = %RpmBar

var _car: Node


func _ready() -> void:
	_car = get_node_or_null(target_path)
	if not _car:
		_car = get_parent().find_child("Car350Z", true, false)
	_rpm_bar.min_value = 0.0
	_rpm_bar.step = 1.0
	_sync_root_to_viewport()


func _process(_delta: float) -> void:
	_sync_root_to_viewport()
	if not _car:
		return

	var rpm := float(_car.get("transmission_rpm"))
	var max_rpm := float(_car.get("max_engine_rpm"))
	var gear := int(_car.get("selected_gear"))
	var speed_kmh := float(_car.get("speed_kmh"))

	_gear_value.text = _format_gear(gear)
	_rpm_value.text = "%04d RPM" % roundi(rpm)
	_speed_value.text = "%03d KM/H" % roundi(speed_kmh)
	_rpm_bar.max_value = maxf(max_rpm, 1.0)
	_rpm_bar.value = clampf(rpm, 0.0, _rpm_bar.max_value)


func _format_gear(gear: int) -> String:
	if gear < 0:
		return "R"
	if gear == 0:
		return "N"
	return str(gear)


func _sync_root_to_viewport() -> void:
	_root.anchor_left = 0.0
	_root.anchor_top = 0.0
	_root.anchor_right = 0.0
	_root.anchor_bottom = 0.0
	_root.position = Vector2.ZERO
	_root.size = get_viewport().get_visible_rect().size
