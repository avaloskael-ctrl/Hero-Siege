class_name WeaponData
extends RefCounted

## Catálogo oficial de las 14 Armas del juego (Fase 9):
## Define tipo (melee/ranged), multiplicadores de daño/cadencia/alcance/velocidad,
## efectos pasivos (ej. Espada 2M reduce velocidad; Escudo da resistencias; Llave inglesa repara)
## y configuración visual 3D placeholder en mano.


static func get_all_weapons() -> Dictionary:
	return {
		"hammer_1h": {
			"id": "hammer_1h",
			"name": "Martillo 1M",
			"style": "melee",
			"damage_mult": 1.15,
			"cooldown_mult": 1.12,
			"range": 4.2,
			"move_speed_mult": 1.0,
			"passive_resist": 0.0,
			"stun_duration": 0.35,
			"knockback": 6.0,
			"color": Color(0.75, 0.78, 0.84),
			"mesh_size": Vector3(0.32, 0.32, 0.85),
			"desc": "Contundente (+15% daño, breve aturdimiento 0.35s y empuje).",
		},
		"shield": {
			"id": "shield",
			"name": "Escudo",
			"style": "melee",
			"damage_mult": 0.88,
			"cooldown_mult": 1.05,
			"range": 3.8,
			"move_speed_mult": 1.0,
			"passive_resist": 0.12,
			"knockback": 10.0,
			"color": Color(0.32, 0.62, 0.92),
			"mesh_size": Vector3(0.72, 0.85, 0.18),
			"desc": "Defensivo (+12% Resistencias pasivas y fuerte empuje al golpear).",
		},
		"wrench": {
			"id": "wrench",
			"name": "Llave inglesa",
			"style": "melee",
			"damage_mult": 1.0,
			"cooldown_mult": 0.94,
			"range": 4.0,
			"move_speed_mult": 1.04,
			"passive_resist": 0.0,
			"repair_on_hit": 12.0,
			"color": Color(0.95, 0.65, 0.2),
			"mesh_size": Vector3(0.24, 0.16, 0.9),
			"desc": "Ágil: cada golpe repara +12 HP a torretas y puertas cercanas.",
		},
		"gauntlets": {
			"id": "gauntlets",
			"name": "Manoplas",
			"style": "melee",
			"damage_mult": 0.86,
			"cooldown_mult": 0.72,
			"range": 3.5,
			"move_speed_mult": 1.06,
			"passive_resist": 0.0,
			"color": Color(0.92, 0.36, 0.24),
			"mesh_size": Vector3(0.34, 0.34, 0.42),
			"desc": "Ultra rápidas (+28% cadencia, +6% velocidad de movimiento).",
		},
		"mace": {
			"id": "mace",
			"name": "Mazo",
			"style": "melee",
			"damage_mult": 1.24,
			"cooldown_mult": 1.2,
			"range": 4.4,
			"move_speed_mult": 0.98,
			"passive_resist": 0.0,
			"vuln_bonus": 0.15,
			"vuln_duration": 2.0,
			"color": Color(0.68, 0.56, 0.38),
			"mesh_size": Vector3(0.36, 0.36, 0.95),
			"desc": "Pesado (+24% daño y aplica +15% vulnerabilidad por 2s).",
		},
		"sword_1h": {
			"id": "sword_1h",
			"name": "Espada 1M",
			"style": "melee",
			"damage_mult": 1.06,
			"cooldown_mult": 0.92,
			"range": 4.5,
			"move_speed_mult": 1.02,
			"passive_resist": 0.0,
			"color": Color(0.84, 0.88, 0.95),
			"mesh_size": Vector3(0.14, 0.18, 1.15),
			"desc": "Equilibrada y veloz (+6% daño, +8% cadencia, alcance 4.5m).",
		},
		"sword_2h": {
			"id": "sword_2h",
			"name": "Espada 2M",
			"style": "melee",
			"damage_mult": 1.48,
			"cooldown_mult": 1.32,
			"range": 5.5,
			"move_speed_mult": 0.88,
			"passive_resist": 0.0,
			"knockback": 8.0,
			"color": Color(0.95, 0.32, 0.32),
			"mesh_size": Vector3(0.22, 0.24, 1.65),
			"desc": "Gran tajo masivo (+48% daño, 5.5m alcance, -12% velocidad mov.).",
		},
		"polearm": {
			"id": "polearm",
			"name": "Lanza / Alabarda",
			"style": "melee",
			"damage_mult": 1.16,
			"cooldown_mult": 1.1,
			"range": 6.0,
			"move_speed_mult": 1.0,
			"passive_resist": 0.0,
			"knockback": 7.0,
			"color": Color(0.75, 0.86, 0.95),
			"mesh_size": Vector3(0.14, 0.14, 2.05),
			"desc": "Largo alcance cuerpo a cuerpo (6.0m) con gran barrido frontal.",
		},
		"staff_elemental": {
			"id": "staff_elemental",
			"name": "Bastón elemental",
			"style": "ranged",
			"damage_mult": 1.1,
			"cooldown_mult": 1.0,
			"range": 20.0,
			"proj_speed": 27.0,
			"proj_lifetime": 1.5,
			"burn_dps": 8.0,
			"move_speed_mult": 1.0,
			"passive_resist": 0.0,
			"color": Color(0.28, 0.82, 1.0),
			"mesh_size": Vector3(0.16, 0.16, 1.6),
			"desc": "Largo alcance elemental: los proyectiles queman (8 DPS, 2.5s).",
		},
		"staff_summoning": {
			"id": "staff_summoning",
			"name": "Bastón invocación",
			"style": "ranged",
			"damage_mult": 1.04,
			"cooldown_mult": 0.98,
			"range": 19.0,
			"proj_speed": 26.0,
			"proj_lifetime": 1.4,
			"bonus_resource_on_hit": 5.0,
			"move_speed_mult": 1.0,
			"passive_resist": 0.0,
			"color": Color(0.88, 0.22, 0.52),
			"mesh_size": Vector3(0.18, 0.18, 1.6),
			"desc": "Arcano carmesí: genera +5 recurso adicional al impactar.",
		},
		"staff_magic": {
			"id": "staff_magic",
			"name": "Bastón de magia",
			"style": "ranged",
			"damage_mult": 1.02,
			"cooldown_mult": 0.95,
			"range": 21.0,
			"proj_speed": 28.0,
			"proj_lifetime": 1.55,
			"bonus_resource_on_hit": 3.0,
			"move_speed_mult": 1.0,
			"passive_resist": 0.0,
			"color": Color(0.58, 0.45, 1.0),
			"mesh_size": Vector3(0.16, 0.16, 1.55),
			"desc": "Orbes mágicos precisos de largo alcance (+3 recurso al impacto).",
		},
		"firearm": {
			"id": "firearm",
			"name": "Arma de fuego",
			"style": "ranged",
			"damage_mult": 1.08,
			"cooldown_mult": 0.85,
			"range": 23.0,
			"proj_speed": 36.0,
			"proj_lifetime": 1.4,
			"move_speed_mult": 1.0,
			"passive_resist": 0.0,
			"color": Color(0.95, 0.78, 0.3),
			"mesh_size": Vector3(0.18, 0.22, 1.05),
			"desc": "Alta velocidad de bala y cadencia (+15% cadencia, bala ultra rápida).",
		},
		"bow": {
			"id": "bow",
			"name": "Arco",
			"style": "ranged",
			"damage_mult": 1.28,
			"cooldown_mult": 1.15,
			"range": 29.0,
			"proj_speed": 33.0,
			"proj_lifetime": 1.9,
			"piercing": true,
			"move_speed_mult": 1.02,
			"passive_resist": 0.0,
			"color": Color(0.45, 0.95, 0.58),
			"mesh_size": Vector3(0.14, 1.15, 0.32),
			"desc": "Máximo alcance (29m), +28% daño y flechas perforantes.",
		},
		"throwing": {
			"id": "throwing",
			"name": "Armas lanzables",
			"style": "ranged",
			"damage_mult": 0.68,
			"cooldown_mult": 0.86,
			"range": 17.0,
			"proj_speed": 30.0,
			"proj_lifetime": 1.05,
			"multi_shot": 2,
			"move_speed_mult": 1.08,
			"passive_resist": 0.0,
			"color": Color(1.0, 0.48, 0.82),
			"mesh_size": Vector3(0.28, 0.1, 0.55),
			"desc": "Lanza 2 proyectiles en abanico (+8% velocidad de movimiento).",
		},
	}


