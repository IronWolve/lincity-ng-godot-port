class_name Commodities
extends RefCounted
## The 10 commodities of the lincity economy.
## Mirrors src/lincity/commodities.hpp.

enum {
	FOOD,
	LABOR,
	COAL,
	GOODS,
	ORE,
	STEEL,
	WASTE,
	LOVOLT,   # low-voltage power (local, on transport)
	HIVOLT,   # high-voltage power (grid, on power lines)
	WATER,
	COUNT,
}

const NAMES := [
	"Food", "Labor", "Coal", "Goods", "Ore",
	"Steel", "Waste", "Lo-Volt", "Hi-Volt", "Water",
]

static func name_of(c: int) -> String:
	return NAMES[c] if c >= 0 and c < COUNT else "?"

## A fresh zeroed commodity vector, indexed by commodity id. A PackedFloat32Array
## (not a Dictionary) so the hot distribution loop does fast array reads/writes;
## inv[cc] indexing is identical either way.
static func new_store() -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(COUNT)
	return a
