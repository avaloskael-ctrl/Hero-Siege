class_name ClassAbilityExecutor
extends RefCounted

## Ejecutor completo de habilidades de las 10 Subclases Oficiales (Fase 8):
## - Ingeniero (Maná: Torreta, Ingeniería 1er Nivel, Sobre Carga, ¡Protones! | Furia: Ingenio Salvaje, Implosión, Neutrones)
## - Tanque (Maná: ¡Detrás de mí!, Grito de Guerra, Soberbia | Furia: Hora de morir, Rugido, Titán)
## - Mago (Maná: Descarga, Pilar de Maná, Adakadabra | Furia: Devorar/Gusanos, Furia Arcana, Inestabilidad)
## - Guardián (Maná: Proteger, Muralla, Resurrección/Mejora Exp. | Furia: Sin Piedad, Infierno, Resurrección/Última Esp.)
## - Carry (Maná: Extinción, Ultra Mejora, Exterminio | Furia: Gloria, Instinto, Danza de Espadas)

const MAX_TURRETS_PER_ENGINEER := 2
const MAX_WOLVES_PER_ENGINEER := 4
const TANK_TAUNT_RADIUS := 9.0
const TANK_TAUNT_DURATION := 4.0
const MAGE_NOVA_RADIUS := 6.5
const MAGE_NOVA_DAMAGE := 45.0
const SUPPORT_HEAL_RADIUS := 10.5
const SUPPORT_HEAL_AMOUNT := 45.0


static func cast_q(
	caster: Node3D,
	hero_class: CharacterClassData.HeroClass,
	aim_direction: Vector3,
	preferred_spawn_point: Vector3,
	projectile_scene: PackedScene,
	turret_scene: PackedScene,
	active_turrets: Array[EngineerTurret],
	stat_multiplier: float = 1.0
) -> bool:
	## Habilidad base [Q] antes de elegir Subclase (y para Aliados IA).
	match hero_class:
		CharacterClassData.HeroClass.TANK:
			return _cast_tank_taunt(caster, TANK_TAUNT_RADIUS, TANK_TAUNT_DURATION, 0.0, 0.0)
		CharacterClassData.HeroClass.ENGINEER:
			return _cast_engineer_turret(caster, aim_direction, preferred_spawn_point, turret_scene, active_turrets, stat_multiplier)
		CharacterClassData.HeroClass.MAGE:
			return _cast_aoe_damage(caster, MAGE_NOVA_RADIUS, MAGE_NOVA_DAMAGE * stat_multiplier, Color(0.32, 0.72, 1.0, 0.85), 0.0)
		CharacterClassData.HeroClass.CARRY:
			return _cast_projectile_fan(caster, aim_direction, projectile_scene, 34.0 * stat_multiplier, [-0.22, 0.0, 0.22])
		CharacterClassData.HeroClass.SUPPORT:
			return _cast_guardian_protect(caster, 9.0, 48.0)
	return false


