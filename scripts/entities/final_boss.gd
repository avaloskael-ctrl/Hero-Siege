class_name FinalBoss
extends CharacterBody3D

## El Ser de la Ciudad Zero — Jefe Final (Fase 6):
## - Fase 1 (100%-50%): Encadenado en el Portal, lanza Hechizos de Maná (salvas y zonas telegráficas).
## - Fase 2 (50%-20%): Rompe cadenas y camina hacia el Núcleo con daño de Furia cuerpo a cuerpo (las puertas lo frenan).
## - Fase 3 (20%-0%): "Espejos de Devastación" — invoca copias inestables de los jugadores:
##     * Matar una copia aplica un Debuff acumulable (+25% daño recibido por el Jefe).
##     * Ignorarla X segundos hace que se sobrecargue y lance habilidades mejoradas sin coste.

enum BossPhase {
	PHASE_1_CHAINED_MANA,
	PHASE_2_FURY_MARCH,
	PHASE_3_DEVASTATION_MIRRORS,
}

signal boss_phase_changed(new_phase: BossPhase, phase_title: String)
signal boss_health_changed(current: float, maximum: float, debuff_stacks: int)
signal boss_debuff_applied(total_stacks: int)
signal mirror_clone_spawned(clone: MirrorClone)
signal mirror_clone_overloaded(clone: MirrorClone)
signal boss_defeated(boss: FinalBoss)

@export var max_health: float = 1500.0
@export var march_speed: float = 3.1
@export var gate_slow_multiplier: float = 0.45
@export var melee_fury_damage: float = 46.0
@export var melee_cooldown: float = 1.35
@export var mana_spell_cooldown: float = 2.4
@export var fury_slam_cooldown: float = 4.6
@export var mirror_summon_cooldown: float = 10.5
@export var max_active_mirrors: int = 3
@export var boss_projectile_scene: PackedScene
@export var mirror_clone_scene: PackedScene

@onready var health_component: HealthComponent = $HealthComponent
@onready var body_mesh: MeshInstance3D = $BodyMesh
@onready var chains_visual: Node3D = $ChainsVisual
@onready var mana_orb: MeshInstance3D = $ManaOrb
@onready var fury_orb: MeshInstance3D = $FuryOrb
@onready var status_label: Label3D = $StatusLabel

var current_phase: BossPhase = BossPhase.PHASE_1_CHAINED_MANA
var mirror_debuff_stacks: int = 0

var _core_target: Node3D = null
var _active_mirrors: Array[MirrorClone] = []
var _spell_timer: float = 1.6
var _melee_timer: float = 0.0
var _fury_slam_timer: float = 3.0
var _mirror_timer: float = 0.0
var _spell_toggle: bool = false
var _burn_dps: float = 0.0
var _burn_timer: float = 0.0
var _burn_tick_accum: float = 0.0
var _burn_attacker: Node = null
var _vuln_bonus_ratio: float = 0.0
var _vuln_timer: float = 0.0
var _stun_timer: float = 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _body_material: StandardMaterial3D
var _base_color: Color = Color(0.16, 0.14, 0.24)


func _ready() -> void:
	add_to_group("enemy")
	add_to_group("boss")
	add_to_group("final_boss")

	health_component.max_health = max_health
	health_component.reset_health()
	health_component.health_changed.connect(_on_health_changed)
	health_component.died.connect(_on_died)

	if body_mesh.material_override is StandardMaterial3D:
		_body_material = body_mesh.material_override.duplicate() as StandardMaterial3D
		body_mesh.material_override = _body_material
		_base_color = _body_material.albedo_color

	_core_target = get_tree().get_first_node_in_group("core") as Node3D
	_apply_phase_visuals()
	_update_label()
	boss_health_changed.emit(health_component.current_health, health_component.max_health, mirror_debuff_stacks)


func is_alive() -> bool:
	return health_component.is_alive()


func get_phase_title() -> String:
	match current_phase:
		BossPhase.PHASE_1_CHAINED_MANA:
			return "FASE 1: ENCADENADO (MANÁ)"
		BossPhase.PHASE_2_FURY_MARCH:
			return "FASE 2: DESATADO (FURIA AL NÚCLEO)"
		BossPhase.PHASE_3_DEVASTATION_MIRRORS:
			return "FASE 3: ESPEJOS DE DEVASTACIÓN"
	return ""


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
	# El Jefe Final tiene resistencia al CC (máx. 35% de duración).
	_stun_timer = maxf(_stun_timer, minf(duration * 0.35, 0.7))


