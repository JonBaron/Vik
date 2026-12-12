# Sølv og markedet (#186)

Sølv (`silver`) er en ikke-negativ heltallssaldo på eieren, vist som Sølv. Ny gård og gammel lagring uten feltet starter på 0. Ære konverteres ikke. Sølv er ikke last, ikke produksjon, ikke byttevare og ikke plyndringsgods. Det finnes én saldo, `player.resources.silver`. Den skrives også i `family_states` slik at alle bygder beholder den.

Det er ett marked bortenfor havet. Alle spillere ser samme pris. Prisen leser ikke lagrene deres. De ti ordinære varene kan kjøpes og selges der, mat inkludert. Ære og sølv er ikke varer. Grunnpris B er 2 for tømmer, avling, fisk, ull og myrmalm, 4 for planker, stoff, jern og skipsdeler, og 8 for seil.

P = clamp(B + trunc(press/5), 1, 3B), trunc mot null. Markedet kjøper fra skipet for max(1, P−1) og selger for P+1. Etter hver solgte enhet synker presset med 1, etter hver kjøpte stiger det med 1, innen [5(1−B), 10B]. En gang per måned går presset ett steg mot 0. Avvist ordre og lokal handel endrer det ikke.

`quote` summerer enhetene på en kopi. `execute` sjekker skip, eier, fase, last og saldo før noe flyttes, og committer kopien samlet. Flere ordre samme tur gir samme sum og sluttpris som én ordre. Spreaden gjør at kjøp og salg av samme vare samme tur ikke gir sølvgevinst. Tilbud og etterspørsel er ubegrenset. Ingen renter, skatter eller annen valuta.

Skipet må stå i fasen `at_market`. Inntil markedsreisen (#13) finnes det ingen vanlig inngang; tester setter fasen selv. Gården kan ikke handle. Varene går mellom markedet og skipets last. Sølvet går til og fra eierens saldo.

Lokal nytte er den gamle knapphetsfaktoren (0,2–3,0) ganger offentlig P. Den globale lagerfaktoren er borte. Press og siste behandlete tur ligger i flåtelagringen. Skipets markedsfase lagres på skipet.
