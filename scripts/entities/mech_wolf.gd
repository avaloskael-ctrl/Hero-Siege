class_name MechWolf
extends CharacterBody3D

## Lobo Mecánico del Ingeniero (Furia) — Ingenio Salvaje / Implosión / Neutrones:
## - Persigue y muerde al mismo enemigo al que ataca su dueño (o al enemigo más cercano).
## - Cada mordisco genera +2 de Furia para el dueño.
## - Puede ser buffeado con Neutrones (+velocidad de ataque, +daño, y potencia Implosión).
## - Puede detonarse con Implosión (daño masivo en área + quemadura).

signal wolf_destroyed(wolf: MechWolf)

@export var move_speed: float = 9.8
@export var bite_damage: float = 18.0
@export var bite_cooldown: float = 0.72
@export var bite_range: float = 1.9
@export var fury_per_bite: float = 2.0
@export var lifetime: float = 22.0

@onready var health_component: HealthComponent = $HealthComponent
@onready var visual_pivot: Node3D = $VisualPivot
@onready var body_mesh: MeshInstance3D = $VisualPivot/BodyMesh
@onready var status_label: Label3D = $StatusLabel

var owner_actor: Node = null
var is_neutron_empowered: bool = false

var _remaining_lifetime: float = 22.0
var _bite_timer: float = 0.2
var _neutron_timer: float = 0.0
var _damage_mult: float = 1.0
var _speed_mult: float = 1.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _body_material: StandardMaterial3D
var _base_color: Color = Color(0.86, 0.36, 0.14)


func _ready() -> void:
	add_to_group("mech_wolf")
	add_to_group("friendly")
	_remaining_lifetime = lifetime
	if body_mesh.material_override is StandardMaterial3D:
		_body_material = body_mesh.material_override.duplicate() as StandardMaterial3D
		body_mesh.material_override = _body_material
		_base_color = _body_material.albedo_color
	health_component.died.connect(_on_died)
	_update_label()


func initialize(deployer: Node, stat_mult: float = 1.0) -> void:
	owner_actor = deployer
	_damage_mult = maxf(stat_mult, 0.1)
	_remaining_lifetime = lifetime
	_update_label()


func is_alive() -> bool:
	return health_component.is_alive()


func take_damage(amount: float, attacker: Node = null) -> void:
	health_component.take_damage(amount, attacker)


func apply_neutron_buff(duration: float = 8.0) -> void:
	is_neutron_empowered = true
	_neutron_timer = maxf(_neutron_timer, duration)
	_remaining_lifetime = maxf(_remaining_lifetime, duration + 4.0)
	_speed_mult = 1.45
	if _body_material != null:
		_body_material.albedo_color = Color(1.0, 0.45, 0.1)
		_body_material.emission_enabled = true
		_body_material.emission = Color(1.0, 0.32, 0.08)
		_body_material.emission_energy_multiplier = 2.0
	visual_pivot.scale = Vector3(1.22, 1.22, 1.22)
	_update_label()


func implode(caster: Node) -> float:
	## Activa Implosión: explota haciendo gran daño en área y quemando a los enemigos.
	if not is_inside_tree():
		return 0.0
	var radius := 8.5 if is_neutron_empowered else 5.5
	var dmg := (112.0 if is_neutron_empowered else 74.0) * _damage_mult
	var burn_dps := 22.0 if is_neutron_empowered else 14.0
	var burn_dur := 4.5 if is_neutron_empowered else 3.5

	var attacker: Node = caster if is_instance_valid(caster) else (owner_actor if is_instance_valid(owner_actor) else null)
	var total_dealt := 0.0
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Node3D
		if enemy == null or not enemy.is_inside_tree() or not enemy.has_method("take_damage"):
			continue
		var hc := enemy.get_node_or_null("HealthComponent") as HealthComponent
		if hc == null or not hc.is_alive():
			continue
		if _flat_distance(global_position, enemy.global_position) <= radius:
			enemy.take_damage(dmg, attacker)
			if enemy.has_method("apply_burn"):
				enemy.apply_burn(burn_dps, burn_dur, attacker)
			total_dealt += dmg

	var vfx_color := Color(1.0, 0.25, 0.08, 0.95) if is_neutron_empowered else Color(1.0, 0.5, 0.14, 0.9)
	ClassAbilityExecutor._spawn_ring_vfx(self, radius, vfx_color)
	_destroy_wolf()
	return total_dealt


