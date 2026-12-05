extends Node3D

## Escena principal Fase 7:
## Integra CitadelArena modular (3 niveles de elevación, 9 carriles convergentes), Minimapa táctico,
## telemetría de oleadas, y todos los sistemas de Fases 1-6.

@export var ally_scene: PackedScene

@onready var game_manager: GameManager = $GameManager
@onready var citadel_arena: CitadelArena = $CitadelArena
@onready var camera_rig: IsometricCameraRig = $IsometricCameraRig
@onready var portal: Portal = $Portal
@onready var core: Core = $Core
@onready var npc: CitadelNPC = $NPC
@onready var player: Player = $Player
@onready var allies_container: Node3D = $Allies
@onready var enemies_container: Node3D = $Enemies
@onready var villagers_container: Node3D = $Villagers
@onready var squad_selection_ui: SquadSelectionUI = $SquadSelectionUI
@onready var game_hud: GameHUD = $GameHUD
@onready var skill_tree_ui: SkillTreeUI = $SkillTreeUI
@onready var shop_bank_ui: ShopBankUI = $ShopBankUI
@onready var synergy_ui: SynergyUI = $SynergyUI

var _spawned_allies: Array[AllyAI] = []
var _match_started: bool = false


func _ready() -> void:
	if is_instance_valid(camera_rig) and is_instance_valid(player):
		camera_rig.target = player

	if is_instance_valid(player):
		player.controls_enabled = false

	var gates: Array[Gate] = []
	if is_instance_valid(citadel_arena):
		gates = citadel_arena.get_gates()
		citadel_arena.arena_gate_destroyed.connect(_on_gate_destroyed)
		citadel_arena.arena_gate_sealed.connect(_on_gate_sealed)
		citadel_arena.arena_gate_under_attack.connect(_on_gate_under_attack)

	if is_instance_valid(game_manager):
		game_manager.synergy_choice_unlocked.connect(_on_synergy_unlocked)
		game_manager.possession_started.connect(_on_possession_started)
		game_manager.possession_ended.connect(_on_possession_ended)
		game_manager.setup(
			portal,
			core,
			player,
			npc,
			gates,
			enemies_container,
			villagers_container,
			false,
			citadel_arena
		)

	if is_instance_valid(game_hud):
		game_hud.bind(game_manager, player, core, citadel_arena)
		game_hud.open_skill_tree_requested.connect(_toggle_skill_tree)
		game_hud.open_shop_bank_requested.connect(_toggle_shop_bank)
		game_hud.open_synergy_requested.connect(_toggle_synergy)
		game_hud.visible = false

	if is_instance_valid(skill_tree_ui):
		skill_tree_ui.bind(game_manager, player)
		skill_tree_ui.closed.connect(_sync_player_controls)

	if is_instance_valid(shop_bank_ui):
		shop_bank_ui.bind(game_manager)
		shop_bank_ui.closed.connect(_sync_player_controls)

	if is_instance_valid(synergy_ui):
		synergy_ui.bind(game_manager)
		synergy_ui.closed.connect(_sync_player_controls)

	if is_instance_valid(squad_selection_ui):
		squad_selection_ui.squad_confirmed.connect(_on_squad_confirmed)
	else:
		_on_squad_confirmed(
			CharacterClassData.HeroClass.TANK,
			CharacterClassData.get_default_allies_for(CharacterClassData.HeroClass.TANK)
		)


func _on_squad_confirmed(
	player_class: CharacterClassData.HeroClass,
	ally_classes: Array[CharacterClassData.HeroClass]
) -> void:
	if _match_started:
		return
	_match_started = true

	if is_instance_valid(player):
		player.apply_hero_class(player_class)

	_spawn_allies(ally_classes)

	if is_instance_valid(game_manager):
		game_manager.register_squad(player_class, ally_classes, _spawned_allies)
		game_manager.begin_match()

	if is_instance_valid(game_hud):
		game_hud.visible = true
		game_hud.refresh()

	_sync_player_controls()


func _spawn_allies(ally_classes: Array[CharacterClassData.HeroClass]) -> void:
	for child in allies_container.get_children():
		child.queue_free()
	_spawned_allies.clear()

	if ally_scene == null:
		push_warning("Main: ally_scene no asignada.")
		return

	var formation_offsets: Array[Vector3] = [
		Vector3(-2.4, 0.0, 1.8),
		Vector3(2.4, 0.0, 1.8),
		Vector3(0.0, 0.0, 2.8),
	]

	for i in range(ally_classes.size()):
		var ally := ally_scene.instantiate() as AllyAI
		if ally == null:
			continue
		var offset := formation_offsets[i % formation_offsets.size()]
		allies_container.add_child(ally)
		ally.global_position = player.global_position + offset
		ally.setup(ally_classes[i], player, core, offset)
		ally.state_changed.connect(func(_a: AllyAI, _s: AllyAI.AIState) -> void:
			if is_instance_valid(game_hud):
				game_hud.refresh()
		)
		_spawned_allies.append(ally)


