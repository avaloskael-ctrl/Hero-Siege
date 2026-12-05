class_name Enemy
extends CharacterBody3D

## Enemigo base (Fase 2):
## - Navega hacia el Núcleo (Core.tscn) con NavigationAgent3D.
## - Prioridad por defecto: Núcleo > Puertas que bloquean su ruta > Jugador.
## - Sistema de Aggro: si un atacante (ej. Jugador) le hace suficiente daño, cambia su objetivo para perseguirlo y atacarlo.

signal aggro_changed(new_target: Node3D)
signal enemy_died(enemy: Enemy, killer: Node)

enum EnemyArchetype {
	ASSAULTER,
	BRUTE,
	ASSASSIN,
}

@export var enemy_archetype: EnemyArchetype = EnemyArchetype.ASSAULTER
@export var move_speed: float = 4.2
@export var attack_damage: float = 15.0
@export var attack_cooldown: float = 1.1
@export var core_attack_range: float = 2.8
@export var gate_attack_range: float = 1.65
@export var player_attack_range: float = 1.9
@export var npc_attack_range: float = 1.9
@export var npc_detect_range: float = 4.5
@export var gate_detect_range: float = 2.1
@export var path_update_interval: float = 0.25

@export_group("Aggro")
@export var aggro_damage_threshold: float = 25.0
@export var aggro_duration: float = 5.0
@export var aggro_leash_range: float = 14.0

@onready var navigation_agent: NavigationAgent3D = $NavigationAgent3D
@onready var health_component: HealthComponent = $HealthComponent
@onready var body_mesh: MeshInstance3D = $BodyMesh
@onready var visor_mesh: MeshInstance3D = $BodyMesh/VisorMesh
@onready var health_label: Label3D = $HealthLabel

var core_target: Node3D = null

var _aggro_target: Node3D = null
var _aggro_timer: float = 0.0
var _threat_by_attacker: Dictionary = {}
var _blocking_gate: Gate = null
var _last_nav_target: Node3D = null

var _attack_timer: float = 0.0
var _path_timer: float = 0.0
var _burn_dps: float = 0.0
var _burn_timer: float = 0.0
var _burn_tick_accum: float = 0.0
var _burn_attacker: Node = null
var _stun_timer: float = 0.0
var _vuln_bonus_ratio: float = 0.0
var _vuln_timer: float = 0.0
var _knockback_vel: Vector3 = Vector3.ZERO
var _knockback_timer: float = 0.0
var _wave_resist_mult: float = 1.0
var _archetype_name: String = "Asaltante"
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _body_material: StandardMaterial3D
var _visor_material: StandardMaterial3D
var _base_color: Color = Color(0.86, 0.22, 0.24)
var _base_visor_color: Color = Color(0.14, 0.08, 0.1)


func _ready() -> void:
	add_to_group("enemy")

	if body_mesh.material_override is StandardMaterial3D:
		_body_material = body_mesh.material_override.duplicate() as StandardMaterial3D
		body_mesh.material_override = _body_material
		_base_color = _body_material.albedo_color

	if visor_mesh.material_override is StandardMaterial3D:
		_visor_material = visor_mesh.material_override.duplicate() as StandardMaterial3D
		visor_mesh.material_override = _visor_material
		_base_visor_color = _visor_material.albedo_color

	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)
	navigation_agent.velocity_computed.connect(_on_velocity_computed)

	_update_health_label()
	call_deferred("_acquire_core_target")


func _acquire_core_target() -> void:
	if not is_instance_valid(core_target):
		core_target = get_tree().get_first_node_in_group("core") as Node3D
	if is_instance_valid(core_target):
		navigation_agent.target_position = core_target.global_position


