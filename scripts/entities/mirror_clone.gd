class_name MirrorClone
extends CharacterBody3D

## Copia inestable invocada por El Ser de la Ciudad Zero en Fase 3 ("Espejos de Devastación"):
## - Decisión: matarla aplica un Debuff acumulable al Jefe Final (+25% daño recibido).
## - Descontrol (Sobrecarga): si sobrevive `overload_delay` segundos, se sobrecarga visualmente
##   y lanza versiones mejoradas de habilidades (mayor área, mayor daño, sin coste de recursos).

signal clone_destroyed_for_debuff(clone: MirrorClone)
signal clone_overloaded(clone: MirrorClone)

@export var move_speed: float = 5.4
@export var overload_delay: float = 8.0
@export var base_attack_damage: float = 16.0
@export var overloaded_aoe_damage: float = 42.0
@export var overloaded_aoe_radius: float = 7.5
@export var overloaded_bolt_damage: float = 28.0
@export var boss_projectile_scene: PackedScene

@onready var health_component: HealthComponent = $HealthComponent
@onready var visual_pivot: Node3D = $VisualPivot
@onready var body_mesh: MeshInstance3D = $VisualPivot/BodyMesh
@onready var status_label: Label3D = $StatusLabel

var copied_class_name: String = "Jugador"
var is_overloaded: bool = false

var _alive_time: float = 0.0
var _attack_timer: float = 0.9
var _overload_skill_timer: float = 1.4
var _burn_dps: float = 0.0
var _burn_timer: float = 0.0
var _burn_tick_accum: float = 0.0
var _burn_attacker: Node = null
var _stun_timer: float = 0.0
var _vuln_bonus_ratio: float = 0.0
var _vuln_timer: float = 0.0
var _knockback_vel: Vector3 = Vector3.ZERO
var _knockback_timer: float = 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _body_material: StandardMaterial3D
var _base_color: Color = Color(0.45, 0.85, 1.0, 0.82)


func _ready() -> void:
	add_to_group("enemy")
	add_to_group("mirror_clone")

	if body_mesh.material_override is StandardMaterial3D:
		_body_material = body_mesh.material_override.duplicate() as StandardMaterial3D
		body_mesh.material_override = _body_material
		_base_color = _body_material.albedo_color

	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)
	_update_label()


func setup_mirror(source_label: String, tint_color: Color) -> void:
	copied_class_name = source_label
	_base_color = Color(tint_color.r, tint_color.g, tint_color.b, 0.84)
	if is_node_ready() and _body_material != null and not is_overloaded:
		_body_material.albedo_color = _base_color
		_body_material.emission = tint_color
		_update_label()


func is_alive() -> bool:
	return health_component.is_alive()


func apply_burn(dps: float, duration: float, attacker: Node = null) -> void:
	if not health_component.is_alive() or dps <= 0.0 or duration <= 0.0:
		return
	_burn_dps = maxf(_burn_dps, dps)
	_burn_timer = maxf(_burn_timer, duration)
	if is_instance_valid(attacker):
		_burn_attacker = attacker


func apply_stun(duration: float) -> void:
	if not health_component.is_alive() or duration <= 0.0:
		return
	_stun_timer = maxf(_stun_timer, duration)


func apply_vulnerability(bonus_ratio: float, duration: float) -> void:
	if not health_component.is_alive() or bonus_ratio <= 0.0 or duration <= 0.0:
		return
	_vuln_bonus_ratio = maxf(_vuln_bonus_ratio, bonus_ratio)
	_vuln_timer = maxf(_vuln_timer, duration)


func apply_knockback(direction: Vector3, speed: float = 14.0, duration: float = 0.28) -> void:
	if not health_component.is_alive() or duration <= 0.0:
		return
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() < 0.0001:
		flat = Vector3.FORWARD
	_knockback_vel = flat.normalized() * speed
	_knockback_timer = maxf(_knockback_timer, duration)


