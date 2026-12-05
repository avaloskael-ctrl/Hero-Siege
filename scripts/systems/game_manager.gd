class_name GameManager
extends Node

## Gestor central completo (Fases 3-6):
## - Oleadas regulares, Oleadas de Minibosses (con Fusión y Posesión / Sed de Sangre) y Jefe Final (3 Fases).
## - Economía (XP compartida, oro individual, tienda NPC, banco 1x/oleada), Sinergias permanentes y Soporte Reanimar.

enum GamePhase {
	PREP,
	WAVE_ACTIVE,
	SEALING_INTERMISSION,
	FINAL_BOSS,
	VICTORY,
	DEFEAT,
}

static var instance: GameManager = null

signal phase_changed(new_phase: GamePhase, wave_number: int)
signal wave_started(wave_number: int, total_enemies: int)
signal wave_cleared(wave_number: int)
signal state_updated()
signal player_death_penalized(lost_gold: int, lost_xp: int)
signal player_resurrected(wave_number: int)
signal npc_died_cavalry_triggered(decay_ratio: float)
signal synergy_choice_unlocked(reason: String)
signal level_up(new_level: int)
signal possession_started(miniboss: Miniboss)
signal possession_updated(damage_dealt: float, threshold: float, bloodlust_remaining: float)
signal possession_ended()
signal final_boss_spawned(boss: FinalBoss)
signal status_message(message: String)

@export var villager_scene: PackedScene
@export var prep_duration: float = 3.0
@export var intermission_duration: float = 5.0
@export var post_seal_delay: float = 4.0
@export var wave_duration_seconds: float = 60.0
@export var total_waves_before_boss: int = 10
@export var base_spawn_interval: float = 2.4
@export var gates_sealed_per_intermission: int = 2
@export var max_synergies_per_run: int = 4
@export var allies_deal_damage: bool = false

@export_group("Economía y Penalizaciones")
@export var gold_per_kill: int = 25
@export var shared_xp_per_kill: int = 25
@export var miniboss_gold_reward: int = 80
@export var miniboss_xp_reward: int = 70
@export var death_gold_loss_ratio: float = 0.25
@export var death_xp_loss_ratio: float = 0.25
@export var cavalry_initial_decay: float = 0.20

var current_phase: GamePhase = GamePhase.PREP
var current_wave: int = 0
var waves_survived: int = 0
var is_miniboss_wave: bool = false
var enemies_total_in_wave: int = 0
var enemies_remaining_to_spawn: int = 0
var enemies_alive: int = 0
var total_kills: int = 0
var wave_elapsed_seconds: float = 0.0
var wave_time_remaining: float = 0.0
var last_attacked_gate_id: int = -1

# Economía: XP compartida, oro individual por kill, banco 1x/oleada.
var player_is_dead: bool = false
var player_is_possessed: bool = false
var possessed_miniboss: Miniboss = null
var active_final_boss: FinalBoss = null
var player_gold: int = 100
var ally_gold: Dictionary = {} # AllyAI -> int
var shared_xp: int = 0
var squad_level: int = 1
var xp_to_next_level: int = 100
var bank_transfer_used_this_wave: bool = false

# Persistencia de progresión (nunca se pierden al morir).
var saved_items: Array[String] = []
var saved_synergies: Array[Dictionary] = []
var pending_synergy_choices: int = 0
var synergies_unlocked_this_run: int = 0
var _sealed_gates_for_synergy_counter: int = 0
var selected_subclass_id: String = ""
var stat_points: int = 0
var stat_upgrade_levels: Dictionary = {
	"health": 0,
	"damage": 0,
	"resistance": 0,
	"agility": 0,
}
var minibosses_defeated: int = 0

# Soporte: Reanimar (1 vez por oleada).
var reanimar_used_this_wave: bool = false

# Escuadrón.
var selected_player_class: CharacterClassData.HeroClass = CharacterClassData.HeroClass.TANK
var selected_ally_classes: Array[CharacterClassData.HeroClass] = []

# NPC y Caballería.
var npc_alive: bool = true
var cavalry_active: bool = false
var cavalry_stat_decay: float = 0.0

var _portal: Portal = null
var _core: Core = null
var _player: Player = null
var _npc: CitadelNPC = null
var _arena: CitadelArena = null
var _gates: Array[Gate] = []
var _allies: Array[AllyAI] = []
var _enemies_container: Node3D = null
var _villagers_container: Node3D = null
var _player_spawn_position: Vector3 = Vector3(0.0, 0.45, 15.2)

var _pending_seals: int = 0
var _phase_timer: Timer = null
var _clearing_wave_stragglers: bool = false


func _enter_tree() -> void:
	instance = self


func _exit_tree() -> void:
	if instance == self:
		instance = null


func _ready() -> void:
	_phase_timer = Timer.new()
	_phase_timer.one_shot = true
	add_child(_phase_timer)
	_phase_timer.timeout.connect(_on_phase_timer_timeout)


func _process(delta: float) -> void:
	if current_phase == GamePhase.WAVE_ACTIVE:
		wave_elapsed_seconds += delta
		wave_time_remaining = maxf(wave_time_remaining - delta, 0.0)
		if wave_time_remaining <= 0.0:
			_on_wave_cleared()
	elif current_phase == GamePhase.FINAL_BOSS:
		wave_elapsed_seconds += delta


