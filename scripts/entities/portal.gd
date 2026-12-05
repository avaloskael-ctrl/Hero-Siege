class_name Portal
extends Node3D

## Portal de la Ciudad Zero y Gestor de Brechas del Dungeon (Fase 8):
## - Durante las oleadas cronometradas de 1 minuto, genera oleadas continuas desde las brechas
##   correspondientes a las puertas que aún NO están selladas ("comiendo mapa a las hordas").
## - Aplica escalado progresivo de Vida, Daño y Resistencias por oleada a enemigos y minibosses.
## - Al sellarse 9/9 puertas, invoca al Jefe Final en la Arena Exterior de Ciudad Zero.

signal enemy_spawned(enemy: Enemy)
signal miniboss_spawned(miniboss: Miniboss)

@export var enemy_scene: PackedScene
@export var miniboss_scene: PackedScene
@export var final_boss_scene: PackedScene
@export var default_spawn_interval: float = 2.0
@export var ring_rotation_speed: float = 1.2

@onready var portal_ring: MeshInstance3D = $PortalRing
@onready var status_label: Label3D = $StatusLabel
@onready var spawn_timer: Timer = $SpawnTimer
@onready var spawn_points_container: Node3D = $SpawnPoints

var _is_timed_spawning: bool = false
var _current_wave_number: int = 1
var _max_concurrent_alive: int = 14
var _remaining_minibosses: int = 0
var _spawn_ticks: int = 0
var _active_breach_points: Array[Vector3] = []
var _miniboss_roster_cursor: int = 0
var _spawn_index: int = 0
var _enemies_container: Node3D = null


func _ready() -> void:
	add_to_group("portal")
	spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	_update_label()


func _process(delta: float) -> void:
	if is_instance_valid(portal_ring):
		portal_ring.rotate_z(ring_rotation_speed * delta)


func set_enemies_container(container: Node3D) -> void:
	_enemies_container = container


func start_timed_wave(
	spawn_interval: float,
	miniboss_count: int,
	wave_number: int,
	breach_points: Array[Vector3],
	max_concurrent_alive: int = 16
) -> void:
	_is_timed_spawning = true
	_current_wave_number = maxi(wave_number, 1)
	_remaining_minibosses = maxi(miniboss_count, 0)
	_max_concurrent_alive = maxi(max_concurrent_alive, 6)
	_spawn_ticks = 0
	_active_breach_points = breach_points.duplicate()

	spawn_timer.wait_time = spawn_interval if spawn_interval > 0.0 else default_spawn_interval
	# Aparición inicial rápida para acción inmediata al iniciar el minuto.
	_spawn_regular_enemy()
	_spawn_regular_enemy()
	spawn_timer.start()
	_update_label()


func spawn_single_miniboss(wave_number: int = -1) -> Miniboss:
	if miniboss_scene == null:
		push_warning("Portal: miniboss_scene no asignada.")
		return null
	var mb := miniboss_scene.instantiate() as Miniboss
	if mb == null:
		return null
	var parent_node: Node = _enemies_container if is_instance_valid(_enemies_container) else get_tree().current_scene
	parent_node.add_child(mb)
	mb.global_position = _get_next_spawn_position()
	mb.configure_miniboss(_miniboss_roster_cursor)
	var w_num := wave_number if wave_number > 0 else _current_wave_number
	mb.apply_wave_scaling(w_num)
	_miniboss_roster_cursor += 1
	miniboss_spawned.emit(mb)
	return mb


func spawn_final_boss() -> FinalBoss:
	if final_boss_scene == null:
		push_warning("Portal: final_boss_scene no asignada.")
		return null
	var boss := final_boss_scene.instantiate() as FinalBoss
	if boss == null:
		return null
	var parent_node: Node = _enemies_container if is_instance_valid(_enemies_container) else get_tree().current_scene
	parent_node.add_child(boss)
	boss.global_position = global_position + Vector3(0.0, 0.05, 3.0)
	status_label.text = "EL SER DE LA CIUDAD ZERO"
	status_label.modulate = Color(1.0, 0.32, 0.32)
	return boss


func stop_spawning() -> void:
	_is_timed_spawning = false
	_remaining_minibosses = 0
	spawn_timer.stop()
	_update_label()


func _on_spawn_timer_timeout() -> void:
	if not _is_timed_spawning:
		spawn_timer.stop()
		return

	_spawn_ticks += 1
	var alive_count := get_tree().get_nodes_in_group("enemy").size()
	if alive_count >= _max_concurrent_alive:
		return

	# En oleadas de Miniboss, aparecen escalonados para dar tiempo a fusión/combate.
	if _remaining_minibosses > 0 and (_spawn_ticks == 3 or _spawn_ticks == 8 or _spawn_ticks % 5 == 0):
		_remaining_minibosses -= 1
		spawn_single_miniboss(_current_wave_number)
	else:
		_spawn_regular_enemy()
	_update_label()


func _spawn_regular_enemy() -> void:
	if enemy_scene == null:
		return
	var enemy := enemy_scene.instantiate() as Enemy
	if enemy == null:
		return
	var parent_node: Node = _enemies_container if is_instance_valid(_enemies_container) else get_tree().current_scene
	parent_node.add_child(enemy)
	enemy.global_position = _get_next_spawn_position()
	var archetypes: Array[Enemy.EnemyArchetype] = [
		Enemy.EnemyArchetype.ASSAULTER,
		Enemy.EnemyArchetype.BRUTE,
		Enemy.EnemyArchetype.ASSASSIN,
	]
	enemy.configure_archetype(archetypes[_spawn_index % archetypes.size()])
	enemy.apply_wave_scaling(_current_wave_number)
	enemy_spawned.emit(enemy)


func _get_next_spawn_position() -> Vector3:
	if not _active_breach_points.is_empty():
		var pt := _active_breach_points[_spawn_index % _active_breach_points.size()]
		_spawn_index += 1
		return pt

	var markers := spawn_points_container.get_children()
	if markers.is_empty():
		return global_position + Vector3(0.0, 0.05, 2.0)

	var marker := markers[_spawn_index % markers.size()] as Marker3D
	_spawn_index += 1
	if marker == null:
		return global_position + Vector3(0.0, 0.05, 2.0)
	return marker.global_position


func _update_label() -> void:
	if _is_timed_spawning:
		var mb_tag := " | Minibosses pend.: %d" % _remaining_minibosses if _remaining_minibosses > 0 else ""
		status_label.text = "PORTAL ZERO — OLEADA %d%s" % [_current_wave_number, mb_tag]
		status_label.modulate = Color(0.95, 0.55, 1.0)
	else:
		status_label.text = "PORTAL DE CIUDAD ZERO"
		status_label.modulate = Color(0.75, 0.55, 0.95)
