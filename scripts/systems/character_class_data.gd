class_name CharacterClassData
extends RefCounted

## Definición centralizada de las 5 clases base (Fase 4).
## Ninguna clase tiene recurso fijo: Maná o Furia se asignará al elegir Subclase en el Árbol de Habilidades (Fase 5).

enum HeroClass {
	TANK,
	ENGINEER,
	MAGE,
	CARRY,
	SUPPORT,
}


static func get_all_classes() -> Array[HeroClass]:
	return [
		HeroClass.TANK,
		HeroClass.ENGINEER,
		HeroClass.MAGE,
		HeroClass.CARRY,
		HeroClass.SUPPORT,
	]


static func get_default_allies_for(player_class: HeroClass) -> Array[HeroClass]:
	var preferred_order: Array[HeroClass] = [
		HeroClass.TANK,
		HeroClass.ENGINEER,
		HeroClass.SUPPORT,
		HeroClass.MAGE,
		HeroClass.CARRY,
	]
	var result: Array[HeroClass] = []
	for cls in preferred_order:
		if cls != player_class and result.size() < 3:
			result.append(cls)
	return result


static func get_config(hero_class: HeroClass) -> Dictionary:
	match hero_class:
		HeroClass.TANK:
			return {
				"id": HeroClass.TANK,
				"name": "Tanque",
				"max_resource": 100.0,
				"mana_regen": 10.0,
				"max_health": 200.0,
				"move_speed": 8.2,
				"basic_damage": 20.0,
				"attack_cooldown": 0.45,
				"attack_range": 4.2,
				"color": Color(0.82, 0.64, 0.22, 1.0),
				"q_name": "Taunt",
				"q_cost": 25.0,
				"q_cooldown": 6.0,
				"q_desc": "Provoca a todos los enemigos cercanos (9m) durante 4.5s.",
			}
		HeroClass.ENGINEER:
			return {
				"id": HeroClass.ENGINEER,
				"name": "Ingeniero",
				"max_resource": 100.0,
				"mana_regen": 10.0,
				"max_health": 115.0,
				"move_speed": 8.8,
				"basic_damage": 22.0,
				"attack_cooldown": 0.38,
				"attack_range": 10.5,
				"color": Color(0.92, 0.48, 0.16, 1.0),
				"q_name": "Torreta",
				"q_cost": 35.0,
				"q_cooldown": 7.0,
				"q_desc": "Despliega una torreta automática (máx. 2 activas).",
			}
		HeroClass.MAGE:
			return {
				"id": HeroClass.MAGE,
				"name": "Mago",
				"max_resource": 120.0,
				"mana_regen": 12.0,
				"max_health": 95.0,
				"move_speed": 9.0,
				"basic_damage": 25.0,
				"attack_cooldown": 0.35,
				"attack_range": 12.0,
				"color": Color(0.24, 0.56, 0.96, 1.0),
				"q_name": "Nova Arcana",
				"q_cost": 30.0,
				"q_cooldown": 5.0,
				"q_desc": "Explosión de energía que daña a enemigos cercanos (6.5m).",
			}
		HeroClass.CARRY:
			return {
				"id": HeroClass.CARRY,
				"name": "Carry",
				"max_resource": 100.0,
				"mana_regen": 10.0,
				"max_health": 90.0,
				"move_speed": 9.8,
				"basic_damage": 30.0,
				"attack_cooldown": 0.28,
				"attack_range": 11.5,
				"color": Color(0.88, 0.22, 0.56, 1.0),
				"q_name": "Ráfaga Letal",
				"q_cost": 25.0,
				"q_cooldown": 4.5,
				"q_desc": "Dispara 3 proyectiles potenciados en abanico.",
			}
		HeroClass.SUPPORT:
			return {
				"id": HeroClass.SUPPORT,
				"name": "Guardián",
				"max_resource": 120.0,
				"mana_regen": 12.0,
				"max_health": 130.0,
				"move_speed": 8.9,
				"basic_damage": 18.0,
				"attack_cooldown": 0.4,
				"attack_range": 9.5,
				"color": Color(0.24, 0.85, 0.62, 1.0),
				"q_name": "Proteger",
				"q_cost": 28.0,
				"q_cooldown": 5.5,
				"q_desc": "Onda protectora que aleja enemigos y cura aliados cercanos.",
			}
	return get_config(HeroClass.MAGE)