func setup(
	portal: Portal,
	core: Core,
	player: Player,
	npc: CitadelNPC,
	gates: Array[Gate],
	enemies_container: Node3D,
	villagers_container: Node3D,
	auto_start: bool = true,
	arena: CitadelArena = null
) -> void:
	_portal = portal
	_core = core
	_player = player
	_npc = npc
	_gates = gates
	_enemies_container = enemies_container
	_villagers_container = villagers_container
	_arena = arena

	if is_instance_valid(_portal):
		_portal.set_enemies_container(_enemies_container)
		if not _portal.enemy_spawned.is_connected(_on_portal_enemy_spawned):
			_portal.enemy_spawned.connect(_on_portal_enemy_spawned)
		if not _portal.miniboss_spawned.is_connected(_on_portal_miniboss_spawned):
			_portal.miniboss_spawned.connect(_on_portal_miniboss_spawned)

	if is_instance_valid(_core):
		if not _core.core_destroyed.is_connected(_on_core_destroyed):
			_core.core_destroyed.connect(_on_core_destroyed)

	if is_instance_valid(_player):
		_player_spawn_position = _player.global_position
		if not _player.player_died.is_connected(_on_player_died):
			_player.player_died.connect(_on_player_died)

	if is_instance_valid(_npc):
		if not _npc.npc_died.is_connected(_on_npc_died):
			_npc.npc_died.connect(_on_npc_died)

	if auto_start:
		begin_match()


func register_squad(
	player_class: CharacterClassData.HeroClass,
	ally_classes: Array[CharacterClassData.HeroClass],
	allies: Array[AllyAI]
) -> void:
	selected_player_class = player_class
	selected_ally_classes = ally_classes
	_allies = allies
	ally_gold.clear()
	var mult := get_cavalry_stat_multiplier()
	for ally in _allies:
		if is_instance_valid(ally):
			ally_gold[ally] = 40
			ally.set_stat_multiplier(mult)
			ally.deal_damage_enabled = allies_deal_damage
	state_updated.emit()


func set_allies_deal_damage(enabled: bool) -> void:
	allies_deal_damage = enabled
	for ally in _allies:
		if is_instance_valid(ally):
			ally.deal_damage_enabled = enabled
	_emit_status("Daño de compañeros IA: %s." % ("ACTIVADO" if enabled else "DESACTIVADO (Modo Pruebas)"))
	state_updated.emit()


func begin_match() -> void:
	_begin_preparation()


func get_allies() -> Array[AllyAI]:
	return _allies


func get_ally_gold(ally: AllyAI) -> int:
	return int(ally_gold.get(ally, 0))


func get_cavalry_stat_multiplier() -> float:
	if not cavalry_active:
		return 1.0
	return clampf(1.0 - cavalry_stat_decay, 0.4, 1.0)


func reduce_cavalry_penalty(reduction: float) -> void:
	## Matar jefes (Minibosses) reduce la penalización de la Caballería.
	if not cavalry_active:
		return
	cavalry_stat_decay = maxf(cavalry_stat_decay - reduction, 0.0)
	var mult := get_cavalry_stat_multiplier()
	if is_instance_valid(_player):
		_player.set_stat_multiplier(mult)
	for ally in _allies:
		if is_instance_valid(ally):
			ally.set_stat_multiplier(mult)
	if is_instance_valid(_npc):
		_npc.update_cavalry_penalty(cavalry_stat_decay)
	_emit_status("¡Jefe derrotado! Penalización de Caballería reducida a -%d%%." % roundi(cavalry_stat_decay * 100.0))
	state_updated.emit()


# --- SUBCLASES (SIN RESPEC) ---

func choose_player_subclass(subclass_id: String) -> bool:
	if not selected_subclass_id.is_empty() or not is_instance_valid(_player):
		return false
	if not _player.apply_subclass(subclass_id):
		return false

	selected_subclass_id = subclass_id
	var sub := SubclassData.get_subclass_by_id(subclass_id)
	var rname: String = "Maná" if int(sub["resource_type"]) == ResourceComponent.ResourceType.MANA else "Furia"
	_emit_status("Subclase elegida (sin respec): %s [%s]. Habilidades desbloqueadas." % [sub["name"], rname])
	state_updated.emit()
	return true


func spend_stat_point(stat_key: String) -> bool:
	if stat_points <= 0 or not is_instance_valid(_player):
		return false
	if not _player.apply_tree_stat_upgrade(stat_key):
		return false
	stat_points -= 1
	stat_upgrade_levels[stat_key] = int(stat_upgrade_levels.get(stat_key, 0)) + 1
	_emit_status("Mejora permanente del Árbol aplicada (%s Nv.%d). Puntos restantes: %d." % [
		stat_key.to_upper(),
		int(stat_upgrade_levels[stat_key]),
		stat_points
	])
	state_updated.emit()
	return true


# --- TIENDA NPC Y BANCO DE ORO ---

func get_item_effective_cost(item_id: String) -> int:
	var item := ItemData.get_item_by_id(item_id)
	if item.is_empty():
		return 999999
	var base_cost := int(item["cost"])
	if cavalry_active:
		return int(ceil(float(base_cost) * 1.25))
	return base_cost