func apply_vulnerability(bonus_ratio: float, duration: float) -> void:
	if not health_component.is_alive() or bonus_ratio <= 0.0 or duration <= 0.0:
		return
	_vuln_bonus_ratio = maxf(_vuln_bonus_ratio, bonus_ratio)
	_vuln_timer = maxf(_vuln_timer, duration)


func apply_knockback(direction: Vector3, speed: float = 10.0, duration: float = 0.2) -> void:
	if current_phase == BossPhase.PHASE_1_CHAINED_MANA or not health_component.is_alive():
		return
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.length_squared() > 0.001:
		global_position += flat.normalized() * minf(speed * duration * 0.25, 0.8)


func take_damage(amount: float, attacker: Node = null) -> void:
	if not health_component.is_alive():
		return

	# Cada Debuff de Espejo aumenta +25% el daño que recibe el Jefe Final + vulnerabilidad temporal.
	var debuff_mult := 1.0 + float(mirror_debuff_stacks) * 0.25 + _vuln_bonus_ratio
	health_component.take_damage(amount * debuff_mult, attacker)
	_play_hit_flash()
	_check_phase_transitions()


func apply_mirror_debuff() -> void:
	## Aplicado al matar una Copia de Espejos de Devastación.
	if not health_component.is_alive():
		return
	mirror_debuff_stacks += 1
	# Resonancia directa al destruir un espejo + debuff acumulable permanente.
	health_component.take_damage(40.0, null)
	ClassAbilityExecutor._spawn_ring_vfx(self, 6.0, Color(1.0, 0.88, 0.25, 0.95))
	print("[Jefe Final] ¡DEBUFF DE ESPEJO x%d! (+%d%% daño recibido)." % [
		mirror_debuff_stacks,
		mirror_debuff_stacks * 25
	])
	_update_label()
	boss_debuff_applied.emit(mirror_debuff_stacks)
	boss_health_changed.emit(health_component.current_health, health_component.max_health, mirror_debuff_stacks)


func force_advance_phase_for_debug() -> void:
	## Utilidad de prueba: lleva al Jefe al umbral de la siguiente fase (50% o 20%).
	if not health_component.is_alive():
		return
	if current_phase == BossPhase.PHASE_1_CHAINED_MANA:
		var target_hp := health_component.max_health * 0.48
		if health_component.current_health > target_hp:
			health_component.take_damage(health_component.current_health - target_hp, null)
			_check_phase_transitions()
	elif current_phase == BossPhase.PHASE_2_FURY_MARCH:
		var target_hp := health_component.max_health * 0.19
		if health_component.current_health > target_hp:
			health_component.take_damage(health_component.current_health - target_hp, null)
			_check_phase_transitions()


func _check_phase_transitions() -> void:
	if not health_component.is_alive():
		return
	var ratio := health_component.current_health / maxf(health_component.max_health, 1.0)

	if current_phase == BossPhase.PHASE_1_CHAINED_MANA and ratio <= 0.50:
		_enter_phase(BossPhase.PHASE_2_FURY_MARCH)
	if current_phase != BossPhase.PHASE_3_DEVASTATION_MIRRORS and ratio <= 0.20:
		_enter_phase(BossPhase.PHASE_3_DEVASTATION_MIRRORS)


func _enter_phase(new_phase: BossPhase) -> void:
	current_phase = new_phase
	_apply_phase_visuals()
	_update_label()
	boss_phase_changed.emit(current_phase, get_phase_title())

	if current_phase == BossPhase.PHASE_2_FURY_MARCH:
		ClassAbilityExecutor._spawn_ring_vfx(self, 10.0, Color(1.0, 0.22, 0.12, 0.95))
		print("[Jefe Final] ¡El Ser de la Ciudad Zero ROMPE SUS CADENAS y marcha hacia el Núcleo!")
	elif current_phase == BossPhase.PHASE_3_DEVASTATION_MIRRORS:
		ClassAbilityExecutor._spawn_ring_vfx(self, 11.0, Color(0.75, 0.25, 1.0, 0.95))
		print("[Jefe Final] ¡FASE 3: ESPEJOS DE DEVASTACIÓN! Invocando copias inestables...")
		_summon_mirror_clones(2)
		_mirror_timer = mirror_summon_cooldown


