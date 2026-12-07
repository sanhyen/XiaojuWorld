extends Node3D

func _process(delta: float) -> void:
	rotation.z += delta * 0.14
