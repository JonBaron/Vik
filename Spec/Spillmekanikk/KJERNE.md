# Kjernemekanikk

## Spillloop

FJORD er et **idle/incremental** spill med følgende grunnleggende loop:

```
1. Spiller tildeler arbeidere til oppgaver
2. Game ticks går (uavhengig av om spiller er online)
3. Ressurser samles, bygninger produserer, prosjekter fremskrider
4. Spiller sjekker status og justerer strategi
5. Gjenta
```

## Tid og Ticks

### Game Tick
- Spillet oppdateres med jevne intervaller (game ticks)
- **Forslag:** 1 realtime-time = 1 game tick
- Hver tick representerer omtrent 1 uke i spilltid

### Sesong-syklus
- 4 sesonger: Vår, Sommer, Høst, Vinter
- Hver sesong = ca. 12-13 ticks (3 måneder spilltid)
- Sesonger påvirker:
  - Matproduksjon (høyest sommer/høst, lavest vinter)
  - Byggearbeid (vanskeligst vinter)
  - Ekspedisjoner (farligst vinter, best sommer)

### År
- 1 spillår = ca. 52 ticks (52 timer realtime ≈ 2 dager)
- Spilleren starter rundt år 500 e.Kr.
- Teknologisk progresjon over hundrevis av spillår

## Høvdingens rolle

Spilleren er **høvdingen** — lederen av landsbyen. Du:
- Tildeler arbeidere til oppgaver (hogst, jordbruk, fiske, bygging, osv.)
- Bestemmer hva som skal bygges
- Prioriterer forskning og teknologiutvikling
- Planlegger ekspedisjoner når skip er tilgjengelig
- Håndterer kriser (sult, sykdom, angrep)

### Passiv ledelse
I motsetning til tradisjonelle strategispill:
- Du gir **retning**, ikke mikro-ordre
- Arbeidere jobber automatisk med tildelte oppgaver
- Systemet håndterer daglig drift
- Du griper inn ved behov eller for å endre strategi

## Vekst og suksess

### Befolkningsvekst
Landsbyen tiltrekker nye innbyggere basert på:
- Mat-overskudd (folk vil bo der det er mat)
- Boligkapasitet (langhus, hytter)
- Ry og suksess (vellykkede ekspedisjoner øker ryktet)
- Moral og levekår

### Progresjonsmål
1. **Overlevelse** — Sikre mat og ly for alle
2. **Stabilitet** — Bygge infrastruktur og lagre ressurser
3. **Ekspansjon** — Vokse befolkning og territorium
4. **Sjøfart** — Bygge skip og åpne sjøveien
5. **Handel og raids** — Delta i den større verden

## Tilstander

### Landsby-helse
Landsbyen har en overordnet helsetilstand:

| Tilstand | Beskrivelse |
|----------|-------------|
| **Blomstrende** | Overskudd av ressurser, høy moral, befolkningsvekst |
| **Stabil** | Nok til alle, vedlikehold fungerer |
| **Slitende** | Knappe ressurser, folk er bekymret |
| **Krise** | Matmangel, sykdom, eller annen nødsituasjon |
| **Kollaps** | Landsbyen dør ut hvis ikke reddet |

### Varsler og hendelser
- Spillet varsler om kritiske situasjoner
- Push-varsler (valgfritt) ved viktige hendelser
- Hendelseslogg viser hva som skjedde mellom besøk
