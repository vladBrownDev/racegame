extends Control

const TRACKS: Array[Dictionary] = [
	{
		"name": "Budget Speedway",
		"description": "A straight test course with a central crossing.",
		"path": "res://scenes/levels/main.tscn",
	},
	{
		"name": "Parking Lot Sprint",
		"description": "A wider practice layout with open turns.",
		"path": "res://scenes/levels/parking_lot_sprint.tscn",
	},
	{
		"name": "Euro City Boulevard",
		"description": "A long city sprint through old-town blocks, sidewalks, lamps, and a cobbled square.",
		"path": "res://scenes/levels/euro_city_boulevard.tscn",
	},
	{
		"name": "Closed Loop Circuit",
		"description": "A full loop circuit with inner and outer barriers for repeated laps.",
		"path": "res://scenes/levels/loop_circuit.tscn",
	},
	{
		"name": "Spa Francorchamps 1992",
		"description": "A scaled imported Spa circuit with generated mesh collision.",
		"path": "res://scenes/levels/spa_francorchamps_1992.tscn",
	},
]

@onready var _track_select: OptionButton = %TrackSelect
@onready var _description_label: Label = %DescriptionLabel
@onready var _play_button: Button = %PlayButton


func _ready() -> void:
	for track in TRACKS:
		_track_select.add_item(str(track["name"]))

	_track_select.item_selected.connect(_on_track_selected)
	_play_button.pressed.connect(_on_play_pressed)

	_track_select.select(0)
	_on_track_selected(0)
	_play_button.grab_focus()


func _on_track_selected(index: int) -> void:
	_description_label.text = str(TRACKS[index]["description"])


func _on_play_pressed() -> void:
	var selected_track := TRACKS[_track_select.selected]
	get_tree().change_scene_to_file(str(selected_track["path"]))