func buy_item(item_id: String) -> bool:
	var item := ItemData.get_item_by_id(item_id)
	if item.is_empty() or not is_instance_valid(_player):
		return false

	var cost := get_item_effective_cost(item_id)
	if player_gold < cost:
		_emit_status("Oro insuficiente para comprar %s (necesitas %d)." % [item["name"], cost])
		return false

	player_gold -= cost
	if bool(item.get("consumable_repair", false)):
		for gate in _gates:
			if is_instance_valid(gate) and gate.is_attackable():
				gate.repair(100.0)
		if is_instance_valid(_core) and not _core.is_destroyed():
			_core.health_component.heal(80.0)
		_emit_status("Usado %s: Puertas +100 HP, Núcleo +80 HP." % item["name"])
	else:
		saved_items.append(str(item["name"]))
		_player.apply_item_bonuses(item)
		_emit_status("Comprado %s (%d Oro). Guardado permanentemente." % [item["name"], cost])

	state_updated.emit()
	return true


func can_use_bank_transfer() -> bool:
	return not bank_transfer_used_this_wave


func transfer_gold_to_ally(ally: AllyAI, amount: int) -> bool:
	if bank_transfer_used_this_wave or amount <= 0 or player_gold < amount or not is_instance_valid(ally):
		return false

	player_gold -= amount
	ally_gold[ally] = get_ally_gold(ally) + amount
	bank_transfer_used_this_wave = true
	ally.apply_gold_upgrade()
	_emit_status("Banco: transferidos %d Oro a %s (aliado mejorado +15%%). [1/1 oleada]" % [
		amount,
		ally.get_class_display_name()
	])
	state_updated.emit()
	return true


func withdraw_gold_from_ally(ally: AllyAI, amount: int) -> bool:
	if bank_transfer_used_this_wave or amount <= 0 or not is_instance_valid(ally):
		return false

	var available := get_ally_gold(ally)
	var actual := mini(available, amount)
	if actual <= 0:
		return false

	ally_gold[ally] = available - actual
	player_gold += actual
	bank_transfer_used_this_wave = true
	_emit_status("Banco: recibidos %d Oro de %s. [1/1 oleada]" % [
		actual,
		ally.get_class_display_name()
	])
	state_updated.emit()
	return true


# --- SINERGIAS ADAPTATIVAS PERMANENTES (1 cada 2 puertas cerradas = 4 por run) ---

func unlock_synergy_choice(reason: String) -> void:
	if synergies_unlocked_this_run >= max_synergies_per_run:
		return
	synergies_unlocked_this_run += 1
	pending_synergy_choices += 1
	_emit_status("¡Sinergia Adaptativa %d/%d desbloqueada (%s)! Elige un aliado [Y]." % [
		synergies_unlocked_this_run,
		max_synergies_per_run,
		reason
	])
	synergy_choice_unlocked.emit(reason)
	state_updated.emit()


func has_synergy_for_class(hero_class: CharacterClassData.HeroClass) -> bool:
	for s in saved_synergies:
		if int(s.get("ally_class", -1)) == int(hero_class):
			return true
	return false


func get_squad_classes_for_synergy() -> Array[CharacterClassData.HeroClass]:
	## Devuelve las 4 clases únicas del escuadrón (Jugador + 3 Compañeros IA = 4 sinergias sin repetir).
	var classes: Array[CharacterClassData.HeroClass] = []
	if is_instance_valid(_player):
		classes.append(_player.hero_class)
	for ally in _allies:
		if is_instance_valid(ally) and not classes.has(ally.hero_class):
			classes.append(ally.hero_class)
	return classes


func choose_synergy_for_ally(ally: AllyAI) -> bool:
	if not is_instance_valid(ally):
		return false
	return choose_synergy_for_class(ally.hero_class)


func choose_synergy_for_class(target_class: CharacterClassData.HeroClass) -> bool:
	if pending_synergy_choices <= 0 or not is_instance_valid(_player):
		return false
	if has_synergy_for_class(target_class):
		return false

	var syn := SynergyData.get_synergy_for_class(target_class)
	if syn.is_empty():
		return false

	pending_synergy_choices -= 1
	saved_synergies.append({
		"id": syn["id"],
		"ally_class": target_class,
		"ally_name": syn["ally_name"],
		"title": syn["title"],
	})

	_player.apply_synergy(target_class)
	if target_class == CharacterClassData.HeroClass.SUPPORT:
		for a in _allies:
			if is_instance_valid(a):
				a.apply_support_synergy_boost()

	_emit_status("Sinergia permanente activada (%s): %s [%d/%d]." % [
		syn["ally_name"],
		syn["title"],
		saved_synergies.size(),
		max_synergies_per_run
	])
	state_updated.emit()
	return true


# --- POSESIÓN (SED DE SANGRE EN OLEADAS DE MINIBOSSES) ---

func find_possessable_miniboss() -> Miniboss:
	for node in get_tree().get_nodes_in_group("miniboss"):
		var mb := node as Miniboss
		if mb != null and mb.is_inside_tree() and mb.health_component.is_alive() and not mb.is_possessed_by_player:
			return mb
	return null


func start_possession(miniboss: Miniboss) -> bool:
	if not is_instance_valid(miniboss) or player_is_possessed:
		return false

	player_is_possessed = true
	possessed_miniboss = miniboss
	if is_instance_valid(_player):
		_player.is_possessed = true

	if not miniboss.possession_damage_progressed.is_connected(_on_possession_progressed):
		miniboss.possession_damage_progressed.connect(_on_possession_progressed)
	if not miniboss.possession_threshold_reached.is_connected(_on_possession_threshold_reached):
		miniboss.possession_threshold_reached.connect(_on_possession_threshold_reached)
	if not miniboss.possession_bloodlust_expired.is_connected(_on_possession_bloodlust_expired):
		miniboss.possession_bloodlust_expired.connect(_on_possession_bloodlust_expired)

	miniboss.set_possessed_by_player(true)
	possession_started.emit(miniboss)
	_emit_status("¡POSESIÓN: SED DE SANGRE! Controlas a %s (WASD + Clic Izq). Alcanza el umbral de daño para liberarte o espera Reanimar." % miniboss.miniboss_title)
	state_updated.emit()
	return true


