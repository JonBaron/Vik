# Startlast og første langhus (#183)

Hvert samfunn starter med én familie og én færing. Landlager, sølv og ære er 0. Det finnes ingen tilfeldige startvarer.

Lasten er nøyaktig 5 avling og 5 tømmer, og den ligger i skipet. Færingen har kapasitet 10, så lasten får plass. Før gården finnes er det ingen arbeidsplass, ingen landproduksjon og intet matforbruk.

`found_settlement` krever eget startskip, en kjent gyldig plass og minst 5 tømmer om bord. Tømmeret trekkes fra lasten og blir ikke liggende på land. Langhuset settes til nivå 1. De 5 avlingene losses til lageret én gang. Samme skip og samme familie blir igjen. Et avslag endrer verken last, nivå eller terreng. Nivå 0 før grunnleggelse. Kapasitet og oppgradering kommer i #184.

Bonden åpnes fortsatt ved grunnleggelse. Den overgangen fjernes når arbeidsplassene blir betalt (#185).

En gammel lagring der søkeren ikke har tømmer i lasten, får denne lasten én gang, og annet landlager enn ære nullstilles. En lagring som allerede har tømmeret, lastes uendret.

Tallene står i `FoundingService` (`START_CROPS`, `HOUSE_LUMBER`).
