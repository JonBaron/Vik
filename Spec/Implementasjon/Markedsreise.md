# Markedsreise (#13)

Et rigget skip med minst 3 rom kan dra på markedet bortenfor havet. Kommandoen er `market_voyage` med eksportvare, eksportmengde, importvare og importmaks. Begge mengdene er ikke-negative, og minst én er større enn null. En mengde over null krever en ordinær markedsvare, også mat. Ære og sølv er ikke varer.

Alt sjekkes før noe trekkes: eget skip hjemme, rigg, sesong, mannskap, lasteplass, varene på lageret og to mat i tillegg. Fisk tas først, så korn. Eksporteres mat, kommer forsyningen oppå den mengden. Mangler noe, blir lageret stående.

Skipet seiler til nærmeste kjente farbar kant. Deretter er det tre måneder på vei ut, én måned på markedet og tre måneder tilbake. Samme kant brukes på vei inn, og er den opptatt venter skipet. Hjemturen er en vanlig seilas. Skipet beholder id og mannskap. Utenfor kartet står det ikke i veien, synes ikke og kan ikke besøkes, fiske eller handle lokalt. Det er ingen ekstra risiko der ute. Vinterregelen som sender skip hjem gjelder ikke denne ferden.

På markedsmåneden selges eksporten én gang, deretter kjøpes så mye av importen som saldo, ledig last og importmaks tillater. Kjøpet bruker markedsnoteringen. Flagget settes i samme måned, så en lagring ikke handler en gang til. Ære kommer ved hjemkomst bare når det faktisk ble handlet.
