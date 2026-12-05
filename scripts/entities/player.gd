class_name Player
extends CharacterBody3D

## Controlador del jugador (Fase 8):
## - Soporta las 5 clases base y las 10 Subclases oficiales (3 habilidades Q/E/R + [2] Torreta en Ingeniero Maná).
## - Soporta Escudos, Inmortalidad, Robo de Vida, Dash/Salto, Auras persistentes (Soberbia, Hora de morir,
##   Pilar de Maná, Furia Arcana/Éxtasis, Inestabilidad, Muralla, Infierno, Danza de Espadas) y Lobos Mecánicos.

signal player_died()
signal class_changed(hero_class: CharacterClassData.HeroClass)
signal subclass_applied(subclass_id: String, subclass_name: String)
signal weapon_changed(weapon_id: String, weapon_name: String)
signal abilities_updated()

@export var hero_class: CharacterClassData.HeroClass = CharacterClassData.HeroClass.TANK
@export var move_speed: float = 9.0
@export var acceleration: float = 18.0
@export var rotation_speed: float = 16.0
@export var basic_attack_damage: float = 25.0
@export var attack_cooldown: float = 0.35
@export var hit_flash_duration: float = 0.12
@export var projectile_scene: PackedScene
@export var turret_scene: PackedScene
@export var mech_wolf_scene: PackedScene

@onready var health_component: HealthComponent = $HealthComponent
@onready var resource_component: ResourceComponent = $ResourceComponent
@onready var visual_pivot: Node3D = $VisualPivot
@onready var body_mesh: MeshInstance3D = $VisualPivot/BodyMesh
@onready var weapon_mesh: MeshInstance3D = $VisualPivot/WeaponMesh
@onready var attack_origin: Marker3D = $VisualPivot/AttackOrigin
@onready var health_label: Label3D = $HealthLabel

var stat_multiplier: float = 1.0
var controls_enabled: bool = true
var is_possessed: bool = false

# Estado de build, armas, ítems y sinergias permanentes (no se pierden al morir).
var subclass_id: String = ""
var subclass_name: String = ""
var equipped_weapon_id: String = ""
var _equipped_weapon: Dictionary = {}

var _class_name_text: String = "Tanque"
var _range_style: String = "default"
var _base_max_health: float = 100.0
var _base_move_speed: float = 9.0
var _base_basic_damage: float = 25.0
var _base_attack_cooldown: float = 0.35

var _bonus_health: float = 0.0
var _bonus_damage: float = 0.0
var _bonus_speed: float = 0.0
var _damage_mult: float = 1.0
var _speed_mult: float = 1.0
var _cooldown_scale: float = 1.0
var _damage_taken_mult: float = 1.0
var _level_mult: float = 1.0
var _electrify_stacks: int = 0

# Buffs temporales y estados de combate (Fase 8).
var _temp_damage_mult: float = 1.0
var _temp_speed_mult: float = 1.0
var _temp_buff_timer: float = 0.0
var _attack_speed_mult: float = 1.0
var _attack_speed_timer: float = 0.0
var _temp_resist_mult: float = 1.0
var _resist_timer: float = 0.0
var _regen_per_sec: float = 0.0
var _regen_timer: float = 0.0
var _lifesteal_ratio: float = 0.0
var _lifesteal_timer: float = 0.0
var _scale_mult: float = 1.0
var _scale_timer: float = 0.0
var _repel_aura_timer: float = 0.0
var _repel_tick_accum: float = 0.0
var _burn_aura_dps: float = 0.0
var _burn_aura_timer: float = 0.0
var _burn_aura_accum: float = 0.0
var _basic_empower_dmg_mult: float = 1.0
var _basic_empower_range_mult: float = 1.0
var _basic_empower_timer: float = 0.0
var _ecstasy_timer: float = 0.0

# Auras / canalizaciones específicas de subclases.
var _soberbia_timer: float = 0.0
var _soberbia_accum: float = 0.0
var _soberbia_mult: float = 1.0

var _hora_morir_timer: float = 0.0
var _hora_morir_accum: float = 0.0
var _hora_morir_mult: float = 1.0

var _pilar_delay_timer: float = 0.0
var _pilar_pending_dur: float = 0.0
var _pilar_pending_mult: float = 1.0
var _pilar_burn_timer: float = 0.0
var _pilar_burn_accum: float = 0.0

var _inestabilidad_delay_timer: float = 0.0
var _inestabilidad_pending_dur: float = 0.0

var _danza_ticks_left: int = 0
var _danza_tick_timer: float = 0.0
var _danza_mult: float = 1.0

var _worm_waves_left: int = 0
var _worm_wave_timer: float = 0.0
var _worm_mult: float = 1.0

# Dash / desplazamiento suave.
var _is_dashing: bool = false
var _dash_start: Vector3 = Vector3.ZERO
var _dash_target: Vector3 = Vector3.ZERO
var _dash_elapsed: float = 0.0
var _dash_duration: float = 0.22
var _dash_callback: Callable = Callable()

# Ranuras Q, W([2]), E, R.
var _ability_slots: Dictionary = {
	"q": {},
	"w": {},
	"e": {},
	"r": {},
}
var _ability_cooldowns: Dictionary = {
	"q": 0.0,
	"w": 0.0,
	"e": 0.0,
	"r": 0.0,
}

var _active_turrets: Array[EngineerTurret] = []
var _active_wolves: Array[MechWolf] = []
var _last_attacked_enemy: Node3D = null
var _attack_timer: float = 0.0
var _gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var _body_material: StandardMaterial3D
var _base_color: Color = Color(0.18, 0.56, 0.88)


func _ready() -> void:
	add_to_group("player")
	add_to_group("friendly")

	if body_mesh.material_override is StandardMaterial3D:
		_body_material = body_mesh.material_override.duplicate() as StandardMaterial3D
		body_mesh.material_override = _body_material
		_base_color = _body_material.albedo_color

	health_component.health_changed.connect(_on_health_changed)
	health_component.shield_changed.connect(func(_s: float) -> void: _update_overhead_label())
	health_component.died.connect(_on_died)
	resource_component.resource_changed.connect(_on_resource_changed)

	apply_hero_class(hero_class)


