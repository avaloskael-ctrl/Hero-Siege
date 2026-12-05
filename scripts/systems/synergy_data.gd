class_name SynergyData
extends RefCounted

## Sinergias Adaptativas Permanentes (Fase 5).
## Se desbloquean al cerrar puertas (o matar minibosses en Fase 6). El jugador elige a UN ALIADO.


static func get_synergy_for_class(ally_class: CharacterClassData.HeroClass) -> Dictionary:
	match ally_class:
		CharacterClassData.HeroClass.ENGINEER:
			return {
				"id": "syn_engineer",
				"ally_class": ally_class,
				"ally_name": "Ingeniero",
				"title": "Electrificación",
				"desc": "Electrifica tus ataques: salta un rayo (+50% daño) a un enemigo cercano (5.5m).",
			}
		CharacterClassData.HeroClass.CARRY:
			return {
				"id": "syn_carry",
				"ally_class": ally_class,
				"ally_name": "Carry",
				"title": "Foco y Movilidad",
				"desc": "+18% Velocidad de movimiento y +20% cadencia de ataque básico.",
			}
		CharacterClassData.HeroClass.MAGE:
			return {
				"id": "syn_mage",
				"ally_class": ally_class,
				"ally_name": "Mago",
				"title": "Encantamiento Arcano",
				"desc": "Encanta tu arsenal: +25% daño total en ataques básicos y habilidades QWER.",
			}
		CharacterClassData.HeroClass.TANK:
			return {
				"id": "syn_tank",
				"ally_class": ally_class,
				"ally_name": "Tanque",
				"title": "Refuerzo de Bastión",
				"desc": "+60 Vida máxima y -20% daño recibido permanentemente.",
			}
		CharacterClassData.HeroClass.SUPPORT:
			return {
				"id": "syn_support",
				"ally_class": ally_class,
				"ally_name": "Guardián",
				"title": "Potenciación Integral",
				"desc": "+12% a Daño, Vida máxima y Velocidad para ti y tus compañeros.",
			}
	return {}