func _release_possession(revive_player: bool, revive_anchor: Vector3) -> void:
	if is_instance_valid(possessed_miniboss):
		possessed_miniboss.set_possessed_by_player(false)
	possessed_miniboss = null
	player_is_possessed = false
	if is_instance_valid(_player):
		_player.is_possessed = false
		if revive_player:
			player_is_dead = false
			_player.respawn(revive_anchor, 0.75)
			_player.set_stat_multiplier(get_cavalry_stat_multiplier())
			player_resurrected.emit(current_wave)
	possession_ended.emit()
	state_updated.emit()


func _on_possession_progressed(dmg: float, threshold: float, bloodlust_rem: float) -> void:
	possession_updated.emit(dmg, threshold, bloodlust_rem)


func _on_possession_threshold_reached(mb: Miniboss) -> void:
	if possessed_miniboss != mb and not player_is_possessed:
		return
	_release_possession(true, _player_spawn_position)
	_emit_status("¡UMBRAL DE DAÑO SUPERADO! Rompiste el control de Sed de Sangre y regresaste al combate.")


func _on_possession_bloodlust_expired(mb: Miniboss) -> void:
	if possessed_miniboss != mb and not player_is_possessed:
		return
	_release_possession(false, _player_spawn_position)
	_emit_status("La Sed de Sangre se agotó. Quedas fuera de combate hasta fin de oleada o Reanimar.")


# --- SOPORTE: REANIMAR (1 VEZ POR OLEADA + EXPULSIÓN DE POSESIÓN) ---

func can_use_reanimar() -> bool:
	return not reanimar_used_this_wave


func has_reanimar_target() -> bool:
	if player_is_possessed or player_is_dead:
		return true
	for ally in _allies:
		if is_instance_valid(ally) and not ally.is_alive():
			return true
	return false


func set_player_possessed(possessed: bool) -> void:
	player_is_possessed = possessed
	if is_instance_valid(_player):
		_player.is_possessed = possessed
	state_updated.emit()


func try_execute_reanimar(caster: Node3D) -> bool:
	if reanimar_used_this_wave:
		return false

	var revive_anchor := _player_spawn_position
	if is_instance_valid(caster) and caster.is_inside_tree():
		revive_anchor = caster.global_position + Vector3(1.5, 0.0, 1.0)

	# Prioridad 1: Expulsar al jugador si está poseyendo un Miniboss.
	if player_is_possessed and is_instance_valid(_player):
		reanimar_used_this_wave = true
		_release_possession(true, revive_anchor)
		_emit_status("¡REANIMAR! %s expulsó al jugador de la Posesión (Sed de Sangre) y lo devolvió al combate." % caster.name)
		return true

	# Prioridad 2: Revivir al jugador si está muerto (cuando lo lanza el Soporte IA).
	if player_is_dead and is_instance_valid(_player) and caster != _player:
		player_is_dead = false
		_player.respawn(revive_anchor, 0.75)
		_player.set_stat_multiplier(get_cavalry_stat_multiplier())
		reanimar_used_this_wave = true
		player_resurrected.emit(current_wave)
		_emit_status("¡RESURRECCIÓN! El Guardián revivió al jugador en plena oleada (1/1).")
		state_updated.emit()
		return true

	# Prioridad 3: Revivir a un Compañero IA caído.
	for ally in _allies:
		if is_instance_valid(ally) and not ally.is_alive():
			ally.respawn(revive_anchor, 0.75)
			ally.set_stat_multiplier(get_cavalry_stat_multiplier())
			reanimar_used_this_wave = true
			_emit_status("¡REANIMAR! %s revivió al aliado %s (1/1 oleada)." % [
				caster.name,
				ally.get_class_display_name()
			])
			state_updated.emit()
			return true

	return false


# --- CONSULTAS Y BUCLE DE OLEADAS + JEFE FINAL ---

func get_sealed_gate_count() -> int:
	var count := 0
	for gate in _gates:
		if is_instance_valid(gate) and gate.is_sealed:
			count += 1
	return count


func get_total_gate_count() -> int:
	return _gates.size()


func get_enemies_remaining_total() -> int:
	if current_phase == GamePhase.FINAL_BOSS:
		return 1 if (is_instance_valid(active_final_boss) and active_final_boss.is_alive()) else 0
	return enemies_alive


func get_phase_timer_remaining() -> float:
	if current_phase == GamePhase.WAVE_ACTIVE:
		return wave_time_remaining
	if is_instance_valid(_phase_timer) and not _phase_timer.is_stopped():
		return _phase_timer.time_left
	return 0.0


func get_enemy_scaling_summary() -> String:
	var steps := maxi(current_wave - 1, 0)
	return "Bruto +%d%%HP/+%d%%Res | Ases. +%d%%Daño" % [
		steps * 22,
		mini(steps * 6, 54),
		steps * 18
	]


