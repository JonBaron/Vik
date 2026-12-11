class_name ShipCrewSpec
extends RefCounted
## Crew of a ship by rom: one oar pair per rom, two rowers per pair and a helmsman,
## crew = 2 * rom + 1. Households supply this many men (FamilyCrew), and this is what
## every ship shows.
## Spec: Spec/Implementasjon/Mannskap.md

const HELM := "helm"
const ROWER := "rower"


static func rower_pairs(rom: int) -> int:
	return maxi(rom, 1)


static func crew(rom: int) -> int:
	return 2 * rower_pairs(rom) + 1


## Stations in the order they are manned: the oars first, pair by pair, then the helmsman.
static func stations(rom: int) -> Array[String]:
	var out: Array[String] = []
	for i in 2 * rower_pairs(rom):
		out.append(ROWER)
	out.append(HELM)
	return out
