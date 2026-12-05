class_name GameHUD
extends CanvasLayer

## HUD principal Fase 5: Vida del Núcleo, Oro, Nivel/XP compartida, Recurso, ranuras QWER y accesos a UIs.

signal open_skill_tree_requested()
signal open_shop_bank_requested()
signal open_synergy_requested()

@onready var core_hp_bar: ProgressBar = $TopBar/HBox/CoreBox/CoreHpBar
@onready var core_hp_label: Label = $TopBar/HBox/CoreBox/CoreHpLabel
@onready var wave_label: Label = $TopBar/HBox/WaveLabel
@onready var econ_label: Label = $TopBar/HBox/EconBox/EconLabel
@onready var xp_bar: ProgressBar = $TopBar/HBox/EconBox/XpBar
@onready var npc_label: Label = $TopBar/HBox/NpcLabel

@onready var event_label: Label = $EventBanner/EventLabel
@onready var boss_bar_panel: PanelContainer = $BossBarPanel
@onready var boss_label: Label = $BossBarPanel/VBox/BossLabel
@onready var boss_hp_bar: ProgressBar = $BossBarPanel/VBox/BossHpBar
@onready var possession_panel: PanelContainer = $PossessionPanel
@onready var possession_label: Label = $PossessionPanel/PossessionLabel
@onready var minimap_ui: MinimapUI = $TacticalLeftPanel/Margin/VBox/MinimapUI
@onready var telemetry_label: Label = $TacticalLeftPanel/Margin/VBox/TelemetryLabel
@onready var allies_label: Label = $RightPanel/Margin/VBox/AlliesLabel
@onready var builds_label: Label = $RightPanel/Margin/VBox/BuildsLabel

@onready var player_title_label: Label = $BottomBar/Margin/VBox/TopRow/PlayerTitleLabel
@onready var player_hp_bar: ProgressBar = $BottomBar/Margin/VBox/TopRow/PlayerHpBar
@onready var player_res_bar: ProgressBar = $BottomBar/Margin/VBox/TopRow/PlayerResBar
@onready var slot_q_label: Label = $BottomBar/Margin/VBox/AbilitiesRow/SlotQ
@onready var slot_w_label: Label = $BottomBar/Margin/VBox/AbilitiesRow/SlotW
@onready var slot_e_label: Label = $BottomBar/Margin/VBox/AbilitiesRow/SlotE
@onready var slot_r_label: Label = $BottomBar/Margin/VBox/AbilitiesRow/SlotR

@onready var btn_skill_tree: Button = $BottomBar/Margin/VBox/ButtonsRow/BtnSkillTree
@onready var btn_shop_bank: Button = $BottomBar/Margin/VBox/ButtonsRow/BtnShopBank
@onready var btn_synergy: Button = $BottomBar/Margin/VBox/ButtonsRow/BtnSynergy

var _gm: GameManager = null
var _player: Player = null
var _core: Core = null
var _arena: CitadelArena = null
var _telemetry_tick: float = 0.0


func _ready() -> void:
	btn_skill_tree.pressed.connect(func() -> void: open_skill_tree_requested.emit())
	btn_shop_bank.pressed.connect(func() -> void: open_shop_bank_requested.emit())
	btn_synergy.pressed.connect(func() -> void: open_synergy_requested.emit())


func _process(delta: float) -> void:
	if not visible:
		return
	_telemetry_tick += delta
	if _telemetry_tick >= 0.25:
		_telemetry_tick = 0.0
		_refresh_wave_clock()
		_refresh_telemetry()


func bind(gm: GameManager, player: Player, core: Core, arena: CitadelArena = null) -> void:
	_gm = gm
	_player = player
	_core = core
	_arena = arena

	if is_instance_valid(minimap_ui):
		minimap_ui.bind(_arena, _gm)

	if is_instance_valid(_gm):
		_gm.state_updated.connect(refresh)
		_gm.status_message.connect(set_event_message)
		_gm.final_boss_spawned.connect(_on_final_boss_spawned)
		_gm.possession_updated.connect(_on_possession_updated)
		_gm.possession_ended.connect(func() -> void: refresh())
	if is_instance_valid(_player):
		_player.abilities_updated.connect(refresh)
		_player.health_component.health_changed.connect(func(_c: float, _m: float) -> void: refresh())
		_player.resource_component.resource_changed.connect(func(_c: float, _m: float, _t: int) -> void: refresh())
	if is_instance_valid(_core):
		_core.core_damaged.connect(func(_c: float, _m: float) -> void: refresh())
		_core.core_destroyed.connect(refresh)

	refresh()