static func cast_ability_by_id(
	ability_id: String,
	caster: Node3D,
	aim_direction: Vector3,
	preferred_spawn_point: Vector3,
	projectile_scene: PackedScene,
	turret_scene: PackedScene,
	active_turrets: Array[EngineerTurret],
	stat_multiplier: float = 1.0,
	mech_wolf_scene: PackedScene = null,
	active_wolves: Array[MechWolf] = []
) -> bool:
	match ability_id:
		# =========================================================
		# INGENIERO (MANÁ)
		# =========================================================
		"eng_mana_turret":
			return _cast_engineer_turret(caster, aim_direction, preferred_spawn_point, turret_scene, active_turrets, stat_multiplier)

		"eng_mana_q": # Ingeniería de primer nivel: Buff defensa, velocidad y ataque a todos los aliados incluyéndote.
			for hero in _get_alive_squad(caster):
				if hero.has_method("apply_temporary_buff"):
					hero.apply_temporary_buff(1.22, 1.22, 7.0)
				if hero.has_method("apply_resistance_buff"):
					hero.apply_resistance_buff(0.75, 7.0)
			_spawn_ring_vfx(caster, 11.0, Color(0.35, 0.88, 1.0, 0.9))
			_notify_status("Ingeniería de primer nivel: +22% Ataque/Vel. y +25% Defensa para todo el escuadrón (7s).")
			return true

		"eng_mana_e": # Sobre Carga: Aumenta daño, defensa y velocidad de ataque de las torretas.
			var count := 0
			for node in caster.get_tree().get_nodes_in_group("turret"):
				var t := node as EngineerTurret
				if t != null and t.is_alive():
					t.apply_overcharge(8.0)
					_spawn_ring_vfx(t, 3.2, Color(1.0, 0.65, 0.16, 0.9))
					count += 1
			if count == 0:
				# Si aún no había torretas, desplegar una sobrecargada para que la tecla siempre responda bien.
				if _cast_engineer_turret(caster, aim_direction, preferred_spawn_point, turret_scene, active_turrets, stat_multiplier):
					for t in active_turrets:
						if is_instance_valid(t) and t.is_alive():
							t.apply_overcharge(8.0)
					_notify_status("Sobre Carga: Torreta desplegada y sobrecargada (+45% daño/vel. ataque y defensa, 8s).")
					return true
				return false
			_notify_status("Sobre Carga: %d torreta(s) potenciadas (+45%% daño, +45%% vel. ataque, +40%% defensa, 8s)." % count)
			return true

		"eng_mana_r": # ¡Protones!: Electrifica torretas (daño eléctrico rebotante) y estructuras (daño/seg y duran más).
			var t_count := 0
			for node in caster.get_tree().get_nodes_in_group("turret"):
				var t := node as EngineerTurret
				if t != null and t.is_alive():
					t.apply_protons(10.0)
					_spawn_ring_vfx(t, 4.2, Color(0.28, 0.92, 1.0, 0.95))
					t_count += 1
			var g_count := 0
			for node in caster.get_tree().get_nodes_in_group("gate"):
				var g := node as Gate
				if g != null and g.is_blocking():
					g.apply_proton_charge(10.0, 22.0 * stat_multiplier, 80.0, caster)
					g_count += 1
			_spawn_ring_vfx(caster, 12.0, Color(0.25, 0.9, 1.0, 0.95))
			_notify_status("¡PROTONES! %d torretas con rayos rebotantes y %d estructuras electrificadas (10s)." % [t_count, g_count])
			return true

		# =========================================================
		# INGENIERO (FURIA)
		# =========================================================
		"eng_fury_q": # Ingenio Salvaje: Fabrica 2 Lobos Mecánicos que atacan a tu mismo objetivo (+2 Furia/golpe).
			return _cast_mech_wolves(caster, aim_direction, mech_wolf_scene, active_wolves, stat_multiplier)

		"eng_fury_e": # Implosión: Detona tus Lobos Mecánicos (gran daño en área + quemadura).
			var valid_wolves := _prune_wolves(active_wolves)
			if valid_wolves.is_empty():
				_notify_status("Implosión: no tienes Lobos Mecánicos activos (usa [Q] Ingenio Salvaje primero).")
				return false
			var detonated := 0
			for wolf in valid_wolves:
				wolf.implode(caster)
				detonated += 1
			active_wolves.clear()
			_notify_status("¡IMPLOSIÓN! %d Lobo(s) Mecánico(s) detonados con quemadura en área." % detonated)
			return true

		"eng_fury_r": # Neutrones: Buffea lobos (+vel. ataque y daño) y potencia rango y daño de Implosión.
			var valid_wolves := _prune_wolves(active_wolves)
			if valid_wolves.is_empty():
				# Si no había lobos vivos, fabrica 2 y los potencia inmediatamente con Neutrones.
				_cast_mech_wolves(caster, aim_direction, mech_wolf_scene, active_wolves, stat_multiplier)
				valid_wolves = _prune_wolves(active_wolves)
			for wolf in valid_wolves:
				wolf.apply_neutron_buff(8.0)
				_spawn_ring_vfx(wolf, 3.2, Color(1.0, 0.35, 0.12, 0.92))
			_spawn_ring_vfx(caster, 6.5, Color(1.0, 0.42, 0.14, 0.85))
			_notify_status("¡NEUTRONES! %d Lobos potenciados (+vel. ataque, +daño y súper Implosión, 8s)." % valid_wolves.size())
			return true

		# =========================================================
		# TANQUE (MANÁ)
		# =========================================================
		"tank_mana_q": # ¡Detrás de mí!: Dash hacia cursor + escuda aliados cercanos y a sí mismo (2x si quedan detrás).
			var target_pt := _resolve_dash_target(caster, aim_direction, preferred_spawn_point, 7.5)
			var facing := (target_pt - caster.global_position)
			facing.y = 0.0
			var forward_dir := facing.normalized() if facing.length_squared() > 0.01 else aim_direction.normalized()
			var on_arrive := func() -> void:
				if not is_instance_valid(caster):
					return
				var base_shield := 55.0 * stat_multiplier
				var c_hc := caster.get_node_or_null("HealthComponent") as HealthComponent
				if c_hc != null:
					c_hc.add_shield(base_shield, 5.5, false)
				var doubled := 0
				for hero in _get_alive_squad(caster):
					if hero == caster:
						continue
					var dist := _flat_distance(caster.global_position, hero.global_position)
					if dist <= 7.5:
						var to_ally := (hero.global_position - caster.global_position)
						to_ally.y = 0.0
						var is_behind := to_ally.length_squared() > 0.01 and to_ally.normalized().dot(forward_dir) <= -0.25
						var shield_val := base_shield * (2.0 if is_behind else 1.0)
						if is_behind:
							doubled += 1
						var h_hc := hero.get_node_or_null("HealthComponent") as HealthComponent
						if h_hc != null:
							h_hc.add_shield(shield_val, 5.5, false)
				_spawn_ring_vfx(caster, 7.5, Color(0.32, 0.78, 1.0, 0.92))
				_notify_status("¡DETRÁS DE MÍ! Escudo aplicado (%d aliado(s) protegidos detrás con DOBLE escudo)." % doubled)
			if caster.has_method("dash_to"):
				caster.dash_to(target_pt, 7.5, on_arrive)
			else:
				on_arrive.call()
			return true

		"tank_mana_e": # Grito de Guerra: Provoca enemigos 3s + resistencias + regeneración de vida.
			_cast_tank_taunt(caster, 9.5, 3.0, 0.0, 0.0)
			if caster.has_method("apply_resistance_buff"):
				caster.apply_resistance_buff(0.65, 4.5)
			if caster.has_method("apply_regen_buff"):
				caster.apply_regen_buff(18.0, 4.5)
			_notify_status("Grito de Guerra: enemigos provocados 3s + resistencias (-35% daño) y regeneración.")
			return true

		"tank_mana_r": # Soberbia: Armadura brilla, quema enemigos en radio cercano y cura aliados 20 HP/s.
			if caster.has_method("activate_soberbia"):
				caster.activate_soberbia(6.0, stat_multiplier)
			_spawn_ring_vfx(caster, 7.5, Color(1.0, 0.88, 0.25, 0.95))
			_notify_status("¡SOBERBIA! Armadura radiante: quemadura cercana y +20 HP/s a aliados (6s).")
			return true

		# =========================================================
		# TANQUE (FURIA)
		# =========================================================
		"tank_fury_q": # Hora de morir: En llamas quemando/seg, luego explota alejando enemigos.
			if caster.has_method("activate_hora_de_morir"):
				caster.activate_hora_de_morir(3.5, stat_multiplier)
			_spawn_ring_vfx(caster, 5.5, Color(1.0, 0.35, 0.1, 0.9))
			_notify_status("¡HORA DE MORIR! En llamas (3.5s) antes de explotar en onda expansiva.")
			return true

		"tank_fury_e": # Rugido: Onda expansiva que provoca enemigos y aumenta daño recibido por 3s.
			_cast_tank_taunt(caster, 9.5, 3.5, 0.35, 3.0)
			_cast_aoe_damage(caster, 9.5, 28.0 * stat_multiplier, Color(1.0, 0.42, 0.14, 0.9), 0.0)
			_notify_status("¡RUGIDO! Enemigos provocados y vulnerables (+35% daño recibido por 3s).")
			return true

		"tank_fury_r": # Titán: Aumenta tamaño, resistencias, gana vida y doble furia por 3s.
			if caster.has_method("apply_scale_buff"):
				caster.apply_scale_buff(1.45, 7.0)
			if caster.has_method("apply_resistance_buff"):
				caster.apply_resistance_buff(0.6, 7.0)
			var t_hc := caster.get_node_or_null("HealthComponent") as HealthComponent
			if t_hc != null:
				t_hc.heal(80.0)
				t_hc.add_shield(80.0, 7.0, false)
			var t_rc := caster.get_node_or_null("ResourceComponent") as ResourceComponent
			if t_rc != null:
				t_rc.boost_fury_gain(2.0, 3.0)
			_spawn_ring_vfx(caster, 6.0, Color(1.0, 0.28, 0.12, 0.95))
			_notify_status("¡TITÁN! Tamaño y resistencias aumentados, +80 vida y DOBLE Furia por 3s.")
			return true

		# =========================================================
		# MAGO (MANÁ)
		# =========================================================
		"mage_mana_q": # Descarga: Rayo potente que atraviesa enemigos y rebota entre objetivos.
			var ok := _cast_lightning_bolts(caster, aim_direction, projectile_scene, 52.0 * stat_multiplier, [0.0], 2)
			if ok:
				_spawn_ring_vfx(caster, 3.2, Color(0.32, 0.88, 1.0, 0.85))
			return ok

		"mage_mana_e": # Pilar de Maná: Tras 2s sobrecarga alcance básico, regen maná y quema cercanos 2s.
			if caster.has_method("activate_pilar_de_mana"):
				caster.activate_pilar_de_mana(2.0, 6.0, stat_multiplier)
			_spawn_ring_vfx(caster, 4.5, Color(0.28, 0.72, 1.0, 0.92))
			_notify_status("Pilar de Maná canalizando (2s)... preparándose para sobrecarga.")
			return true

		"mage_mana_r": # Adakadabra: Replicas Descarga con 3 rayos simultáneos.
			var ok := _cast_lightning_bolts(caster, aim_direction, projectile_scene, 56.0 * stat_multiplier, [-0.22, 0.0, 0.22], 2)
			if ok:
				_spawn_ring_vfx(caster, 5.5, Color(0.5, 0.92, 1.0, 0.95))
				_notify_status("¡ADAKADABRA! Triple Descarga perforante y rebotante lanzada.")
			return ok

		# =========================================================
		# MAGO (FURIA)
		# =========================================================
		"mage_fury_q": # Devorar (normal: púas que empalan y aturden; en Éxtasis: gusanos del suelo que curan).
			var in_ecstasy: bool = caster.has_method("is_ecstasy_active") and caster.is_ecstasy_active()
			if in_ecstasy:
				if caster.has_method("trigger_ecstasy_worms"):
					caster.trigger_ecstasy_worms(stat_multiplier)
				_notify_status("¡DEVORAR (ÉXTASIS)! Gusanos subterráneos emergen golpeando y curándote.")
				return true
			else:
				return _cast_devorar_spikes(caster, 6.8, 56.0 * stat_multiplier)

		"mage_fury_e": # Furia Arcana: Entra en Éxtasis (8s), transforma Devorar en gusanos curativos.
			if caster.has_method("activate_ecstasy"):
				caster.activate_ecstasy(8.0)
			_spawn_ring_vfx(caster, 6.0, Color(0.95, 0.14, 0.35, 0.95))
			_notify_status("¡FURIA ARCANA (ÉXTASIS)! 'Devorar' ahora invoca gusanos del piso que golpean y curan (8s).")
			return true

		"mage_fury_r": # Inestabilidad: Solo con 100 Furia; tras 2s carga furia pasivamente x2 + extra en skills/golpes.
			if caster.has_method("activate_inestabilidad"):
				caster.activate_inestabilidad(2.0, 8.0)
			_spawn_ring_vfx(caster, 7.0, Color(0.85, 0.12, 0.65, 0.95))
			_notify_status("¡INESTABILIDAD! En 2s comienza la sobrecarga pasiva de Furia (8s).")
			return true

		# =========================================================
		# GUARDIÁN (MANÁ) — Ex-Soporte
		# =========================================================
		"guard_mana_q": # Proteger a los débiles: Onda expansiva que aleja enemigos y cura aliados.
			return _cast_guardian_protect(caster, 9.5, 55.0)

		"guard_mana_e": # Muralla: Resistencias extras y repeler enemigos cada 1s para aliados (6s).
			for hero in _get_alive_squad(caster):
				if hero.has_method("apply_resistance_buff"):
					hero.apply_resistance_buff(0.7, 6.0)
				if hero.has_method("apply_repel_aura"):
					hero.apply_repel_aura(6.0)
			_spawn_ring_vfx(caster, 10.5, Color(0.32, 0.95, 0.72, 0.9))
			_notify_status("¡MURALLA! Aliados con +30% resistencia y repulsión de enemigos cada 1s (6s).")
			return true

		"guard_mana_r": # Resurrección (1/oleada) o Mejora Experimental si no está disponible.
			if GameManager.instance != null and GameManager.instance.can_use_reanimar() and GameManager.instance.has_reanimar_target():
				return cast_support_reanimar(caster)
			# Intercambio automático → Mejora Experimental: aumenta tamaño + onda de choque que empuja y daña.
			if caster.has_method("apply_scale_buff"):
				caster.apply_scale_buff(1.38, 6.0)
			_cast_shockwave_knockback(caster, 9.0, 58.0 * stat_multiplier, 17.0, 0.34, Color(0.38, 0.95, 0.82, 0.95))
			_notify_status("¡MEJORA EXPERIMENTAL! Tamaño aumentado + onda de choque repulsiva.")
			return true

		# =========================================================
		# GUARDIÁN (FURIA) — Ex-Soporte
		# =========================================================
		"guard_fury_q": # Sin Piedad: Salto al cursor, escudo no acumulable al saltar y al caer + onda derriba enemigos.
			var target_pt := _resolve_dash_target(caster, aim_direction, preferred_spawn_point, 8.5)
			var shield_amt := 52.0 * stat_multiplier
			# Escudo al saltar (no acumulable: stackable = false).
			_shield_nearby_allies(caster, 6.5, shield_amt, 5.5)
			_spawn_ring_vfx(caster, 5.5, Color(1.0, 0.55, 0.22, 0.85))
			var on_land := func() -> void:
				if not is_instance_valid(caster):
					return
				_shield_nearby_allies(caster, 6.5, shield_amt, 5.5)
				_cast_shockwave_knockback(caster, 7.0, 48.0 * stat_multiplier, 14.0, 0.3, Color(1.0, 0.32, 0.14, 0.95), 1.4)
				_notify_status("¡SIN PIEDAD! Impacto derribador y escudos repartidos al saltar y caer.")
			if caster.has_method("dash_to"):
				caster.dash_to(target_pt, 8.5, on_land)
			else:
				on_land.call()
			return true

		"guard_fury_e": # Infierno: Aura compartida con aliados cercanos -> daño quemadura melee y ataques queman.
			for hero in _get_alive_squad(caster):
				if _flat_distance(caster.global_position, hero.global_position) <= 11.0:
					if hero.has_method("apply_burn_aura_buff"):
						hero.apply_burn_aura_buff(16.0 * stat_multiplier, 6.5)
			_spawn_ring_vfx(caster, 11.0, Color(1.0, 0.28, 0.08, 0.92))
			_notify_status("¡INFIERNO! Aura de quemadura compartida con aliados cercanos (6.5s).")
			return true

		"guard_fury_r": # Resurrección (1/oleada) o Última Esperanza si no está disponible.
			if GameManager.instance != null and GameManager.instance.can_use_reanimar() and GameManager.instance.has_reanimar_target():
				return cast_support_reanimar(caster)
			# Intercambio automático → Última Esperanza: robo de vida grupal + no pueden morir los primeros 2s.
			for hero in _get_alive_squad(caster):
				if _flat_distance(caster.global_position, hero.global_position) <= 13.0:
					if hero.has_method("apply_lifesteal_buff"):
						hero.apply_lifesteal_buff(0.35, 6.0)
					var hc := hero.get_node_or_null("HealthComponent") as HealthComponent
					if hc != null:
						hc.set_undying(2.0)
			_spawn_ring_vfx(caster, 13.0, Color(1.0, 0.85, 0.25, 0.98))
			_notify_status("¡ÚLTIMA ESPERANZA! Todo el escuadrón gana +35% Robo de Vida (6s) e INMORTALIDAD (2s).")
			return true

		# =========================================================
		# CARRY (MANÁ — LARGO ALCANCE)
		# =========================================================
		"carry_mana_q": # Extinción: Impulso hacia dirección + robo de vida + velocidad de ataque.
			var target_pt := _resolve_dash_target(caster, aim_direction, preferred_spawn_point, 7.0)
			if caster.has_method("apply_lifesteal_buff"):
				caster.apply_lifesteal_buff(0.30, 5.0)
			if caster.has_method("apply_attack_speed_buff"):
				caster.apply_attack_speed_buff(1.45, 5.0)
			if caster.has_method("dash_to"):
				caster.dash_to(target_pt, 7.0)
			_spawn_ring_vfx(caster, 3.8, Color(0.95, 0.35, 0.78, 0.9))
			_notify_status("¡EXTINCIÓN! Impulso + 30% Robo de Vida y +45% Velocidad de Ataque (5s).")
			return true

		"carry_mana_e": # Ultra Mejora: Mejora ataque básico según el arma equipada (+daño y rango).
			if caster.has_method("apply_basic_attack_empower"):
				caster.apply_basic_attack_empower(1.45, 1.38, 7.0)
			_spawn_ring_vfx(caster, 4.2, Color(0.42, 0.92, 1.0, 0.92))
			var wm_name: String = str(caster.get_equipped_weapon_name()) if caster.has_method("get_equipped_weapon_name") else "Arma"
			_notify_status("¡ULTRA MEJORA (%s)! Ataque básico potenciado: +45%% daño y +38%% rango (7s)." % wm_name)
			return true

		"carry_mana_r": # Exterminio: Onda expansiva que aleja enemigos; daño inversamente proporcional a distancia.
			var max_radius := 10.5
			for node in caster.get_tree().get_nodes_in_group("enemy"):
				var enemy := node as Node3D
				if enemy == null or not enemy.is_inside_tree() or not enemy.has_method("take_damage"):
					continue
				var hc := enemy.get_node_or_null("HealthComponent") as HealthComponent
				if hc == null or not hc.is_alive():
					continue
				var diff := enemy.global_position - caster.global_position
				diff.y = 0.0
				var dist := diff.length()
				if dist <= max_radius:
					# Más cerca = hasta 140 daño; más lejos = ~35 daño.
					var closeness := clampf(1.0 - (dist / max_radius), 0.15, 1.0)
					var dmg := (30.0 + 110.0 * closeness) * stat_multiplier
					enemy.take_damage(dmg, caster)
					if caster.has_method("on_lifesteal_damage_dealt"):
						caster.on_lifesteal_damage_dealt(dmg)
					if enemy.has_method("apply_knockback"):
						var push_dir := diff.normalized() if dist > 0.05 else aim_direction
						enemy.apply_knockback(push_dir, 18.0, 0.35)
			_spawn_ring_vfx(caster, max_radius, Color(1.0, 0.25, 0.65, 0.95))
			_notify_status("¡EXTERMINIO! Onda expansiva letal a corta distancia.")
			return true

		# =========================================================
		# CARRY (FURIA — CORTO ALCANCE)
		# =========================================================
		"carry_fury_q": # Gloria: Impulso hacia ubicación, ataque según el arma equipada al llegar + velocidad mov.
			var target_pt := _resolve_dash_target(caster, aim_direction, preferred_spawn_point, 7.5)
			if caster.has_method("apply_temporary_buff"):
				caster.apply_temporary_buff(1.12, 1.35, 4.0)
			var wid: String = str(caster.equipped_weapon_id) if (caster is Player) else "sword_1h"
			var on_arrive := func() -> void:
				if not is_instance_valid(caster):
					return
				match wid:
					"sword_2h":
						_cast_shockwave_knockback(caster, 6.4, 96.0 * stat_multiplier, 13.0, 0.28, Color(1.0, 0.22, 0.16, 0.96))
						_notify_status("¡GLORIA (Espada 2M)! Gran tajo sísmico en área +35% velocidad (4s).")
					"polearm":
						_cast_shockwave_knockback(caster, 7.4, 78.0 * stat_multiplier, 16.0, 0.32, Color(0.75, 0.9, 1.0, 0.95))
						_notify_status("¡GLORIA (Lanza/Alabarda)! Barrido largo repulsivo +35% velocidad (4s).")
					"gauntlets":
						_cast_shockwave_knockback(caster, 4.6, 72.0 * stat_multiplier, 8.0, 0.18, Color(1.0, 0.45, 0.14, 0.95), 1.5)
						_notify_status("¡GLORIA (Manoplas)! Impacto aturdidor (1.5s) +35% velocidad (4s).")
					_:
						_cast_aoe_damage(caster, 5.0, 82.0 * stat_multiplier, Color(1.0, 0.35, 0.18, 0.95), 0.0)
						_notify_status("¡GLORIA (Espada 1M)! Doble tajo veloz al llegar +35% velocidad (4s).")
			if caster.has_method("dash_to"):
				caster.dash_to(target_pt, 7.5, on_arrive)
			else:
				on_arrive.call()
			return true

		"carry_fury_e": # Instinto: Mejora ataque básico cuerpo a cuerpo según el arma equipada (+daño y rango).
			if caster.has_method("apply_basic_attack_empower"):
				caster.apply_basic_attack_empower(1.45, 1.45, 7.0)
			_spawn_ring_vfx(caster, 4.5, Color(1.0, 0.25, 0.22, 0.92))
			var wf_name: String = str(caster.get_equipped_weapon_name()) if caster.has_method("get_equipped_weapon_name") else "Arma"
			_notify_status("¡INSTINTO (%s)! Ataque potenciado según arma: +45%% daño y +45%% alcance (7s)." % wf_name)
			return true

		"carry_fury_r": # Danza de Espadas: Paraliza enemigos cercanos y corta varias veces en área.
			if caster.has_method("activate_danza_de_espadas"):
				caster.activate_danza_de_espadas(stat_multiplier)
			_notify_status("¡DANZA DE ESPADAS! Enemigos paralizados bajo cortes múltiples en área.")
			return true

		"sup_reanimar":
			return cast_support_reanimar(caster)

	return false