static func get_weapon(weapon_id: String) -> Dictionary:
	var all := get_all_weapons()
	if all.has(weapon_id):
		return all[weapon_id] as Dictionary
	return all["sword_1h"] as Dictionary


static func get_default_weapon_for_class(hero_class: CharacterClassData.HeroClass) -> String:
	match hero_class:
		CharacterClassData.HeroClass.ENGINEER:
			return "wrench"
		CharacterClassData.HeroClass.TANK:
			return "shield"
		CharacterClassData.HeroClass.MAGE:
			return "staff_magic"
		CharacterClassData.HeroClass.SUPPORT:
			return "polearm"
		CharacterClassData.HeroClass.CARRY:
			return "firearm"
	return "sword_1h"


static func get_base_allowed_weapons(hero_class: CharacterClassData.HeroClass) -> Array[String]:
	match hero_class:
		CharacterClassData.HeroClass.ENGINEER:
			return ["wrench", "hammer_1h", "shield", "gauntlets"]
		CharacterClassData.HeroClass.TANK:
			return ["shield", "mace", "hammer_1h", "sword_2h", "gauntlets"]
		CharacterClassData.HeroClass.MAGE:
			return ["staff_magic", "staff_elemental", "staff_summoning", "mace", "sword_1h", "shield", "hammer_1h", "gauntlets"]
		CharacterClassData.HeroClass.SUPPORT:
			return ["polearm", "staff_magic", "mace", "sword_1h", "shield", "hammer_1h", "gauntlets"]
		CharacterClassData.HeroClass.CARRY:
			return ["firearm", "bow", "throwing", "sword_1h", "sword_2h", "polearm", "gauntlets"]
	return ["sword_1h"]