func _on_final_boss_spawned(boss: FinalBoss) -> void:
	if is_instance_valid(boss):
		boss.boss_health_changed.connect(func(_c: float, _m: float, _d: int) -> void: refresh())
		boss.boss_phase_changed.connect(func(_p: FinalBoss.BossPhase, _t: String) -> void: refresh())
	refresh()


func _on_possession_updated(dmg: float, threshold: float, bloodlust_rem: float) -> void:
	if is_instance_valid(possession_panel) and is_instance_valid(possession_label):
		possession_panel.visible = true
		possession_label.text = "¡POSESIÓN (SED DE SANGRE)! WASD + Clic Izq | Umbral Daño: %d / %d | Sed: %.1fs" % [
			int(dmg),
			int(threshold),
			bloodlust_rem
		]


func set_event_message(text: String) -> void:
	if is_instance_valid(event_label):
		event_label.text = text


func refresh() -> void:
	if not is_node_ready():
		return

	if is_instance_valid(_core):
		var c_hp := _core.health_component.current_health
		var c_max := _core.health_component.max_health
		core_hp_bar.max_value = c_max
		core_hp_bar.value = c_hp
		core_hp_label.text = "Núcleo: %d / %d" % [ceili(c_hp), ceili(c_max)]

	if is_instance_valid(_gm):
		if is_instance_valid(boss_bar_panel):
			var boss := _gm.active_final_boss
			if is_instance_valid(boss) and boss.is_alive():
				boss_bar_panel.visible = true
				boss_hp_bar.max_value = boss.health_component.max_health
				boss_hp_bar.value = boss.health_component.current_health
				var d_str := " | Debuff Espejo x%d (+%d%%)" % [boss.mirror_debuff_stacks, boss.mirror_debuff_stacks * 25] if boss.mirror_debuff_stacks > 0 else ""
				boss_label.text = "EL SER DE LA CIUDAD ZERO — %s | %d / %d%s" % [
					boss.get_phase_title(),
					ceili(boss.health_component.current_health),
					ceili(boss.health_component.max_health),
					d_str
				]
			else:
				boss_bar_panel.visible = false

		if is_instance_valid(possession_panel):
			possession_panel.visible = _gm.player_is_possessed

		_refresh_wave_clock()

		econ_label.text = "Oro: %d | Nivel %d (XP %d/%d)" % [
			_gm.player_gold,
			_gm.squad_level,
			_gm.shared_xp,
			_gm.xp_to_next_level
		]
		xp_bar.max_value = _gm.xp_to_next_level
		xp_bar.value = _gm.shared_xp

		if _gm.cavalry_active:
			npc_label.text = "Caballería (-%d%%)" % roundi(_gm.cavalry_stat_decay * 100.0)
			npc_label.modulate = Color(1.0, 0.45, 0.25)
		else:
			npc_label.text = "NPC: Vivo"
			npc_label.modulate = Color(0.55, 1.0, 0.8)

		# Aliados IA + Oro individual.
		var ally_lines: PackedStringArray = ["COMPAÑEROS IA:"]
		for ally in _gm.get_allies():
			if is_instance_valid(ally):
				ally_lines.append("• %s [%s] HP %d/%d | %d Oro" % [
					ally.get_class_display_name(),
					ally.get_state_name(),
					ceili(ally.health_component.current_health),
					ceili(ally.health_component.max_health),
					_gm.get_ally_gold(ally)
				])
		allies_label.text = "\n".join(ally_lines)

		var syn_names: PackedStringArray = []
		for s in _gm.saved_synergies:
			syn_names.append("%s (%s)" % [s["ally_name"], s["title"]])
		var syn_str := ", ".join(syn_names) if not syn_names.is_empty() else "Ninguna"
		var items_str := ", ".join(_gm.saved_items) if not _gm.saved_items.is_empty() else "Ninguno"
		var rean_str := "LISTA" if _gm.can_use_reanimar() else "USADA"
		builds_label.text = "SINERGIAS (%d/%d): %s\nÍTEMS (%d): %s\nResurrección (oleada): %s" % [
			_gm.saved_synergies.size(),
			_gm.max_synergies_per_run,
			syn_str,
			_gm.saved_items.size(),
			items_str,
			rean_str
		]

		var pts_hint := " (+%d Pts)" % _gm.stat_points if _gm.stat_points > 0 else ""
		btn_skill_tree.text = "[T] Árbol / Stats%s" % pts_hint if not _gm.selected_subclass_id.is_empty() else "[T] ELEGIR SUBCLASE (!)%s" % pts_hint
		btn_synergy.text = "[Y] SINERGIA PENDIENTE (%d)!" % _gm.pending_synergy_choices if _gm.pending_synergy_choices > 0 else "[Y] Sinergias (%d/%d)" % [_gm.saved_synergies.size(), _gm.max_synergies_per_run]

	if is_instance_valid(_player):
		player_title_label.text = "%s | %s" % [_player.get_class_display_name(), _player.get_equipped_weapon_name()]
		player_hp_bar.max_value = _player.health_component.max_health
		player_hp_bar.value = _player.health_component.current_health

		var rc := _player.resource_component
		player_res_bar.max_value = rc.max_resource
		player_res_bar.value = rc.current_resource if rc.is_configured() else 0.0
		if rc.resource_type == ResourceComponent.ResourceType.MANA:
			player_res_bar.modulate = Color(0.35, 0.72, 1.0)
		elif rc.resource_type == ResourceComponent.ResourceType.FURY:
			player_res_bar.modulate = Color(1.0, 0.35, 0.2)
		else:
			player_res_bar.modulate = Color(0.65, 0.65, 0.7)

		slot_q_label.text = _player.get_slot_status_text("q", "Q")
		var w_txt := _player.get_slot_status_text("w", "2")
		slot_w_label.visible = not w_txt.is_empty()
		slot_w_label.text = w_txt
		slot_e_label.text = _player.get_slot_status_text("e", "E")
		slot_r_label.text = _player.get_slot_status_text("r", "R")

	_refresh_telemetry()


