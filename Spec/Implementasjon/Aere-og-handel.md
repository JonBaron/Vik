# Ære og byttehandel (#103, del A)

Ære er kollektiv, ikke valuta. Den produseres ikke av en arbeidsplass. Fremmede skip fører fysiske varer, og handel validerer lager, last og kapasitet før overføring. Mat handles ikke lokalt. Grunnprisene er de offentlige markedsprisene (2 for råvarer, 4 for bearbeidet, 8 for seil). Når sølv rekker til minst én enhet, brukes gjeldende offentlige pris uten påslag. Ellers brukes varebytte etter forholdet mellom grunnprisene. Se Marked.md og Handel.md.

Hjemkomst gir høyeste av fiske med fangst (1), oppdagelse av nye ruter (2) og gjennomført handel (3). Første faktiske kontakt gir 5 til den besøkende bygda. En ferds belønningsmarkør lagres, og nullstilles ved ny avreise. Gamle lagringer uten markør får ikke tilbakevirkende belønning. Gamle honor-lagre nullstilles ved innlasting uten settlement_honor-felt; honor i skipslast forkastes. Nytt settlement_honor-felt lagrer ære for alle bygder.

`SlotJarl` er byttet ut med `SlotSailmaker` (#115). Langhuset står. Seilmakeren syr seilenheter av stoff: 2 stoff per enhet, høyst 2 per måned. Uten nok stoff skjer ingenting. En gammel lagring som hadde `SlotJarl` bemannet, får `SlotSailmaker` i stedet. Ære vises fortsatt som beholdning, ikke som lønn.

50-års sjekk (seeds 1, 2, 3, 42 og 777, 600 måneder, fem bygder): motorreglene holdt, og ære bare økte. Sluttbeholdning per bygd lå mellom 14 og 556. Det er en sjekk av at ære samles fra ferder og ikke brukes som betaling, ikke en balanse av seilskip. 100-års sammenligning og flåtebalanse hører til senere deler.

Nye hushold (#117). Grunnleggerfamilien står uten ære. Et nytt hushold krever minst 3 ære (`FamilyDemographics.NEW_HOUSEHOLD_HONOR`), enten ekteparet stifter det eller bygda tar imot nybyggere. Æren brukes ikke opp. Matbuffer og slektskap er uendret. Lav ære oppløser ingen familie som allerede finnes. Ekteskap inn i et hushold som har barn, krever ikke ære og gir ikke en ny familie. Kjente naboer følger samme krav; ukjente bygder er ikke kandidater. Seilskipets æreterskel hører til senere. 50-årssjekk (seeds 1, 2, 3, 42 og 777, 600 måneder): 24 av 25 bygder vokser. Den ene som dør hadde allerede passert 3 ære. Terskelen beholdes.

Seilmakeren (#115) endrer ikke skipsbygging, rigg eller æreterskel. Seilrigg og flåtestrategi gjenstår.
