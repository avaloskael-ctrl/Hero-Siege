class_name BossProjectile
extends Area3D

## Proyectil hostil usado por el Jefe Final (Fase 1 Maná) y las Copias Espejo sobrecargadas (Fase 3).

@export var speed: float = 18.0
@export var damage: float = 22.0
@export var lifetime: float = 2.6

var direction: Vector3 = Vector3.BACK
var shooter: Node = null
var _elapsed: float = 0.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func initialize(spawn_direction: Vector3, attack_damage: float, attack_shooter: Node, proj_speed: float = 18.0, color: Color = Color(0.28, 0.85, 1.0)) -> void:
	var flat_dir := Vector3(spawn_direction.x, 0.0, spawn_direction.z)
	direction = flat_dir.normalized() if flat_dir.length_squared() > 0.0001 else Vector3.BACK
	damage = attack_damage
	shooter = attack_shooter
	speed = proj_speed

	var mesh_node := get_node_or_null("MeshInstance3D") as MeshInstance3D
	if mesh_node != null and mesh_node.material_override is StandardMaterial3D:
		var mat := (mesh_node.material_override as StandardMaterial3D).duplicate() as StandardMaterial3D
		mat.albedo_color = color
		mat.emission = color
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
	if (shooter_valid and body == shooter) or body.is_in_group("enemy") or body.is_in_group("boss") or body.is_in_group("walkable_floor"):
		return

	if (body.is_in_group("player") or body.is_in_group("ally") or body.is_in_group("npc") or body.is_in_group("core") or body.is_in_group("gate") or body.is_in_group("turret")) and body.has_method("take_damage"):
		body.take_damage(damage, shooter if shooter_valid else null)
		queue_free()
		return

	if body is StaticBody3D:
		queue_free()