func _is_any_modal_open() -> bool:
	return (
		(is_instance_valid(skill_tree_ui) and skill_tree_ui.visible)
		or (is_instance_valid(shop_bank_ui) and shop_bank_ui.visible)
		or (is_instance_valid(synergy_ui) and synergy_ui.visible)
	)


func _close_all_modals() -> void:
	if is_instance_valid(skill_tree_ui) and skill_tree_ui.visible:
		skill_tree_ui.close_panel()
	if is_instance_valid(shop_bank_ui) and shop_bank_ui.visible:
		shop_bank_ui.close_panel()
	if is_instance_valid(synergy_ui) and synergy_ui.visible:
		synergy_ui.close_panel()
	_sync_player_controls()


func _sync_player_controls() -> void:
	if is_instance_valid(player):
		player.controls_enabled = _match_started and not _is_any_modal_open()


func _toggle_skill_tree() -> void:
	if not _match_started or not is_instance_valid(skill_tree_ui):
		return
	var will_open := not skill_tree_ui.visible
	_close_all_modals()
	if will_open:
		skill_tree_ui.open_panel()
	_sync_player_controls()


func _toggle_shop_bank() -> void:
	if not _match_started or not is_instance_valid(shop_bank_ui):
		return
	var will_open := not shop_bank_ui.visible
	_close_all_modals()
	if will_open:
		shop_bank_ui.open_panel()
	_sync_player_controls()


func _toggle_synergy() -> void:
	if not _match_started or not is_instance_valid(synergy_ui):
		return
	var will_open := not synergy_ui.visible
	_close_all_modals()
	if will_open:
		synergy_ui.open_panel()
	_sync_player_controls()


func _on_synergy_unlocked(_reason: String) -> void:
	if _match_started and not _is_any_modal_open() and is_instance_valid(synergy_ui):
		synergy_ui.open_panel()
		_sync_player_controls()


func _on_possession_started(miniboss: Miniboss) -> void:
	if is_instance_valid(camera_rig) and is_instance_valid(miniboss):
		camera_rig.target = miniboss


func _on_possession_ended() -> void:
	if is_instance_valid(camera_rig) and is_instance_valid(player):
		camera_rig.target = player


func _unhandled_input(event: InputEvent) -> void:
	if not _match_started or not (event is InputEventKey) or not event.pressed or event.echo:
		return

	match event.keycode:
		KEY_ESCAPE:
			if _is_any_modal_open():
				_close_all_modals()
		KEY_T:
			_toggle_skill_tree()
		KEY_B:
			_toggle_shop_bank()
		KEY_Y:
			_toggle_synergy()
		KEY_J:
			# Prueba: herir al primer aliado IA para comprobar estado HUIR / Reanimar.
			if not _spawned_allies.is_empty() and is_instance_valid(_spawned_allies[0]):
				var a := _spawned_allies[0]
				if a.is_alive():
					a.take_damage(a.health_component.max_health * 0.72, null)
		KEY_K:
			# Prueba: dañar al NPC para verificar Caballería y recargo de tienda.
			if is_instance_valid(npc) and npc.is_alive():
				npc.take_damage(75.0, null)
		KEY_L:
			# Prueba: limpiar oleada activa para verificar Aldeanos + Sinergias + Jefe Final.
			if is_instance_valid(game_manager):
				game_manager.debug_clear_active_wave()
		KEY_M:
			# Prueba Fase 6: si hay Jefe Final avanza de fase (50%/20%); si no, invoca un Miniboss.
			if is_instance_valid(game_manager):
				if is_instance_valid(game_manager.active_final_boss) and game_manager.active_final_boss.is_alive():
					game_manager.active_final_boss.force_advance_phase_for_debug()
				else:
					game_manager.debug_spawn_test_miniboss()
		KEY_P:
			# Prueba Fase 6: simula muerte del jugador para probar Posesión (Sed de Sangre) si hay Miniboss.
			if is_instance_valid(player) and player.is_alive():
				player.take_damage(9999.0, null)
		KEY_U:
			# Prueba: activar/desactivar daño de compañeros IA en tiempo real.
			if is_instance_valid(game_manager):
				game_manager.set_allies_deal_damage(not game_manager.allies_deal_damage)


func _on_gate_under_attack(gate: Gate) -> void:
	if is_instance_valid(game_manager):
		game_manager.notify_gate_attacked(gate)
	if is_instance_valid(game_hud):
		game_hud.refresh()


func _on_gate_destroyed(gate: Gate) -> void:
	if is_instance_valid(game_hud):
		game_hud.set_event_message("¡BRECHA! Puerta #%d destruida. Los enemigos bajan por el embudo." % gate.gate_id)
		game_hud.refresh()


func _on_gate_sealed(_gate: Gate) -> void:
	if is_instance_valid(game_hud):
		game_hud.refresh()
