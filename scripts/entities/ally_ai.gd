class_name AllyAI
extends CharacterBody3D

## Compañero controlado por IA (Fase 4):
## - Estados: FOLLOW (seguir al jugador en formación), ATTACK (atacar enemigos y usar habilidad Q) y FLEE (huir con baja vida).
## - Usa el mismo sistema de clases, recursos (Maná/Furia) y habilidades Q que el jugador.

enum AIState {
	FOLLOW,
	ATTACK,
	FLEE,
	DEAD,
}

signal ally_died(ally: AllyAI)
signal state_changed(ally: AllyAI, new_state: AIState)

@export var hero_class: CharacterClassData.HeroClass = CharacterClassData.HeroClass.ENGINEER
@export var deal_damage_enabled: bool = false
@export var engage_range: float = 16.0
@export var flee_health_ratio: float = 0.32
@export var flee_recover_ratio: float = 0.52
@export var flee_danger_range: float = 9.0
@export var follow_stop_distance: float = 1.6
@export var out_of_combat_regen_per_sec: float = 6.0
@export var projectile_scene: PackedScene
@export var turret_scene: PackedScene

@onready var health_component: HealthComponent = $HealthComponent
@onready var resource_component: ResourceComponent = $ResourceComponent
@onready var navigation_agent: NavigationAgent3D = $NavigationAgent3D
@onready var visual_pivot: Node3D = $VisualPivot
@onready var body_mesh: MeshInstance3D = $VisualPivot/BodyMesh
@onready var attack_origin: Marker3D = $VisualPivot/AttackOrigin
@onready var status_label: Label3D = $StatusLabel

var current_state: AIState = AIState.FOLLOW
var stat_multiplier: float = 1.0

var _class_name_text: String = "Ingeniero"
var _base_max_health: float = 115.0
var _base_move_speed: float = 8.5
var _base_basic_damage: float = 20.0
var _move_speed: float = 8.5
var _basic_damage: float = 20.0
var _attack_cooldown: float = 0.42
var _attack_range: float = 10.0
var _q_cost: float = 35.0
var _q_cooldown: float = 7.0
var _q_cooldown_timer: float = 0.0
var _reanimar_delay_timer: float = 0.0
var _attack_timer: float = 0.0
var _path_timer: float = 0.0
var _upgrade_mult: float = 1.0
var _synergy_mult: float = 1.0
var _level_mult: float = 1.0
var _temp_damage_mult: float = 1.0
var _temp_speed_mult: float = 1.0
var _temp_buff_timer: float = 0.0
var _temp_resist_mult: float = 1.0
var _resist_timer: float = 0.0
var _regen_per_sec: float = 0.0
var _regen_timer: float = 0.0
var _lifesteal_ratio: float = 0.0
var _lifesteal_timer: float = 0.0
var _repel_aura_timer: float = 0.0
var _repel_tick_accum: float = 0.0
var _burn_aura_dps: float = 0.0
var _burn_aura_timer: float = 0.0
var _burn_aura_accum: float = 0.0

var _follow_target: Node3D = null
var _core_target: Node3D = null
var _formation_offset: Vector3 = Vector3(2.4, 0.0, 2.0)
var _current_enemy: Node3D = null
var _active_turrets: Array[EngineerTurret] = []

var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _body_material: StandardMaterial3D
var _base_color: Color = Color(0.92, 0.48, 0.16)


func _ready() -> void:
	add_to_group("ally")
	add_to_group("friendly")

	if body_mesh.material_override is StandardMaterial3D:
		_body_material = body_mesh.material_override.duplicate() as StandardMaterial3D
		body_mesh.material_override = _body_material
		_base_color = _body_material.albedo_color

	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)
	resource_component.resource_changed.connect(_on_resource_changed)

	apply_hero_class(hero_class)


func setup(
	new_class: CharacterClassData.HeroClass,
	follow_node: Node3D,
	core_node: Node3D,
	formation_offset: Vector3
) -> void:
	_follow_target = follow_node
	_core_target = core_node
	_formation_offset = formation_offset
	if is_node_ready():
		apply_hero_class(new_class)
	else:
		hero_class = new_class