func _physics_process(delta: float) -> void:
	if not is_inside_tree() or not health_component.is_alive():
		return

	_process_status_effects(delta)
	if not health_component.is_alive():
		return

	if _knockback_timer > 0.0:
		_knockback_timer = maxf(_knockback_timer - delta, 0.0)
		_apply_velocity(_knockback_vel, delta)
		return

	if _stun_timer > 0.0:
		_stun_timer = maxf(_stun_timer - delta, 0.0)
		if _stun_timer <= 0.0:
			_update_health_label()
		_apply_velocity(Vector3.ZERO, delta)
		return

	if _attack_timer > 0.0:
		_attack_timer = maxf(_attack_timer - delta, 0.0)

	if not is_instance_valid(core_target):
		_acquire_core_target()
		return

	if core_target.has_method("is_destroyed") and core_target.is_destroyed():
		_clear_aggro()
		_move_with_avoidance(Vector3.ZERO, delta)
		return

	_update_aggro_state(delta)
	_refresh_blocking_gate()

	var active_target: Node3D = _select_active_target()
	if not is_instance_valid(active_target):
		_move_with_avoidance(Vector3.ZERO, delta)
		return

	var target_point := _get_target_point(active_target)
	var to_target := target_point - global_position
	to_target.y = 0.0
	var distance_to_target := to_target.length()
	var required_range := _get_attack_range_for(active_target)

	if distance_to_target <= required_range:
		_move_with_avoidance(Vector3.ZERO, delta)
		_face_direction(to_target, delta)
		if _attack_timer <= 0.0:
			_perform_attack(active_target)
		return

	var next_path_pos := target_point
	if not (active_target is Gate and distance_to_target <= gate_detect_range + 0.5):
		# Esperar a que el mapa de navegación esté sincronizado antes de consultar rutas.
		if NavigationServer3D.map_get_iteration_id(navigation_agent.get_navigation_map()) == 0:
			return

		_path_timer -= delta
		if _path_timer <= 0.0 or _last_nav_target != active_target:
			_path_timer = path_update_interval
			_last_nav_target = active_target
			navigation_agent.target_position = target_point

		next_path_pos = navigation_agent.get_next_path_position()

	var move_dir := next_path_pos - global_position
	move_dir.y = 0.0

	var desired_horizontal := Vector3.ZERO
	if move_dir.length_squared() > 0.001:
		move_dir = move_dir.normalized()
		desired_horizontal = move_dir * move_speed
		_face_direction(move_dir, delta)

	_move_with_avoidance(desired_horizontal, delta)


func _select_active_target() -> Node3D:
	## Prioridad base: Núcleo > Puertas > Jugador.
	## Si el enemigo está provocado por daño (Aggro), persigue al atacante salvo que una puerta atacable le bloquee el paso.
	if is_instance_valid(_aggro_target):
		if is_instance_valid(_blocking_gate) and _blocking_gate.is_attackable():
			if _is_gate_between_me_and(_aggro_target, _blocking_gate):
				return _blocking_gate
		return _aggro_target

	# Si el Núcleo está al alcance directo, siempre tiene la máxima prioridad.
	var to_core := core_target.global_position - global_position
	to_core.y = 0.0
	if to_core.length() <= core_attack_range:
		return core_target

	# Si una puerta sin sellar bloquea la ruta hacia el Núcleo, el enemigo la ataca para abrir paso.
	if is_instance_valid(_blocking_gate) and _blocking_gate.is_attackable():
		return _blocking_gate

	# Si el enemigo llega a la zona del Núcleo y el NPC Mercader está vivo cerca, puede atacarlo.
	var nearby_npc := _find_nearby_alive_npc(npc_detect_range)
	if is_instance_valid(nearby_npc):
		return nearby_npc

	# En Fase 2 (cuando las 4 puertas de Fase 1 ya están selladas y el Núcleo está detrás),
	# si el enemigo cruza una brecha de Fase 2, persigue activamente al héroe más cercano.
	var nearby_hero := _find_nearest_alive_hero(22.0)
	if is_instance_valid(nearby_hero) and global_position.z < 3.0 and not navigation_agent.is_target_reachable():
		return nearby_hero

	return core_target


func _find_nearest_alive_hero(max_distance: float) -> Node3D:
	var best: Node3D = null
	var best_dist := max_distance
	var candidates: Array[Node] = []
	candidates.append_array(get_tree().get_nodes_in_group("player"))
	candidates.append_array(get_tree().get_nodes_in_group("ally"))
	for node in candidates:
		var h := node as Node3D
		if h == null or not h.is_inside_tree():
			continue
		if h.has_method("is_alive") and not h.is_alive():
			continue
		var d := _flat_distance(global_position, h.global_position)
		if d <= best_dist:
			best_dist = d
			best = h
	return best


func _find_nearby_alive_npc(max_distance: float) -> Node3D:
	for node in get_tree().get_nodes_in_group("npc"):
		var npc_node := node as Node3D
		if npc_node == null:
			continue
		if npc_node.has_method("is_alive") and not npc_node.is_alive():
			continue
		if _flat_distance(global_position, npc_node.global_position) <= max_distance:
			return npc_node
	return null