func _apply_phase_visuals() -> void:
	chains_visual.visible = (current_phase == BossPhase.PHASE_1_CHAINED_MANA)
	if _body_material == null:
		return
	match current_phase:
		BossPhase.PHASE_1_CHAINED_MANA:
			_base_color = Color(0.16, 0.26, 0.48)
			_body_material.albedo_color = _base_color
			_body_material.emission_enabled = true
			_body_material.emission = Color(0.18, 0.65, 1.0)
			_body_material.emission_energy_multiplier = 1.2
		BossPhase.PHASE_2_FURY_MARCH:
			_base_color = Color(0.58, 0.1, 0.14)
			_body_material.albedo_color = _base_color
			_body_material.emission_enabled = true
			_body_material.emission = Color(1.0, 0.22, 0.12)
			_body_material.emission_energy_multiplier = 1.8
		BossPhase.PHASE_3_DEVASTATION_MIRRORS:
			_base_color = Color(0.45, 0.12, 0.62)
			_body_material.albedo_color = _base_color
			_body_material.emission_enabled = true
			_body_material.emission = Color(0.85, 0.28, 1.0)
			_body_material.emission_energy_multiplier = 2.2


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
	if _stun_timer > 0.0:
		_stun_timer = maxf(_stun_timer - delta, 0.0)
		_apply_velocity(Vector3.ZERO, delta)
		return

	mana_orb.rotate_y(1.8 * delta)
	fury_orb.rotate_y(-2.4 * delta)

	if _melee_timer > 0.0:
		_melee_timer = maxf(_melee_timer - delta, 0.0)
	if _fury_slam_timer > 0.0:
		_fury_slam_timer = maxf(_fury_slam_timer - delta, 0.0)

	match current_phase:
		BossPhase.PHASE_1_CHAINED_MANA:
			_process_phase_1_mana(delta)
		BossPhase.PHASE_2_FURY_MARCH:
			_process_phase_2_fury_march(delta, 1.0)
		BossPhase.PHASE_3_DEVASTATION_MIRRORS:
			_process_phase_3_mirrors(delta)


func _process_phase_1_mana(delta: float) -> void:
	_apply_velocity(Vector3.ZERO, delta)
	# Espera a que el escuadrón salga del Castillo hacia el Norte (z <= -14) o ataque al Jefe para iniciar el duelo.
	var hero := _find_nearest_hero()
	var player_exited_castle := is_instance_valid(hero) and hero.global_position.z <= -14.0
	var already_engaged := health_component.current_health < health_component.max_health
	if not player_exited_castle and not already_engaged:
		return

	_spell_timer -= delta
	if _spell_timer <= 0.0:
		_spell_timer = mana_spell_cooldown
		_spell_toggle = not _spell_toggle
		if _spell_toggle:
			_cast_mana_barrage()
		else:
			_cast_telegraphed_mana_nova()


func _process_phase_2_fury_march(delta: float, speed_factor: float) -> void:
	if not is_instance_valid(_core_target):
		_core_target = get_tree().get_first_node_in_group("core") as Node3D
		return
	if _core_target.has_method("is_destroyed") and _core_target.is_destroyed():
		_apply_velocity(Vector3.ZERO, delta)
		return

	# Comprobar si alguna puerta (intacta o sellada) frena al Jefe en su marcha hacia el Núcleo.
	var blocking_gate := _find_blocking_gate_ahead(3.6)
	if is_instance_valid(blocking_gate):
		var g_pt := blocking_gate.get_closest_attack_point(global_position)
		var to_gate := g_pt - global_position
		to_gate.y = 0.0
		if to_gate.length() <= 2.7:
			_apply_velocity(Vector3.ZERO, delta)
			if _melee_timer <= 0.0:
				_smash_gate_with_fury(blocking_gate)
			return
		# Freno al aproximarse a la puerta.
		_apply_velocity(to_gate.normalized() * march_speed * gate_slow_multiplier * speed_factor, delta)
		return

	# Si el Núcleo está en rango cuerpo a cuerpo, golpearlo con Furia.
	var to_core := _core_target.global_position - global_position
	to_core.y = 0.0
	if to_core.length() <= 3.8:
		_apply_velocity(Vector3.ZERO, delta)
		if _melee_timer <= 0.0:
			_melee_fury_attack(_core_target)
		return

	# Si un héroe está muy cerca, golpearlo también con Furia en área.
	if _fury_slam_timer <= 0.0:
		_cast_fury_slam()

	var move_dir := to_core.normalized()
	_apply_velocity(move_dir * march_speed * speed_factor, delta)