func apply_hero_class(new_class: CharacterClassData.HeroClass) -> void:
	hero_class = new_class
	var cfg := CharacterClassData.get_config(hero_class)

	_class_name_text = str(cfg["name"])
	_base_max_health = float(cfg["max_health"])
	_base_move_speed = float(cfg["move_speed"]) * 0.95
	_base_basic_damage = float(cfg["basic_damage"])
	_attack_cooldown = float(cfg["attack_cooldown"]) + 0.08
	_attack_range = float(cfg["attack_range"])
	_q_cost = float(cfg["q_cost"])
	_q_cooldown = float(cfg["q_cooldown"])
	_q_cooldown_timer = 1.0

	_recalculate_stats(true)
	resource_component.configure_capacity(
		float(cfg["max_resource"]),
		float(cfg["mana_regen"])
	)

	_base_color = cfg["color"] as Color
	if _body_material != null:
		_body_material.albedo_color = _base_color

	_set_state(AIState.FOLLOW)
	_update_status_label()


func is_alive() -> bool:
	return current_state != AIState.DEAD and health_component.is_alive()


func set_stat_multiplier(multiplier: float) -> void:
	stat_multiplier = clampf(multiplier, 0.25, 3.0)


func apply_temporary_buff(dmg_mult: float, spd_mult: float, duration: float) -> void:
	_temp_damage_mult = maxf(_temp_damage_mult, dmg_mult)
	_temp_speed_mult = maxf(_temp_speed_mult, spd_mult)
	_temp_buff_timer = maxf(_temp_buff_timer, duration)


func apply_resistance_buff(dmg_taken_mult: float, duration: float) -> void:
	_temp_resist_mult = minf(_temp_resist_mult, dmg_taken_mult)
	_resist_timer = maxf(_resist_timer, duration)


func apply_regen_buff(hp_per_sec: float, duration: float) -> void:
	_regen_per_sec = maxf(_regen_per_sec, hp_per_sec)
	_regen_timer = maxf(_regen_timer, duration)


func apply_lifesteal_buff(ratio: float, duration: float) -> void:
	_lifesteal_ratio = maxf(_lifesteal_ratio, ratio)
	_lifesteal_timer = maxf(_lifesteal_timer, duration)


func apply_repel_aura(duration: float) -> void:
	_repel_aura_timer = maxf(_repel_aura_timer, duration)


func apply_burn_aura_buff(dps: float, duration: float) -> void:
	_burn_aura_dps = maxf(_burn_aura_dps, dps)
	_burn_aura_timer = maxf(_burn_aura_timer, duration)


func get_burn_on_hit_dps() -> float:
	return _burn_aura_dps if _burn_aura_timer > 0.0 else 0.0


func on_lifesteal_damage_dealt(damage_dealt: float) -> void:
	if _lifesteal_timer > 0.0 and _lifesteal_ratio > 0.0 and damage_dealt > 0.0:
		health_component.heal(damage_dealt * _lifesteal_ratio)


func apply_gold_upgrade() -> void:
	_upgrade_mult += 0.15
	_recalculate_stats(false)
	health_component.heal(25.0)


func apply_support_synergy_boost() -> void:
	_synergy_mult *= 1.12
	_recalculate_stats(false)
	health_component.heal(20.0)


func apply_level_bonus(level: int) -> void:
	_level_mult = 1.0 + float(maxi(level - 1, 0)) * 0.08
	_recalculate_stats(false)
	health_component.heal(15.0)


func _recalculate_stats(reset_hp: bool) -> void:
	var new_max_hp := _base_max_health * _upgrade_mult * _synergy_mult * _level_mult
	var ratio := health_component.current_health / maxf(health_component.max_health, 1.0)
	health_component.max_health = new_max_hp
	if reset_hp:
		health_component.reset_health()
	elif health_component.is_alive():
		health_component.current_health = clampf(new_max_hp * ratio, 1.0, new_max_hp)
		health_component.health_changed.emit(health_component.current_health, health_component.max_health)
	_move_speed = _base_move_speed * _synergy_mult
	_basic_damage = _base_basic_damage * _upgrade_mult * _synergy_mult * _level_mult
	_update_status_label()


func get_class_display_name() -> String:
	return _class_name_text


func get_state_name() -> String:
	match current_state:
		AIState.FOLLOW:
			return "SEGUIR"
		AIState.ATTACK:
			return "ATACAR"
		AIState.FLEE:
			return "HUIR"
		AIState.DEAD:
			return "CAÍDO"
	return ""


func take_damage(amount: float, attacker: Node = null) -> void:
	if not is_alive():
		return
	var mitigated := amount * _temp_resist_mult
	health_component.take_damage(mitigated, attacker)
	resource_component.on_damage_taken(mitigated)
	_play_hit_flash()


func on_attack_hit(damage_dealt: float) -> void:
	resource_component.on_damage_dealt(damage_dealt)