func get_map_phase_text() -> String:
	if is_instance_valid(_arena):
		if get_sealed_gate_count() >= get_total_gate_count():
			return "CASTILLO SELLADO -> JEFE FINAL"
		if _arena.is_phase_1_sealed():
			return "FASE 2 DEL MAPA (5 Puertas Norte)"
	return "FASE 1 DEL MAPA (4 Puertas Interior)"


func get_next_pair_text() -> String:
	var targets := _select_gates_to_seal_next()
	if targets.is_empty():
		return "Todas selladas (Salida al Jefe Final)"
	if targets.size() == 1:
		return "Última Puerta #%d (Oleada 10)" % targets[0].gate_id
	var ids: PackedStringArray = []
	for g in targets:
		ids.append("#%d" % g.gate_id)
	var next_seal_wave := (floori(float(current_wave) / 2.0) + 1) * 2
	if current_phase == GamePhase.WAVE_ACTIVE and current_wave % 2 == 0:
		next_seal_wave = current_wave
	return "%s (tras Oleada %d)" % [" y ".join(ids), mini(next_seal_wave, 8)]


func get_next_wave_forecast_text() -> String:
	if current_phase == GamePhase.FINAL_BOSS:
		return "¡Sal del Castillo al Norte (Jefe Final)!"
	if current_phase == GamePhase.VICTORY:
		return "Ciudadela a salvo"
	if get_sealed_gate_count() >= get_total_gate_count():
		return "JEFE FINAL (Salida del Castillo)"
	var next_w := current_wave + 1
	if next_w > total_waves_before_boss:
		return "JEFE FINAL (El Ser de la Ciudad Zero)"
	if next_w == total_waves_before_boss:
		return "Oleada 10 (1:00): Última Puerta #7 + Minibosses"
	if next_w % 2 == 0:
		return "Oleada %d (1:00): Minibosses + Cierre de 2 puertas" % next_w
	return "Oleada %d (1:00): Horda por clase (%s)" % [next_w, "Fase 2" if next_w >= 5 else "Fase 1"]


func notify_gate_attacked(gate: Gate) -> void:
	if is_instance_valid(gate):
		last_attacked_gate_id = gate.gate_id


func _begin_preparation() -> void:
	current_phase = GamePhase.PREP
	phase_changed.emit(current_phase, current_wave + 1)
	_emit_status("Preparación: elige tu Subclase [T]. Oleada 1/10 (1:00) comienza en %.1f s..." % prep_duration)
	state_updated.emit()
	_phase_timer.start(prep_duration)


func _on_phase_timer_timeout() -> void:
	if current_phase == GamePhase.DEFEAT or current_phase == GamePhase.VICTORY:
		return
	if get_sealed_gate_count() >= get_total_gate_count() or current_wave >= total_waves_before_boss:
		_start_final_boss_encounter()
	else:
		_start_next_wave()


func _start_next_wave() -> void:
	if current_phase == GamePhase.DEFEAT or current_phase == GamePhase.VICTORY:
		return

	current_wave += 1
	current_phase = GamePhase.WAVE_ACTIVE
	wave_elapsed_seconds = 0.0
	wave_time_remaining = wave_duration_seconds
	last_attacked_gate_id = -1
	bank_transfer_used_this_wave = false
	reanimar_used_this_wave = false

	# Oleadas pares (2, 4, 6, 8, 10) incluyen Minibosses (y al acabarlas cierran puertas!).
	is_miniboss_wave = (current_wave % 2 == 0)
	var miniboss_count := 2 if is_miniboss_wave else 0
	var spawn_interval := maxf(base_spawn_interval - float(current_wave - 1) * 0.12, 1.15)
	var max_alive := 10 + current_wave * 2
	var breach_points: Array[Vector3] = []
	if is_instance_valid(_arena):
		breach_points = _arena.get_active_breach_spawn_points()

	enemies_total_in_wave = max_alive
	enemies_remaining_to_spawn = 0
	enemies_alive = 0

	phase_changed.emit(current_phase, current_wave)
	wave_started.emit(current_wave, enemies_total_in_wave)
	if current_wave == total_waves_before_boss:
		_emit_status("¡OLEADA 10/10 — ÚLTIMA PUERTA #7 (1:00)! Sobrevive para sellar el Castillo y salir contra el Jefe Final.")
	elif is_miniboss_wave:
		_emit_status("¡OLEADA %d/10 [%s] — MINIBOSSES (1:00)! Escalado horda: %s." % [
			current_wave,
			"FASE 2" if (is_instance_valid(_arena) and _arena.is_phase_1_sealed()) else "FASE 1",
			get_enemy_scaling_summary()
		])
	else:
		_emit_status("¡OLEADA %d/10 [%s] (1:00)! Sobrevive para ganar +1 Punto de Árbol [T] y +40 Oro [B]." % [
			current_wave,
			"FASE 2" if (is_instance_valid(_arena) and _arena.is_phase_1_sealed()) else "FASE 1"
		])
	state_updated.emit()

	if is_instance_valid(_portal):
		_portal.start_timed_wave(spawn_interval, miniboss_count, current_wave, breach_points, max_alive)