func _refresh_wave_clock() -> void:
	if not is_instance_valid(wave_label) or not is_instance_valid(_gm):
		return
	var phase_text := ""
	var rem_secs := ceili(_gm.get_phase_timer_remaining())
	var mins := floori(float(rem_secs) / 60.0)
	var secs := rem_secs % 60
	match _gm.current_phase:
		GameManager.GamePhase.PREP:
			phase_text = "Descanso (%02d:%02d)" % [mins, secs]
		GameManager.GamePhase.WAVE_ACTIVE:
			phase_text = "Oleada %d/%d [%02d:%02d]" % [_gm.current_wave, _gm.total_waves_before_boss, mins, secs]
		GameManager.GamePhase.SEALING_INTERMISSION:
			phase_text = "Aldeanos sellando..."
		GameManager.GamePhase.FINAL_BOSS:
			phase_text = "JEFE FINAL (SAL DEL CASTILLO)"
		GameManager.GamePhase.VICTORY:
			phase_text = "VICTORIA"
		GameManager.GamePhase.DEFEAT:
			phase_text = "DERROTA"

	wave_label.text = "%s | Enemigos: %d | Puertas: %d/%d" % [
		phase_text,
		_gm.get_enemies_remaining_total(),
		_gm.get_sealed_gate_count(),
		_gm.get_total_gate_count()
	]


func _refresh_telemetry() -> void:
	if not is_instance_valid(telemetry_label) or not is_instance_valid(_gm):
		return

	var rem_s := ceili(_gm.get_phase_timer_remaining())
	var mins := floori(float(rem_s) / 60.0)
	var secs := rem_s % 60
	var gate_line := "Puertas: %d/%d selladas" % [_gm.get_sealed_gate_count(), _gm.get_total_gate_count()]
	if is_instance_valid(_arena):
		var c := _arena.get_gate_telemetry_counts()
		gate_line = "Puertas: %d Intactas | %d Selladas | %d Brechas" % [c["intact"], c["sealed"], c["breached"]]

	var alert_line := ""
	if _gm.last_attacked_gate_id > 0:
		alert_line = "\nAlerta: Puerta #%d bajo ataque" % _gm.last_attacked_gate_id

	var ia_dmg_txt := "ON" if _gm.allies_deal_damage else "OFF [U]"
	var res_pct := _player.get_resistance_percent() if is_instance_valid(_player) else 0
	telemetry_label.text = "%s\nReloj: %02d:%02d | Bajas: %d | Daño IA: %s\nTus Stats: Pts Árbol %d [T] | Res: %d%%\nHorda (O.%d): %s\n%s\nCierre: %s\nSig.: %s%s" % [
		_gm.get_map_phase_text(),
		mins,
		secs,
		_gm.total_kills,
		ia_dmg_txt,
		_gm.stat_points,
		res_pct,
		maxi(_gm.current_wave, 1),
		_gm.get_enemy_scaling_summary(),
		gate_line,
		_gm.get_next_pair_text(),
		_gm.get_next_wave_forecast_text(),
		alert_line
	]
