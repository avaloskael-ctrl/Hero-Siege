class_name CitadelArena
extends Node3D

## Escena modular del Castillo en 2 Fases (4 Puertas + 5 Puertas):
## - FASE 1 (Línea Interior, z=+3.5): 4 puertas espaciadas (#1, #2, #3, #4). Ningún enemigo puede rodearlas;
##   al sellar las 4 (#1/#4 tras Oleada 2, #2/#3 tras Oleada 4), todo el sector Sur queda protegido y avanzas a Fase 2.
## - FASE 2 (Muralla Exterior, z=-16.5): 5 puertas espaciadas (#5, #6, #7, #8, #9). Al sellarlas
##   (#5/#9 tras Oleada 6, #6/#8 tras Oleada 8, y #7 sola tras Oleada 10), se abre la Salida del Castillo hacia el Jefe Final.

signal arena_gate_destroyed(gate: Gate)
signal arena_gate_sealed(gate: Gate)
signal arena_gate_under_attack(gate: Gate)

@export var gate_scene: PackedScene

@onready var navigation_region: NavigationRegion3D = $NavigationRegion3D
@onready var arena_geometry: Node3D = $NavigationRegion3D/ArenaGeometry
@onready var gates_container: Node3D = $NavigationRegion3D/Gates
@onready var lane_strips_container: Node3D = $LaneStrips
@onready var boss_exit_barrier: StaticBody3D = $NavigationRegion3D/ArenaGeometry/BossExitBarrier

var boss_exit_opened: bool = false

var _gates: Array[Gate] = []
var _lane_materials: Dictionary = {} # gate_id -> StandardMaterial3D
var _lane_flash_timers: Dictionary = {} # gate_id -> float

# Brechas de Fase 1 (patio medio presionando las 4 puertas interiores) y Fase 2 (exterior presionando las 5 puertas norte).
const GATE_BREACH_SPAWNS: Dictionary = {
	1: Vector3(-20.0, 0.05, -5.5),
	2: Vector3(-7.2, 0.05, -5.5),
	3: Vector3(7.2, 0.05, -5.5),
	4: Vector3(20.0, 0.05, -5.5),
	5: Vector3(-21.6, 0.05, -20.2),
	6: Vector3(-10.8, 0.05, -20.2),
	7: Vector3(0.0, 0.05, -20.2),
	8: Vector3(10.8, 0.05, -20.2),
	9: Vector3(21.6, 0.05, -20.2),
}

const GATE_PATH_TARGETS: Dictionary = {
	1: Vector3(-8.0, 0.03, 12.5),
	2: Vector3(-3.5, 0.03, 12.5),
	3: Vector3(3.5, 0.03, 12.5),
	4: Vector3(8.0, 0.03, 12.5),
	5: Vector3(-18.0, 0.03, -2.0),
	6: Vector3(-8.5, 0.03, -2.0),
	7: Vector3(0.0, 0.03, -2.0),
	8: Vector3(8.5, 0.03, -2.0),
	9: Vector3(18.0, 0.03, -2.0),
}


func _ready() -> void:
	_tag_walkable_floors()
	_collect_and_connect_gates()
	_build_dungeon_sector_paths()
	call_deferred("rebake_navigation_mesh")


static func get_ground_height_at(world_x: float, world_z: float) -> float:
	if world_z <= -25.4:
		return 1.0
	if world_z < -21.8 and absf(world_x) <= 7.5:
		var t_n := clampf((-21.8 - world_z) / 3.6, 0.0, 1.0)
		return t_n * 1.0
	if world_z >= 14.8 and absf(world_x) <= 9.2:
		return 0.38
	if world_z > 12.0 and world_z < 14.8 and absf(world_x) <= 5.5:
		var t_s := clampf((world_z - 12.0) / 2.8, 0.0, 1.0)
		return t_s * 0.38
	return 0.0