func apply_hero_class(new_class: CharacterClassData.HeroClass) -> void:
	hero_class = new_class
	var cfg := CharacterClassData.get_config(hero_class)

	_class_name_text = str(cfg["name"])
	_range_style = "default"
	_base_max_health = float(cfg["max_health"])
	_base_move_speed = float(cfg["move_speed"])
	_base_basic_damage = float(cfg["basic_damage"])
	_base_attack_cooldown = float(cfg["attack_cooldown"])
	subclass_id = ""
	subclass_name = ""

	_ability_slots["q"] = {
		"id": "base_q",
		"name": str(cfg["q_name"]),
		"cost": float(cfg["q_cost"]),
		"cooldown": float(cfg["q_cooldown"]),
		"desc": str(cfg["q_desc"]),
	}
	_ability_slots["w"] = {}
	_ability_slots["e"] = {}
	if hero_class == CharacterClassData.HeroClass.SUPPORT:
		_ability_slots["r"] = {
			"id": "sup_reanimar",
			"name": "Resurrección",
			"cost": 35.0,
			"cooldown": 10.0,
			"desc": "Revive 1 aliado por oleada (y expulsa Posesión).",
		}
	else:
		_ability_slots["r"] = {}

	for k in _ability_cooldowns.keys():
		_ability_cooldowns[k] = 0.0

	_recalculate_stats(true)
	resource_component.configure_capacity(float(cfg["max_resource"]), float(cfg["mana_regen"]))

	_base_color = cfg["color"] as Color
	if _body_material != null:
		_body_material.albedo_color = _base_color

	var default_w := WeaponData.get_default_weapon_for_class(hero_class)
	equip_weapon(default_w)

	_update_overhead_label()
	class_changed.emit(hero_class)
	abilities_updated.emit()


func apply_subclass(new_subclass_id: String) -> bool:
	if not subclass_id.is_empty():
		return false

	var sub := SubclassData.get_subclass_by_id(new_subclass_id)
	if sub.is_empty():
		return false

	subclass_id = new_subclass_id
	subclass_name = str(sub["name"])

	var rtype: ResourceComponent.ResourceType = int(sub["resource_type"]) as ResourceComponent.ResourceType
	resource_component.set_resource_type(rtype)

	# Limpia ranuras y carga exactamente las de la Subclase (Q/E/R + [2] en Ingeniero Maná).
	for slot in ["q", "w", "e", "r"]:
		_ability_slots[slot] = {}
		_ability_cooldowns[slot] = 0.0

	var sub_abilities := sub["abilities"] as Dictionary
	for slot in ["q", "w", "e", "r"]:
		if sub_abilities.has(slot):
			_ability_slots[slot] = (sub_abilities[slot] as Dictionary).duplicate(true)

	# Asegura que el arma equipada pertenezca a las armas permitidas por esta subclase.
	var allowed := get_allowed_weapon_ids()
	if not allowed.has(equipped_weapon_id) and not allowed.is_empty():
		equip_weapon(allowed[0])

	_update_overhead_label()
	subclass_applied.emit(subclass_id, subclass_name)
	abilities_updated.emit()
	return true


func get_allowed_weapon_ids() -> Array[String]:
	if not subclass_id.is_empty():
		var sub := SubclassData.get_subclass_by_id(subclass_id)
		if sub.has("weapon_ids"):
			var out: Array[String] = []
			for w in (sub["weapon_ids"] as Array):
				out.append(str(w))
			if not out.is_empty():
				return out
	return WeaponData.get_base_allowed_weapons(hero_class)


func get_equipped_weapon_name() -> String:
	return str(_equipped_weapon.get("name", "Espada 1M"))


func equip_weapon(weapon_id: String) -> bool:
	var allowed := get_allowed_weapon_ids()
	if not allowed.has(weapon_id):
		return false
	equipped_weapon_id = weapon_id
	_equipped_weapon = WeaponData.get_weapon(weapon_id)
	_range_style = str(_equipped_weapon.get("style", "melee"))
	_update_weapon_3d_visual()
	_recalculate_stats(false)
	weapon_changed.emit(equipped_weapon_id, get_equipped_weapon_name())
	abilities_updated.emit()
	return true


func _update_weapon_3d_visual() -> void:
	if not is_instance_valid(weapon_mesh):
		return
	var box := BoxMesh.new()
	var sz: Vector3 = _equipped_weapon.get("mesh_size", Vector3(0.18, 0.18, 1.0)) as Vector3
	box.size = sz
	weapon_mesh.mesh = box

	var mat := StandardMaterial3D.new()
	var col: Color = _equipped_weapon.get("color", Color(0.85, 0.88, 0.94)) as Color
	mat.albedo_color = col
	if _range_style == "ranged":
		mat.emission_enabled = true
		mat.emission = col
		mat.emission_energy_multiplier = 0.85
	weapon_mesh.material_override = mat
	weapon_mesh.position = Vector3(0.56, 1.0, -0.35 - sz.z * 0.25)


func has_subclass() -> bool:
	return not subclass_id.is_empty()


func apply_item_bonuses(item: Dictionary) -> void:
	if item.has("bonus_damage"):
		_bonus_damage += float(item["bonus_damage"])
	if item.has("bonus_health"):
		var add_hp := float(item["bonus_health"])
		_bonus_health += add_hp
		_recalculate_stats(false)
		health_component.heal(add_hp)
	if item.has("bonus_speed"):
		_bonus_speed += float(item["bonus_speed"])
	if item.has("cooldown_reduction"):
		_cooldown_scale = maxf(_cooldown_scale * (1.0 - float(item["cooldown_reduction"])), 0.45)
	if item.has("bonus_resistance"):
		_damage_taken_mult = maxf(_damage_taken_mult * (1.0 - float(item["bonus_resistance"])), 0.35)
	if item.has("bonus_resource"):
		resource_component.max_resource += float(item["bonus_resource"])
		resource_component.mana_regen_per_second += 4.0
		resource_component.fury_gain_on_deal_damage += 5.0
		resource_component.gain_resource(float(item["bonus_resource"]))
	_recalculate_stats(false)
	abilities_updated.emit()


