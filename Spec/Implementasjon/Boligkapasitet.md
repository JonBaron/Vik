# Boligkapasitet (#184)

Langhusnivået fra grunnleggelsen er kapasiteten. Nivå N gir plass til N familier. Folketallet kan være lavere. Det faller aldri når folk dør eller flytter.

`upgrade_longhouse` går gjennom `PlayerCommand`. Motoren trekker 5 tømmer fra hjemmelageret og hever nivået med 1. Klienten sender ingen kostnad. Det er ingen byggetid og ingen automatisk utvidelse. Gården må være grunnlagt. Samme kostnad på hvert nivå, det samme tallet som det første huset (`FoundingService.HOUSE_LUMBER`).

Et nytt hushold, enten det kommer av ekteskap eller av arbeidssøkere, krever ledig plass i tillegg til dagens ære (3) og matregler. Æren brukes ikke. Fødsler og ekteskap inn i en familie som finnes, krever ikke nytt nivå. Er huset fullt, skjer det ingen betaling og ingen ny familie.

En gammel grunnlagt gård lastes med nivå minst `max(1, folketall)`, så familiene som allerede bor der får plass.

Inntil #188: når huset er fullt, æren er minst 3 og maten er minst 4 per familie inkludert den neste, prioriterer AI-en 5 tømmer til utvidelsen. Tømmeret hogges hjemme. Åkeren blir stående hvis en annen plass kan vike. Er åkeren den eneste plassen og matreserven holder, hogger den ene familien i stedet.

## Visuell lengde (#125)

`LonghouseAppearance.length_for_level`: nivå 1 = 14 m, +2 m per ekstra nivå. Samme seed beholder bredde og byggemetode. Verdensscenen regenererer markøren via `settlement_facilities_changed` etter `upgrade_longhouse` (`test_world_farm_work._check_longhouse_grows`).