func respawn(spawn_position: Vector3, hp_ratio: float = 1.0) -> void:
	global_position = spawn_position
	velocity = Vector3.ZERO
	health_component.reset_health()
	if hp_ratio < 1.0:
		health_component.current_health = maxf(health_component.max_health * clampf(hp_ratio, 0.25, 1.0), 1.0)
		health_component.health_changed.emit(health_component.current_health, health_component.max_health)
	resource_component.reset_resource()
	if _body_material != null:
		_body_material.albedo_color = _base_color
	_set_state(AIState.FOLLOW)
	_update_status_label()


func _physics_process(delta: float) -> void:
	if _temp_buff_timer > 0.0:
		_temp_buff_timer = maxf(_temp_buff_timer - delta, 0.0)
		if _temp_buff_timer <= 0.0:
			_temp_damage_mult = 1.0
			_temp_speed_mult = 1.0
	if _resist_timer > 0.0:
		_resist_timer = maxf(_resist_timer - delta, 0.0)
		if _resist_timer <= 0.0:
			_temp_resist_mult = 1.0
	if _regen_timer > 0.0:
		_regen_timer = maxf(_regen_timer - delta, 0.0)
		if is_alive():
			health_component.heal(_regen_per_sec * delta)
		if _regen_timer <= 0.0:
			_regen_per_sec = 0.0
	if _lifesteal_timer > 0.0:
		_lifesteal_timer = maxf(_lifesteal_timer - delta, 0.0)
		if _lifesteal_timer <= 0.0:
			_lifesteal_ratio = 0.0
	if _repel_aura_timer > 0.0 and is_alive():
		_repel_aura_timer = maxf(_repel_aura_timer - delta, 0.0)
		_repel_tick_accum += delta
		if _repel_tick_accum >= 1.0:
			_repel_tick_accum = 0.0
			ClassAbilityExecutor._cast_shockwave_knockback(self, 4.4, 0.0, 11.0, 0.22, Color(0.32, 0.95, 0.72, 0.5))
	if _burn_aura_timer > 0.0 and is_alive():
		_burn_aura_timer = maxf(_burn_aura_timer - delta, 0.0)
		_burn_aura_accum += delta
		if _burn_aura_accum >= 0.5:
			_burn_aura_accum = 0.0
			for node in get_tree().get_nodes_in_group("enemy"):
				var e := node as Node3D
				if e != null and e.is_inside_tree() and _flat_distance(global_position, e.global_position) <= 4.5:
					if e.has_method("apply_burn"):
						e.apply_burn(_burn_aura_dps, 2.0, self)
		if _burn_aura_timer <= 0.0:
			_burn_aura_dps = 0.0

	if not is_inside_tree() or current_state == AIState.DEAD or not health_component.is_alive():
		if is_inside_tree():
			_apply_horizontal_velocity(Vector3.ZERO, delta)
		return

	if _attack_timer > 0.0:
		_attack_timer = maxf(_attack_timer - delta, 0.0)
	if _q_cooldown_timer > 0.0:
		_q_cooldown_timer = maxf(_q_cooldown_timer - delta, 0.0)

	# Soporte IA: usa Reanimar (1 vez por oleada) si el jugador o un aliado cae o está poseído.
	if hero_class == CharacterClassData.HeroClass.SUPPORT and GameManager.instance != null:
		if GameManager.instance.can_use_reanimar() and GameManager.instance.has_reanimar_target():
			_reanimar_delay_timer += delta
			if _reanimar_delay_timer >= 1.2:
				_reanimar_delay_timer = 0.0
				ClassAbilityExecutor.cast_support_reanimar(self)
		else:
			_reanimar_delay_timer = 0.0

	_current_enemy = _find_nearest_enemy(engage_range)
	_evaluate_state(delta)

	match current_state:
		AIState.FLEE:
			_process_flee(delta)
		AIState.ATTACK:
			_process_attack(delta)
		AIState.FOLLOW:
			_process_follow(delta)


func _evaluate_state(delta: float) -> void:
	var hp_ratio := health_component.current_health / maxf(health_component.max_health, 1.0)
	var nearest_danger := _find_nearest_enemy(flee_danger_range)

	# Soporte intenta curar si alguien cercano (o él mismo) está herido.
	if hero_class == CharacterClassData.HeroClass.SUPPORT:
		_try_use_support_q()

	if current_state == AIState.FLEE:
		var enemy_still_near := is_instance_valid(_find_nearest_enemy(flee_danger_range + 2.0))
		if not enemy_still_near:
			health_component.heal(out_of_combat_regen_per_sec * delta)
		if hp_ratio >= flee_recover_ratio or (not enemy_still_near and hp_ratio > flee_health_ratio):
			_set_state(AIState.ATTACK if is_instance_valid(_current_enemy) else AIState.FOLLOW)
		return

	if hp_ratio <= flee_health_ratio and is_instance_valid(nearest_danger):
		_set_state(AIState.FLEE)
		return

	if is_instance_valid(_current_enemy):
		_set_state(AIState.ATTACK)
	else:
		_set_state(AIState.FOLLOW)
		health_component.heal(out_of_combat_regen_per_sec * 0.5 * delta)


