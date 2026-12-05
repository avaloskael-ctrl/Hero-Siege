class_name Villager
extends CharacterBody3D

## Aldeano de la Ciudadela (Fase 3): sale al terminar una oleada para sellar una puerta asignada.

enum State {
	IDLE,
	MOVING_TO_GATE,
	SEALING,
	RETURNING,
}

signal gate_sealed_by_villager(villager: Villager, gate: Gate)
signal returned_to_core(villager: Villager)

@export var move_speed: float = 6.0
@export var seal_duration: float = 2.5
@export var arrive_distance: float = 1.4

@onready var navigation_agent: NavigationAgent3D = $NavigationAgent3D
@onready var visual_pivot: Node3D = $VisualPivot
@onready var status_label: Label3D = $StatusLabel

var _state: State = State.IDLE
var _target_gate: Gate = null
var _seal_stand_position: Vector3 = Vector3.ZERO
var _return_position: Vector3 = Vector3.ZERO
var _seal_elapsed: float = 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)


func _ready() -> void:
	add_to_group("villager")


func assign_gate(gate: Gate, return_position: Vector3) -> void:
	_target_gate = gate
	_return_position = return_position
	# Posición segura del lado del Núcleo (+Z) frente a la puerta.
	_seal_stand_position = gate.global_position + Vector3(0.0, 0.0, 1.45)
	_state = State.MOVING_TO_GATE
	_seal_elapsed = 0.0
	status_label.text = "ALDEANO -> PUERTA #%d" % gate.gate_id
	status_label.modulate = Color(0.75, 1.0, 0.78)
	call_deferred("_set_nav_target", _seal_stand_position)


func _set_nav_target(target_pos: Vector3) -> void:
	if is_instance_valid(navigation_agent):
		navigation_agent.target_position = target_pos


func _physics_process(delta: float) -> void:
	match _state:
		State.IDLE:
			_apply_horizontal_velocity(Vector3.ZERO, delta)
		State.MOVING_TO_GATE:
			_process_moving_to_gate(delta)
		State.SEALING:
			_process_sealing(delta)
		State.RETURNING:
			_process_returning(delta)


func _process_moving_to_gate(delta: float) -> void:
	if not is_instance_valid(_target_gate) or _target_gate.is_sealed:
		_start_returning()
		return

	var dist := _flat_distance(global_position, _seal_stand_position)
	if dist <= arrive_distance:
		_state = State.SEALING
		_seal_elapsed = 0.0
		_apply_horizontal_velocity(Vector3.ZERO, delta)
		return

	_navigate_toward(_seal_stand_position, delta)


func _process_sealing(delta: float) -> void:
	_apply_horizontal_velocity(Vector3.ZERO, delta)

	if not is_instance_valid(_target_gate) or _target_gate.is_sealed:
		_start_returning()
		return

	_face_direction(_target_gate.global_position - global_position, delta)
	_seal_elapsed += delta
	var progress := clampf(_seal_elapsed / maxf(seal_duration, 0.1), 0.0, 1.0)
	var pulse := 1.0 + sin(_seal_elapsed * 10.0) * 0.08
	visual_pivot.scale = Vector3(pulse, 1.0 / pulse, pulse)
	status_label.text = "SELLANDO #%d (%d%%)" % [_target_gate.gate_id, int(progress * 100.0)]
	status_label.modulate = Color(1.0, 0.9, 0.35)

	if _seal_elapsed >= seal_duration:
		visual_pivot.scale = Vector3.ONE
		var sealed_gate := _target_gate
		sealed_gate.seal()
		gate_sealed_by_villager.emit(self, sealed_gate)
		_start_returning()


func _process_returning(delta: float) -> void:
	var dist := _flat_distance(global_position, _return_position)
	if dist <= arrive_distance + 0.4:
		returned_to_core.emit(self)
		queue_free()
		return

	_navigate_toward(_return_position, delta)


func _start_returning() -> void:
	_state = State.RETURNING
	visual_pivot.scale = Vector3.ONE
	status_label.text = "¡SELLADA!"
	status_label.modulate = Color(0.55, 1.0, 0.6)
	_set_nav_target(_return_position)


func _navigate_toward(target_pos: Vector3, delta: float) -> void:
	var next_pos := target_pos
	if NavigationServer3D.map_get_iteration_id(navigation_agent.get_navigation_map()) > 0:
		navigation_agent.target_position = target_pos
		if navigation_agent.is_target_reachable():
			next_pos = navigation_agent.get_next_path_position()

	var move_dir := next_pos - global_position
	move_dir.y = 0.0
	if move_dir.length_squared() < 0.001:
		move_dir = target_pos - global_position
		move_dir.y = 0.0

	if move_dir.length_squared() > 0.001:
		move_dir = move_dir.normalized()
		_face_direction(move_dir, delta)
		_apply_horizontal_velocity(move_dir * move_speed, delta)
	else:
		_apply_horizontal_velocity(Vector3.ZERO, delta)


func _apply_horizontal_velocity(horizontal_velocity: Vector3, delta: float) -> void:
	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.z
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0
	move_and_slide()


func _face_direction(direction: Vector3, delta: float) -> void:
	direction.y = 0.0
	if direction.length_squared() < 0.001:
		return
	var target_yaw := atan2(-direction.x, -direction.z)
	visual_pivot.rotation.y = lerp_angle(visual_pivot.rotation.y, target_yaw, clampf(10.0 * delta, 0.0, 1.0))


func _flat_distance(a: Vector3, b: Vector3) -> float:
	var diff := b - a
	diff.y = 0.0
	return diff.length()
