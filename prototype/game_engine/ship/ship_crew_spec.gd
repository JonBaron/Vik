class_name ShipCrewSpec
extends RefCounted
## Crew of a ship by rom. Two numbers matter for the game:
##   full complement - every station manned: helmsmen, rowers, men at the bow and by the mast.
##                     This is how a fully crewed ship looks.
##   minimum crew    - what a ship needs to put out: a rower pair per rom and a helmsman.
##                     Households supply this many men.
## Spec: Spec/Implementasjon/Mannskap.md

const HELM := "helm"
const ROWER := "rower"
const BOW := "bow"
const MAST := "mast"


static func helmsmen(rom: int) -> int:
	return 1 + maxi(rom, 1) / 7


## One manned oar pair per rom; the hull has more oar holes, which stay empty.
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
	return 2 * rower_pairs(rom) + 1


## Stations in the order they are manned when the crew is smaller than the full complement:
## the oars first, pair by pair, then the helmsman, bow, mast and extra helmsmen.
static func stations(rom: int) -> Array[String]:
	var out: Array[String] = []
	for i in 2 * rower_pairs(rom):
		out.append(ROWER)
	out.append(HELM)
	for i in bow_men(rom):
		out.append(BOW)
	for i in mast_men(rom):
		out.append(MAST)
	for i in helmsmen(rom) - 1:
		out.append(HELM)
	return out

