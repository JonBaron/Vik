# VIK

Et spillprosjekt under utvikling, bygget i Godot 4.

## Spill i nettleseren

Spillet kan kjøres direkte i nettleseren via en WebAssembly-build:

**Spill nå:** [jonbaron.github.io/vik-web](https://jonbaron.github.io/vik-web/)

Anbefalt nettleser: Chrome, Edge eller Firefox (siste versjon). Krever
WebGL2 og noen sekunder lastetid første gang.

## Dokumentasjon

Tilleggsinformasjon og spilldokumentasjon finnes på samme adresse:
[jonbaron.github.io/vik-web](https://jonbaron.github.io/vik-web/)

## Utvikling

Endringer går via pull request mot `main`, og CI (`godot-tests`) må være grønn før merge.
Arkitektur, testkrav og arbeidsflyt står i [`AGENTS.md`](./AGENTS.md). Kjør testene lokalt med:

```bash
GODOT=/sti/til/Godot_v4.7.2-stable tools/ci/run_godot_tests.sh
```

---

## Lisens og opphavsrett

© 2026 Jon Hermansen. Alle rettigheter forbeholdt / All rights reserved.

Denne kildekoden er gjort offentlig tilgjengelig **kun for visning og som
portefølje/demonstrasjon**. Det gis ingen tillatelse til å bruke, kopiere,
endre eller distribuere koden uten skriftlig samtykke fra opphavspersonen.

Se [`LICENSE`](./LICENSE) for fullstendige vilkår.

Tredjepartsassets (3D-modeller mv.) er lisensiert separat av sine respektive
opphavspersoner. Se [`THIRD_PARTY_LICENSES.md`](./THIRD_PARTY_LICENSES.md).

Henvendelser om lisensiering: <jon@jonhermansen.no>
