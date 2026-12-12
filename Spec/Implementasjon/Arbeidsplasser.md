# Arbeidsplasser (#185)

En arbeidsplass som er bygget, er noe annet enn familien som bemanner den. Hogst (`SlotLumber`, `SlotLumber2`) er gratis. Fiske krever et skip, ikke et bygg. Alle andre spor betales én gang med `build_workplace`. Kommandoen bemanner ikke sporet. Bytte mellom bygde spor koster ingenting.

Kostnaden står i `Workplace.BUILD_COST`. En åker koster 4 tømmer. Ukjent spor, et spor som alt er bygget, en ugrunnlagt gård, en åker som ikke er åpen, eller for lite materiale, endrer ingenting. `farmer_slots` er fortsatt taket for hvor mange åkre som kan bemannes. Kjøpte anlegg blir stående når folketallet faller.

En ny gård starter med hogst bemannet, 5 avling og 0 tømmer. To måneder hogst gir 4 tømmer. Da bygges den første åkeren og familien flytter dit, før maten tar slutt. AI-en gjør dette med de samme kommandoene og slår ikke av hogsten før tømmeret er samlet. Den prøver ikke å bemanne et ubygd spor.

`build_ship` krever at naustet (`SlotShipbuilder`) er bygget. Det trenger ikke være bemannet. Startfæringen kan brukes og trekkes opp uten naust.

Visningsnavnet for `planks` er Planker. Tømmer er ikke bundet til eik. Oppskriftene i registeret følger motoren: 2 tømmer gir 2 planker, 2 ull gir 2 stoff, 2 myrmalm gir 2 jern, 2 tømmer gir 2 skipsdeler, og 2 stoff gir 1 seil. Ratene er uendret.

En gammel grunnlagt gård uten liste over anlegg får de arbeidsplassene som var åpne for folketallet, så den ikke mister det den allerede kunne gjøre.