func _process_flee(delta: float) -> void:
	var retreat_point := global_position
	if is_instance_valid(_core_target):
		retreat_point = _core_target.global_position + Vector3(_formation_offset.x, 0.0, -1.5)
	elif is_instance_valid(_current_enemy):
		var away := (global_position - _current_enemy.global_position)
		away.y = 0.0
		if away.length_squared() > 0.01:
			retreat_point = global_position + away.normalized() * 8.0

	if _flat_distance(global_position, retreat_point) <= 1.8:
		_apply_horizontal_velocity(Vector3.ZERO, delta)
		return

	_navigate_toward(retreat_point, delta, 1.1)


func _process_attack(delta: float) -> void:
	if not is_instance_valid(_current_enemy):
		_set_state(AIState.FOLLOW)
		return

	var to_enemy := _current_enemy.global_position - global_position
	to_enemy.y = 0.0
	var dist := to_enemy.length()

	_try_use_combat_q(_current_enemy, dist)

	if dist <= _attack_range:
		_apply_horizontal_velocity(Vector3.ZERO, delta)
		_face_direction(to_enemy, delta)
		if _attack_timer <= 0.0:
			_fire_basic_attack(_current_enemy)
	else:
		_navigate_toward(_current_enemy.global_position, delta, 1.0)


func _process_follow(delta: float) -> void:
	var anchor: Node3D = _follow_target
	if not is_instance_valid(anchor) or (anchor.has_method("is_alive") and not anchor.is_alive()):
		anchor = _core_target
	if not is_instance_valid(anchor):
		_apply_horizontal_velocity(Vector3.ZERO, delta)
		return

	var desired_pos := anchor.global_position + _formation_offset
	if _flat_distance(global_position, desired_pos) <= follow_stop_distance:
		_apply_horizontal_velocity(Vector3.ZERO, delta)
		return

	_navigate_toward(desired_pos, delta, 1.0)


func _try_use_combat_q(enemy: Node3D, dist_to_enemy: float) -> void:
	if _q_cooldown_timer > 0.0 or not resource_component.has_enough(_q_cost):
		return

	var should_cast := false
	match hero_class:
		CharacterClassData.HeroClass.TANK:
			should_cast = dist_to_enemy <= ClassAbilityExecutor.TANK_TAUNT_RADIUS * 0.9
		CharacterClassData.HeroClass.ENGINEER:
			should_cast = dist_to_enemy <= 12.5 and _count_alive_turrets() < ClassAbilityExecutor.MAX_TURRETS_PER_ENGINEER
		CharacterClassData.HeroClass.MAGE:
			should_cast = dist_to_enemy <= ClassAbilityExecutor.MAGE_NOVA_RADIUS * 0.9
		CharacterClassData.HeroClass.CARRY:
			should_cast = dist_to_enemy <= _attack_range
		CharacterClassData.HeroClass.SUPPORT:
			return

	if not should_cast:
		return

	var aim_dir := enemy.global_position - global_position
	aim_dir.y = 0.0
	aim_dir = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else -visual_pivot.global_basis.z

	var effective_mult := stat_multiplier if deal_damage_enabled else 0.0
	var casted := ClassAbilityExecutor.cast_q(
		self,
		hero_class,
		aim_dir,
		Vector3.INF,
		projectile_scene,
		turret_scene,
		_active_turrets,
		effective_mult
	)
	if casted:
		resource_component.consume(_q_cost)
		_q_cooldown_timer = _q_cooldown


func _try_use_support_q() -> void:
	if _q_cooldown_timer > 0.0 or not resource_component.has_enough(_q_cost):
		return

	var needs_heal := false
	var friendlies: Array[Node] = []
	friendlies.append_array(get_tree().get_nodes_in_group("player"))
	friendlies.append_array(get_tree().get_nodes_in_group("ally"))

	for node in friendlies:
		var f3d := node as Node3D
		if f3d == null or (f3d.has_method("is_alive") and not f3d.is_alive()):
			continue
		if _flat_distance(global_position, f3d.global_position) > ClassAbilityExecutor.SUPPORT_HEAL_RADIUS:
			continue
		var hc := f3d.get_node_or_null("HealthComponent") as HealthComponent
		if hc != null and hc.current_health / maxf(hc.max_health, 1.0) <= 0.75:
			needs_heal = true
			break

	if not needs_heal:
		return

	if ClassAbilityExecutor.cast_q(
		self,
		hero_class,
		-visual_pivot.global_basis.z,
		Vector3.INF,
		projectile_scene,
		turret_scene,
		_active_turrets,
		stat_multiplier
	):
		resource_component.consume(_q_cost)
		_q_cooldown_timer = _q_cooldown