func _start_final_boss_encounter() -> void:
	if current_phase == GamePhase.FINAL_BOSS or current_phase == GamePhase.DEFEAT or current_phase == GamePhase.VICTORY:
		return

	current_phase = GamePhase.FINAL_BOSS
	wave_elapsed_seconds = 0.0
	wave_time_remaining = 0.0
	is_miniboss_wave = false
	bank_transfer_used_this_wave = false
	reanimar_used_this_wave = false
	phase_changed.emit(current_phase, current_wave)

	if is_instance_valid(_arena):
		_arena.open_castle_exit_for_boss()

	if is_instance_valid(_portal):
		active_final_boss = _portal.spawn_final_boss()

	if is_instance_valid(active_final_boss):
		active_final_boss.boss_phase_changed.connect(_on_final_boss_phase_changed)
		active_final_boss.boss_debuff_applied.connect(_on_final_boss_debuff_applied)
		active_final_boss.mirror_clone_overloaded.connect(_on_mirror_clone_overloaded)
		active_final_boss.boss_defeated.connect(_on_final_boss_defeated)
		final_boss_spawned.emit(active_final_boss)
		_emit_status("¡CASTILLO SELLADO (9/9)! Sal por el Portón Norte hacia Ciudad Zero para enfrentar a El Ser de la Ciudad Zero.")

	state_updated.emit()


func _on_final_boss_phase_changed(_new_phase: FinalBoss.BossPhase, phase_title: String) -> void:
	_emit_status("¡EL SER DE LA CIUDAD ZERO entra en %s!" % phase_title)
	state_updated.emit()


func _on_final_boss_debuff_applied(stacks: int) -> void:
	_emit_status("¡Copia destruida! Debuff acumulable al Jefe Final x%d (+%d%% daño recibido)." % [stacks, stacks * 25])
	state_updated.emit()


func _on_mirror_clone_overloaded(clone: MirrorClone) -> void:
	_emit_status("¡ALERTA! Copia de %s SOBRECARGADA: lanza habilidades mejoradas sin coste." % clone.copied_class_name)
	state_updated.emit()


func _on_final_boss_defeated(_boss: FinalBoss) -> void:
	active_final_boss = null
	_trigger_victory()


func _on_portal_enemy_spawned(enemy: Enemy) -> void:
	enemies_remaining_to_spawn = maxi(enemies_remaining_to_spawn - 1, 0)
	enemies_alive += 1
	enemy.enemy_died.connect(_on_enemy_died)
	state_updated.emit()


func _on_portal_miniboss_spawned(miniboss: Miniboss) -> void:
	if enemies_remaining_to_spawn > 0:
		enemies_remaining_to_spawn -= 1
	enemies_alive += 1
	miniboss.enemy_died.connect(_on_miniboss_died)
	miniboss.miniboss_fused.connect(_on_miniboss_fused)
	state_updated.emit()


func _on_miniboss_fused(survivor: Miniboss, new_tier: int) -> void:
	# Al fusionarse 2 minibosses en 1, el contador de enemigos vivos se ajusta en -1.
	enemies_alive = maxi(enemies_alive - 1, 0)
	_emit_status("¡FUSIÓN DE MINIBOSSES! %s alcanzó Fusión x%d." % [survivor.miniboss_title, new_tier])
	state_updated.emit()


func _on_miniboss_died(enemy: Enemy, killer: Node) -> void:
	minibosses_defeated += 1
	total_kills += 1
	if possessed_miniboss == enemy:
		_release_possession(true, _player_spawn_position)

	# Recompensas especiales de Miniboss: Oro/XP extra + reducción de penalización de Caballería.
	# (Las Sinergias Adaptativas se otorgan estrictamente cada vez que se cierran 2 puertas: 4 por run).
	_grant_shared_xp(miniboss_xp_reward)
	if is_instance_valid(killer) and killer is AllyAI:
		ally_gold[killer] = get_ally_gold(killer as AllyAI) + miniboss_gold_reward
	elif not player_is_dead:
		player_gold += miniboss_gold_reward

	if cavalry_active:
		reduce_cavalry_penalty(0.10)

	enemies_alive = maxi(enemies_alive - 1, 0)
	state_updated.emit()


func _on_enemy_died(_enemy: Enemy, killer: Node) -> void:
	enemies_alive = maxi(enemies_alive - 1, 0)
	if not _clearing_wave_stragglers:
		total_kills += 1
		_grant_shared_xp(shared_xp_per_kill)

		if is_instance_valid(killer) and killer is AllyAI:
			ally_gold[killer] = get_ally_gold(killer as AllyAI) + gold_per_kill
		elif killer == _player or killer == null:
			if not player_is_dead:
				player_gold += gold_per_kill

	state_updated.emit()


func _grant_shared_xp(amount: int) -> void:
	if amount <= 0:
		return
	shared_xp += amount
	while shared_xp >= xp_to_next_level:
		shared_xp -= xp_to_next_level
		squad_level += 1
		stat_points += 1
		xp_to_next_level = 100 * squad_level
		if is_instance_valid(_player):
			_player.apply_level_bonus(squad_level)
		for ally in _allies:
			if is_instance_valid(ally):
				ally.apply_level_bonus(squad_level)
		level_up.emit(squad_level)
		_emit_status("¡NIVEL %d alcanzado! +1 Punto de Stats en Árbol [T] (%d disp.)." % [squad_level, stat_points])