func apply_synergy(ally_class: CharacterClassData.HeroClass) -> void:
	match ally_class:
		CharacterClassData.HeroClass.ENGINEER:
			_electrify_stacks += 1
		CharacterClassData.HeroClass.CARRY:
			_speed_mult *= 1.18
			_cooldown_scale = maxf(_cooldown_scale * 0.82, 0.4)
		CharacterClassData.HeroClass.MAGE:
			_damage_mult *= 1.25
		CharacterClassData.HeroClass.TANK:
			_bonus_health += 60.0
			_damage_taken_mult *= 0.80
			_recalculate_stats(false)
			health_component.heal(60.0)
		CharacterClassData.HeroClass.SUPPORT:
			_damage_mult *= 1.12
			_speed_mult *= 1.12
			_bonus_health += 20.0
			_recalculate_stats(false)
			health_component.heal(20.0)
	_recalculate_stats(false)
	abilities_updated.emit()


func apply_level_bonus(level: int) -> void:
	_level_mult = 1.0 + float(maxi(level - 1, 0)) * 0.08
	_recalculate_stats(false)
	health_component.heal(15.0)


func apply_tree_stat_upgrade(stat_key: String) -> bool:
	## Mejoras permanentes de stats elegidas por el jugador en el Árbol de Habilidades [T].
	match stat_key:
		"health":
			_bonus_health += 35.0
			_recalculate_stats(false)
			health_component.heal(35.0)
		"damage":
			_damage_mult *= 1.10
			_recalculate_stats(false)
		"resistance":
			_damage_taken_mult = maxf(_damage_taken_mult * 0.94, 0.35)
			_recalculate_stats(false)
		"agility":
			_speed_mult *= 1.08
			_cooldown_scale = maxf(_cooldown_scale * 0.94, 0.40)
			_recalculate_stats(false)
		_:
			return false
	abilities_updated.emit()
	return true


func get_resistance_percent() -> int:
	var w_res := float(_equipped_weapon.get("passive_resist", 0.0))
	var eff := _damage_taken_mult * (1.0 - w_res)
	return roundi((1.0 - eff) * 100.0)


func has_electrify_synergy() -> bool:
	return _electrify_stacks > 0


# --- BUFFS Y AURAS (FASE 8) ---

func apply_temporary_buff(dmg_mult: float, spd_mult: float, duration: float) -> void:
	_temp_damage_mult = maxf(_temp_damage_mult, dmg_mult)
	_temp_speed_mult = maxf(_temp_speed_mult, spd_mult)
	_temp_buff_timer = maxf(_temp_buff_timer, duration)


func apply_attack_speed_buff(mult: float, duration: float) -> void:
	_attack_speed_mult = maxf(_attack_speed_mult, mult)
	_attack_speed_timer = maxf(_attack_speed_timer, duration)


func apply_resistance_buff(dmg_taken_mult: float, duration: float) -> void:
	_temp_resist_mult = minf(_temp_resist_mult, dmg_taken_mult)
	_resist_timer = maxf(_resist_timer, duration)


func apply_regen_buff(hp_per_sec: float, duration: float) -> void:
	_regen_per_sec = maxf(_regen_per_sec, hp_per_sec)
	_regen_timer = maxf(_regen_timer, duration)


func apply_lifesteal_buff(ratio: float, duration: float) -> void:
	_lifesteal_ratio = maxf(_lifesteal_ratio, ratio)
	_lifesteal_timer = maxf(_lifesteal_timer, duration)


func apply_scale_buff(scale_mult: float, duration: float) -> void:
	_scale_mult = maxf(_scale_mult, scale_mult)
	_scale_timer = maxf(_scale_timer, duration)
	visual_pivot.scale = Vector3(_scale_mult, _scale_mult, _scale_mult)


func apply_repel_aura(duration: float) -> void:
	_repel_aura_timer = maxf(_repel_aura_timer, duration)


func apply_burn_aura_buff(dps: float, duration: float) -> void:
	_burn_aura_dps = maxf(_burn_aura_dps, dps)
	_burn_aura_timer = maxf(_burn_aura_timer, duration)


func get_burn_on_hit_dps() -> float:
	return _burn_aura_dps if _burn_aura_timer > 0.0 else 0.0


func apply_basic_attack_empower(dmg_mult: float, range_mult: float, duration: float) -> void:
	_basic_empower_dmg_mult = maxf(_basic_empower_dmg_mult, dmg_mult)
	_basic_empower_range_mult = maxf(_basic_empower_range_mult, range_mult)
	_basic_empower_timer = maxf(_basic_empower_timer, duration)


func activate_ecstasy(duration: float) -> void:
	_ecstasy_timer = maxf(_ecstasy_timer, duration)
	abilities_updated.emit()


func is_ecstasy_active() -> bool:
	return _ecstasy_timer > 0.0


func trigger_ecstasy_worms(stat_mult: float) -> void:
	_worm_waves_left = 3
	_worm_wave_timer = 0.01
	_worm_mult = stat_mult


func activate_soberbia(duration: float, stat_mult: float) -> void:
	_soberbia_timer = maxf(_soberbia_timer, duration)
	_soberbia_accum = 0.0
	_soberbia_mult = stat_mult
	if _body_material != null:
		_body_material.emission_enabled = true
		_body_material.emission = Color(1.0, 0.85, 0.25)
		_body_material.emission_energy_multiplier = 2.0


func activate_hora_de_morir(duration: float, stat_mult: float) -> void:
	_hora_morir_timer = duration
	_hora_morir_accum = 0.0
	_hora_morir_mult = stat_mult
	if _body_material != null:
		_body_material.emission_enabled = true
		_body_material.emission = Color(1.0, 0.3, 0.08)
		_body_material.emission_energy_multiplier = 2.2


func activate_pilar_de_mana(delay: float, buff_duration: float, stat_mult: float) -> void:
	_pilar_delay_timer = delay
	_pilar_pending_dur = buff_duration
	_pilar_pending_mult = stat_mult


func activate_inestabilidad(delay: float, buff_duration: float) -> void:
	_inestabilidad_delay_timer = delay
	_inestabilidad_pending_dur = buff_duration


