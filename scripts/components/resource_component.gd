class_name ResourceComponent
extends Node

## Sistema de recursos agnóstico a la clase (Fase 4-5):
## - Ninguna clase tiene recurso fijo; el jugador elegirá Maná o Furia al seleccionar su Subclase en el Árbol de Habilidades (Fase 5).
## - Maná: regeneración pasiva. Furia: generada al infligir o recibir daño.

enum ResourceType {
	UNASSIGNED,
	MANA,
	FURY,
}

signal resource_changed(current: float, maximum: float, resource_type: ResourceType)
signal resource_type_changed(new_type: ResourceType)

@export var resource_type: ResourceType = ResourceType.UNASSIGNED
@export var max_resource: float = 100.0
@export var mana_regen_per_second: float = 10.0
@export var fury_decay_per_second: float = 4.0
@export var fury_decay_delay: float = 4.5
@export var fury_gain_on_deal_damage: float = 18.0
@export var fury_gain_on_take_damage: float = 16.0

var current_resource: float = 0.0
var _time_since_combat: float = 0.0

# Buffs dinámicos (Pilar de Maná, Titán, Inestabilidad).
var mana_regen_mult: float = 1.0
var _mana_boost_timer: float = 0.0
var fury_gain_mult: float = 1.0
var _fury_boost_timer: float = 0.0
var passive_fury_per_second: float = 0.0
var _passive_fury_timer: float = 0.0
var bonus_fury_on_skill: float = 0.0
var bonus_fury_on_damage_taken: float = 0.0


func _ready() -> void:
	reset_resource()


func _process(delta: float) -> void:
	if _mana_boost_timer > 0.0:
		_mana_boost_timer = maxf(_mana_boost_timer - delta, 0.0)
		if _mana_boost_timer <= 0.0:
			mana_regen_mult = 1.0

	if _fury_boost_timer > 0.0:
		_fury_boost_timer = maxf(_fury_boost_timer - delta, 0.0)
		if _fury_boost_timer <= 0.0:
			fury_gain_mult = 1.0

	if _passive_fury_timer > 0.0:
		_passive_fury_timer = maxf(_passive_fury_timer - delta, 0.0)
		if _passive_fury_timer <= 0.0:
			passive_fury_per_second = 0.0
			bonus_fury_on_skill = 0.0
			bonus_fury_on_damage_taken = 0.0

	if resource_type == ResourceType.MANA:
		if current_resource < max_resource:
			current_resource = minf(current_resource + mana_regen_per_second * mana_regen_mult * delta, max_resource)
			resource_changed.emit(current_resource, max_resource, resource_type)
	elif resource_type == ResourceType.FURY:
		if passive_fury_per_second > 0.0:
			_time_since_combat = 0.0
			if current_resource < max_resource:
				current_resource = minf(current_resource + passive_fury_per_second * delta, max_resource)
				resource_changed.emit(current_resource, max_resource, resource_type)
		else:
			_time_since_combat += delta
			if _time_since_combat >= fury_decay_delay and current_resource > 0.0:
				current_resource = maxf(current_resource - fury_decay_per_second * delta, 0.0)
				resource_changed.emit(current_resource, max_resource, resource_type)


func boost_mana_regen(multiplier: float, duration: float) -> void:
	mana_regen_mult = maxf(mana_regen_mult, multiplier)
	_mana_boost_timer = maxf(_mana_boost_timer, duration)


func boost_fury_gain(multiplier: float, duration: float) -> void:
	fury_gain_mult = maxf(fury_gain_mult, multiplier)
	_fury_boost_timer = maxf(_fury_boost_timer, duration)


func enable_instability(passive_rate: float, skill_bonus: float, hit_bonus: float, duration: float) -> void:
	passive_fury_per_second = maxf(passive_fury_per_second, passive_rate)
	bonus_fury_on_skill = maxf(bonus_fury_on_skill, skill_bonus)
	bonus_fury_on_damage_taken = maxf(bonus_fury_on_damage_taken, hit_bonus)
	_passive_fury_timer = maxf(_passive_fury_timer, duration)


func is_instability_active() -> bool:
	return _passive_fury_timer > 0.0


func on_skill_casted() -> void:
	if resource_type == ResourceType.FURY and bonus_fury_on_skill > 0.0:
		gain_resource(bonus_fury_on_skill)


func is_configured() -> bool:
	return resource_type != ResourceType.UNASSIGNED


func set_resource_type(new_type: ResourceType) -> void:
	configure(new_type, max_resource, mana_regen_per_second)


func configure(new_type: ResourceType, new_max: float = 100.0, new_mana_regen: float = 10.0) -> void:
	resource_type = new_type
	max_resource = maxf(new_max, 1.0)
	mana_regen_per_second = new_mana_regen
	reset_resource()
	resource_type_changed.emit(resource_type)


func configure_capacity(new_max: float, new_mana_regen: float = 10.0) -> void:
	## Ajusta capacidad/regeneración sin fijar el tipo de recurso (se asignará en Fase 5).
	max_resource = maxf(new_max, 1.0)
	mana_regen_per_second = new_mana_regen
	if resource_type == ResourceType.MANA:
		current_resource = minf(current_resource, max_resource)
	resource_changed.emit(current_resource, max_resource, resource_type)


func reset_resource() -> void:
	_time_since_combat = 0.0
	if resource_type == ResourceType.MANA:
		current_resource = max_resource
	else:
		current_resource = 0.0
	resource_changed.emit(current_resource, max_resource, resource_type)


func has_enough(cost: float) -> bool:
	if resource_type == ResourceType.UNASSIGNED:
		return true
	return current_resource >= cost


func consume(cost: float) -> bool:
	if resource_type == ResourceType.UNASSIGNED or cost <= 0.0:
		return true
	if current_resource < cost:
		return false
	current_resource = maxf(current_resource - cost, 0.0)
	_time_since_combat = 0.0
	resource_changed.emit(current_resource, max_resource, resource_type)
	return true


func on_damage_dealt(_damage_amount: float = 0.0) -> void:
	if resource_type != ResourceType.FURY:
		return
	gain_resource(fury_gain_on_deal_damage * fury_gain_mult)


func on_damage_taken(_damage_amount: float = 0.0) -> void:
	if resource_type != ResourceType.FURY:
		return
	gain_resource((fury_gain_on_take_damage + bonus_fury_on_damage_taken) * fury_gain_mult)


func gain_flat_fury(amount: float) -> void:
	if resource_type != ResourceType.FURY or amount <= 0.0:
		return
	gain_resource(amount * fury_gain_mult)


func gain_resource(amount: float) -> void:
	if resource_type == ResourceType.UNASSIGNED or amount <= 0.0:
		return
	_time_since_combat = 0.0
	current_resource = minf(current_resource + amount, max_resource)
	resource_changed.emit(current_resource, max_resource, resource_type)


func get_resource_name() -> String:
	match resource_type:
		ResourceType.MANA:
			return "Maná"
		ResourceType.FURY:
			return "Furia"
		_:
			return "Sin asignar"
