extends Node2D

## Small scene used by the godot-mcp end-to-end tests.


func _ready() -> void:
	print("Demo lista: ", name)


func greet(who: String = "mundo") -> String:
	return "Hola " + who