func _count_alive_turrets() -> int:
	var count := 0
	for t in _active_turrets:
		if is_instance_valid(t) and t.is_alive():
			count += 1
	return count


func _fire_basic_attack(target: Node3D) -> void:
	if projectile_scene == null:
		return
	_attack_timer = _attack_cooldown

	var spawn_pos := attack_origin.global_position
	var aim_dir := target.global_position - spawn_pos
	aim_dir.y = 0.0
	aim_dir = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else -visual_pivot.global_basis.z

	var proj := projectile_scene.instantiate() as BasicAttackProjectile
	if proj == null:
		return
	get_tree().current_scene.add_child(proj)
	proj.global_position = spawn_pos
	var final_damage := (_basic_damage * stat_multiplier * _temp_damage_mult) if deal_damage_enabled else 0.0
	proj.initialize(aim_dir, final_damage, self)


func _find_nearest_enemy(max_range: float) -> Node3D:
	var best: Node3D = null
	var best_dist := max_range

	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Node3D
		if enemy == null or not enemy.is_inside_tree():
			continue
		var hc := enemy.get_node_or_null("HealthComponent") as HealthComponent
		if hc == null or not hc.is_alive():
			continue
		var dist := _flat_distance(global_position, enemy.global_position)
		if dist <= best_dist:
			best_dist = dist
			best = enemy

	return best


func _navigate_toward(target_pos: Vector3, delta: float, speed_scale: float) -> void:
	var next_pos := target_pos
	if NavigationServer3D.map_get_iteration_id(navigation_agent.get_navigation_map()) > 0:
		_path_timer -= delta
		if _path_timer <= 0.0:
			_path_timer = 0.2
			navigation_agent.target_position = target_pos
		next_pos = navigation_agent.get_next_path_position()

	var move_dir := next_pos - global_position
	move_dir.y = 0.0
	if move_dir.length_squared() < 0.001:
		move_dir = target_pos - global_position
		move_dir.y = 0.0

	if move_dir.length_squared() > 0.001:
		move_dir = move_dir.normalized()
		_face_direction(move_dir, delta)
		_apply_horizontal_velocity(move_dir * _move_speed * stat_multiplier * _temp_speed_mult * speed_scale, delta)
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
	visual_pivot.rotation.y = lerp_angle(visual_pivot.rotation.y, target_yaw, clampf(12.0 * delta, 0.0, 1.0))


func _set_state(new_state: AIState) -> void:
	if current_state == new_state:
		return
	current_state = new_state
	_update_status_label()
	state_changed.emit(self, current_state)


func _play_hit_flash() -> void:
	if _body_material == null or not is_alive():
		return
	_body_material.albedo_color = Color(1.0, 0.3, 0.3)
	var tween := create_tween()
	tween.tween_property(_body_material, "albedo_color", _base_color, 0.12)


func _on_health_changed(_current: float, _maximum: float) -> void:
	_update_status_label()


func _on_resource_changed(_current: float, _maximum: float, _rtype: ResourceComponent.ResourceType) -> void:
	_update_status_label()


func _on_died(_killer: Node) -> void:
	_set_state(AIState.DEAD)
	if _body_material != null:
		_body_material.albedo_color = Color(0.25, 0.25, 0.28)
	_update_status_label()
	ally_died.emit(self)


func _update_status_label() -> void:
	if current_state == AIState.DEAD:
		status_label.text = "[IA] %s | CAÍDO" % _class_name_text
		status_label.modulate = Color(1.0, 0.35, 0.35)
		return

	status_label.text = "[IA] %s (%s) | %d/%d" % [
		_class_name_text,
		get_state_name(),
		ceili(health_component.current_health),
		ceili(health_component.max_health)
	]
	match current_state:
		AIState.FLEE:
			status_label.modulate = Color(1.0, 0.9, 0.25)
		AIState.ATTACK:
			status_label.modulate = Color(1.0, 0.72, 0.45)
		_:
			status_label.modulate = Color(0.75, 1.0, 0.82)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	var diff := b - a
	diff.y = 0.0
	return diff.length()