func activate_danza_de_espadas(stat_mult: float) -> void:
	# Paraliza enemigos cercanos inmediatamente y lanza 4 cortes rápidos.
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Node3D
		if enemy == null or not enemy.is_inside_tree():
			continue
		var diff := enemy.global_position - global_position
		diff.y = 0.0
		if diff.length() <= 6.5 and enemy.has_method("apply_stun"):
			enemy.apply_stun(2.2)
	_danza_ticks_left = 4
	_danza_tick_timer = 0.01
	_danza_mult = stat_mult


func dash_to(target_pos: Vector3, max_dist: float, on_arrive: Callable = Callable()) -> void:
	var offset := target_pos - global_position
	offset.y = 0.0
	if offset.length() > max_dist:
		offset = offset.normalized() * max_dist
	var final_pos := global_position + offset
	final_pos.x = clampf(final_pos.x, -26.0, 26.0)
	final_pos.z = clampf(final_pos.z, -36.5, 23.5)
	final_pos.y = CitadelArena.get_ground_height_at(final_pos.x, final_pos.z) + 0.05

	_is_dashing = true
	_dash_start = global_position
	_dash_target = final_pos
	_dash_elapsed = 0.0
	_dash_duration = 0.2
	_dash_callback = on_arrive


func on_enemy_targeted(enemy: Node3D) -> void:
	if is_instance_valid(enemy):
		_last_attacked_enemy = enemy


func get_last_attacked_enemy() -> Node3D:
	if is_instance_valid(_last_attacked_enemy) and _last_attacked_enemy.is_inside_tree():
		return _last_attacked_enemy
	return null


func on_lifesteal_damage_dealt(damage_dealt: float) -> void:
	if _lifesteal_timer > 0.0 and _lifesteal_ratio > 0.0 and damage_dealt > 0.0:
		health_component.heal(damage_dealt * _lifesteal_ratio)


func _recalculate_stats(reset_hp: bool) -> void:
	var new_max_hp := (_base_max_health + _bonus_health) * _level_mult
	var ratio := health_component.current_health / maxf(health_component.max_health, 1.0)
	health_component.max_health = new_max_hp
	if reset_hp:
		health_component.reset_health()
	elif health_component.is_alive():
		health_component.current_health = clampf(new_max_hp * ratio, 1.0, new_max_hp)
		health_component.health_changed.emit(health_component.current_health, health_component.max_health)

	var w_spd := float(_equipped_weapon.get("move_speed_mult", 1.0))
	var w_dmg := float(_equipped_weapon.get("damage_mult", 1.0))
	var w_cd := float(_equipped_weapon.get("cooldown_mult", 1.0))
	move_speed = (_base_move_speed + _bonus_speed) * _speed_mult * w_spd
	basic_attack_damage = (_base_basic_damage + _bonus_damage) * _damage_mult * _level_mult * w_dmg
	attack_cooldown = maxf(_base_attack_cooldown * _cooldown_scale * w_cd, 0.12)
	_update_overhead_label()


func is_alive() -> bool:
	return health_component.is_alive()


func set_stat_multiplier(multiplier: float) -> void:
	stat_multiplier = clampf(multiplier, 0.25, 3.0)


func get_slot_info(slot: String) -> Dictionary:
	return _ability_slots.get(slot, {})


func get_slot_cooldown(slot: String) -> float:
	return float(_ability_cooldowns.get(slot, 0.0))


func get_class_display_name() -> String:
	if subclass_name.is_empty():
		return _class_name_text
	return subclass_name


func get_q_status_text() -> String:
	return get_slot_status_text("q", "Q")


func get_slot_status_text(slot: String, key_hint: String) -> String:
	var info := get_slot_info(slot)
	if info.is_empty():
		if slot == "w":
			return ""
		return "[%s] Bloqueada (Árbol [T])" % key_hint
	var cd := get_slot_cooldown(slot)
	var ab_id := str(info["id"])
	var ab_name := str(info["name"])
	var ab_cost := float(info["cost"])

	# Nombres dinámicos para Guardián R y Mago Furia Q en Éxtasis.
	if ab_id == "guard_mana_r":
		var can_res := GameManager.instance != null and GameManager.instance.can_use_reanimar() and GameManager.instance.has_reanimar_target()
		ab_name = "Resurrección" if can_res else "Mejora Experimental"
	elif ab_id == "guard_fury_r":
		var can_res := GameManager.instance != null and GameManager.instance.can_use_reanimar() and GameManager.instance.has_reanimar_target()
		ab_name = "Resurrección" if can_res else "Última Esperanza"
	elif ab_id == "mage_fury_q" and is_ecstasy_active():
		ab_name = "Devorar [GUSANOS]"

	if ab_id == "sup_reanimar" and GameManager.instance != null and not GameManager.instance.can_use_reanimar():
		return "[%s] %s (Usada en oleada)" % [key_hint, ab_name]
	if cd > 0.0:
		return "[%s] %s: %.1fs" % [key_hint, ab_name, cd]
	if bool(info.get("requires_full_fury", false)) and resource_component.current_resource < 100.0:
		return "[%s] %s (Req. 100 Furia)" % [key_hint, ab_name]
	if not resource_component.is_configured() or ab_cost <= 0.0:
		return "[%s] %s (LISTA)" % [key_hint, ab_name]
	var rname := resource_component.get_resource_name()
	if not resource_component.has_enough(ab_cost):
		return "[%s] %s (%d %s)" % [key_hint, ab_name, int(ab_cost), rname]
	return "[%s] %s (%d %s - LISTA)" % [key_hint, ab_name, int(ab_cost), rname]


func _physics_process(delta: float) -> void:
	_tick_cooldowns_and_buffs(delta)

	if not controls_enabled or not health_component.is_alive():
		velocity.x = 0.0
		velocity.z = 0.0
		if not is_on_floor():
			velocity.y -= _gravity * delta
		else:
			velocity.y = 0.0
		move_and_slide()
		return

	if _is_dashing:
		_process_dash(delta)
		return

	if _attack_timer > 0.0:
		_attack_timer = maxf(_attack_timer - delta, 0.0)

	_handle_movement(delta)
	_handle_aim_rotation(delta)
	_handle_basic_attack()
	_handle_abilities()