static func cast_support_reanimar(caster: Node3D) -> bool:
	## Habilidad Resurrección del Guardián: revive 1 aliado (o jugador) por oleada y expulsa de Posesión.
	if GameManager.instance == null:
		return false
	var success := GameManager.instance.try_execute_reanimar(caster)
	if success:
		_spawn_ring_vfx(caster, 9.0, Color(0.35, 1.0, 0.75, 0.95))
	return success


static func apply_electrify_chain(origin_enemy: Node3D, base_damage: float, attacker: Node) -> void:
	apply_lightning_bounces(origin_enemy, base_damage * 0.5, attacker, 1)


static func apply_lightning_bounces(origin_enemy: Node3D, bounce_damage: float, attacker: Node, max_bounces: int) -> void:
	## Hace rebotar rayos eléctricos entre enemigos cercanos (usado por Descarga, Adakadabra, ¡Protones! y Sinergia Ingeniero).
	if not is_instance_valid(origin_enemy) or max_bounces <= 0:
		return
	var tree := origin_enemy.get_tree()
	if tree == null:
		return
	var visited: Dictionary = {origin_enemy.get_instance_id(): true}
	var current: Node3D = origin_enemy
	for _i in range(max_bounces):
		var best: Node3D = null
		var best_dist := 6.5
		for node in tree.get_nodes_in_group("enemy"):
			var candidate := node as Node3D
			if candidate == null or not candidate.is_inside_tree() or visited.has(candidate.get_instance_id()):
				continue
			var hc := candidate.get_node_or_null("HealthComponent") as HealthComponent
			if hc == null or not hc.is_alive():
				continue
			var dist := _flat_distance(current.global_position, candidate.global_position)
			if dist <= best_dist:
				best_dist = dist
				best = candidate
		if best == null:
			break
		visited[best.get_instance_id()] = true
		if best.has_method("take_damage"):
			best.take_damage(bounce_damage, attacker)
			if is_instance_valid(attacker) and attacker.has_method("on_lifesteal_damage_dealt"):
				attacker.on_lifesteal_damage_dealt(bounce_damage)
		_spawn_ring_vfx(best, 2.0, Color(0.35, 0.92, 1.0, 0.88))
		current = best