func _update_aggro_state(delta: float) -> void:
	if not is_instance_valid(_aggro_target):
		if _aggro_timer > 0.0:
			_clear_aggro()
		return

	_aggro_timer = maxf(_aggro_timer - delta, 0.0)
	var dist_to_aggro := _flat_distance(global_position, _aggro_target.global_position)
	if _aggro_timer <= 0.0 or not _is_valid_aggro_target(_aggro_target) or dist_to_aggro > aggro_leash_range:
		_clear_aggro()


func _refresh_blocking_gate() -> void:
	if is_instance_valid(_blocking_gate):
		if not _blocking_gate.is_attackable():
			_blocking_gate = null
		else:
			var dist := _flat_distance(global_position, _blocking_gate.get_closest_attack_point(global_position))
			if dist > gate_detect_range + 1.0:
				_blocking_gate = null

	if _blocking_gate == null:
		_blocking_gate = _find_nearby_attackable_gate(gate_detect_range)


func _find_nearby_attackable_gate(max_distance: float) -> Gate:
	var closest_gate: Gate = null
	var best_dist := max_distance

	for node in get_tree().get_nodes_in_group("gate"):
		var gate := node as Gate
		if gate == null or not gate.is_attackable():
			continue
		var dist := _flat_distance(global_position, gate.get_closest_attack_point(global_position))
		if dist <= best_dist:
			best_dist = dist
			closest_gate = gate

	return closest_gate


func _is_gate_between_me_and(target: Node3D, gate: Gate) -> bool:
	var to_gate := gate.get_closest_attack_point(global_position) - global_position
	to_gate.y = 0.0
	var to_target := target.global_position - global_position
	to_target.y = 0.0

	if to_gate.length_squared() < 0.001 or to_target.length_squared() < 0.001:
		return false

	return to_gate.length() < to_target.length() and to_gate.normalized().dot(to_target.normalized()) > 0.35


func _get_target_point(target: Node3D) -> Vector3:
	if target is Gate:
		return (target as Gate).get_closest_attack_point(global_position)
	return target.global_position


func _get_attack_range_for(target: Node3D) -> float:
	if target == core_target:
		return core_attack_range
	if target is Gate:
		return gate_attack_range
	if target.is_in_group("npc"):
		return npc_attack_range
	return player_attack_range


func _flat_distance(a: Vector3, b: Vector3) -> float:
	var diff := b - a
	diff.y = 0.0
	return diff.length()


func _move_with_avoidance(desired_horizontal: Vector3, delta: float) -> void:
	if navigation_agent.avoidance_enabled:
		navigation_agent.set_velocity(desired_horizontal)
	else:
		_apply_velocity(desired_horizontal, delta)


func _on_velocity_computed(safe_velocity: Vector3) -> void:
	_apply_velocity(safe_velocity, get_physics_process_delta_time())


func _apply_velocity(horizontal_velocity: Vector3, delta: float) -> void:
	velocity.x = horizontal_velocity.x
	velocity.z = horizontal_velocity.z
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0

	move_and_slide()

	# Si colisionamos físicamente con una puerta atacable al intentar avanzar, la fijamos como obstáculo a destruir.
	for i in range(get_slide_collision_count()):
		var collider := get_slide_collision(i).get_collider()
		if collider is Gate:
			var gate := collider as Gate
			if gate.is_attackable():
				_blocking_gate = gate
				break


func _face_direction(direction: Vector3, delta: float) -> void:
	if direction.length_squared() < 0.001:
		return
	var target_yaw := atan2(-direction.x, -direction.z)
	body_mesh.rotation.y = lerp_angle(body_mesh.rotation.y, target_yaw, clampf(10.0 * delta, 0.0, 1.0))


func _perform_attack(target: Node3D) -> void:
	_attack_timer = attack_cooldown
	if target.has_method("take_damage"):
		target.take_damage(attack_damage, self)
	var tween := create_tween()
	body_mesh.scale = Vector3(1.18, 0.88, 1.18)
	tween.tween_property(body_mesh, "scale", Vector3.ONE, 0.14)