func _process_dash(delta: float) -> void:
	_dash_elapsed += delta
	var t := clampf(_dash_elapsed / maxf(_dash_duration, 0.05), 0.0, 1.0)
	var pos := _dash_start.lerp(_dash_target, t)
	pos.y = CitadelArena.get_ground_height_at(pos.x, pos.z) + 0.08 + sin(t * PI) * 0.65
	global_position = pos
	if t >= 1.0:
		_is_dashing = false
		global_position = _dash_target
		var cb := _dash_callback
		_dash_callback = Callable()
		if cb.is_valid():
			cb.call()


func _tick_cooldowns_and_buffs(delta: float) -> void:
	var cd_changed := false
	for slot in _ability_cooldowns.keys():
		var cur := float(_ability_cooldowns[slot])
		if cur > 0.0:
			_ability_cooldowns[slot] = maxf(cur - delta, 0.0)
			cd_changed = true

	if _temp_buff_timer > 0.0:
		_temp_buff_timer = maxf(_temp_buff_timer - delta, 0.0)
		if _temp_buff_timer <= 0.0:
			_temp_damage_mult = 1.0
			_temp_speed_mult = 1.0

	if _attack_speed_timer > 0.0:
		_attack_speed_timer = maxf(_attack_speed_timer - delta, 0.0)
		if _attack_speed_timer <= 0.0:
			_attack_speed_mult = 1.0

	if _resist_timer > 0.0:
		_resist_timer = maxf(_resist_timer - delta, 0.0)
		if _resist_timer <= 0.0:
			_temp_resist_mult = 1.0

	if _regen_timer > 0.0:
		_regen_timer = maxf(_regen_timer - delta, 0.0)
		if health_component.is_alive():
			health_component.heal(_regen_per_sec * delta)
		if _regen_timer <= 0.0:
			_regen_per_sec = 0.0

	if _lifesteal_timer > 0.0:
		_lifesteal_timer = maxf(_lifesteal_timer - delta, 0.0)
		if _lifesteal_timer <= 0.0:
			_lifesteal_ratio = 0.0

	if _scale_timer > 0.0:
		_scale_timer = maxf(_scale_timer - delta, 0.0)
		if _scale_timer <= 0.0:
			_scale_mult = 1.0
			visual_pivot.scale = Vector3.ONE

	if _basic_empower_timer > 0.0:
		_basic_empower_timer = maxf(_basic_empower_timer - delta, 0.0)
		if _basic_empower_timer <= 0.0:
			_basic_empower_dmg_mult = 1.0
			_basic_empower_range_mult = 1.0

	if _ecstasy_timer > 0.0:
		_ecstasy_timer = maxf(_ecstasy_timer - delta, 0.0)
		if _ecstasy_timer <= 0.0:
			cd_changed = true

	if _repel_aura_timer > 0.0 and health_component.is_alive():
		_repel_aura_timer = maxf(_repel_aura_timer - delta, 0.0)
		_repel_tick_accum += delta
		if _repel_tick_accum >= 1.0:
			_repel_tick_accum = 0.0
			ClassAbilityExecutor._cast_shockwave_knockback(self, 4.6, 0.0, 11.0, 0.22, Color(0.32, 0.95, 0.72, 0.55))

	if _burn_aura_timer > 0.0 and health_component.is_alive():
		_burn_aura_timer = maxf(_burn_aura_timer - delta, 0.0)
		_burn_aura_accum += delta
		if _burn_aura_accum >= 0.5:
			_burn_aura_accum = 0.0
			_pulse_nearby_burn(4.8, _burn_aura_dps, 2.5, _burn_aura_dps * 0.5)
		if _burn_aura_timer <= 0.0:
			_burn_aura_dps = 0.0

	# Soberbia (Tanque Maná R): quema enemigos cercanos y cura aliados 20 HP/s.
	if _soberbia_timer > 0.0 and health_component.is_alive():
		_soberbia_timer = maxf(_soberbia_timer - delta, 0.0)
		_soberbia_accum += delta
		if _soberbia_accum >= 0.5:
			_soberbia_accum = 0.0
			_pulse_nearby_burn(4.2, 24.0 * _soberbia_mult, 2.0, 12.0 * _soberbia_mult)
			for hero in ClassAbilityExecutor._get_alive_squad(self):
				if ClassAbilityExecutor._flat_distance(global_position, hero.global_position) <= 8.5:
					var hc := hero.get_node_or_null("HealthComponent") as HealthComponent
					if hc != null:
						hc.heal(10.0) # 20 HP por segundo (10 cada 0.5s).
		if _soberbia_timer <= 0.0 and _body_material != null and _hora_morir_timer <= 0.0:
			_body_material.emission_enabled = false

	# Hora de morir (Tanque Furia Q): llamas por 3.5s y luego explosión repulsiva.
	if _hora_morir_timer > 0.0 and health_component.is_alive():
		_hora_morir_timer = maxf(_hora_morir_timer - delta, 0.0)
		_hora_morir_accum += delta
		if _hora_morir_accum >= 0.5:
			_hora_morir_accum = 0.0
			_pulse_nearby_burn(5.2, 22.0 * _hora_morir_mult, 2.5, 14.0 * _hora_morir_mult)
		if _hora_morir_timer <= 0.0:
			if _body_material != null and _soberbia_timer <= 0.0:
				_body_material.emission_enabled = false
			ClassAbilityExecutor._cast_shockwave_knockback(
				self,
				8.0,
				78.0 * _hora_morir_mult,
				18.0,
				0.35,
				Color(1.0, 0.28, 0.08, 0.95)
			)

	# Pilar de Maná (Mago Maná E): tras 2s, sobrecarga alcance + regen Maná + quema cercanos 2s.
	if _pilar_delay_timer > 0.0 and health_component.is_alive():
		_pilar_delay_timer = maxf(_pilar_delay_timer - delta, 0.0)
		if _pilar_delay_timer <= 0.0:
			apply_basic_attack_empower(1.2, 1.45, _pilar_pending_dur)
			resource_component.boost_mana_regen(2.5, _pilar_pending_dur)
			_pilar_burn_timer = 2.0
			_pilar_burn_accum = 0.0
			ClassAbilityExecutor._spawn_ring_vfx(self, 7.5, Color(0.28, 0.85, 1.0, 0.95))
			ClassAbilityExecutor._notify_status("¡PILAR DE MANÁ ACTIVADO! +45% alcance, 2.5x regen Maná y quemadura cercana (2s).")

	if _pilar_burn_timer > 0.0 and health_component.is_alive():
		_pilar_burn_timer = maxf(_pilar_burn_timer - delta, 0.0)
		_pilar_burn_accum += delta
		if _pilar_burn_accum >= 0.5:
			_pilar_burn_accum = 0.0
			_pulse_nearby_burn(6.5, 22.0 * _pilar_pending_mult, 2.5, 14.0 * _pilar_pending_mult)

	# Inestabilidad (Mago Furia R): tras 2s activa carga pasiva x2 + bonus de furia por skills y daño.
	if _inestabilidad_delay_timer > 0.0 and health_component.is_alive():
		_inestabilidad_delay_timer = maxf(_inestabilidad_delay_timer - delta, 0.0)
		if _inestabilidad_delay_timer <= 0.0:
			resource_component.enable_instability(18.0, 14.0, 10.0, _inestabilidad_pending_dur)
			resource_component.boost_fury_gain(1.5, _inestabilidad_pending_dur)
			ClassAbilityExecutor._spawn_ring_vfx(self, 6.5, Color(0.95, 0.15, 0.72, 0.95))
			ClassAbilityExecutor._notify_status("¡INESTABILIDAD ACTIVA! Carga pasiva de Furia x2 + bonus por habilidades/daño.")

	# Danza de Espadas (Carry Furia R): 4 cortes radiales rápidos.
	if _danza_ticks_left > 0 and health_component.is_alive():
		_danza_tick_timer -= delta
		if _danza_tick_timer <= 0.0:
			_danza_ticks_left -= 1
			_danza_tick_timer = 0.25
			ClassAbilityExecutor._cast_aoe_damage(self, 6.5, 34.0 * _danza_mult, Color(1.0, 0.2, 0.32, 0.9), 0.0)

	# Gusanos subterráneos de Devorar en Éxtasis (Mago Furia).
	if _worm_waves_left > 0 and health_component.is_alive():
		_worm_wave_timer -= delta
		if _worm_wave_timer <= 0.0:
			_worm_waves_left -= 1
			_worm_wave_timer = 0.45
			ClassAbilityExecutor._cast_aoe_damage(self, 7.5, 34.0 * _worm_mult, Color(0.92, 0.12, 0.42, 0.92), 0.35)

	if cd_changed:
		abilities_updated.emit()


