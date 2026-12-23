class_name Items
extends RefCounted
## Inventory items shown to the player. Ids follow docs/MATERIALES.md.

const NAMES := {
	"wood": "Madera",
	"stone": "Piedra",
	"fruit": "Fruta",
	"flint": "Pedernal",
	"clay": "Arcilla",
	"fiber": "Fibra",
	"herbs": "Hierbas",
	"rope": "Cuerda",
	"pot_empty": "Vasija vacía",
	"pot_full": "Vasija con agua",
	"salve": "Ungüento",
	"meat": "Carne",
	"hide": "Piel",
	"bone": "Hueso",
	"jaguar_pelt": "Piel de jaguar",
	"jerky": "Carne seca",
	"leather": "Cuero",
	"leather_armor": "Armadura de cuero",
	"seeds": "Semillas",
	"honey": "Miel",
	"wax": "Cera",
	"copper_ore": "Mineral de cobre",
	"tin_ore": "Mineral de estaño",
	"charcoal": "Carbón vegetal",
	"copper": "Cobre",
	"tin": "Estaño",
	"bronze": "Bronce",
	"copper_tools": "Herramientas de cobre",
	"bronze_weapons": "Armas de bronce",
	"obsidian": "Obsidiana",
	"coal": "Carbón mineral",
	"sulfur": "Azufre",
	"hard_resin": "Resina dura",
	"salt": "Sal",
	"kaolin": "Arcilla blanca",
	"obsidian_spear": "Lanza de obsidiana",
	"iron_ore": "Mineral de hierro",
	"limestone": "Caliza",
	"lime": "Cal",
	"iron": "Hierro",
	"steel": "Acero",
	"iron_tools": "Herramientas de hierro",
	"iron_weapons": "Armas de hierro",
	"iron_armor": "Armadura de hierro",
	"chains": "Cadenas",
	"steel_weapons": "Armas de acero",
	"steel_armor": "Armadura de acero",
	"quartz": "Cuarzo",
	"magnetite": "Magnetita",
	"saltpeter": "Salitre",
	"glass": "Vidrio",
	"spyglass": "Catalejo",
	"compass": "Brújula",
	"gunpowder": "Pólvora",
	"arquebus": "Arcabuz",
	"quina": "Corteza de quina",
	"medicine": "Medicina",
	"spear": "Lanza",
	"bow": "Arco",
	"rifle": "Fusil",
	"machine_gun": "Ametralladora",
}

## Order in which the inventory is listed.
const ORDER := [
	"wood", "stone", "fruit", "meat", "jerky", "seeds", "honey", "wax", "flint", "clay", "fiber",
	"herbs", "rope", "hide", "leather", "bone", "jaguar_pelt", "leather_armor", "pot_full", "pot_empty", "salve",
	"copper_ore", "tin_ore", "charcoal", "copper", "tin", "bronze", "copper_tools", "bronze_weapons",
	"obsidian", "coal", "sulfur", "hard_resin", "salt", "kaolin", "obsidian_spear",
	"iron_ore", "limestone", "lime", "iron", "steel", "iron_tools", "iron_weapons", "iron_armor", "chains",
	"steel_weapons", "steel_armor", "quartz", "magnetite", "saltpeter", "glass", "spyglass", "compass",
	"gunpowder", "arquebus", "quina", "medicine", "spear", "bow", "rifle", "machine_gun",
]


static func label(id: String) -> String:
	return NAMES.get(id, id)


static func empty_inventory() -> Dictionary:
	var inv := {}
	for id in ORDER:
		inv[id] = 0
	return inv


static func cost_text(cost: Dictionary) -> String:
	var parts: Array[String] = []
	for id in cost.keys():
		if int(cost[id]) > 0:
			parts.append("%d %s" % [cost[id], label(id).to_lower()])
	return ", ".join(parts)