static func _cast_lightning_bolts(
	caster: Node3D,
	aim_direction: Vector3,
	projectile_scene: PackedScene,
	damage: float,
	angles: Array,
	bounces: int
) -> bool:
	if projectile_scene == null:
		return false
	var base_dir := Vector3(aim_direction.x, 0.0, aim_direction.z)
	base_dir = base_dir.normalized() if base_dir.length_squared() > 0.001 else Vector3.FORWARD
	var spawn_origin := caster.global_position + Vector3(0.0, 1.05, 0.0) + base_dir * 0.9
	for angle in angles:
		var dir := base_dir.rotated(Vector3.UP, float(angle))
		var proj := projectile_scene.instantiate() as BasicAttackProjectile
		if proj == null:
			continue
		caster.get_tree().current_scene.add_child(proj)
		proj.global_position = spawn_origin
		proj.initialize(dir, damage, caster)
		proj.configure_special(true, bounces, 0.0, 0.0, Color(0.35, 0.92, 1.0), 1.35, 32.0, 1.45)
	return true


static func _cast_devorar_spikes(caster: Node3D, radius: float, damage: float) -> bool:
	var hit_count := 0
	for node in caster.get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Node3D
		if enemy == null or not enemy.is_inside_tree() or not enemy.has_method("take_damage"):
			continue
		var hc := enemy.get_node_or_null("HealthComponent") as HealthComponent
		if hc == null or not hc.is_alive():
			continue
		if _flat_distance(caster.global_position, enemy.global_position) <= radius:
			enemy.take_damage(damage, caster)
			if caster.has_method("on_lifesteal_damage_dealt"):
				caster.on_lifesteal_damage_dealt(damage)
			# Si sobrevive al empalamiento, queda aturdido.
			if is_instance_valid(enemy) and hc.is_alive() and enemy.has_method("apply_stun"):
				enemy.apply_stun(1.8)
			hit_count += 1
	_spawn_ring_vfx(caster, radius, Color(0.82, 0.14, 0.35, 0.92))
	_notify_status("¡DEVORAR! Púas empalan %d enemigo(s) y aturden a los sobrevivientes." % hit_count)
	return true


