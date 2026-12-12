## Seiling og utforskning

Gjelder spillernes egne skip, styrt av AI-en. Utenlandske skip bruker fortsatt den gamle
nabosøkingen.

- Hastighet (#116): seilskip (`has_rig`, 3+ rom) seiler `ShipUnit.SAIL_TILES_PER_TURN` (6) ruter
  per tur. Robåter bruker `ROW_TILES_PER_TURN` (3) når gården også eier et seilskip; en enslig
  færing / urigget startbåt beholder seilfart (søk og tidlig fiske). `TASK_SEEK` er alltid seilfart.
  Robåtens lokalradius 8 er fiskebåndet (`FishingRules`). Hjemreise er alltid tillatt. Fremmede
  skip beholder egen navigasjon. En rute kan svinge, så skipet kommer seg rundt nes og ut av fjorder.
- Ruten planlegges bare over vann eieren kjenner (`ExplorationNavigation.plan_route`), og strammes inn
  til så få rette etapper som mulig. Skipet oppdager alt det passerer, ikke bare der det stopper.
  Etappene ligger i `ShipUnit.last_route`, og visningen seiler skipet gjennom hjørnene.
- Et skip eieren ser, eller et eget skip, kan gjøre at ruten stopper før. Et skip utenfor synsvidde
  er ikke med i planleggingen. Ligger det likevel på stoppet, avvises turen. Ruten søkes ikke på
  nytt i det ekte kartet, og avvisningen skrives ikke inn i kunnskapen. Samme regel gjelder
  avgangsruten ved gården og valg av fiskefelt. Et ukjent samfunn er ikke et seilingsmål. Kontakt
  gir identitet og oppgitt hjem, ikke den andres kart.

### Kontaktdekning (#133)

`tools/simulate.sh --seed 1,2,3,42,777 --turns 600` på denne endringen. Motorreglene holdt.
#113 har ikke et innskrevet baseline ennå. Tabellen i `Fiske.md` hadde i snitt 0,6 av 5 bygder
uten kontakt etter 50 år. Her er snittet 0,2. Seed 42 er den dårligste: Ragnarr utforsker 1352
ruter og møter ingen. Seed 3 møtes alt i de første turene, fordi bygdene ligger nær hverandre.
Blant bygder som møter noen, er første kontakt i snitt tur 194 og senest tur 541. Geografien
kan fortsatt hindre kontakt. Fremmede skip beholder den gamle navigasjonen (#116).
- Mål for utforskning (`choose_frontier`): kjent vann der skipet vil se ukjente ruter. Skipet holder
  på målet (`ShipUnit.explore_target`) til det er utforsket, i stedet for å velge nærmeste kant på
  nytt hver tur. Mål langt fra hjemmet foretrekkes (`OUTWARD_WEIGHT`), og skip fra samme bygd unngår
  hverandres mål (`SPREAD_PENALTY`), så de sprer seg.

### Visning av oppdagelse (#81)

`WorldExplorationFog` lager én tekstur med én tekstel per rute: 0 = uoppdaget, 0,5 = oppdaget og
1 = synlig nå. Terreng, vann og trebillboards leser den gjennom `shaders/exploration_fog.gdshaderinc`:

- Uoppdaget land og sjø dekkes av et ubelyst skydekke som er generert med støy og driver sakte. Det
  skjuler både relieff og silhuett, og erstatter den svarte flaten.
- Skymønsteret ligger på et flatt dekke i havnivå (#86). Hver piksel henter mønster og opasitet der
  synslinjen fra kameraet krysser dekket, ikke der den treffer bakken. En ås og havet bak den får
  dermed nøyaktig samme farge, så verken åsrygger, kystlinje eller skråninger med strukket støy
  vises. Dekket tones ut i himmelen mellom 1700 og 2300 m fra kameraet, før kameraets `far` på 2500 m,
  og fjerne åser står derfor ikke som silhuett mot himmelen.
- Støyen bruker en hash uten `sin()`, som ellers mister presisjon på noen GPU-er og gir striper. Hver
  oktav er rotert, så rutenettet i verdistøyen ikke danner firkanter.
- Oppdagede ruter som ingen ser nå, er dempet til 55 % lysstyrke og litt avfarget.
- Teksturen filtreres lineært mellom rutene, og kanten forskyves med skystøyen. Overgangene blir
  derfor myke og ujevne i stedet for firkantede. Skykanten ligger på den uoppdagede siden, så
  oppdagede ruter holdes klare.
- Observatørmodus slår tåken av. Den velges bare eksplisitt i perspektivvelgeren (#85). Følger man et
  skip med 1–9 eller 0 i et AI-spill, byttes det til eierens perspektiv. Fremmede skip og skip uten
  kjent eier beholder perspektivet, og et fremmed skip som perspektivet ikke ser, kan ikke følges.
  ESC avslutter følging og førsteperson uten å bytte perspektiv. `tests/test_world_perspective_fog.gd`
  trykker alle skipstastene og ESC i verden og sjekker at tåken holdes på.
- Et AI-spill starter i perspektivet til spiller 1 med kameraet over gården (#87). Valget holdes
  over turer, og når skip bygges eller forsvinner, til man velger en annen spiller eller observatør.
  Velger man en spiller i velgeren, flyr kameraet til gården. G går til gården i perspektivet, også
  når spilleren ikke har skip. Kameraet følger et skip bare når man trykker skipstasten, og da
  følger det det skipet; det velges ikke automatisk blant eierens skip.

## Tester

- `test_exploration_navigation`: ruter med svinger, fart per tur, stopp før et skip i sikte, at et
  skjult skip ikke forkorter ruten, at en avkortet rute ikke går over land, og valg av utforskningsmål.
- `test_exploration_knowledge`: to isolerte kart, lagring uten å blande dem, kontakt som ikke blir
  terreng, og observatør som ikke endrer noen av kartene.
