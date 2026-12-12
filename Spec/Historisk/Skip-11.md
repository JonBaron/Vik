# Skip: status for #11

Status for issue #11 («Skipsbygging, skipsrom og flåte som økonomisk progresjon»). Dokumentet
beskriver modellen slik den er implementert, avvik fra `Spec/Planer/Plan2-Naust-og-Skipsbygging.md`
og fra issue-teksten, og hva som gjenstår, delt i egne oppgaver.

## Status for sjekklisten i #11

| Punkt | Status | Merknad |
|---|---|---|
| Bygges i naust via gårdens logistikk; ressurser og arbeid bundet i et prosjekt over flere turer | Ferdig | Ett `ship_project` per gård. Materialer reserveres ved bestilling, `ship_build_turns` teller ned per måned, skroget sjøsettes når tiden er ute. Se bindende regler under. |
| Samme autoritative modell for AI og menneske | Delvis | Kostnad, kapasitet, mannskap, skrog, ære-terskel og byggetid er felles (`build_ship` / `cancel_ship_project`). Seil/årer-valget (`with_sail`) brukes ikke i naust-UI (alltid seil for seilskip). |
| Parametrisk skrog og frøbaserte varianter; rendering leser designparametre | Ferdig | `ShipDesignParams` → `ShipCurveData` → `ShipGenerator`; variasjon via `ShipLook`. |
| Mannskap og last adskilt; materialer reservert og forbrukt; ferdigstillelse og eierskap; flere skip per gård | Ferdig | Reservasjonsbeløpet ligger på prosjektet og trekkes fra lageret. Avbrudd betaler tilbake. Sjøsetting forbruker reservasjonen. |
| Små båter først; store krever mer; tydelig dyphavsegnethet | Delvis | Progresjonen fra små båter finnes for AI. Det finnes ingen regel for hvilke skip som tåler dyphav (`deep_sea` er bare terreng). |
| AI velger og ferdigstiller med legitim produksjon; tester | Delvis | AI bygger via samme kommando og venter mens naustet er opptatt (`test_ship_project`). Dyphav og byggestatus i UI gjenstår. |
| Byggestatus og flåte i eksisterende UI/3D | Delvis | Naustet viser størrelse, kostnad og forhåndsvisning; flåten vises i 3D, på minikartet og som antall i langhuset. Ingen byggestatus, ingen flåteliste. |

## Avvik fra Plan2

Plan2 beskriver at spilleren plasserer et naust på en strandflis (`place_naust`), og at skip bygges i
en kø som teller ned per tur, med ære som kostnad og årer som krever korn. Køen er ett prosjekt per
gård (`ship_project`, `BuildingConstants.ship_build_turns`, samme tall som Plan2s `clamp(rom - 1, 2, 6)`).
`place_naust`, ære som kostnad og korn for årer er ikke i bruk. Naustet står ferdig ved gården
(`SettlementGenerator`). Plan2s `generate_ship_variant` (±1 spant) er erstattet av `ShipLook`-frø.
Naustet viser ikke hvor langt prosjektet er kommet.

Det finnes også to navnelister for skipstyper: `BuildingConstants.get_ship_type_name(rom)` (Færing,
Snekke, Knarr, Langskip) og `ShipGenerator.get_ship_type_name(lengde)` (Sjun … Stórskip). Infoboksene
bruker den siste.

## Forslag til oppdeling av #11

Det som er ferdig (skrog, felles kostnad/kapasitet/mannskap, eierskap, flere skip, lagring, AI-progresjon)
kan krysses av. Resten deles i egne oppgaver:

1. **Bygging over flere turer i naustet.** Ferdig i #135, uten byggestatus i UI. Reglene står under.
2. **Dyphavsegnethet.** Spilleregel for hvilke skip som kan gå ut på `deep_sea` (for eksempel fra
   4 rom og med seil), og at mindre båter holder seg til kysten. Påvirker utforskning (#8) og forlis
   (#17), så det bør avklares sammen med dem.
3. **Felles størrelsesgrense og seil/årer.** Naustet bruker samme opplåsing som AI-en
   (`unlocked_ship_rom`), `with_sail` blir et valg i naustet (årer uten seil er billigere), og én
   navneliste for skipstyper.
4. **Flåteoversikt.** Liste over gårdens skip (navn, rom, mannskap, last, hvor de er) i langhuset
   eller naustet.

## Bindende byggeprosjekt (#135)

Ett prosjekt per grunnlagt gård, i det bygde naustet. Naustet trenger ikke være bemannet.

- `build_ship` reserverer materialene med en gang og starter nedtellingen. Skroget finnes ikke før tiden er ute.
- Byggetid i måneder er `clamp(rom - 1, 2, 6)`. Rom 2 og 3 tar 2 måneder. Rom 8 tar 6.
- Hver måned teller ned før AI bestemmer seg. Når tiden er ute, sjøsettes skroget hvis naust, æreterskel, mannskap og ledig kai fortsatt holder. Ellers blir prosjektet stående på 0 og prøver neste måned, uten nytt trekk.
- Arbeidskraft er mannskap som kan ro, sjekket ved bestilling og ved sjøsetting. Enkeltpersoner låses ikke mens skroget står i naustet.
- `cancel_ship_project` gir reservasjonen tilbake og lager ingen skip. Lagring midt i prosjektet sjøsetter ikke et ekstra skip.
- AI bruker samme kommando og starter ikke et nytt prosjekt mens naustet er opptatt.
- Kostnadstabell og æreterskel er uendret. Ære brukes ikke som betalingsmiddel. Ingen byggestatus i grensesnittet.