static func _cast_tank_taunt(
	caster: Node3D,
	radius: float,
	duration: float,
	vuln_bonus: float,
	vuln_duration: float
) -> bool:
	for node in caster.get_tree().get_nodes_in_group("enemy"):
		var n3d := node as Node3D
		if n3d == null or not n3d.is_inside_tree():
			continue
		if _flat_distance(caster.global_position, n3d.global_position) > radius:
			continue
		if n3d is Enemy:
			var enemy := n3d as Enemy
			if enemy.health_component.is_alive():
				enemy.force_aggro(caster, duration)
		if vuln_bonus > 0.0 and n3d.has_method("apply_vulnerability"):
			n3d.apply_vulnerability(vuln_bonus, vuln_duration)

	_spawn_ring_vfx(caster, radius, Color(1.0, 0.74, 0.18, 0.85))
	return true


static func _cast_guardian_protect(caster: Node3D, radius: float, heal_amount: float) -> bool:
	# Aleja enemigos en el radio y cura aliados.
	_cast_shockwave_knockback(caster, radius, 12.0, 15.0, 0.3, Color(0.28, 0.95, 0.68, 0.9))
	for hero in _get_alive_squad(caster):
		if _flat_distance(caster.global_position, hero.global_position) <= radius + 1.5:
			_heal_node(hero, heal_amount)
	return true