func take_damage(amount: float, attacker: Node = null) -> void:
	if not health_component.is_alive():
		return
	health_component.take_damage(amount * (1.0 + _vuln_bonus_ratio), attacker)
	_play_hit_flash()


func _physics_process(delta: float) -> void:
	if not is_inside_tree() or not health_component.is_alive():
		return

	if _vuln_timer > 0.0:
		_vuln_timer = maxf(_vuln_timer - delta, 0.0)
		if _vuln_timer <= 0.0:
			_vuln_bonus_ratio = 0.0
	if _burn_timer > 0.0:
		_burn_timer = maxf(_burn_timer - delta, 0.0)
		_burn_tick_accum += delta
		if _burn_tick_accum >= 0.5:
			var tick_dmg := _burn_dps * _burn_tick_accum
			_burn_tick_accum = 0.0
			take_damage(tick_dmg, _burn_attacker if is_instance_valid(_burn_attacker) else null)
		if not health_component.is_alive():
			return
	if _knockback_timer > 0.0:
		_knockback_timer = maxf(_knockback_timer - delta, 0.0)
		_apply_velocity(_knockback_vel, delta)
		return
	if _stun_timer > 0.0:
		_stun_timer = maxf(_stun_timer - delta, 0.0)
		_apply_velocity(Vector3.ZERO, delta)
		return

	_alive_time += delta
	if not is_overloaded and _alive_time >= overload_delay:
		_trigger_overload()

	if is_overloaded:
		var pulse := 1.32 + sin(_alive_time * 9.0) * 0.08
		visual_pivot.scale = Vector3(pulse, pulse, pulse)

	_update_label()

	if _attack_timer > 0.0:
		_attack_timer = maxf(_attack_timer - delta, 0.0)
	if is_overloaded and _overload_skill_timer > 0.0:
		_overload_skill_timer = maxf(_overload_skill_timer - delta, 0.0)

	var target := _find_nearest_hero()
	if not is_instance_valid(target):
		_apply_velocity(Vector3.ZERO, delta)
		return

	var to_target := target.global_position - global_position
	to_target.y = 0.0
	var dist := to_target.length()
	var preferred_range := 7.5 if not is_overloaded else 9.0

	if dist > preferred_range:
		var dir := to_target.normalized()
		_face_direction(dir, delta)
		_apply_velocity(dir * move_speed * (1.2 if is_overloaded else 1.0), delta)
	else:
		_face_direction(to_target, delta)
		_apply_velocity(Vector3.ZERO, delta)

	if is_overloaded and _overload_skill_timer <= 0.0:
		_cast_overloaded_ability(to_target.normalized())
	elif _attack_timer <= 0.0:
		_fire_mirror_bolt(to_target.normalized())


func _trigger_overload() -> void:
	is_overloaded = true
	_overload_skill_timer = 0.5
	if _body_material != null:
		_body_material.albedo_color = Color(1.0, 0.18, 0.42, 0.96)
		_body_material.emission_enabled = true
		_body_material.emission = Color(1.0, 0.25, 0.15)
		_body_material.emission_energy_multiplier = 3.2

	ClassAbilityExecutor._spawn_ring_vfx(self, overloaded_aoe_radius, Color(1.0, 0.2, 0.35, 0.95))
	print("[Espejos de Devastación] ¡Copia de %s SOBRECARGADA! Lanza habilidades mejoradas sin coste." % copied_class_name)
	clone_overloaded.emit(self)


func _fire_mirror_bolt(aim_dir: Vector3) -> void:
	_attack_timer = 1.15 if not is_overloaded else 0.75
	if boss_projectile_scene == null:
		return

	var proj := boss_projectile_scene.instantiate() as BossProjectile
	if proj == null:
		return
	get_tree().current_scene.add_child(proj)
	proj.global_position = global_position + Vector3(0.0, 1.1, 0.0) + aim_dir * 0.9
	var dmg := overloaded_bolt_damage if is_overloaded else base_attack_damage
	var col := Color(1.0, 0.22, 0.45) if is_overloaded else Color(0.45, 0.85, 1.0)
	proj.initialize(aim_dir, dmg, self, 20.0, col)


