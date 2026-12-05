class_name MinimapUI
extends Control

## Minimapa táctico del Castillo Dungeon (Fase 8):
## Dibuja la estructura del Castillo, sus corredores conectados, las 9 puertas esparcidas
## (iluminando en dorado las zonas conquistadas), la Arena Exterior del Jefe Final y todos los actores.

const WORLD_MIN_X := -29.0
const WORLD_MAX_X := 29.0
const WORLD_MIN_Z := -39.0
const WORLD_MAX_Z := 26.0

var _arena: CitadelArena = null
var _gm: GameManager = null
var _pulse_time: float = 0.0
var _gate_alert_timers: Dictionary = {} # gate_id -> float


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func bind(arena: CitadelArena, gm: GameManager) -> void:
	_arena = arena
	_gm = gm
	if is_instance_valid(_arena) and not _arena.arena_gate_under_attack.is_connected(_on_gate_under_attack):
		_arena.arena_gate_under_attack.connect(_on_gate_under_attack)


func _on_gate_under_attack(gate: Gate) -> void:
	_gate_alert_timers[gate.gate_id] = 1.4


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_pulse_time += delta
	for gid in _gate_alert_timers.keys():
		var rem := float(_gate_alert_timers[gid])
		if rem > 0.0:
			_gate_alert_timers[gid] = maxf(rem - delta, 0.0)
	queue_redraw()


func _world_to_map(pos: Vector3) -> Vector2:
	var pad := 9.0
	var w := maxf(size.x - pad * 2.0, 10.0)
	var h := maxf(size.y - pad * 2.0, 10.0)
	var nx := clampf((pos.x - WORLD_MIN_X) / (WORLD_MAX_X - WORLD_MIN_X), 0.0, 1.0)
	var nz := clampf((pos.z - WORLD_MIN_Z) / (WORLD_MAX_Z - WORLD_MIN_Z), 0.0, 1.0)
	return Vector2(pad + nx * w, pad + nz * h)


func _draw_world_box(min_x: float, min_z: float, max_x: float, max_z: float, col: Color, filled: bool = true) -> void:
	var p1 := _world_to_map(Vector3(min_x, 0.0, min_z))
	var p2 := _world_to_map(Vector3(max_x, 0.0, max_z))
	if filled:
		draw_rect(Rect2(p1, p2 - p1), col, true)
	else:
		draw_rect(Rect2(p1, p2 - p1), col, false, 1.3)