static func _cast_shockwave_knockback(
	caster: Node3D,
	radius: float,
	damage: float,
	push_speed: float,
	push_duration: float,
	color: Color,
	stun_duration: float = 0.0
) -> void:
	for node in caster.get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Node3D
		if enemy == null or not enemy.is_inside_tree():
			continue
		var hc := enemy.get_node_or_null("HealthComponent") as HealthComponent
		if hc == null or not hc.is_alive():
			continue
		var diff := enemy.global_position - caster.global_position
		diff.y = 0.0
		if diff.length() <= radius:
			if damage > 0.0 and enemy.has_method("take_damage"):
				enemy.take_damage(damage, caster)
				if caster.has_method("on_lifesteal_damage_dealt"):
					caster.on_lifesteal_damage_dealt(damage)
			if is_instance_valid(enemy) and hc.is_alive():
				if enemy.has_method("apply_knockback"):
					var dir := diff.normalized() if diff.length_squared() > 0.001 else Vector3.FORWARD
					enemy.apply_knockback(dir, push_speed, push_duration)
				if stun_duration > 0.0 and enemy.has_method("apply_stun"):
					enemy.apply_stun(stun_duration)
	_spawn_ring_vfx(caster, radius, color)


static func _cast_mech_wolves(
	caster: Node3D,
	aim_direction: Vector3,
	mech_wolf_scene: PackedScene,
	active_wolves: Array[MechWolf],
	stat_multiplier: float
) -> bool:
	if mech_wolf_scene == null:
		push_warning("ClassAbilityExecutor: mech_wolf_scene no asignada.")
		return false

	var valid := _prune_wolves(active_wolves)
	active_wolves.clear()
	active_wolves.append_array(valid)

	var flat_dir := Vector3(aim_direction.x, 0.0, aim_direction.z)
	flat_dir = flat_dir.normalized() if flat_dir.length_squared() > 0.001 else Vector3.FORWARD
	var side := Vector3(-flat_dir.z, 0.0, flat_dir.x)

	for i in range(2):
		while active_wolves.size() >= MAX_WOLVES_PER_ENGINEER:
			var oldest := active_wolves.pop_front() as MechWolf
			if is_instance_valid(oldest):
				oldest.queue_free()
		var wolf := mech_wolf_scene.instantiate() as MechWolf
		if wolf == null:
			continue
		var offset := flat_dir * 1.8 + side * (-1.2 if i == 0 else 1.2)
		var pos := caster.global_position + offset
		pos.y = CitadelArena.get_ground_height_at(pos.x, pos.z) + 0.05
		caster.get_tree().current_scene.add_child(wolf)
		wolf.global_position = pos
		wolf.initialize(caster, stat_multiplier)
		active_wolves.append(wolf)

	_spawn_ring_vfx(caster, 3.5, Color(1.0, 0.45, 0.14, 0.9))
	_notify_status("Ingenio Salvaje: 2 Lobos Mecánicos fabricados (%d/%d activos)." % [active_wolves.size(), MAX_WOLVES_PER_ENGINEER])
	return true