func _process_status_effects(delta: float) -> void:
	var dirty := false
	if _vuln_timer > 0.0:
		_vuln_timer = maxf(_vuln_timer - delta, 0.0)
		if _vuln_timer <= 0.0:
			_vuln_bonus_ratio = 0.0
			dirty = true

	if _burn_timer > 0.0:
		_burn_timer = maxf(_burn_timer - delta, 0.0)
		_burn_tick_accum += delta
		if _burn_tick_accum >= 0.5:
			var tick_dmg := _burn_dps * _burn_tick_accum
			_burn_tick_accum = 0.0
			var att := _burn_attacker if is_instance_valid(_burn_attacker) else null
			take_damage(tick_dmg, att)
		if _burn_timer <= 0.0:
			_burn_dps = 0.0
			dirty = true

	if dirty:
		_update_health_label()


func apply_burn(dps: float, duration: float, attacker: Node = null) -> void:
	if not health_component.is_alive() or dps <= 0.0 or duration <= 0.0:
		return
	_burn_dps = maxf(_burn_dps, dps)
	_burn_timer = maxf(_burn_timer, duration)
	if is_instance_valid(attacker):
		_burn_attacker = attacker
	_update_health_label()


func apply_stun(duration: float) -> void:
	if not health_component.is_alive() or duration <= 0.0:
		return
	_stun_timer = maxf(_stun_timer, duration)
	_update_health_label()


func apply_vulnerability(bonus_ratio: float, duration: float) -> void:
	if not health_component.is_alive() or bonus_ratio <= 0.0 or duration <= 0.0:
		return
	_vuln_bonus_ratio = maxf(_vuln_bonus_ratio, bonus_ratio)
	_vuln_timer = maxf(_vuln_timer, duration)
	_update_health_label()


func apply_knockback(direction: Vector3, speed: float = 14.0, duration: float = 0.28) -> void:
	if not health_component.is_alive() or duration <= 0.0:
		return
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.0001:
		flat = Vector3.FORWARD
	_knockback_vel = flat.normalized() * speed
	_knockback_timer = maxf(_knockback_timer, duration)


func configure_archetype(archetype: EnemyArchetype) -> void:
	## Define la clase del enemigo de oleada (Bruto / Asaltante / Asesino) antes de aplicar el escalado por oleada.
	enemy_archetype = archetype
	match archetype:
		EnemyArchetype.BRUTE:
			_archetype_name = "Bruto"
			health_component.max_health = 145.0
			attack_damage = 14.0
			move_speed = 3.4
			_base_color = Color(0.55, 0.16, 0.2)
			scale = Vector3(1.18, 1.18, 1.18)
		EnemyArchetype.ASSASSIN:
			_archetype_name = "Asesino"
			health_component.max_health = 78.0
			attack_damage = 20.0
			move_speed = 5.3
			_base_color = Color(0.68, 0.14, 0.5)
			scale = Vector3(0.9, 0.9, 0.9)
		_:
			_archetype_name = "Asaltante"
			health_component.max_health = 100.0
			attack_damage = 16.0
			move_speed = 4.2
			_base_color = Color(0.86, 0.22, 0.24)
			scale = Vector3.ONE
	health_component.reset_health()
	if _body_material != null:
		_body_material.albedo_color = _base_color
	_update_health_label()


func apply_wave_scaling(wave_number: int) -> void:
	## Escala Vida, Daño y Resistencias por oleada según la clase del enemigo.
	var steps := maxi(wave_number - 1, 0)
	if steps <= 0:
		return
	var hp_per_wave := 0.14
	var dmg_per_wave := 0.12
	var res_per_wave := 0.04
	var max_res := 0.40
	match enemy_archetype:
		EnemyArchetype.BRUTE:
			hp_per_wave = 0.22
			dmg_per_wave = 0.06
			res_per_wave = 0.06
			max_res = 0.54
		EnemyArchetype.ASSASSIN:
			hp_per_wave = 0.09
			dmg_per_wave = 0.18
			res_per_wave = 0.02
			max_res = 0.24

	var hp_mult := 1.0 + float(steps) * hp_per_wave
	var dmg_mult := 1.0 + float(steps) * dmg_per_wave
	_wave_resist_mult = maxf(1.0 - minf(float(steps) * res_per_wave, max_res), 0.45)
	health_component.max_health = health_component.max_health * hp_mult
	health_component.reset_health()
	attack_damage = attack_damage * dmg_mult
	_update_health_label()


func take_damage(amount: float, attacker: Node = null) -> void:
	if amount <= 0.0:
		return
	var final_amount := amount * _wave_resist_mult * (1.0 + _vuln_bonus_ratio)
	health_component.take_damage(final_amount, attacker)
	_play_hit_flash()

	if health_component.is_alive() and is_instance_valid(attacker) and attacker is Node3D:
		_register_threat(attacker as Node3D, final_amount)