func _tag_walkable_floors() -> void:
	if not is_instance_valid(arena_geometry):
		return
	var floor_names: Array[String] = [
		"FloorMain",
		"UpperZeroPlateau",
		"UpperFunnelRamp",
		"SanctumPlatform",
		"SanctumRamp",
	]
	for fname in floor_names:
		var node := arena_geometry.get_node_or_null(fname)
		if node != null:
			node.add_to_group("walkable_floor")


func _process(delta: float) -> void:
	for gate_id in _lane_flash_timers.keys():
		var t := float(_lane_flash_timers[gate_id])
		if t > 0.0:
			t = maxf(t - delta, 0.0)
			_lane_flash_timers[gate_id] = t
			if t <= 0.0:
				var gate := get_gate_by_id(int(gate_id))
				if gate != null:
					_update_lane_visual_for_gate(gate)


func get_gates() -> Array[Gate]:
	return _gates


func get_gate_by_id(gate_id: int) -> Gate:
	for g in _gates:
		if is_instance_valid(g) and g.gate_id == gate_id:
			return g
	return null


func is_phase_1_sealed() -> bool:
	## Devuelve true cuando las 4 puertas de la Fase 1 (#1..#4) ya están selladas.
	for gid in [1, 2, 3, 4]:
		var g := get_gate_by_id(gid)
		if g != null and not g.is_sealed:
			return false
	return true


func get_current_map_phase() -> int:
	return 2 if is_phase_1_sealed() else 1


func get_active_breach_spawn_points() -> Array[Vector3]:
	## En Fase 1: los enemigos salen frente a las puertas abiertas de Fase 1 (#1..#4).
	## En Fase 2 (cuando #1..#4 ya están selladas): salen frente a las puertas abiertas de Fase 2 (#5..#9).
	var points: Array[Vector3] = []
	var target_ids: Array[int] = [1, 2, 3, 4]
	if is_phase_1_sealed():
		target_ids = [5, 6, 7, 8, 9]
	for gid in target_ids:
		var g := get_gate_by_id(gid)
		if g != null and not g.is_sealed and GATE_BREACH_SPAWNS.has(gid):
			points.append(GATE_BREACH_SPAWNS[gid] as Vector3)
	if points.is_empty():
		points.append(GATE_BREACH_SPAWNS[7] as Vector3)
	return points


func open_castle_exit_for_boss() -> void:
	if boss_exit_opened:
		return
	boss_exit_opened = true
	if is_instance_valid(boss_exit_barrier):
		var col := boss_exit_barrier.get_node_or_null("CollisionShape3D") as CollisionShape3D
		if col != null:
			col.disabled = true
		boss_exit_barrier.collision_layer = 0
		var mesh := boss_exit_barrier.get_node_or_null("MeshInstance3D") as MeshInstance3D
		if mesh != null:
			mesh.visible = false
		var lbl := boss_exit_barrier.get_node_or_null("ExitLabel") as Label3D
		if lbl != null:
			lbl.text = "¡SALIDA DEL CASTILLO ABIERTA! AVANZA AL JEFE FINAL ▲"
			lbl.modulate = Color(1.0, 0.88, 0.3)
	rebake_navigation_mesh()


func get_gate_telemetry_counts() -> Dictionary:
	var intact := 0
	var sealed := 0
	var breached := 0
	for g in _gates:
		if not is_instance_valid(g):
			continue
		if g.is_sealed:
			sealed += 1
		elif g.is_intact():
			intact += 1
		else:
			breached += 1
	return {
		"intact": intact,
		"sealed": sealed,
		"breached": breached,
		"total": _gates.size(),
	}


func rebake_navigation_mesh() -> void:
	if is_instance_valid(navigation_region) and navigation_region.is_inside_tree():
		navigation_region.bake_navigation_mesh(false)


func _collect_and_connect_gates() -> void:
	_gates.clear()
	if not is_instance_valid(gates_container):
		return

	for child in gates_container.get_children():
		var gate := child as Gate
		if gate == null:
			continue
		_gates.append(gate)
		if not gate.gate_damaged.is_connected(_on_gate_damaged):
			gate.gate_damaged.connect(_on_gate_damaged)
		if not gate.gate_destroyed.is_connected(_on_gate_destroyed):
			gate.gate_destroyed.connect(_on_gate_destroyed)
		if not gate.gate_sealed.is_connected(_on_gate_sealed):
			gate.gate_sealed.connect(_on_gate_sealed)


