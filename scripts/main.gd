extends Control

@onready var terminal: Label = $Terminal


func _ready() -> void:
	terminal.text = "whope v0.0\n> _"
	print("whope: main scene ready")