func _pulse_nearby_burn(radius: float, burn_dps: float, burn_dur: float, direct_dmg: float) -> void:
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Node3D
		if enemy == null or not enemy.is_inside_tree():
			continue
		var hc := enemy.get_node_or_null("HealthComponent") as HealthComponent
		if hc == null or not hc.is_alive():
			continue
		if ClassAbilityExecutor._flat_distance(global_position, enemy.global_position) <= radius:
			if direct_dmg > 0.0 and enemy.has_method("take_damage"):
				enemy.take_damage(direct_dmg, self)
				on_lifesteal_damage_dealt(direct_dmg)
			if is_instance_valid(enemy) and enemy.has_method("apply_burn"):
				enemy.apply_burn(burn_dps, burn_dur, self)


func _handle_movement(delta: float) -> void:
	var input_vec := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var move_dir := _get_camera_relative_direction(input_vec)

	var effective_speed := move_speed * stat_multiplier * _temp_speed_mult
	var target_vx := move_dir.x * effective_speed
	var target_vz := move_dir.z * effective_speed
	var blend := clampf(acceleration * delta, 0.0, 1.0)

	velocity.x = lerpf(velocity.x, target_vx, blend)
	velocity.z = lerpf(velocity.z, target_vz, blend)

	if not is_on_floor():
		velocity.y -= _gravity * delta
	else:
		velocity.y = 0.0

	move_and_slide()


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


func _handle_aim_rotation(delta: float) -> void:
	var aim_point := _get_mouse_world_position(global_position.y)
	if aim_point == Vector3.INF:
		return

	var to_aim := aim_point - global_position
	to_aim.y = 0.0
	if to_aim.length_squared() < 0.01:
		return

	var target_yaw := atan2(-to_aim.x, -to_aim.z)
	visual_pivot.rotation.y = lerp_angle(visual_pivot.rotation.y, target_yaw, clampf(rotation_speed * delta, 0.0, 1.0))


func _handle_basic_attack() -> void:
	if Input.is_action_pressed("basic_attack") and _attack_timer <= 0.0:
		perform_basic_attack()


func _handle_abilities() -> void:
	if Input.is_action_just_pressed("ability_q"):
		try_cast_slot("q")
	if Input.is_action_just_pressed("ability_w"):
		try_cast_slot("w")
	if Input.is_action_just_pressed("ability_e"):
		try_cast_slot("e")
	if Input.is_action_just_pressed("ability_r"):
		try_cast_slot("r")


func try_cast_q() -> bool:
	return try_cast_slot("q")


func try_cast_slot(slot: String) -> bool:
	if not is_alive():
		return false
	var info := get_slot_info(slot)
	if info.is_empty():
		return false
	if get_slot_cooldown(slot) > 0.0:
		return false

	if bool(info.get("requires_full_fury", false)) and resource_component.current_resource < 100.0:
		ClassAbilityExecutor._notify_status("%s requiere 100 de Furia para activarse." % str(info["name"]))
		return false

	var cost := float(info["cost"])
	if not resource_component.has_enough(cost):
		return false

	var cursor_pos := _get_mouse_world_position(global_position.y)
	var aim_dir := -visual_pivot.global_basis.z
	if cursor_pos != Vector3.INF:
		var raw := cursor_pos - global_position
		raw.y = 0.0
		if raw.length_squared() > 0.01:
			aim_dir = raw.normalized()

	var effective_mult := stat_multiplier * _damage_mult * _level_mult * _temp_damage_mult
	var ab_id := str(info["id"])
	var casted := false
	if ab_id == "base_q":
		casted = ClassAbilityExecutor.cast_q(
			self,
			hero_class,
			aim_dir,
			cursor_pos,
			projectile_scene,
			turret_scene,
			_active_turrets,
			effective_mult
		)
	else:
		casted = ClassAbilityExecutor.cast_ability_by_id(
			ab_id,
			self,
			aim_dir,
			cursor_pos,
			projectile_scene,
			turret_scene,
			_active_turrets,
			effective_mult,
			mech_wolf_scene,
			_active_wolves
		)

	if not casted:
		return false

	resource_component.consume(cost)
	resource_component.on_skill_casted()
	_ability_cooldowns[slot] = float(info["cooldown"]) * _cooldown_scale
	_play_attack_feedback()
	abilities_updated.emit()
	return true