func _draw() -> void:
	# Fondo del radar táctico.
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.06, 0.1, 0.88), true)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.32, 0.42, 0.58, 0.9), false, 1.5)

	# 1. Arena Exterior del Jefe Final (Ciudad Zero — Norte).
	_draw_world_box(-27.0, -37.8, 27.0, -24.5, Color(0.18, 0.1, 0.28, 0.88), true)
	# 2. Fase 2 del Castillo (Patio Exterior Norte — 5 Puertas).
	var p1_done := is_instance_valid(_arena) and _arena.is_phase_1_sealed()
	_draw_world_box(-27.0, -16.5, 27.0, 3.5, Color(0.16, 0.15, 0.24, 0.9), true)
	# 3. Fase 1 del Castillo (Patio Interior Sur — 4 Puertas; se ilumina en dorado al sellarse).
	var p1_fill := Color(0.24, 0.22, 0.13, 0.9) if p1_done else Color(0.13, 0.17, 0.24, 0.9)
	_draw_world_box(-27.0, 3.5, 27.0, 24.0, p1_fill, true)
	# 4. Santuario del Núcleo (Sur).
	_draw_world_box(-9.5, 14.5, 9.5, 24.0, Color(0.14, 0.24, 0.36, 0.92), true)

	# Rampa de salida hacia el Jefe Final.
	var exit_col := Color(0.98, 0.82, 0.28, 0.85) if (is_instance_valid(_arena) and _arena.boss_exit_opened) else Color(0.55, 0.22, 0.78, 0.65)
	_draw_world_box(-7.0, -25.2, 7.0, -21.5, exit_col, true)

	# Contorno y las 2 líneas de murallas (Fase 1 z=+3.5 con 4 puertas, Fase 2 z=-16.5 con 5 puertas).
	_draw_world_box(-27.0, -37.8, 27.0, 24.0, Color(0.48, 0.56, 0.7, 0.85), false)
	var wall_col := Color(0.44, 0.52, 0.64, 0.9)
	draw_line(_world_to_map(Vector3(-27.0, 0, 3.5)), _world_to_map(Vector3(27.0, 0, 3.5)), wall_col, 2.0)
	draw_line(_world_to_map(Vector3(-27.0, 0, -16.5)), _world_to_map(Vector3(27.0, 0, -16.5)), wall_col, 2.0)

	var pulse := 0.5 + 0.5 * sin(_pulse_time * 8.0)

	# 9 Puertas en 2 Fases (4 Interior + 5 Exterior).
	if is_instance_valid(_arena):
		for gate in _arena.get_gates():
			if not is_instance_valid(gate) or not gate.is_inside_tree():
				continue
			var g_pos := _world_to_map(gate.global_position)
			var target_world: Vector3 = CitadelArena.GATE_PATH_TARGETS.get(gate.gate_id, Vector3(0.0, 0.0, 12.0)) as Vector3
			var lane_end := _world_to_map(target_world)
			var alerted := float(_gate_alert_timers.get(gate.gate_id, 0.0)) > 0.0

			var line_col := Color(0.32, 0.38, 0.48, 0.45)
			var gate_col := Color(0.75, 0.55, 0.32, 1.0)
			if gate.is_sealed:
				line_col = Color(0.95, 0.78, 0.22, 0.65)
				gate_col = Color(1.0, 0.85, 0.25, 1.0)
				draw_circle(g_pos, 7.0, Color(0.95, 0.78, 0.22, 0.16))
			elif not gate.is_intact():
				line_col = Color(1.0, 0.2, 0.2, 0.45 + pulse * 0.4)
				gate_col = Color(1.0, 0.18, 0.18, 0.4 + pulse * 0.6)
			elif alerted:
				line_col = Color(1.0, 0.5, 0.15, 0.75)
				gate_col = Color(1.0, 0.45, 0.12, 1.0)

			draw_line(g_pos, lane_end, line_col, 1.2)
			draw_rect(Rect2(g_pos - Vector2(5.0, 2.4), Vector2(10.0, 4.8)), gate_col, true)

	var tree := get_tree()
	if tree == null:
		return

	# Portal (arriba, Arena Exterior del Boss).
	for p in tree.get_nodes_in_group("portal"):
		if p is Node3D and p.is_inside_tree():
			var mp := _world_to_map((p as Node3D).global_position)
			draw_circle(mp, 5.5, Color(0.75, 0.25, 1.0, 0.9))
			draw_arc(mp, 8.0, 0.0, TAU, 18, Color(0.9, 0.5, 1.0, 0.65), 1.5)

	# Núcleo (abajo, Santuario).
	for c in tree.get_nodes_in_group("core"):
		if c is Node3D and c.is_inside_tree():
			var mc := _world_to_map((c as Node3D).global_position)
			var diamond := PackedVector2Array([
				mc + Vector2(0, -6.5),
				mc + Vector2(6.5, 0),
				mc + Vector2(0, 6.5),
				mc + Vector2(-6.5, 0),
			])
			draw_colored_polygon(diamond, Color(0.25, 0.85, 1.0, 0.95))

	# NPC / Caballería.
	for n in tree.get_nodes_in_group("npc"):
		if n is CitadelNPC and n.is_inside_tree():
			var mn := _world_to_map((n as Node3D).global_position)
			var ncol := Color(0.3, 0.95, 0.72) if (n as CitadelNPC).is_alive() else Color(0.95, 0.3, 0.25)
			draw_rect(Rect2(mn - Vector2(3.2, 3.2), Vector2(6.4, 6.4)), ncol, true)

	# Torretas y Lobos Mecánicos.
	for t in tree.get_nodes_in_group("turret"):
		if t is Node3D and t.is_inside_tree():
			draw_circle(_world_to_map((t as Node3D).global_position), 2.5, Color(1.0, 0.62, 0.18))
	for w in tree.get_nodes_in_group("mech_wolf"):
		if w is Node3D and w.is_inside_tree():
			draw_circle(_world_to_map((w as Node3D).global_position), 2.3, Color(1.0, 0.42, 0.14))

	# Aldeanos.
	for v in tree.get_nodes_in_group("villager"):
		if v is Node3D and v.is_inside_tree():
			draw_circle(_world_to_map((v as Node3D).global_position), 2.8, Color(0.75, 1.0, 0.35))

	# Enemigos, Minibosses, Copias Espejo y Jefe Final.
	for e in tree.get_nodes_in_group("enemy"):
		if not (e is Node3D) or not e.is_inside_tree():
			continue
		var me := _world_to_map((e as Node3D).global_position)
		if e is FinalBoss:
			draw_circle(me, 6.0 + pulse * 1.5, Color(0.95, 0.18, 0.55, 0.95))
			draw_arc(me, 9.0, 0.0, TAU, 18, Color(1.0, 0.85, 0.3, 0.9), 1.6)
		elif e is Miniboss:
			draw_circle(me, 4.2, Color(0.95, 0.2, 0.35))
			draw_arc(me, 5.8, 0.0, TAU, 14, Color(1.0, 0.8, 0.22), 1.2)
		elif e is MirrorClone:
			var mcol := Color(1.0, 0.15, 0.25) if (e as MirrorClone).is_overloaded else Color(0.65, 0.85, 1.0)
			draw_circle(me, 3.2, mcol)
		else:
			draw_circle(me, 2.3, Color(0.95, 0.28, 0.28))

	# Compañeros IA.
	for a in tree.get_nodes_in_group("ally"):
		if a is AllyAI and a.is_inside_tree() and (a as AllyAI).is_alive():
			draw_circle(_world_to_map((a as Node3D).global_position), 3.1, Color(0.32, 0.95, 0.52))

	# Jugador.
	for pl in tree.get_nodes_in_group("player"):
		if pl is Player and pl.is_inside_tree() and (pl as Player).is_alive():
			var mp := _world_to_map((pl as Node3D).global_position)
			draw_circle(mp, 4.0, Color(1.0, 1.0, 1.0))
			draw_arc(mp, 5.8, 0.0, TAU, 16, Color(0.28, 0.88, 1.0), 1.5)
