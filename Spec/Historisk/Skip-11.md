# Skip: status for #11

Status for issue #11 («Skipsbygging, skipsrom og flåte som økonomisk progresjon»). Dokumentet
beskriver modellen slik den er implementert, avvik fra `Spec/Planer/Plan2-Naust-og-Skipsbygging.md`
og fra issue-teksten, og hva som gjenstår, delt i egne oppgaver.

## Status for sjekklisten i #11

| Punkt | Status | Merknad |
|---|---|---|
| Bygges i naust via gårdens logistikk; ressurser og arbeid bundet i et prosjekt over flere turer | Delvis | Materialene kommer fra langhuset, men skipet blir til på én tur. Ingen byggekø, ingen byggetid, arbeid reserveres ikke. |
| Samme autoritative modell for AI og menneske | Delvis | Kostnad, kapasitet, mannskap og skrog er felles. Byggetid finnes ikke. Seil/årer-valget (`with_sail`) brukes ikke (alltid seil). Naustet har egen grense 2–8 og bruker ikke `unlocked_ship_rom` som AI-en. |
| Parametrisk skrog og frøbaserte varianter; rendering leser designparametre | Ferdig | `ShipDesignParams` → `ShipCurveData` → `ShipGenerator`; variasjon via `ShipLook`. |
| Mannskap og last adskilt; materialer reservert og forbrukt; ferdigstillelse og eierskap; flere skip per gård | Delvis | Mannskap/last, eierskap og flere skip er på plass. Materialer forbrukes ved bygging, men reserveres ikke i et prosjekt. |
| Små båter først; store krever mer; tydelig dyphavsegnethet | Delvis | Progresjonen fra små båter finnes for AI. Det finnes ingen regel for hvilke skip som tåler dyphav (`deep_sea` er bare terreng). |
| AI velger og ferdigstiller med legitim produksjon; tester | Delvis | AI bygger skip i simuleringen (`test_simulation`, `test_engine_ships`, `test_ship_progression`), kapasitet testes (`test_ship_cargo`), lagring av skip testes. Mangler tester for kostnadstabellen og for byggekø (finnes ikke). |
| Byggestatus og flåte i eksisterende UI/3D | Delvis | Naustet viser størrelse, kostnad og forhåndsvisning; flåten vises i 3D, på minikartet og som antall i langhuset. Ingen byggestatus, ingen flåteliste. |

## Avvik fra Plan2

Plan2 beskriver at spilleren plasserer et naust på en strandflis (`place_naust`), og at skip bygges i
en kø som teller ned per tur (`ship_constructions`, `get_ship_build_turns`), med ære som kostnad og
årer som krever korn. Ingenting av dette er implementert. Naustet står ferdig ved gården
(`SettlementGenerator`), kostnaden er planker/jern/skipsdeler/duk, og skipet blir til med en gang.
Plan2s `generate_ship_variant` (±1 spant) er erstattet av `ShipLook`-frø.

Det finnes også to navnelister for skipstyper: `BuildingConstants.get_ship_type_name(rom)` (Færing,
Snekke, Knarr, Langskip) og `ShipGenerator.get_ship_type_name(lengde)` (Sjun … Stórskip). Infoboksene
bruker den siste.

## Forslag til oppdeling av #11

Det som er ferdig (skrog, felles kostnad/kapasitet/mannskap, eierskap, flere skip, lagring, AI-progresjon)
kan krysses av. Resten deles i egne oppgaver:

1. **Bygging over flere turer i naustet.** Byggeprosjekt per gård: materialer reserveres ved start,
   byggetid per rom (for eksempel ett kvartal per 2 rom), fremdrift per tur, skipet blir til når
   prosjektet er ferdig. Felles for AI og menneske. Naustet viser fremdrift. Tester for kø,
   ferdigstillelse og lagring av prosjekt under bygging.
2. **Dyphavsegnethet.** Spilleregel for hvilke skip som kan gå ut på `deep_sea` (for eksempel fra
   4 rom og med seil), og at mindre båter holder seg til kysten. Påvirker utforskning (#8) og forlis
   (#17), så det bør avklares sammen med dem.
3. **Felles størrelsesgrense og seil/årer.** Naustet bruker samme opplåsing som AI-en
   (`unlocked_ship_rom`), `with_sail` blir et valg i naustet (årer uten seil er billigere), og én
   navneliste for skipstyper.
4. **Flåteoversikt.** Liste over gårdens skip (navn, rom, mannskap, last, hvor de er) i langhuset
   eller naustet.