func _on_wave_cleared() -> void:
	if current_phase != GamePhase.WAVE_ACTIVE:
		return

	if is_instance_valid(_portal):
		_portal.stop_spawning()

	if player_is_possessed:
		_release_possession(true, _player_spawn_position)

	# Al cumplirse el minuto de supervivencia, las hordas restantes se repliegan al Portal.
	_clearing_wave_stragglers = true
	for node in get_tree().get_nodes_in_group("enemy"):
		if node is Enemy and is_instance_valid(node):
			(node as Enemy).queue_free()
	enemies_alive = 0
	_clearing_wave_stragglers = false

	# Recompensa por sobrevivir la oleada: +1 Punto de Árbol [T] y +40 Oro para Tienda [B].
	# (Los personajes mejoran sus stats en Tienda y Árbol; las oleadas enemigas escalan por clase).
	waves_survived += 1
	stat_points += 1
	player_gold += 40

	wave_cleared.emit(current_wave)
	_emit_status("¡OLEADA %d/10 SOBREVIVIDA! +1 Punto de Stats [T] (%d disp.) y +40 Oro [B]." % [
		current_wave,
		stat_points
	])

	var mult := get_cavalry_stat_multiplier()
	if player_is_dead and is_instance_valid(_player):
		player_is_dead = false
		_player.respawn(_player_spawn_position)
		_player.set_stat_multiplier(mult)
		player_resurrected.emit(current_wave)

	for i in range(_allies.size()):
		var ally := _allies[i]
		if is_instance_valid(ally) and not ally.is_alive():
			var offset := Vector3((i - 1) * 2.4, 0.0, 1.8)
			ally.respawn(_player_spawn_position + offset)
			ally.set_stat_multiplier(mult)

	# Regla de cierre en 2 Fases:
	# - Fase 1 (4 puertas): Oleada 2 -> #1 y #4 | Oleada 4 -> #2 y #3 (¡Fase 1 completada!)
	# - Fase 2 (5 puertas): Oleada 6 -> #5 y #9 | Oleada 8 -> #6 y #8 | Oleada 10 -> #7 sola (9/9!)
	var should_seal_pair := (current_wave % 2 == 0 and current_wave <= 8)
	var should_seal_last_gate := (current_wave >= total_waves_before_boss)

	if should_seal_pair or should_seal_last_gate:
		_start_sealing_intermission(should_seal_last_gate)
	else:
		current_phase = GamePhase.PREP
		phase_changed.emit(current_phase, current_wave + 1)
		_emit_status("¡Oleada %d/10 superada! Mejora stats en [T] o [B]. Oleada %d/10 en %.0f s..." % [
			current_wave,
			current_wave + 1,
			intermission_duration
		])
		state_updated.emit()
		_phase_timer.start(intermission_duration)


func _start_sealing_intermission(is_last_single_gate: bool = false) -> void:
	var targets := _select_gates_to_seal_next(is_last_single_gate)
	if targets.is_empty():
		_start_final_boss_encounter()
		return

	current_phase = GamePhase.SEALING_INTERMISSION
	_pending_seals = targets.size()
	phase_changed.emit(current_phase, current_wave)

	var gate_ids: PackedStringArray = []
	for g in targets:
		gate_ids.append("#%d" % g.gate_id)
	if targets.size() == 1:
		_emit_status("¡ÚLTIMA PUERTA! Sale un Aldeano a sellar el Portón Central (%s) — Excepción final (9/9)." % ", ".join(gate_ids))
	else:
		_emit_status("Salen Aldeanos a sellar 2 puertas: %s." % ", ".join(gate_ids))
	state_updated.emit()

	if villager_scene == null:
		for gate in targets:
			gate.seal()
		_pending_seals = 0
		_on_pair_sealing_completed()
		return

	# En Fase 1 nacen desde el Santuario; en Fase 2 nacen desde la línea adelantada del patio (z=+1.0) ya conquistado.
	var phase2_spawn := is_instance_valid(_arena) and _arena.is_phase_1_sealed()
	var origin_base := Vector3(0.0, 0.05, 0.5) if phase2_spawn else (_core.global_position + Vector3(0.0, 0.0, -3.5) if is_instance_valid(_core) else Vector3(0.0, 0.05, 16.5))
	var parent_node: Node = _villagers_container if is_instance_valid(_villagers_container) else get_tree().current_scene

	for i in range(targets.size()):
		var gate: Gate = targets[i]
		var villager := villager_scene.instantiate() as Villager
		if villager == null:
			continue
		parent_node.add_child(villager)
		var lateral_offset := (-2.4 if i % 2 == 0 else 2.4)
		var spawn_pos := origin_base + Vector3(lateral_offset, 0.0, 0.0)
		villager.global_position = spawn_pos
		villager.gate_sealed_by_villager.connect(_on_villager_sealed_gate)
		villager.assign_gate(gate, spawn_pos)


func _select_gates_to_seal_next(allow_single_last: bool = true) -> Array[Gate]:
	# Primero cierra las 4 puertas de Fase 1 en pares simétricos (#1/#4, luego #2/#3).
	# Luego cierra las 5 puertas de Fase 2 (#5/#9, luego #6/#8, y finalmente #7 sola en Oleada 10).
	var p1_unsealed: Array[Gate] = []
	var p2_unsealed: Array[Gate] = []
	for gate in _gates:
		if not is_instance_valid(gate) or gate.is_sealed:
			continue
		if gate.gate_id <= 4:
			p1_unsealed.append(gate)
		else:
			p2_unsealed.append(gate)

	p1_unsealed.sort_custom(func(a: Gate, b: Gate) -> bool: return a.gate_id < b.gate_id)
	p2_unsealed.sort_custom(func(a: Gate, b: Gate) -> bool: return a.gate_id < b.gate_id)

	var active_pool := p1_unsealed if not p1_unsealed.is_empty() else p2_unsealed
	var result: Array[Gate] = []
	if active_pool.size() >= 2:
		result.append(active_pool.front())
		result.append(active_pool.back())
	elif active_pool.size() == 1 and allow_single_last:
		result.append(active_pool[0])
	return result