static func _prune_wolves(active_wolves: Array[MechWolf]) -> Array[MechWolf]:
	var out: Array[MechWolf] = []
	for w in active_wolves:
		if is_instance_valid(w) and w.is_inside_tree() and w.is_alive():
			out.append(w)
	return out


static func _cast_engineer_turret(
	caster: Node3D,
	aim_direction: Vector3,
	preferred_spawn_point: Vector3,
	turret_scene: PackedScene,
	active_turrets: Array[EngineerTurret],
	stat_multiplier: float
) -> bool:
	if turret_scene == null:
		push_warning("ClassAbilityExecutor: turret_scene no asignada.")
		return false

	var valid_turrets: Array[EngineerTurret] = []
	for t in active_turrets:
		if is_instance_valid(t) and t.is_alive():
			valid_turrets.append(t)
	active_turrets.clear()
	active_turrets.append_array(valid_turrets)

	while active_turrets.size() >= MAX_TURRETS_PER_ENGINEER:
		var oldest := active_turrets.pop_front() as EngineerTurret
		if is_instance_valid(oldest):
			oldest.queue_free()

	var deploy_pos := preferred_spawn_point
	if deploy_pos == Vector3.INF:
		var flat_dir := Vector3(aim_direction.x, 0.0, aim_direction.z)
		flat_dir = flat_dir.normalized() if flat_dir.length_squared() > 0.001 else Vector3.FORWARD
		deploy_pos = caster.global_position + flat_dir * 2.4
	else:
		var offset := deploy_pos - caster.global_position
		offset.y = 0.0
		if offset.length() > 6.5:
			offset = offset.normalized() * 6.5
		elif offset.length() < 1.5:
			var flat_dir := Vector3(aim_direction.x, 0.0, aim_direction.z)
			flat_dir = flat_dir.normalized() if flat_dir.length_squared() > 0.001 else Vector3.FORWARD
			offset = flat_dir * 2.2
		deploy_pos = caster.global_position + offset
	deploy_pos.y = CitadelArena.get_ground_height_at(deploy_pos.x, deploy_pos.z)

	var turret := turret_scene.instantiate() as EngineerTurret
	if turret == null:
		return false

	caster.get_tree().current_scene.add_child(turret)
	turret.global_position = deploy_pos
	turret.initialize(caster, stat_multiplier)
	active_turrets.append(turret)

	_spawn_ring_vfx(turret, 2.2, Color(1.0, 0.55, 0.16, 0.85))
	return true


