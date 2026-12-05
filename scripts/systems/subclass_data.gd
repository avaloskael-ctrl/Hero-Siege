class_name SubclassData
extends RefCounted

## Definición oficial de las 10 Subclases (5 Clases × Maná / Furia — Fase 8).
## Cada subclase cuenta con 3 habilidades principales [Q], [E], [R] (sin respec).
## Ingeniero (Maná) cuenta además con la ranura extra [2] para desplegar Torretas.


static func get_subclasses_for(hero_class: CharacterClassData.HeroClass) -> Array[Dictionary]:
	match hero_class:
		CharacterClassData.HeroClass.ENGINEER:
			return [
				{
					"id": "engineer_mana",
					"hero_class": hero_class,
					"name": "Ingeniero (Maná)",
					"resource_type": ResourceComponent.ResourceType.MANA,
					"range_style": "default",
					"weapon_ids": ["wrench", "hammer_1h", "shield", "gauntlets"],
					"weapons": ["Llave inglesa", "Martillos 1M", "Escudo", "Manoplas"],
					"summary": "Soporte táctico, torretas electrificadas y estructuras mejoradas con Maná.",
					"abilities": {
						"w": {
							"id": "eng_mana_turret",
							"name": "Torreta",
							"cost": 25.0,
							"cooldown": 6.0,
							"desc": "Despliega una torreta automática (máx. 2 activas)."
						},
						"q": {
							"id": "eng_mana_q",
							"name": "Ingeniería de primer nivel",
							"cost": 28.0,
							"cooldown": 8.0,
							"desc": "Buff de defensa (-25% daño), velocidad (+22%) y ataque (+22%) a todos los aliados incluyéndote (7s)."
						},
						"e": {
							"id": "eng_mana_e",
							"name": "Sobre Carga",
							"cost": 30.0,
							"cooldown": 9.0,
							"desc": "Aumenta el daño (+45%), defensa y velocidad de ataque (+45%) de tus torretas (8s)."
						},
						"r": {
							"id": "eng_mana_r",
							"name": "¡Protones!",
							"cost": 50.0,
							"cooldown": 14.0,
							"desc": "Electrifica torretas (disparos rebotan) y estructuras (daño eléctrico/seg y mayor duración/escudo, 10s)."
						},
					},
				},
				{
					"id": "engineer_fury",
					"hero_class": hero_class,
					"name": "Ingeniero (Furia)",
					"resource_type": ResourceComponent.ResourceType.FURY,
					"range_style": "default",
					"weapon_ids": ["wrench", "hammer_1h", "shield", "gauntlets"],
					"weapons": ["Llave inglesa", "Martillos 1M", "Escudo", "Manoplas"],
					"summary": "Fabrica Lobos Mecánicos agresivos que generan Furia y detonan en área.",
					"abilities": {
						"q": {
							"id": "eng_fury_q",
							"name": "Ingenio Salvaje",
							"cost": 20.0,
							"cooldown": 6.5,
							"desc": "Fabrica 2 Lobos Mecánicos (máx. 4) que atacan a tu mismo objetivo y generan +2 Furia por golpe."
						},
						"e": {
							"id": "eng_fury_e",
							"name": "Implosión",
							"cost": 25.0,
							"cooldown": 7.5,
							"desc": "Detona tus Lobos Mecánicos causando gran daño en área y quemadura a los enemigos."
						},
						"r": {
							"id": "eng_fury_r",
							"name": "Neutrones",
							"cost": 45.0,
							"cooldown": 13.0,
							"desc": "Buffea a tus lobos (+vel. ataque y daño); además potencia el rango y daño de 'Implosión' (8s)."
						},
					},
				},
			]

		CharacterClassData.HeroClass.TANK:
			return [
				{
					"id": "tank_mana",
					"hero_class": hero_class,
					"name": "Tanque (Maná)",
					"resource_type": ResourceComponent.ResourceType.MANA,
					"range_style": "default",
					"weapon_ids": ["shield", "mace", "hammer_1h", "sword_2h", "gauntlets"],
					"weapons": ["Escudos", "Mazos", "Martillos 1M", "Espadas 2M", "Manoplas"],
					"summary": "Vanguardia protectora con escudos posicionales, provocación y aura curativa/ardiente.",
					"abilities": {
						"q": {
							"id": "tank_mana_q",
							"name": "¡Detrás de mí!",
							"cost": 26.0,
							"cooldown": 7.0,
							"desc": "Te desplazas hacia el cursor y escudas aliados cercanos y a ti mismo (DOBLE escudo a aliados detrás de ti)."
						},
						"e": {
							"id": "tank_mana_e",
							"name": "Grito de Guerra",
							"cost": 28.0,
							"cooldown": 8.0,
							"desc": "Provoca enemigos cercanos por 3s, ganas resistencias (-35% daño) y regeneración de vida (4s)."
						},
						"r": {
							"id": "tank_mana_r",
							"name": "Soberbia",
							"cost": 50.0,
							"cooldown": 14.0,
							"desc": "Tu armadura brilla (6s): quema enemigos en tu radio cercano y cura a aliados 20 HP/seg."
						},
					},
				},
				{
					"id": "tank_fury",
					"hero_class": hero_class,
					"name": "Tanque (Furia)",
					"resource_type": ResourceComponent.ResourceType.FURY,
					"range_style": "default",
					"weapon_ids": ["shield", "mace", "hammer_1h", "sword_2h", "gauntlets"],
					"weapons": ["Escudos", "Mazos", "Martillos 1M", "Espadas 2M", "Manoplas"],
					"summary": "Coloso incendiario que provoca, debilita enemigos y se vuelve un Titán.",
					"abilities": {
						"q": {
							"id": "tank_fury_q",
							"name": "Hora de morir",
							"cost": 25.0,
							"cooldown": 8.5,
							"desc": "Te envuelves en llamas (3.5s) quemando enemigos/seg y al finalizar explotas alejando a todos."
						},
						"e": {
							"id": "tank_fury_e",
							"name": "Rugido",
							"cost": 22.0,
							"cooldown": 7.5,
							"desc": "Onda expansiva que provoca a los enemigos y aumenta +35% el daño que reciben durante 3s."
						},
						"r": {
							"id": "tank_fury_r",
							"name": "Titán",
							"cost": 45.0,
							"cooldown": 14.0,
							"desc": "Aumentas tu tamaño, resistencias (-40% daño), ganas +80 vida y el DOBLE de Furia por 3s."
						},
					},
				},
			]

		CharacterClassData.HeroClass.MAGE:
			return [
				{
					"id": "mage_mana",
					"hero_class": hero_class,
					"name": "Mago (Maná)",
					"resource_type": ResourceComponent.ResourceType.MANA,
					"range_style": "ranged",
					"weapon_ids": ["staff_elemental", "staff_magic", "mace", "sword_1h", "shield", "hammer_1h", "gauntlets"],
					"weapons": ["Bastón elemental", "Bastón de magia", "Mazos", "Espadas 1M", "Escudos", "Martillos 1M", "Manoplas"],
					"summary": "Lanzador de rayos perforantes rebotantes y sobrecarga elemental de Maná.",
					"abilities": {
						"q": {
							"id": "mage_mana_q",
							"name": "Descarga",
							"cost": 26.0,
							"cooldown": 5.0,
							"desc": "Potente rayo que atraviesa enemigos y se disipa en rayos que rebotan entre objetivos."
						},
						"e": {
							"id": "mage_mana_e",
							"name": "Pilar de Maná",
							"cost": 30.0,
							"cooldown": 10.0,
							"desc": "Tras 2s te sobrecargas: más alcance básico, 2.5x regeneración de Maná y quemas enemigos cercanos 2s."
						},
						"r": {
							"id": "mage_mana_r",
							"name": "Adakadabra",
							"cost": 52.0,
							"cooldown": 13.0,
							"desc": "Replicas 'Descarga' disparando 3 rayos perforantes y rebotantes simultáneos."
						},
					},
				},
				{
					"id": "mage_fury",
					"hero_class": hero_class,
					"name": "Mago (Furia)",
					"resource_type": ResourceComponent.ResourceType.FURY,
					"range_style": "default",
					"weapon_ids": ["staff_summoning", "staff_magic", "mace", "sword_1h", "shield", "hammer_1h", "gauntlets"],
					"weapons": ["Bastón invocación", "Bastón de magia", "Mazos", "Espadas 1M", "Escudos", "Martillos 1M", "Manoplas"],
					"summary": "Invocador brutal de púas, gusanos subterráneos en Éxtasis e Inestabilidad de Furia.",
					"abilities": {
						"q": {
							"id": "mage_fury_q",
							"name": "Devorar",
							"cost": 25.0,
							"cooldown": 5.5,
							"desc": "Invoca púas alrededor que empalan y aturden sobrevivientes (en Éxtasis invoca gusanos que curan)."
						},
						"e": {
							"id": "mage_fury_e",
							"name": "Furia Arcana",
							"cost": 30.0,
							"cooldown": 11.0,
							"desc": "Entras en Éxtasis (8s): transforma 'Devorar' en gusanos que emergen del piso golpeando y curándote."
						},
						"r": {
							"id": "mage_fury_r",
							"name": "Inestabilidad",
							"cost": 100.0,
							"requires_full_fury": true,
							"cooldown": 15.0,
							"desc": "Solo con 100 Furia: tras 2s cargas Furia pasivamente al doble + extra por habilidades y daño recibido (8s)."
						},
					},
				},
			]

		CharacterClassData.HeroClass.SUPPORT:
			return [
				{
					"id": "guardian_mana",
					"hero_class": hero_class,
					"name": "Guardián (Maná)",
					"resource_type": ResourceComponent.ResourceType.MANA,
					"range_style": "default",
					"weapon_ids": ["polearm", "staff_magic", "mace", "sword_1h", "shield", "hammer_1h", "gauntlets"],
					"weapons": ["Lanzas/Alabardas", "Bastón de magia", "Mazos", "Espadas 1M", "Escudos", "Martillos 1M", "Manoplas"],
					"summary": "Protector (Ex-Soporte) con repulsión, curación, Muralla y Resurrección / Mejora Experimental.",
					"abilities": {
						"q": {
							"id": "guard_mana_q",
							"name": "Proteger a los débiles",
							"cost": 28.0,
							"cooldown": 6.0,
							"desc": "Libera una onda expansiva que aleja a los enemigos y cura +55 HP a los aliados cercanos."
						},
						"e": {
							"id": "guard_mana_e",
							"name": "Muralla",
							"cost": 32.0,
							"cooldown": 10.0,
							"desc": "Otorga resistencias extras (-30% daño) y aura de repulsión cada 1s a tus aliados (6s)."
						},
						"r": {
							"id": "guard_mana_r",
							"name": "Resurrección / Mejora Exp.",
							"cost": 40.0,
							"cooldown": 11.0,
							"desc": "Revive 1 aliado/oleada. Si no está disponible: Mejora Experimental (creces + onda de choque dañina)."
						},
					},
				},
				{
					"id": "guardian_fury",
					"hero_class": hero_class,
					"name": "Guardián (Furia)",
					"resource_type": ResourceComponent.ResourceType.FURY,
					"range_style": "default",
					"weapon_ids": ["polearm", "staff_magic", "mace", "sword_1h", "shield", "hammer_1h", "gauntlets"],
					"weapons": ["Lanzas/Alabardas", "Bastón de magia", "Mazos", "Espadas 1M", "Escudos", "Martillos 1M", "Manoplas"],
					"summary": "Guardián ofensivo con salto sísmico, aura infernal y Resurrección / Última Esperanza.",
					"abilities": {
						"q": {
							"id": "guard_fury_q",
							"name": "Sin Piedad",
							"cost": 25.0,
							"cooldown": 7.0,
							"desc": "Saltas al cursor derribando enemigos al caer y dando escudo (no acumulable) a aliados al saltar y caer."
						},
						"e": {
							"id": "guard_fury_e",
							"name": "Infierno",
							"cost": 28.0,
							"cooldown": 9.5,
							"desc": "Aura compartida con aliados cercanos (6s): otorga quemadura cuerpo a cuerpo y ataques que queman."
						},
						"r": {
							"id": "guard_fury_r",
							"name": "Resurrección / Última Esp.",
							"cost": 40.0,
							"cooldown": 12.0,
							"desc": "Revive 1 aliado/oleada. Si no está disponible: Última Esperanza (robo de vida grupal + 2s inmortales)."
						},
					},
				},
			]

		CharacterClassData.HeroClass.CARRY:
			return [
				{
					"id": "carry_mana",
					"hero_class": hero_class,
					"name": "Carry (Maná - Largo Alcance)",
					"resource_type": ResourceComponent.ResourceType.MANA,
					"range_style": "ranged",
					"weapon_ids": ["firearm", "bow", "throwing"],
					"weapons": ["Armas de fuego", "Arcos", "Armas lanzables"],
					"summary": "Tirador ágil de largo alcance con impulso, mejora balística y onda inversamente proporcional.",
					"abilities": {
						"q": {
							"id": "carry_mana_q",
							"name": "Extinción",
							"cost": 24.0,
							"cooldown": 6.5,
							"desc": "Te impulsas hacia la dirección del cursor y ganas robo de vida (30%) y velocidad de ataque (5s)."
						},
						"e": {
							"id": "carry_mana_e",
							"name": "Ultra Mejora",
							"cost": 28.0,
							"cooldown": 9.0,
							"desc": "Mejora el ataque básico según tu arma: +45% daño y +35% rango durante 7s."
						},
						"r": {
							"id": "carry_mana_r",
							"name": "Exterminio",
							"cost": 48.0,
							"cooldown": 12.0,
							"desc": "Onda expansiva (10m) que aleja enemigos e inflige mucho más daño cuanto más cerca estén."
						},
					},
				},
				{
					"id": "carry_fury",
					"hero_class": hero_class,
					"name": "Carry (Furia - Corto Alcance)",
					"resource_type": ResourceComponent.ResourceType.FURY,
					"range_style": "melee",
					"weapon_ids": ["sword_1h", "sword_2h", "polearm", "gauntlets"],
					"weapons": ["Espadas 1M", "Espadas 2M (-vel)", "Lanzas/Alabardas", "Manoplas"],
					"summary": "Duelista cuerpo a cuerpo con embestida, Instinto y Danza de Espadas paralizante.",
					"abilities": {
						"q": {
							"id": "carry_fury_q",
							"name": "Gloria",
							"cost": 22.0,
							"cooldown": 6.0,
							"desc": "Te impulsas hacia una ubicación, ejecutas un ataque de arma al llegar y ganas +35% velocidad (4s)."
						},
						"e": {
							"id": "carry_fury_e",
							"name": "Instinto",
							"cost": 26.0,
							"cooldown": 8.5,
							"desc": "Mejora tu ataque básico cuerpo a cuerpo según arma: +45% daño y +45% alcance de tajo (7s)."
						},
						"r": {
							"id": "carry_fury_r",
							"name": "Danza de Espadas",
							"cost": 50.0,
							"cooldown": 13.0,
							"desc": "Paraliza enemigos cercanos (2.2s) y ejecuta 4 cortes rápidos en área a tu alrededor."
						},
					},
				},
			]

	return []


static func get_subclass_by_id(subclass_id: String) -> Dictionary:
	for cls in CharacterClassData.get_all_classes():
		for sub in get_subclasses_for(cls):
			if str(sub["id"]) == subclass_id:
				return sub
	return {}