func force_aggro(target: Node3D, duration: float = 4.0) -> void:
	## Fuerza el aggro hacia un objetivo concreto (preparado para el Taunt del Tanque en Fase 4).
	if not _is_valid_aggro_target(target):
		return
	_threat_by_attacker[target] = maxf(float(_threat_by_attacker.get(target, 0.0)), aggro_damage_threshold * 2.0)
	_set_aggro_target(target, duration)


func _register_threat(attacker: Node3D, damage_amount: float) -> void:
	if not _is_valid_aggro_target(attacker):
		return

	var new_threat := float(_threat_by_attacker.get(attacker, 0.0)) + damage_amount
	_threat_by_attacker[attacker] = new_threat

	var top_attacker: Node3D = null
	var highest_threat := aggro_damage_threshold - 0.001

	for key in _threat_by_attacker.keys():
		var candidate := key as Node3D
		if not _is_valid_aggro_target(candidate):
			_threat_by_attacker.erase(key)
			continue
		if _flat_distance(global_position, candidate.global_position) > aggro_leash_range:
			continue
		var candidate_threat := float(_threat_by_attacker[key])
		if candidate_threat >= highest_threat:
			highest_threat = candidate_threat
			top_attacker = candidate

	if top_attacker != null:
		_set_aggro_target(top_attacker, aggro_duration)


func _set_aggro_target(target: Node3D, duration: float) -> void:
	var changed := _aggro_target != target
	_aggro_target = target
	_aggro_timer = maxf(_aggro_timer, duration)
	_update_aggro_visuals()
	if changed:
		aggro_changed.emit(_aggro_target)


func _clear_aggro() -> void:
	var had_aggro := _aggro_target != null
	_aggro_target = null
	_aggro_timer = 0.0
	_threat_by_attacker.clear()
	_update_aggro_visuals()
	if had_aggro:
		aggro_changed.emit(null)


func _is_valid_aggro_target(candidate: Node3D) -> bool:
	if not is_instance_valid(candidate):
		return false
	if candidate == core_target or candidate is Gate or candidate.is_in_group("enemy") or candidate.is_in_group("villager"):
		return false
	if candidate.has_method("is_alive") and not candidate.is_alive():
		return false
	return true


func _update_aggro_visuals() -> void:
	if _visor_material != null:
		if is_instance_valid(_aggro_target):
			_visor_material.albedo_color = Color(1.0, 0.55, 0.08)
			_visor_material.emission_enabled = true
			_visor_material.emission = Color(1.0, 0.42, 0.05)
			_visor_material.emission_energy_multiplier = 2.0
		else:
			_visor_material.albedo_color = _base_visor_color
			_visor_material.emission_enabled = false
	_update_health_label()


func _play_hit_flash() -> void:
	if _body_material == null:
		return
	_body_material.albedo_color = Color(1.0, 0.85, 0.85)
	var tween := create_tween()
	tween.tween_property(_body_material, "albedo_color", _base_color, 0.1)


func _on_health_changed(_current: float, _maximum: float) -> void:
	_update_health_label()


func _on_died(killer: Node) -> void:
	enemy_died.emit(self, killer)
	queue_free()


func _update_health_label() -> void:
	var hp_text := "%s | %d / %d" % [_archetype_name, ceili(health_component.current_health), ceili(health_component.max_health)]
	var tags: PackedStringArray = []
	if _stun_timer > 0.0:
		tags.append("ATURD")
	if _burn_timer > 0.0:
		tags.append("QUEMA")
	if _vuln_timer > 0.0:
		tags.append("+%d%%" % roundi(_vuln_bonus_ratio * 100.0))
	var tag_str := (" [%s]" % ",".join(tags)) if not tags.is_empty() else ""

	if is_instance_valid(_aggro_target):
		health_label.text = "! AGGRO | %s%s" % [hp_text, tag_str]
		health_label.modulate = Color(1.0, 0.65, 0.15)
	elif _burn_timer > 0.0:
		health_label.text = "%s%s" % [hp_text, tag_str]
		health_label.modulate = Color(1.0, 0.45, 0.2)
	elif _stun_timer > 0.0:
		health_label.text = "%s%s" % [hp_text, tag_str]
		health_label.modulate = Color(1.0, 0.92, 0.35)
	else:
		health_label.text = "%s%s" % [hp_text, tag_str]
		health_label.modulate = Color(1.0, 1.0, 1.0)