func _physics_process(delta: float) -> void:
	if not is_inside_tree() or not health_component.is_alive():
		return

	_remaining_lifetime -= delta
	if _remaining_lifetime <= 0.0:
		_destroy_wolf()
		return

	if _neutron_timer > 0.0:
		_neutron_timer = maxf(_neutron_timer - delta, 0.0)
		if _neutron_timer <= 0.0:
			is_neutron_empowered = false
			_speed_mult = 1.0
			visual_pivot.scale = Vector3.ONE
			if _body_material != null:
				_body_material.albedo_color = _base_color
				_body_material.emission_enabled = false

	if _bite_timer > 0.0:
		_bite_timer = maxf(_bite_timer - delta, 0.0)

	_update_label()

	var target := _acquire_target()
	if not is_instance_valid(target):
		# Seguir cerca del dueño si no hay enemigos.
		if is_instance_valid(owner_actor) and owner_actor is Node3D:
			var to_owner := (owner_actor as Node3D).global_position - global_position
			to_owner.y = 0.0
			if to_owner.length() > 3.2:
				_move_horizontal(to_owner.normalized() * move_speed * 0.85, delta)
				return
		_move_horizontal(Vector3.ZERO, delta)
		return

	var to_target := target.global_position - global_position
	to_target.y = 0.0
	var dist := to_target.length()
	if dist <= bite_range:
		_move_horizontal(Vector3.ZERO, delta)
		_face_direction(to_target, delta)
		if _bite_timer <= 0.0:
			_perform_bite(target)
	else:
		_face_direction(to_target, delta)
		_move_horizontal(to_target.normalized() * move_speed * _speed_mult, delta)


func _acquire_target() -> Node3D:
	# Prioridad 1: El mismo enemigo que el dueño está atacando.
	if is_instance_valid(owner_actor) and owner_actor.has_method("get_last_attacked_enemy"):
		var focused := owner_actor.get_last_attacked_enemy() as Node3D
		if is_instance_valid(focused) and focused.is_inside_tree():
			var hc := focused.get_node_or_null("HealthComponent") as HealthComponent
			if hc != null and hc.is_alive():
				return focused

	# Prioridad 2: Enemigo vivo más cercano.
	var best: Node3D = null
	var best_dist := 24.0
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Node3D
		if enemy == null or not enemy.is_inside_tree():
			continue
		var hc := enemy.get_node_or_null("HealthComponent") as HealthComponent
		if hc == null or not hc.is_alive():
			continue
		var d := _flat_distance(global_position, enemy.global_position)
		if d <= best_dist:
			best_dist = d
			best = enemy
	return best


func _perform_bite(target: Node3D) -> void:
	var cd_scale := 0.62 if is_neutron_empowered else 1.0
	_bite_timer = bite_cooldown * cd_scale
	var dmg := bite_damage * _damage_mult * (1.45 if is_neutron_empowered else 1.0)
	var credit := owner_actor if is_instance_valid(owner_actor) else self
	if target.has_method("take_damage"):
		target.take_damage(dmg, credit)
	if is_instance_valid(owner_actor):
		var rc := owner_actor.get_node_or_null("ResourceComponent") as ResourceComponent
		if rc != null:
			rc.gain_flat_fury(fury_per_bite)
		if owner_actor.has_method("on_lifesteal_damage_dealt"):
			owner_actor.on_lifesteal_damage_dealt(dmg)
	var tween := create_tween()
	visual_pivot.scale = Vector3(1.3, 0.88, 1.3)
	var base_sc := Vector3(1.22, 1.22, 1.22) if is_neutron_empowered else Vector3.ONE
	tween.tween_property(visual_pivot, "scale", base_sc, 0.12)


func _move_horizontal(horiz: Vector3, delta: float) -> void:
	velocity.x = horiz.x
	velocity.z = horiz.z
	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0
	move_and_slide()


func _face_direction(dir: Vector3, delta: float) -> void:
	if dir.length_squared() < 0.001:
		return
	var yaw := atan2(-dir.x, -dir.z)
	visual_pivot.rotation.y = lerp_angle(visual_pivot.rotation.y, yaw, clampf(14.0 * delta, 0.0, 1.0))


func _on_died(_killer: Node) -> void:
	_destroy_wolf()


func _destroy_wolf() -> void:
	wolf_destroyed.emit(self)
	queue_free()


func _update_label() -> void:
	if not is_node_ready():
		return
	var tag := " [NEUTRONES]" if is_neutron_empowered else ""
	status_label.text = "LOBO%s (%ds)" % [tag, ceili(maxf(_remaining_lifetime, 0.0))]
	status_label.modulate = Color(1.0, 0.45, 0.15) if is_neutron_empowered else Color(1.0, 0.75, 0.35)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	var diff := b - a
	diff.y = 0.0
	return diff.length()
