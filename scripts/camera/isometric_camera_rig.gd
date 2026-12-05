class_name IsometricCameraRig
extends Node3D

## Rig de cámara ortogonal isométrica (2.5D) que sigue suavemente al objetivo asignado.

@export var target: Node3D
@export var follow_smoothing: float = 8.0
@export var pitch_degrees: float = -35.264
@export var yaw_degrees: float = 45.0
@export var camera_distance: float = 35.0
@export var ortho_size: float = 22.0
@export var min_ortho_size: float = 14.0
@export var max_ortho_size: float = 34.0
@export var zoom_step: float = 2.0

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	_configure_camera()
	if is_inside_tree() and is_instance_valid(target) and target.is_inside_tree():
		global_position = Vector3(target.global_position.x, 0.0, target.global_position.z)


func _configure_camera() -> void:
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = ortho_size
	camera.near = 0.1
	camera.far = 200.0
	camera.rotation_degrees = Vector3(pitch_degrees, yaw_degrees, 0.0)
	# Desplaza la cámara hacia atrás a lo largo de su eje +Z local para apuntar al origen del rig.
	var offset_direction: Vector3 = camera.basis.z.normalized()
	camera.position = offset_direction * camera_distance


func _process(delta: float) -> void:
	if not is_inside_tree() or not is_instance_valid(target) or not target.is_inside_tree():
		return

	var desired_pos := Vector3(target.global_position.x, 0.0, target.global_position.z)
	var weight := 1.0 - exp(-follow_smoothing * delta)
	global_position = global_position.lerp(desired_pos, weight)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			ortho_size = maxf(min_ortho_size, ortho_size - zoom_step)
			camera.size = ortho_size
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			ortho_size = minf(max_ortho_size, ortho_size + zoom_step)
			camera.size = ortho_size
