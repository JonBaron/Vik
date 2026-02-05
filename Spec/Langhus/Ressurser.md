# Ressurser — ikoner og beskrivelser

Dette dokumentet beskriver de 16 ressursikonene i `resource_icons_16.png` (4×4 rutenett). Ikonene brukes i Langhus-UIets ressurspanel nederst på skjermen.

---

## Ikonark: `resource_icons_16.png`

Rekkefølge **rad for rad**, venstre til høyre (indeks 1–16):

| # | ID | Norsk navn | Kategori | Beskrivelse |
|---|----|------------|----------|-------------|
| 1 | `hard_wood_log` | Eiketømmer | Råvare (tre) | Tømmer fra eik. Må tørkes før bruk. Grunnlag for planker til skip. Hentes i skog. |
| 2 | `hard_wood_roots` | Eikekroker | Råvare (tre) | Naturlig buede trestykker fra røtter eller grener. Brukes til spant og knær i skip. Må finnes, kan ikke lages. |
| 3 | `bog_iron` | Myrmalm | Råvare (metall) | Jernoksid hentet fra myrer. Må smeltes i blesterovn for å bli brukbart jern. |
| 4 | `wool_raw` | Rå ull | Råvare (tekstil) | Ubehandlet ull fra sau. Må vaskes, kardes og spinnes før veving. Sesong: sommer. |
| 5 | `flax` | Lin | Råvare (tekstil) | Linplante for produksjon av tau og stoff. Hentes fra jordbruk. |
| 6 | `soft_wood_log` | Furutømmer | Råvare (tre) | Tømmer fra furu eller gran. Brukes til tjæreproduksjon og generell konstruksjon. |
| 7 | `iron` | Jern | Foredlet (metall) | Smeltet jern fra myrmalm. Klart for smiing til nagler og verktøy. Produseres i blesterovn. |
| 8 | `hard_wood_planks` | Eikplanker | Foredlet (tre) | Planker kløyvd fra eiketømmer. Hovedmateriale i skipsskrog. 1 tømmer → 4 planker (sagbruk). |
| 9 | `wool_yarn` | Ullgarn | Foredlet (tekstil) | Spunnet ull. Svært tidkrevende. Produseres i spinning. 1 rå ull → 1 ullgarn. |
| 10 | `woven_cloth` | Vevd stoff | Foredlet (tekstil) | Vevd ullstoff. Brukes til klær og seil. 2 ullgarn → 1 stoff (vev). |
| 11 | `tar` | Tjære | Foredlet (kjemisk) | Tjære for impregnering av skip og tau. 10 furutømmer → 1 tjære (tjærekjel). |
| 12 | `rope` | Tau | Foredlet (tekstil) | Tau for rigging og fortøyning. 2 lin → 1 tau (tauverk). |
| 13 | `iron_nails` | Jernnagler | Komponent | Smidde jernnagler for klinkbygging. 1 jern → 100 nagler (smedje). Skuldelev 3: 1500 nagler. |
| 14 | `oars` | Årer | Komponent | Årer for robåter og skip. 1 eiketømmer → 2 årer (snekker). |
| 15 | `sail` | Seil | Komponent | Ullseil (f.eks. 45 m² for Skuldelev 3). 40 vevd stoff → 1 seil (seilmaker). |
| 16 | *(mat)* | Mat / korn | Råvare (spill) | Generell matressurs for bosetning. Brukes i MVP for visning; kan knyttes til jordbruk/innhøsting senere. |

---

## Kategorier

- **Råvarer** — samles inn fra natur (skog, myr, sau, åker).
- **Foredlede materialer** — produseres i arbeidsområder (ovn, sagbruk, vev, tjærekjel, tauverk).
- **Komponenter** — brukes direkte i skip-bygging (nagler, årer, seil).

---

## Kilde

Ressurs-IDer og beskrivelser er hentet fra `GameData/resources.json`. Ikon 16 (mat) er en UI-plassholder som kan kobles til en egen ressurs i JSON ved behov.