func perform_basic_attack() -> void:
	var instinct_speed := 1.25 if (_basic_empower_timer > 0.0 and (equipped_weapon_id == "gauntlets" or equipped_weapon_id == "sword_1h")) else 1.0
	_attack_timer = maxf(attack_cooldown / maxf(_attack_speed_mult * instinct_speed, 0.25), 0.1)

	var spawn_pos := attack_origin.global_position
	var aim_point := _get_mouse_world_position(spawn_pos.y)
	var aim_dir := -visual_pivot.global_basis.z
	if aim_point != Vector3.INF:
		var raw_dir := aim_point - spawn_pos
		raw_dir.y = 0.0
		if raw_dir.length_squared() > 0.01:
			aim_dir = raw_dir.normalized()

	var final_dmg := basic_attack_damage * stat_multiplier * _temp_damage_mult * _basic_empower_dmg_mult

	# Armas Cuerpo a Cuerpo (Martillo, Escudo, Llave inglesa, Manoplas, Mazo, Espada 1M/2M, Lanza/Alabarda).
	if _range_style == "melee":
		_perform_melee_basic_attack(aim_dir, final_dmg)
		_play_attack_feedback()
		return

	# Armas a Distancia (Bastones, Arma de fuego, Arco, Armas lanzables).
	if projectile_scene == null:
		push_warning("Player: projectile_scene no asignada para el ataque básico.")
		return

	var empowered := _basic_empower_timer > 0.0
	var proj_speed := float(_equipped_weapon.get("proj_speed", 27.0)) * (1.2 if empowered else 1.0)
	var proj_life := float(_equipped_weapon.get("proj_lifetime", 1.5)) * _basic_empower_range_mult
	var is_piercing := bool(_equipped_weapon.get("piercing", false)) or (empowered and equipped_weapon_id == "bow")
	var w_burn := float(_equipped_weapon.get("burn_dps", 0.0))
	var total_burn := maxf(w_burn, get_burn_on_hit_dps())
	var tint: Color = Color(1.0, 0.88, 0.28) if empowered else (_equipped_weapon.get("color", Color(0.4, 0.92, 1.0)) as Color)
	var v_scale := 1.32 if empowered else 1.0

	var angles: Array[float] = [0.0]
	var base_multi := int(_equipped_weapon.get("multi_shot", 1))
	if equipped_weapon_id == "throwing":
		if empowered:
			angles = [-0.21, -0.07, 0.07, 0.21]
		else:
			angles = [-0.1, 0.1]
	elif equipped_weapon_id == "firearm" and empowered:
		angles = [-0.05, 0.05]
	elif base_multi == 2:
		angles = [-0.1, 0.1]

	for ang in angles:
		var dir := aim_dir.rotated(Vector3.UP, ang)
		var projectile := projectile_scene.instantiate() as BasicAttackProjectile
		if projectile == null:
			continue
		get_tree().current_scene.add_child(projectile)
		projectile.global_position = spawn_pos
		projectile.initialize(dir, final_dmg, self)
		projectile.configure_special(
			is_piercing,
			0,
			total_burn,
			2.5 if total_burn > 0.0 else 0.0,
			tint,
			proj_life,
			proj_speed,
			v_scale
		)
	_play_attack_feedback()


func _perform_melee_basic_attack(aim_dir: Vector3, damage: float) -> void:
	var base_reach := float(_equipped_weapon.get("range", 4.2))
	var empowered := _basic_empower_timer > 0.0
	var extra_reach_mult := 1.15 if (empowered and equipped_weapon_id == "polearm") else 1.0
	var reach := base_reach * _basic_empower_range_mult * extra_reach_mult
	var w_stun := float(_equipped_weapon.get("stun_duration", 0.0))
	var w_kb := float(_equipped_weapon.get("knockback", 0.0))
	if empowered and (equipped_weapon_id == "polearm" or equipped_weapon_id == "gauntlets"):
		w_kb = maxf(w_kb, 9.0)
	var w_vuln := float(_equipped_weapon.get("vuln_bonus", 0.0))
	var w_vuln_dur := float(_equipped_weapon.get("vuln_duration", 0.0))
	if empowered and equipped_weapon_id == "sword_2h":
		w_vuln = maxf(w_vuln, 0.25)
		w_vuln_dur = maxf(w_vuln_dur, 3.0)
	var w_repair := float(_equipped_weapon.get("repair_on_hit", 0.0))

	var hit_any := false
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Node3D
		if enemy == null or not enemy.is_inside_tree() or not enemy.has_method("take_damage"):
			continue
		var hc := enemy.get_node_or_null("HealthComponent") as HealthComponent
		if hc == null or not hc.is_alive():
			continue
		var diff := enemy.global_position - global_position
		diff.y = 0.0
		var dist := diff.length()
		if dist <= reach:
			var in_arc := dist <= 1.8 or diff.normalized().dot(aim_dir) >= 0.1
			if in_arc:
				enemy.take_damage(damage, self)
				on_enemy_targeted(enemy)
				on_lifesteal_damage_dealt(damage)
				if is_instance_valid(enemy) and hc.is_alive():
					if w_stun > 0.0 and enemy.has_method("apply_stun"):
						enemy.apply_stun(w_stun)
					if w_kb > 0.0 and enemy.has_method("apply_knockback"):
						var kdir := diff.normalized() if dist > 0.05 else aim_dir
						enemy.apply_knockback(kdir, w_kb, 0.2)
					if w_vuln > 0.0 and enemy.has_method("apply_vulnerability"):
						enemy.apply_vulnerability(w_vuln, w_vuln_dur)
				var b_dps := get_burn_on_hit_dps()
				if empowered and equipped_weapon_id == "gauntlets":
					b_dps = maxf(b_dps, 12.0)
				if b_dps > 0.0 and is_instance_valid(enemy) and enemy.has_method("apply_burn"):
					enemy.apply_burn(b_dps, 3.0, self)
				if has_electrify_synergy() and is_instance_valid(enemy):
					ClassAbilityExecutor.apply_electrify_chain(enemy, damage, self)
				hit_any = true

	if hit_any:
		on_attack_hit(damage)
		if w_repair > 0.0:
			_repair_nearby_structures(w_repair)

	var slash_col: Color = Color(1.0, 0.32, 0.2, 0.9) if empowered else (_equipped_weapon.get("color", Color(1.0, 0.55, 0.28)) as Color)
	slash_col.a = 0.72
	ClassAbilityExecutor._spawn_ring_vfx(self, reach * 0.72, slash_col)