static func _cast_aoe_damage(caster: Node3D, radius: float, damage: float, vfx_color: Color, lifesteal_ratio: float) -> bool:
	var total_dealt := 0.0
	for node in caster.get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Node3D
		if enemy == null or not enemy.is_inside_tree() or not enemy.has_method("take_damage"):
			continue
		var hc := enemy.get_node_or_null("HealthComponent") as HealthComponent
		if hc == null or not hc.is_alive():
			continue
		if _flat_distance(caster.global_position, enemy.global_position) <= radius:
			enemy.take_damage(damage, caster)
			total_dealt += damage
			if caster.has_method("on_lifesteal_damage_dealt"):
				caster.on_lifesteal_damage_dealt(damage)

	if lifesteal_ratio > 0.0 and total_dealt > 0.0:
		_heal_node(caster, total_dealt * lifesteal_ratio)

	_spawn_ring_vfx(caster, radius, vfx_color)
	return true


static func _cast_projectile_fan(
	caster: Node3D,
	aim_direction: Vector3,
	projectile_scene: PackedScene,
	damage: float,
	angles: Array
) -> bool:
	if projectile_scene == null:
		return false

	var base_dir := Vector3(aim_direction.x, 0.0, aim_direction.z)
	base_dir = base_dir.normalized() if base_dir.length_squared() > 0.001 else Vector3.FORWARD
	var spawn_origin := caster.global_position + Vector3(0.0, 1.15, 0.0) + base_dir * 0.9

	for angle in angles:
		var dir := base_dir.rotated(Vector3.UP, float(angle))
		var proj := projectile_scene.instantiate() as BasicAttackProjectile
		if proj == null:
			continue
		caster.get_tree().current_scene.add_child(proj)
		proj.global_position = spawn_origin
		proj.initialize(dir, damage, caster)
	return true


static func _shield_nearby_allies(caster: Node3D, radius: float, amount: float, duration: float) -> void:
	for hero in _get_alive_squad(caster):
		if _flat_distance(caster.global_position, hero.global_position) <= radius:
			var hc := hero.get_node_or_null("HealthComponent") as HealthComponent
			if hc != null:
				hc.add_shield(amount, duration, false)


static func _resolve_dash_target(caster: Node3D, aim_direction: Vector3, cursor_pos: Vector3, max_dist: float) -> Vector3:
	var dir := Vector3(aim_direction.x, 0.0, aim_direction.z)
	dir = dir.normalized() if dir.length_squared() > 0.001 else Vector3.FORWARD
	var target := caster.global_position + dir * max_dist
	if cursor_pos != Vector3.INF:
		var offset := cursor_pos - caster.global_position
		offset.y = 0.0
		if offset.length() > max_dist:
			offset = offset.normalized() * max_dist
		elif offset.length() < 1.8:
			offset = dir * minf(max_dist, 4.5)
		target = caster.global_position + offset
	target.x = clampf(target.x, -26.0, 26.0)
	target.z = clampf(target.z, -36.5, 23.5)
	target.y = CitadelArena.get_ground_height_at(target.x, target.z) + 0.05
	return target


static func _get_alive_squad(caster: Node3D) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var nodes: Array[Node] = []
	nodes.append_array(caster.get_tree().get_nodes_in_group("player"))
	nodes.append_array(caster.get_tree().get_nodes_in_group("ally"))
	for node in nodes:
		var n3d := node as Node3D
		if n3d == null or not n3d.is_inside_tree():
			continue
		if n3d.has_method("is_alive") and not n3d.is_alive():
			continue
		result.append(n3d)
	return result


static func _heal_node(target: Node, amount: float) -> void:
	var hc := target.get_node_or_null("HealthComponent") as HealthComponent
	if hc != null and hc.is_alive():
		hc.heal(amount)


static func _notify_status(msg: String) -> void:
	if GameManager.instance != null:
		GameManager.instance.status_message.emit(msg)


static func _spawn_ring_vfx(origin_node: Node3D, radius: float, color: Color) -> void:
	if not is_instance_valid(origin_node) or not origin_node.is_inside_tree():
		return
	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.86
	torus.outer_radius = 1.0
	ring.mesh = torus

	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = mat

	origin_node.get_tree().current_scene.add_child(ring)
	var ground_y := CitadelArena.get_ground_height_at(origin_node.global_position.x, origin_node.global_position.z)
	ring.global_position = Vector3(origin_node.global_position.x, ground_y + 0.22, origin_node.global_position.z)
	ring.scale = Vector3(0.4, 0.4, 0.4)

	var tween := ring.create_tween()
	tween.set_parallel(true)
	tween.tween_property(ring, "scale", Vector3(radius, 0.4, radius), 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(mat, "albedo_color:a", 0.0, 0.42)
	tween.chain().tween_callback(ring.queue_free)


static func _flat_distance(a: Vector3, b: Vector3) -> float:
	var diff := b - a
	diff.y = 0.0
	return diff.length()