func _process_phase_3_mirrors(delta: float) -> void:
	_process_phase_2_fury_march(delta, 0.78)

	_mirror_timer -= delta
	if _mirror_timer <= 0.0:
		_mirror_timer = mirror_summon_cooldown
		_prune_dead_mirrors()
		if _active_mirrors.size() < max_active_mirrors:
			_summon_mirror_clones(1)


func _get_effective_attack_mult() -> float:
	# Cada debuff de Espejo reduce -8% el daño infligido por el Jefe (hasta -40%).
	return maxf(1.0 - float(mirror_debuff_stacks) * 0.08, 0.6)


func _cast_mana_barrage() -> void:
	if boss_projectile_scene == null:
		return
	var target := _find_nearest_hero()
	var aim_dir := Vector3.BACK
	if is_instance_valid(target):
		aim_dir = target.global_position - global_position
		aim_dir.y = 0.0
		aim_dir = aim_dir.normalized() if aim_dir.length_squared() > 0.001 else Vector3.BACK

	var dmg := 24.0 * _get_effective_attack_mult()
	for angle in [-0.4, -0.2, 0.0, 0.2, 0.4]:
		var dir := aim_dir.rotated(Vector3.UP, float(angle))
		var proj := boss_projectile_scene.instantiate() as BossProjectile
		if proj == null:
			continue
		get_tree().current_scene.add_child(proj)
		proj.global_position = global_position + Vector3(0.0, 2.2, 0.0) + dir * 1.6
		proj.initialize(dir, dmg, self, 19.0, Color(0.28, 0.85, 1.0))

	ClassAbilityExecutor._spawn_ring_vfx(self, 5.5, Color(0.25, 0.8, 1.0, 0.85))


func _cast_telegraphed_mana_nova() -> void:
	var target := _find_nearest_hero()
	if not is_instance_valid(target):
		return
	var strike_pos := Vector3(target.global_position.x, 0.15, target.global_position.z)
	var radius := 4.2
	var dmg := 34.0 * _get_effective_attack_mult()

	# Zona de aviso telegráfica antes de detonar.
	var telegraph := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.08
	telegraph.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.2, 0.85, 1.0, 0.42)
	mat.emission_enabled = true
	mat.emission = Color(0.25, 0.85, 1.0)
	mat.emission_energy_multiplier = 1.6
	telegraph.material_override = mat

	get_tree().current_scene.add_child(telegraph)
	telegraph.global_position = strike_pos

	var tween := telegraph.create_tween()
	tween.tween_property(mat, "albedo_color:a", 0.82, 1.1)
	tween.tween_callback(func() -> void:
		if is_instance_valid(self) and health_component.is_alive():
			_detonate_mana_zone(strike_pos, radius, dmg)
		if is_instance_valid(telegraph):
			telegraph.queue_free()
	)


func _detonate_mana_zone(center: Vector3, radius: float, damage: float) -> void:
	var targets: Array[Node] = []
	targets.append_array(get_tree().get_nodes_in_group("player"))
	targets.append_array(get_tree().get_nodes_in_group("ally"))
	for node in targets:
		var t3d := node as Node3D
		if t3d == null or not t3d.is_inside_tree():
			continue
		if t3d.has_method("is_alive") and not t3d.is_alive():
			continue
		if _flat_distance(center, t3d.global_position) <= radius and t3d.has_method("take_damage"):
			t3d.take_damage(damage, self)


func _smash_gate_with_fury(gate: Gate) -> void:
	_melee_timer = melee_cooldown
	var dmg := melee_fury_damage * _get_effective_attack_mult()
	if gate.has_method("take_boss_fury_damage"):
		gate.take_boss_fury_damage(dmg, self)
	elif gate.has_method("take_damage"):
		gate.take_damage(dmg, self)
	ClassAbilityExecutor._spawn_ring_vfx(gate, 4.0, Color(1.0, 0.25, 0.12, 0.9))


func _melee_fury_attack(target: Node3D) -> void:
	_melee_timer = melee_cooldown
	var dmg := melee_fury_damage * _get_effective_attack_mult()
	if target.has_method("take_damage"):
		target.take_damage(dmg, self)
	ClassAbilityExecutor._spawn_ring_vfx(self, 4.5, Color(1.0, 0.22, 0.12, 0.9))


