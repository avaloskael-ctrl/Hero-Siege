class_name Miniboss
extends Enemy

## Miniboss de la Ciudad Zero (Fase 6):
## - 9 variantes que pueden fusionarse entre sí al acercarse (incrementando tamaño, vida y daño).
## - Al morir desbloquea Sinergias y reduce la penalización de la Caballería.
## - Puede ser poseído por el Jugador si muere durante una oleada de Minibosses (Sed de Sangre y umbral de daño).

signal miniboss_fused(survivor: Miniboss, new_tier: int)
signal possession_damage_progressed(current_damage: float, threshold: float, bloodlust_remaining: float)
signal possession_threshold_reached(miniboss: Miniboss)
signal possession_bloodlust_expired(miniboss: Miniboss)

const MINIBOSS_NAMES: PackedStringArray = [
	"Heraldo del Vacío",
	"Rompepuertas",
	"Tejedor de Maná",
	"Coloso Carmesí",
	"Centinela Zero",
	"Devorador",
	"Aullador",
	"Señor de Ceniza",
	"Vanguardia Corrupta",
]

@export var fusion_range: float = 3.2
@export var fusion_arm_delay: float = 4.0
@export var possession_damage_threshold: float = 120.0
@export var possession_bloodlust_duration: float = 12.0
@export var possession_attack_damage: float = 42.0
@export var possession_attack_radius: float = 4.6

var miniboss_index: int = 0
var miniboss_title: String = "Miniboss"
var fusion_tier: int = 1
var is_possessed_by_player: bool = false

var _alive_time: float = 0.0
var _fusion_consumed: bool = false
var _possession_damage_dealt: float = 0.0
var _bloodlust_timer: float = 0.0
var _possessed_attack_cd: float = 0.0


func _ready() -> void:
	super._ready()
	add_to_group("miniboss")
	add_to_group("boss")
	_apply_miniboss_stats()


func configure_miniboss(index: int) -> void:
	miniboss_index = index % MINIBOSS_NAMES.size()
	miniboss_title = MINIBOSS_NAMES[miniboss_index]
	if is_node_ready():
		_update_health_label()


func apply_wave_scaling(wave_number: int) -> void:
	## Los Minibosses escalan +20% Vida, +14% Daño y +5% Resistencias por oleada.
	var steps := maxi(wave_number - 1, 0)
	if steps <= 0:
		return
	var hp_mult := 1.0 + float(steps) * 0.20
	var dmg_mult := 1.0 + float(steps) * 0.14
	_wave_resist_mult = maxf(1.0 - minf(float(steps) * 0.05, 0.45), 0.55)
	health_component.max_health = health_component.max_health * hp_mult
	health_component.reset_health()
	attack_damage = attack_damage * dmg_mult
	_update_health_label()


func _apply_miniboss_stats() -> void:
	var scale_val := 1.45 + float(fusion_tier - 1) * 0.25
	scale = Vector3(scale_val, scale_val, scale_val)
	move_speed = 3.5 + float(fusion_tier - 1) * 0.2
	attack_damage = 28.0 + float(fusion_tier - 1) * 12.0
	core_attack_range = 3.4
	gate_attack_range = 2.1
	player_attack_range = 2.4
	_update_health_label()


func set_possessed_by_player(active: bool) -> void:
	is_possessed_by_player = active
	if active:
		_possession_damage_dealt = 0.0
		_bloodlust_timer = possession_bloodlust_duration
		_possessed_attack_cd = 0.0
		_clear_aggro()
		if _body_material != null:
			_body_material.albedo_color = Color(0.85, 0.12, 0.95)
			_body_material.emission_enabled = true
			_body_material.emission = Color(0.75, 0.1, 0.95)
			_body_material.emission_energy_multiplier = 1.6
	else:
		if _body_material != null:
			_body_material.albedo_color = _base_color
			_body_material.emission_enabled = false
	_update_health_label()


func _physics_process(delta: float) -> void:
	if not is_inside_tree() or not health_component.is_alive() or _fusion_consumed:
		return

	_alive_time += delta

	if is_possessed_by_player:
		_process_possessed_control(delta)
		return

	_try_fuse_with_nearby_miniboss()
	super._physics_process(delta)


func _process_possessed_control(delta: float) -> void:
	if _possessed_attack_cd > 0.0:
		_possessed_attack_cd = maxf(_possessed_attack_cd - delta, 0.0)

	_bloodlust_timer = maxf(_bloodlust_timer - delta, 0.0)
	possession_damage_progressed.emit(_possession_damage_dealt, possession_damage_threshold, _bloodlust_timer)
	_update_health_label()

	if _bloodlust_timer <= 0.0:
		set_possessed_by_player(false)
		possession_bloodlust_expired.emit(self)
		return

	# Movimiento WASD relativo a cámara durante Posesión.
	var input_vec := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var move_dir := _get_camera_relative_direction(input_vec)
	var horizontal := move_dir * (move_speed * 1.9)
	if move_dir.length_squared() > 0.01:
		_face_direction(move_dir, delta)
	_apply_velocity(horizontal, delta)

	# Clic Izquierdo (o Q): Golpe de Sed de Sangre que acumula daño hacia el umbral.
	if (Input.is_action_pressed("basic_attack") or Input.is_action_just_pressed("ability_q")) and _possessed_attack_cd <= 0.0:
		_perform_possessed_slam()


