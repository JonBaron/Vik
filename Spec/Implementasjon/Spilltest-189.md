# Spilltest #189 – baseline før #194

**Status:** pre-integrasjon baseline på `main` @ `459c4e7`.  
**Ikke** sluttakseptanse for V1-kontrakten (#182); den krever #184–#187 / #13 og AI #188.

## Kommando

```bash
GODOT=/path/to/Godot_v4.7.2-stable tools/simulate.sh \
  --seed 1,2,3,42,777 --turns 600 \
  --csv logs/sim/issue189_y50.csv \
  --events logs/sim/issue189_y50.jsonl
```

Maskinlesbar kopi: `baseline-189.json`. Rå JSONL/CSV ble generert lokalt under `logs/sim/issue189_y50_*` (ikke commitet).

## Resultat (600 turer / år 51)

| Seed | Folk | Skip nå | Bygd | Forlis | Regler | Game over |
|------|------|---------|------|--------|--------|-----------|
| 1 | 225 | 39 | 158 | 18 | ok | – |
| 2 | 462 | 43 | 231 | 12 | ok | – |
| 3 | 559 | 55 | 210 | 10 | ok | – |
| 42 | 252 | 29 | 156 | 11 | ok | – |
| 777 | 349 | 40 | 206 | 13 | ok | – |

Alle fem seeds: `violations: []`, ingen game over.

## Observasjoner (alle seeds, inkl. dårlige)

- **Etablering:** De fleste AI grunnlegger innen første år; enkelte forblir til sjøs (`founded_tick: -1`) når landing avvises (occupied / no_sea / too_close) – merket STILLE i konsollen.
- **Sult:** Lavt totalt. Eksempler: seed 2 `ai_1` starvation 1; seed 3 `ai_0` 2 og `ai_3` 9; seed 777 `ai_3` sult + utdøing (0 folk).
- **Variasjon:** Sterke gårder vokser til 100–200+ folk med blandet flåte (rom 2–4) og fiske/handel; svake forblir uten gård eller dør ut. Fiskedominans; handel oppstår når ære/flåte tillater.
- **Crew-avslag:** Høye `build_refusals.crew` er vanlig når flåten vokser raskere enn hushold – forventet under dagens #119-regler.
- **Sølv / offentlig marked / betalte arbeidsplasser:** ikke målt her (kommer med #194+#186+#185). Ære er uforbrukbar og akkumulert i summary.

## Utsatt til etter #194

- 12 startmåneder etter grunnleggelse (åker/hogst-kontrakt)
- Boligkapasitet / betalt utvidelse
- Markedspris P, sølvbevaring, markedsreise 7 måneder
- AI investeringsvalg (#188)
- Manuell test av første langhus + markedsreise

Part of #189. Ingen balanseendring i denne PR-en.