func _cast_overloaded_ability(aim_dir: Vector3) -> void:
	## Habilidad mejorada sin coste de recursos: gran área (7.5m), mayor daño y salva de 5 proyectiles.
	_overload_skill_timer = 2.6

	var targets: Array[Node] = []
	targets.append_array(get_tree().get_nodes_in_group("player"))
	targets.append_array(get_tree().get_nodes_in_group("ally"))
	targets.append_array(get_tree().get_nodes_in_group("core"))

	for node in targets:
		var t3d := node as Node3D
		if t3d == null or not t3d.is_inside_tree():
			continue
		if t3d.has_method("is_alive") and not t3d.is_alive():
			continue
		if _flat_distance(global_position, t3d.global_position) <= overloaded_aoe_radius:
			if t3d.has_method("take_damage"):
				t3d.take_damage(overloaded_aoe_damage, self)

	if boss_projectile_scene != null:
		for angle in [-0.45, -0.22, 0.0, 0.22, 0.45]:
			var dir := aim_dir.rotated(Vector3.UP, float(angle))
			var proj := boss_projectile_scene.instantiate() as BossProjectile
			if proj == null:
				continue
			get_tree().current_scene.add_child(proj)
			proj.global_position = global_position + Vector3(0.0, 1.2, 0.0) + dir * 1.0
			proj.initialize(dir, overloaded_bolt_damage, self, 22.0, Color(1.0, 0.2, 0.15))

	ClassAbilityExecutor._spawn_ring_vfx(self, overloaded_aoe_radius, Color(1.0, 0.18, 0.35, 0.95))


func _find_nearest_hero() -> Node3D:
	var best: Node3D = null
	var best_dist := 999.0
	var candidates: Array[Node] = []
	candidates.append_array(get_tree().get_nodes_in_group("player"))
	candidates.append_array(get_tree().get_nodes_in_group("ally"))
	for node in candidates:
		var n3d := node as Node3D
		if n3d == null or not n3d.is_inside_tree():
			continue
		if n3d.has_method("is_alive") and not n3d.is_alive():
			continue
		var d := _flat_distance(global_position, n3d.global_position)
		if d < best_dist:
			best_dist = d
			best = n3d
	return best


func _apply_velocity(horizontal: Vector3, delta: float) -> void:
	velocity.x = horizontal.x
	velocity.z = horizontal.z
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


func _play_hit_flash() -> void:
	if _body_material == null:
		return
	var prev := _body_material.albedo_color
	_body_material.albedo_color = Color(1.0, 1.0, 1.0, 0.95)
	var tween := create_tween()
	tween.tween_property(_body_material, "albedo_color", prev, 0.1)


func _on_health_changed(_cur: float, _max: float) -> void:
	_update_label()


func _on_died(_killer: Node) -> void:
	clone_destroyed_for_debuff.emit(self)
	ClassAbilityExecutor._spawn_ring_vfx(self, 3.6, Color(1.0, 0.88, 0.25, 0.9))
	queue_free()


func _update_label() -> void:
	var hp_str := "%d/%d" % [ceili(health_component.current_health), ceili(health_component.max_health)]
	if is_overloaded:
		status_label.text = "¡COPIA %s SOBRECARGADA! | %s" % [copied_class_name.to_upper(), hp_str]
		status_label.modulate = Color(1.0, 0.3, 0.22)
	else:
		var rem := maxf(overload_delay - _alive_time, 0.0)
		status_label.text = "COPIA %s (Sobrecarga: %.1fs) | %s" % [copied_class_name, rem, hp_str]
		status_label.modulate = Color(0.65, 0.92, 1.0)


func _flat_distance(a: Vector3, b: Vector3) -> float:
	var diff := b - a
	diff.y = 0.0
	return diff.length()