func _repair_nearby_structures(amount: float) -> void:
	for node in get_tree().get_nodes_in_group("turret"):
		var t3d := node as Node3D
		if t3d != null and ClassAbilityExecutor._flat_distance(global_position, t3d.global_position) <= 9.0:
			var hc := t3d.get_node_or_null("HealthComponent") as HealthComponent
			if hc != null:
				hc.heal(amount)
	for node in get_tree().get_nodes_in_group("gate"):
		var g := node as Gate
		if g != null and g.is_attackable() and ClassAbilityExecutor._flat_distance(global_position, g.global_position) <= 8.0:
			g.repair(amount)


func on_attack_hit(damage_dealt: float) -> void:
	resource_component.on_damage_dealt(damage_dealt)
	var bonus_res := float(_equipped_weapon.get("bonus_resource_on_hit", 0.0))
	if bonus_res > 0.0:
		resource_component.gain_resource(bonus_res)


func _get_mouse_world_position(plane_height: float) -> Vector3:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return Vector3.INF

	var mouse_pos := get_viewport().get_mouse_position()
	var ray_origin := camera.project_ray_origin(mouse_pos)
	var ray_normal := camera.project_ray_normal(mouse_pos)

	var world := get_world_3d()
	if world != null:
		var query := PhysicsRayQueryParameters3D.create(
			ray_origin,
			ray_origin + ray_normal * 180.0,
			5
		)
		var hit := world.direct_space_state.intersect_ray(query)
		if not hit.is_empty():
			return hit["position"] as Vector3

	var ground_plane := Plane(Vector3.UP, plane_height)
	var intersection = ground_plane.intersects_ray(ray_origin, ray_normal)
	if intersection == null:
		return Vector3.INF
	return intersection as Vector3


func _play_attack_feedback() -> void:
	var tween := create_tween()
	var base_sc := Vector3(_scale_mult, _scale_mult, _scale_mult)
	visual_pivot.scale = base_sc * Vector3(1.12, 0.92, 1.12)
	tween.tween_property(visual_pivot, "scale", base_sc, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if is_instance_valid(weapon_mesh):
		var w_tween := create_tween()
		weapon_mesh.rotation.x = -0.65
		w_tween.tween_property(weapon_mesh, "rotation:x", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func take_damage(amount: float, attacker: Node = null) -> void:
	if not health_component.is_alive():
		return
	var w_res := float(_equipped_weapon.get("passive_resist", 0.0))
	var mitigated := amount * _damage_taken_mult * (1.0 - w_res) * _temp_resist_mult
	health_component.take_damage(mitigated, attacker)
	resource_component.on_damage_taken(mitigated)
	_play_hit_flash()


func respawn(spawn_position: Vector3, hp_ratio: float = 1.0) -> void:
	global_position = spawn_position
	velocity = Vector3.ZERO
	is_possessed = false
	_is_dashing = false
	health_component.reset_health()
	if hp_ratio < 1.0:
		health_component.current_health = maxf(health_component.max_health * clampf(hp_ratio, 0.25, 1.0), 1.0)
		health_component.health_changed.emit(health_component.current_health, health_component.max_health)
	resource_component.reset_resource()
	if _body_material != null:
		_body_material.albedo_color = _base_color
		_body_material.emission_enabled = false
	_update_overhead_label()


func _play_hit_flash() -> void:
	if _body_material == null or not health_component.is_alive():
		return
	_body_material.albedo_color = Color(1.0, 0.28, 0.28)
	var tween := create_tween()
	tween.tween_property(_body_material, "albedo_color", _base_color, hit_flash_duration)


func _on_health_changed(_current: float, _maximum: float) -> void:
	_update_overhead_label()


func _on_resource_changed(_current: float, _maximum: float, _rtype: ResourceComponent.ResourceType) -> void:
	_update_overhead_label()


func _on_died(_killer: Node) -> void:
	if _body_material != null:
		_body_material.albedo_color = Color(0.25, 0.25, 0.28)
		_body_material.emission_enabled = false
	health_label.text = "FUERA DE COMBATE (Fin oleada / Resurrección)"
	health_label.modulate = Color(1.0, 0.35, 0.35)
	player_died.emit()


func _update_overhead_label() -> void:
	if not health_component.is_alive():
		return
	var shd_str := " (+%d ESC)" % ceili(health_component.shield) if health_component.shield > 0.5 else ""
	var und_str := " [INMORTAL]" if health_component.is_undying() else ""
	if resource_component.is_configured():
		health_label.text = "%s | HP: %d/%d%s%s | %s: %d" % [
			get_class_display_name(),
			ceili(health_component.current_health),
			ceili(health_component.max_health),
			shd_str,
			und_str,
			resource_component.get_resource_name(),
			int(resource_component.current_resource)
		]
	else:
		health_label.text = "%s | HP: %d/%d%s%s" % [
			get_class_display_name(),
			ceili(health_component.current_health),
			ceili(health_component.max_health),
			shd_str,
			und_str
		]
	health_label.modulate = Color(0.75, 0.95, 1.0)
