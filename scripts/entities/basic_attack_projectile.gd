class_name BasicAttackProjectile
extends Area3D

## Proyectil placeholder del ataque básico (Clic Izquierdo).

@export var speed: float = 26.0
@export var damage: float = 25.0
@export var lifetime: float = 1.6

var direction: Vector3 = Vector3.FORWARD
var shooter: Node = null
var credit_owner: Node = null

var piercing: bool = false
var bounce_count: int = 0
var burn_dps: float = 0.0
var burn_duration: float = 0.0

var _elapsed: float = 0.0
var _hit_ids: Dictionary = {}


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func initialize(spawn_direction: Vector3, attack_damage: float, attack_shooter: Node) -> void:
	var flat_dir := Vector3(spawn_direction.x, 0.0, spawn_direction.z)
	direction = flat_dir.normalized() if flat_dir.length_squared() > 0.0001 else Vector3.FORWARD
	damage = attack_damage
	shooter = attack_shooter
	credit_owner = attack_shooter
	if is_instance_valid(attack_shooter) and attack_shooter is EngineerTurret:
		var owner_node := (attack_shooter as EngineerTurret).owner_actor
		if is_instance_valid(owner_node):
			credit_owner = owner_node


func configure_special(
	is_piercing: bool = false,
	bounces: int = 0,
	apply_burn_dps: float = 0.0,
	apply_burn_dur: float = 0.0,
	tint: Color = Color(0.4, 0.92, 1.0),
	custom_lifetime: float = -1.0,
	custom_speed: float = -1.0,
	visual_scale: float = 1.0
) -> void:
	piercing = is_piercing
	bounce_count = bounces
	burn_dps = apply_burn_dps
	burn_duration = apply_burn_dur
	if custom_lifetime > 0.0:
		lifetime = custom_lifetime
	if custom_speed > 0.0:
		speed = custom_speed
	if visual_scale != 1.0:
		scale = Vector3(visual_scale, visual_scale, visual_scale)
	var mesh_node := get_node_or_null("MeshInstance3D") as MeshInstance3D
	if mesh_node != null and mesh_node.material_override is StandardMaterial3D:
		var mat := (mesh_node.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		mat.albedo_color = tint
		mat.emission = tint
		mesh_node.material_override = mat


func _physics_process(delta: float) -> void:
	if not is_inside_tree():
		return
	global_position += direction * speed * delta
	var target_y := CitadelArena.get_ground_height_at(global_position.x, global_position.z) + 0.95
	global_position.y = move_toward(global_position.y, target_y, 20.0 * delta)
	_elapsed += delta
	if _elapsed >= lifetime:
		queue_free()


func _on_body_entered(body: Node3D) -> void:
	if not is_inside_tree() or body == null:
		return
	var shooter_valid := is_instance_valid(shooter)
	if (shooter_valid and body == shooter) or body.is_in_group("core") or body.is_in_group("walkable_floor"):
		return

	if body.is_in_group("enemy") and body.has_method("take_damage"):
		var bid := body.get_instance_id()
		if _hit_ids.has(bid):
			return
		_hit_ids[bid] = true

		var credit_attacker: Node = credit_owner if is_instance_valid(credit_owner) else (shooter if shooter_valid else null)
		body.take_damage(damage, credit_attacker)

		if burn_dps > 0.0 and burn_duration > 0.0 and body.has_method("apply_burn"):
			body.apply_burn(burn_dps, burn_duration, credit_attacker)

		if shooter_valid and shooter.has_method("on_attack_hit"):
			shooter.on_attack_hit(damage)
		if is_instance_valid(credit_attacker):
			if credit_attacker.has_method("on_enemy_targeted"):
				credit_attacker.on_enemy_targeted(body)
			if credit_attacker.has_method("on_lifesteal_damage_dealt"):
				credit_attacker.on_lifesteal_damage_dealt(damage)
			if credit_attacker.has_method("get_burn_on_hit_dps") and body.has_method("apply_burn"):
				var bonus_burn := float(credit_attacker.get_burn_on_hit_dps())
				if bonus_burn > 0.0:
					body.apply_burn(bonus_burn, 3.0, credit_attacker)
			if credit_attacker.has_method("has_electrify_synergy") and credit_attacker.has_electrify_synergy():
				ClassAbilityExecutor.apply_electrify_chain(body, damage, credit_attacker)

		if bounce_count > 0:
			ClassAbilityExecutor.apply_lightning_bounces(body, damage * 0.6, credit_attacker, bounce_count)

		if not piercing:
			queue_free()
		return

	if body is StaticBody3D and not body.is_in_group("turret") and not body.is_in_group("gate"):
		queue_free()
