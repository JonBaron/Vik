class_name ShipCrewSpec
extends RefCounted
## Crew of a ship by rom (one rom = one oar pair). Two numbers matter for the game:
##   full complement - every station manned: helmsmen, two rowers per rom, men at the bow and
##                     by the mast. This is how a fully crewed ship looks.
##   minimum crew    - what a ship needs to put out: one helmsman and one man per oar pair
##                     (half the oars, or the sail). Households supply at least this many men.
## Spec: Spec/Implementasjon/Mannskap.md

const HELM := "helm"
const ROWER := "rower"
const BOW := "bow"
const MAST := "mast"


static func helmsmen(rom: int) -> int:
	return 1 + maxi(rom, 1) / 7


static func rower_pairs(rom: int) -> int:
	return maxi(rom, 1)


## Lookout and line handling at the bow; small boats (under 4 rom) have none.
static func bow_men(rom: int) -> int:
	return 0 if rom < 4 else 1 + rom / 7


## Sail handlers by the mast; the sail needs hands from 4 rom.
static func mast_men(rom: int) -> int:
	return maxi(0, rom - 3)


static func full_complement(rom: int) -> int:
	return helmsmen(rom) + 2 * rower_pairs(rom) + bow_men(rom) + mast_men(rom)


static func minimum_crew(rom: int) -> int:
	return 1 + rower_pairs(rom)


## Stations in the order they are manned when the crew is smaller than the full complement:
## first helmsman, then the rowers pair by pair, then bow, mast and extra helmsmen.
static func stations(rom: int) -> Array[String]:
	var out: Array[String] = [HELM]
	for i in 2 * rower_pairs(rom):
		out.append(ROWER)
	for i in bow_men(rom):
		out.append(BOW)
	for i in mast_men(rom):
		out.append(MAST)
	for i in helmsmen(rom) - 1:
		out.append(HELM)
	return out