func _cast_fury_slam() -> void:
	_fury_slam_timer = fury_slam_cooldown
	var dmg := 36.0 * _get_effective_attack_mult()
	var radius := 5.8
	var targets: Array[Node] = []
	targets.append_array(get_tree().get_nodes_in_group("player"))
	targets.append_array(get_tree().get_nodes_in_group("ally"))
	targets.append_array(get_tree().get_nodes_in_group("turret"))

	var hit_any := false
	for node in targets:
		var t3d := node as Node3D
		if t3d == null or not t3d.is_inside_tree():
			continue
		if t3d.has_method("is_alive") and not t3d.is_alive():
			continue
		if _flat_distance(global_position, t3d.global_position) <= radius and t3d.has_method("take_damage"):
			t3d.take_damage(dmg, self)
			hit_any = true

	if hit_any:
		ClassAbilityExecutor._spawn_ring_vfx(self, radius, Color(1.0, 0.2, 0.1, 0.9))


func _summon_mirror_clones(count: int) -> void:
	if mirror_clone_scene == null:
		return
	_prune_dead_mirrors()

	var player := get_tree().get_first_node_in_group("player") as Player
	var source_name := player.get_class_display_name() if is_instance_valid(player) else "Héroe"
	var source_color := Color(0.42, 0.85, 1.0)
	if is_instance_valid(player):
		var cfg := CharacterClassData.get_config(player.hero_class)
		source_color = cfg["color"] as Color

	for i in range(count):
		if _active_mirrors.size() >= max_active_mirrors:
			break
		var clone := mirror_clone_scene.instantiate() as MirrorClone
		if clone == null:
			continue
		get_tree().current_scene.add_child(clone)
		var lateral := (-4.5 if i % 2 == 0 else 4.5)
		clone.global_position = Vector3(
			clampf(global_position.x + lateral, -10.0, 10.0),
			0.05,
			clampf(global_position.z + 3.2, -16.0, 10.0)
		)
		clone.setup_mirror(source_name, source_color)
		clone.clone_destroyed_for_debuff.connect(_on_mirror_clone_killed)
		clone.clone_overloaded.connect(_on_mirror_clone_overloaded)
		_active_mirrors.append(clone)
		mirror_clone_spawned.emit(clone)


func _on_mirror_clone_killed(clone: MirrorClone) -> void:
	_active_mirrors.erase(clone)
	apply_mirror_debuff()


func _on_mirror_clone_overloaded(clone: MirrorClone) -> void:
	mirror_clone_overloaded.emit(clone)


func _prune_dead_mirrors() -> void:
	var alive_list: Array[MirrorClone] = []
	for m in _active_mirrors:
		if is_instance_valid(m) and m.is_alive():
			alive_list.append(m)
	_active_mirrors = alive_list


func _find_blocking_gate_ahead(max_distance: float) -> Gate:
	var best: Gate = null
	var best_dist := max_distance
	for node in get_tree().get_nodes_in_group("gate"):
		var gate := node as Gate
		if gate == null or not gate.is_blocking():
			continue
		# Solo frenan las puertas que aún están delante del Jefe hacia el Núcleo (+Z).
		if gate.global_position.z < global_position.z - 1.2:
			continue
		var dist := _flat_distance(global_position, gate.get_closest_attack_point(global_position))
		if dist <= best_dist:
			best_dist = dist
			best = gate
	return best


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


func _play_hit_flash() -> void:
	if _body_material == null:
		return
	_body_material.albedo_color = Color(1.0, 0.9, 0.9)
	var tween := create_tween()
	tween.tween_property(_body_material, "albedo_color", _base_color, 0.1)


func _on_health_changed(current: float, maximum: float) -> void:
	_update_label()
	boss_health_changed.emit(current, maximum, mirror_debuff_stacks)


func _on_died(_killer: Node) -> void:
	for m in _active_mirrors:
		if is_instance_valid(m):
			m.queue_free()
	_active_mirrors.clear()
	ClassAbilityExecutor._spawn_ring_vfx(self, 12.0, Color(1.0, 0.92, 0.35, 1.0))
	boss_defeated.emit(self)
	queue_free()


func _update_label() -> void:
	var debuff_txt := " | Debuff x%d (+%d%% dmg)" % [mirror_debuff_stacks, mirror_debuff_stacks * 25] if mirror_debuff_stacks > 0 else ""
	status_label.text = "EL SER DE LA CIUDAD ZERO\n%s | %d / %d%s" % [
		get_phase_title(),
		ceili(health_component.current_health),
		ceili(health_component.max_health),
		debuff_txt
	]


func _flat_distance(a: Vector3, b: Vector3) -> float:
	var diff := b - a
	diff.y = 0.0
	return diff.length()