func _perform_possessed_slam() -> void:
	_possessed_attack_cd = 0.65
	var hit_damage := 0.0

	# Puede descargar la Sed de Sangre sobre enemigos, puertas o aliados cercanos para llenar el umbral.
	var targets: Array[Node] = []
	targets.append_array(get_tree().get_nodes_in_group("enemy"))
	targets.append_array(get_tree().get_nodes_in_group("ally"))
	targets.append_array(get_tree().get_nodes_in_group("gate"))

	for node in targets:
		var t3d := node as Node3D
		if t3d == null or t3d == self or not t3d.is_inside_tree():
			continue
		if _flat_distance(global_position, t3d.global_position) <= possession_attack_radius:
			if t3d.has_method("take_damage"):
				t3d.take_damage(possession_attack_damage, self)
				hit_damage += possession_attack_damage

	# Incluso en combate aislado, el estallido corrompido inflige desgaste interno de Sed de Sangre.
	if hit_damage <= 0.0:
		hit_damage = 20.0

	_possession_damage_dealt += hit_damage
	_bloodlust_timer = minf(_bloodlust_timer + 1.5, possession_bloodlust_duration)
	ClassAbilityExecutor._spawn_ring_vfx(self, possession_attack_radius, Color(0.88, 0.14, 0.95, 0.9))
	possession_damage_progressed.emit(_possession_damage_dealt, possession_damage_threshold, _bloodlust_timer)
	_update_health_label()

	if _possession_damage_dealt >= possession_damage_threshold:
		set_possessed_by_player(false)
		# Ruptura interna del Miniboss al superar el umbral de daño de Posesión.
		health_component.take_damage(health_component.max_health * 0.45, null)
		possession_threshold_reached.emit(self)


func _get_camera_relative_direction(input_vec: Vector2) -> Vector3:
	if input_vec.length_squared() < 0.0001:
		return Vector3.ZERO
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return Vector3(input_vec.x, 0.0, input_vec.y).normalized()
	var cam_forward := -camera.global_basis.z
	cam_forward.y = 0.0
	cam_forward = cam_forward.normalized()
	var cam_right := camera.global_basis.x
	cam_right.y = 0.0
	cam_right = cam_right.normalized()
	return (cam_right * input_vec.x - cam_forward * input_vec.y).normalized()


func _try_fuse_with_nearby_miniboss() -> void:
	if _alive_time < fusion_arm_delay or fusion_tier >= 3:
		return

	for node in get_tree().get_nodes_in_group("miniboss"):
		var other := node as Miniboss
		if other == null or other == self or other._fusion_consumed or other.is_possessed_by_player:
			continue
		if not other.health_component.is_alive() or other._alive_time < fusion_arm_delay:
			continue
		# Desempate determinista por instance_id para evitar fusión doble en el mismo frame.
		if get_instance_id() > other.get_instance_id():
			continue
		if _flat_distance(global_position, other.global_position) <= fusion_range:
			_absorb_miniboss(other)
			return


func _absorb_miniboss(other: Miniboss) -> void:
	other._fusion_consumed = true
	fusion_tier += other.fusion_tier
	var added_hp := other.health_component.current_health * 0.85
	health_component.max_health += added_hp
	health_component.heal(added_hp)
	_apply_miniboss_stats()

	ClassAbilityExecutor._spawn_ring_vfx(self, 5.5, Color(0.75, 0.2, 1.0, 0.9))
	print("[Miniboss] ¡FUSIÓN! %s absorbió a %s (Fusión Nv.%d, HP %d)." % [
		miniboss_title,
		other.miniboss_title,
		fusion_tier,
		ceili(health_component.current_health)
	])
	other.queue_free()
	miniboss_fused.emit(self, fusion_tier)


func _on_died(killer: Node) -> void:
	if _fusion_consumed:
		queue_free()
		return
	if is_possessed_by_player:
		set_possessed_by_player(false)
		possession_threshold_reached.emit(self)
	super._on_died(killer)


func _update_health_label() -> void:
	var hp_text := "%d / %d" % [ceili(health_component.current_health), ceili(health_component.max_health)]
	if is_possessed_by_player:
		health_label.text = "POSEÍDO (SED %.1fs) | Umbral %d/%d | %s" % [
			_bloodlust_timer,
			int(_possession_damage_dealt),
			int(possession_damage_threshold),
			hp_text
		]
		health_label.modulate = Color(0.95, 0.45, 1.0)
		return

	var tier_tag := " [Fusión x%d]" % fusion_tier if fusion_tier > 1 else ""
	if is_instance_valid(_aggro_target):
		health_label.text = "! MINIBOSS %s%s | %s" % [miniboss_title, tier_tag, hp_text]
		health_label.modulate = Color(1.0, 0.65, 0.15)
	else:
		health_label.text = "MINIBOSS %s%s | %s" % [miniboss_title, tier_tag, hp_text]
		health_label.modulate = Color(1.0, 0.42, 0.65)