func _on_villager_sealed_gate(_villager: Villager, gate: Gate) -> void:
	_pending_seals = maxi(_pending_seals - 1, 0)
	_sealed_gates_for_synergy_counter += 1
	_emit_status("Puerta #%d sellada por un Aldeano (%d/%d)." % [
		gate.gate_id,
		get_sealed_gate_count(),
		get_total_gate_count()
	])

	# Cada 2 puertas cerradas se desbloquea 1 Sinergia Adaptativa (4 por run = 4 jugadores).
	if _sealed_gates_for_synergy_counter >= 2:
		_sealed_gates_for_synergy_counter -= 2
		unlock_synergy_choice("2 puertas cerradas")

	state_updated.emit()

	if _pending_seals <= 0:
		_on_pair_sealing_completed()


func _on_pair_sealing_completed() -> void:
	if current_phase == GamePhase.DEFEAT:
		return

	current_phase = GamePhase.PREP
	phase_changed.emit(current_phase, current_wave + 1)

	if get_sealed_gate_count() >= get_total_gate_count():
		_emit_status("¡9/9 PUERTAS SELLADAS! Abriendo Salida del Castillo hacia el Jefe Final en %.0f s..." % post_seal_delay)
	elif is_instance_valid(_arena) and _arena.is_phase_1_sealed() and current_wave == 4:
		_emit_status("¡FASE 1 COMPLETADA (4/4 puertas selladas)! Avanza al Norte hacia las 5 puertas de Fase 2. Oleada 5/10 en %.0f s..." % post_seal_delay)
	else:
		_emit_status("Sector sellado (%d/9). La Oleada %d/10 (1:00) comenzará en %.0f s..." % [
			get_sealed_gate_count(),
			current_wave + 1,
			post_seal_delay
		])

	state_updated.emit()
	_phase_timer.start(post_seal_delay)


func _on_player_died() -> void:
	if player_is_dead or current_phase == GamePhase.DEFEAT:
		return

	player_is_dead = true
	var lost_gold := int(floor(float(player_gold) * death_gold_loss_ratio))
	var lost_xp := int(floor(float(shared_xp) * death_xp_loss_ratio))
	player_gold = maxi(player_gold - lost_gold, 0)
	shared_xp = maxi(shared_xp - lost_xp, 0)

	player_death_penalized.emit(lost_gold, lost_xp)

	# Si mueres en una oleada de Minibosses y hay un Miniboss vivo -> Posesión (Sed de Sangre)!
	var mb := find_possessable_miniboss()
	if (is_miniboss_wave or mb != null) and mb != null:
		start_possession(mb)
		return

	_emit_status("Has caído (-%d Oro, -%d XP; ítems y sinergias intactos). Revives al fin de oleada o con Reanimar." % [
		lost_gold,
		lost_xp
	])
	state_updated.emit()


func _on_npc_died(_npc_ref: CitadelNPC) -> void:
	if not npc_alive:
		return

	npc_alive = false
	cavalry_active = true
	cavalry_stat_decay = cavalry_initial_decay

	var mult := get_cavalry_stat_multiplier()
	if is_instance_valid(_npc):
		_npc.activate_cavalry_replacement(cavalry_stat_decay)
	if is_instance_valid(_player):
		_player.set_stat_multiplier(mult)
	for ally in _allies:
		if is_instance_valid(ally):
			ally.set_stat_multiplier(mult)

	npc_died_cavalry_triggered.emit(cavalry_stat_decay)
	_emit_status("¡El NPC ha muerto! Caballería activa (-%d%% stats, +25%% coste en tienda). Matar jefes reduce penalización." % roundi(cavalry_stat_decay * 100.0))
	state_updated.emit()


func _on_core_destroyed() -> void:
	current_phase = GamePhase.DEFEAT
	_phase_timer.stop()
	if is_instance_valid(_portal):
		_portal.stop_spawning()
	phase_changed.emit(current_phase, current_wave)
	_emit_status("DERROTA: el Núcleo de la Ciudadela ha caído.")
	state_updated.emit()


func _trigger_victory() -> void:
	current_phase = GamePhase.VICTORY
	_phase_timer.stop()
	if is_instance_valid(_portal):
		_portal.stop_spawning()
	phase_changed.emit(current_phase, current_wave)
	_emit_status("¡VICTORIA TOTAL! El Ser de la Ciudad Zero ha sido derrotado y la Ciudadela sobrevive.")
	state_updated.emit()


func debug_clear_active_wave() -> void:
	if current_phase == GamePhase.WAVE_ACTIVE:
		wave_time_remaining = 0.0
		_on_wave_cleared()
	elif current_phase == GamePhase.PREP and not _phase_timer.is_stopped():
		_phase_timer.stop()
		_on_phase_timer_timeout()


func debug_spawn_test_miniboss() -> void:
	if is_instance_valid(_portal):
		is_miniboss_wave = true
		_portal.spawn_single_miniboss()
		_emit_status("Prueba [M]: Miniboss invocado desde el Portal.")


func _emit_status(text: String) -> void:
	print("[GameManager] %s" % text)
	status_message.emit(text)
