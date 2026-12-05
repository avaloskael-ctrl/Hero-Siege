class_name ItemData
extends RefCounted

## Catálogo de ítems de la Tienda del NPC (Fase 5).
## Los ítems comprados se guardan en GameManager y NO se pierden al morir.


static func get_shop_items() -> Array[Dictionary]:
	return [
		{
			"id": "citadel_blade",
			"name": "Filo de la Ciudadela",
			"cost": 50,
			"desc": "+8 Daño de ataque básico.",
			"bonus_damage": 8.0,
		},
		{
			"id": "bastion_plate",
			"name": "Coraza de Bastión",
			"cost": 60,
			"desc": "+45 Vida máxima y cura +45 HP.",
			"bonus_health": 45.0,
		},
		{
			"id": "runic_ward",
			"name": "Escudo Rúnico",
			"cost": 65,
			"desc": "+8% Resistencias permanentes y +20 Vida máxima.",
			"bonus_resistance": 0.08,
			"bonus_health": 20.0,
		},
		{
			"id": "vigil_boots",
			"name": "Botas del Vigía",
			"cost": 45,
			"desc": "+1.3 Velocidad de movimiento.",
			"bonus_speed": 1.3,
		},
		{
			"id": "focus_crystal",
			"name": "Cristal de Enfoque",
			"cost": 70,
			"desc": "+18% Velocidad de ataque y -15% Cooldowns.",
			"cooldown_reduction": 0.15,
		},
		{
			"id": "energy_amulet",
			"name": "Amuleto Dual",
			"cost": 55,
			"desc": "+30 Recurso máx., +4/s Maná y +5 Furia por golpe.",
			"bonus_resource": 30.0,
		},
		{
			"id": "siege_repair_kit",
			"name": "Kit de Reparación",
			"cost": 40,
			"desc": "Repara +100 HP a puertas intactas y +80 HP al Núcleo.",
			"consumable_repair": true,
		},
	]


static func get_item_by_id(item_id: String) -> Dictionary:
	for item in get_shop_items():
		if str(item["id"]) == item_id:
			return item
	return {}
