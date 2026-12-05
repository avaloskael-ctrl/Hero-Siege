class_name HealthComponent
extends Node

## Componente reutilizable de vida para Núcleo, Jugador, Enemigos y futuras entidades (Puertas, NPC, Jefes).

signal health_changed(current_health: float, max_health: float)
signal shield_changed(current_shield: float)
signal damaged(amount: float, attacker: Node)
signal died(killer: Node)

@export var max_health: float = 100.0

var current_health: float = 0.0
var shield: float = 0.0
var _shield_timer: float = 0.0
var _undying_timer: float = 0.0
var _is_dead: bool = false


func _ready() -> void:
	reset_health()


func _process(delta: float) -> void:
	if _shield_timer > 0.0:
		_shield_timer = maxf(_shield_timer - delta, 0.0)
		if _shield_timer <= 0.0 and shield > 0.0:
			shield = 0.0
			shield_changed.emit(shield)
	if _undying_timer > 0.0:
		_undying_timer = maxf(_undying_timer - delta, 0.0)


func reset_health() -> void:
	current_health = max_health
	shield = 0.0
	_shield_timer = 0.0
	_undying_timer = 0.0
	_is_dead = false
	health_changed.emit(current_health, max_health)
	shield_changed.emit(shield)


func is_alive() -> bool:
	return not _is_dead and current_health > 0.0


func is_undying() -> bool:
	return _undying_timer > 0.0


func add_shield(amount: float, duration: float = 5.0, stackable: bool = false) -> void:
	if _is_dead or amount <= 0.0:
		return
	if stackable:
		shield += amount
	else:
		shield = maxf(shield, amount)
	_shield_timer = maxf(_shield_timer, duration)
	shield_changed.emit(shield)


func set_undying(duration: float) -> void:
	if _is_dead or duration <= 0.0:
		return
	_undying_timer = maxf(_undying_timer, duration)


func take_damage(amount: float, attacker: Node = null) -> void:
	if _is_dead or amount <= 0.0:
		return

	var remaining := amount
	if shield > 0.0:
		var absorbed := minf(shield, remaining)
		shield = maxf(shield - absorbed, 0.0)
		remaining -= absorbed
		shield_changed.emit(shield)

	if remaining <= 0.0:
		damaged.emit(0.0, attacker)
		return

	var min_hp := 1.0 if _undying_timer > 0.0 else 0.0
	current_health = maxf(current_health - remaining, min_hp)
	damaged.emit(remaining, attacker)
	health_changed.emit(current_health, max_health)

	if current_health <= 0.0:
		_is_dead = true
		shield = 0.0
		_shield_timer = 0.0
		shield_changed.emit(shield)
		died.emit(attacker)


func heal(amount: float) -> void:
	if _is_dead or amount <= 0.0:
		return

	current_health = minf(current_health + amount, max_health)
	health_changed.emit(current_health, max_health)