func _build_dungeon_sector_paths() -> void:
	if not is_instance_valid(lane_strips_container):
		return

	for child in lane_strips_container.get_children():
		child.queue_free()
	_lane_materials.clear()

	for gate in _gates:
		if not is_instance_valid(gate):
			continue
		var gid := gate.gate_id
		var p_start := Vector3(gate.position.x, 0.03, gate.position.z)
		var p_end: Vector3 = GATE_PATH_TARGETS.get(gid, Vector3(0.0, 0.03, 12.0)) as Vector3
		var seg := p_end - p_start
		var seg_len := maxf(seg.length(), 1.0)
		var midpoint := (p_start + p_end) * 0.5

		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.32, 0.36, 0.44)
		mat.roughness = 0.85
		mat.emission_enabled = true
		mat.emission = Color(0.18, 0.28, 0.42)
		mat.emission_energy_multiplier = 0.35

		var strip := MeshInstance3D.new()
		strip.name = "DungeonPath_%d" % gid
		var mesh := BoxMesh.new()
		mesh.size = Vector3(1.1 if gid == 7 else 0.82, 0.05, seg_len)
		strip.mesh = mesh
		strip.material_override = mat
		lane_strips_container.add_child(strip)
		strip.position = midpoint
		strip.rotation.y = atan2(seg.x, seg.z)

		var pad := MeshInstance3D.new()
		pad.name = "SectorPad_%d" % gid
		var pad_mesh := BoxMesh.new()
		pad_mesh.size = Vector3(4.2, 0.04, 4.2)
		pad.mesh = pad_mesh
		pad.material_override = mat
		lane_strips_container.add_child(pad)
		pad.position = Vector3(gate.position.x, 0.025, gate.position.z)

		_lane_materials[gid] = mat
		_update_lane_visual_for_gate(gate)


func _update_lane_visual_for_gate(gate: Gate) -> void:
	if not _lane_materials.has(gate.gate_id):
		return
	var mat := _lane_materials[gate.gate_id] as StandardMaterial3D
	if mat == null:
		return

	if gate.is_sealed:
		mat.albedo_color = Color(0.9, 0.74, 0.22)
		mat.emission = Color(0.95, 0.78, 0.22)
		mat.emission_energy_multiplier = 0.95
	elif not gate.is_intact():
		mat.albedo_color = Color(0.84, 0.18, 0.18)
		mat.emission = Color(1.0, 0.18, 0.14)
		mat.emission_energy_multiplier = 1.45
	elif gate.gate_id == 7:
		mat.albedo_color = Color(0.3, 0.48, 0.72)
		mat.emission = Color(0.24, 0.58, 0.96)
		mat.emission_energy_multiplier = 0.7
	else:
		mat.albedo_color = Color(0.32, 0.36, 0.44)
		mat.emission = Color(0.18, 0.28, 0.42)
		mat.emission_energy_multiplier = 0.35


func _on_gate_damaged(gate: Gate, _cur: float, _max: float) -> void:
	_lane_flash_timers[gate.gate_id] = 0.6
	if _lane_materials.has(gate.gate_id):
		var mat := _lane_materials[gate.gate_id] as StandardMaterial3D
		if mat != null:
			mat.albedo_color = Color(1.0, 0.42, 0.15)
			mat.emission = Color(1.0, 0.35, 0.1)
			mat.emission_energy_multiplier = 1.6
	arena_gate_under_attack.emit(gate)


func _on_gate_destroyed(gate: Gate) -> void:
	_lane_flash_timers[gate.gate_id] = 0.0
	_update_lane_visual_for_gate(gate)
	arena_gate_destroyed.emit(gate)


func _on_gate_sealed(gate: Gate) -> void:
	_lane_flash_timers[gate.gate_id] = 0.0
	_update_lane_visual_for_gate(gate)
	rebake_navigation_mesh()
	arena_gate_sealed.emit(gate)
