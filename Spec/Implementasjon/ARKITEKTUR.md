# Teknisk arkitektur

## Oversikt

FJORD er et idle/incremental spill som kjører i realtime. Dette krever en arkitektur der spillogikken kjører på en server, uavhengig av klienten.

## Systemkomponenter

```
┌─────────────────────────────────────────────────────────────┐
│                         KLIENTER                            │
├─────────────┬─────────────┬─────────────┬─────────────────┤
│   Web App   │  Mobile iOS │ Mobile And. │   Desktop       │
│  (React?)   │  (Native?)  │  (Native?)  │   (Electron?)   │
└──────┬──────┴──────┬──────┴──────┬──────┴────────┬────────┘
       │             │             │               │
       └─────────────┴──────┬──────┴───────────────┘
                            │
                      [HTTPS/WSS]
                            │
       ┌────────────────────▼────────────────────┐
       │              API GATEWAY                │
       │         (Auth, Rate Limiting)           │
       └────────────────────┬────────────────────┘
                            │
       ┌────────────────────▼────────────────────┐
       │            GAME SERVER                  │
       │    (Spillogikk, Tick-prosessering)      │
       └────────────────────┬────────────────────┘
                            │
       ┌────────────────────▼────────────────────┐
       │              DATABASE                   │
       │     (Spilltilstand, Brukerdata)         │
       └─────────────────────────────────────────┘
```

## Server-arkitektur

### Game Server

Ansvar:
- Prosessere game ticks for alle aktive landsbyer
- Beregne ressursproduksjon
- Håndtere ekspedisjoner
- Oppdatere spilltilstand

### Tick Worker

En bakgrunnsprosess som kjører periodisk:

```
TICK WORKER (kjører hvert tick-intervall)

1. Hent alle aktive landsbyer
2. For hver landsby:
   a. Beregn ressursproduksjon
   b. Oppdater byggeprosjekter
   c. Oppdater ekspedisjoner
   d. Sjekk mat/forbruk
   e. Oppdater befolkning
   f. Lagre ny tilstand
3. Prosesser markeder (globalt)
4. Logg tick-statistikk
```

### API-endepunkter

| Endpoint | Metode | Beskrivelse |
|----------|--------|-------------|
| `/api/village` | GET | Hent landsby-tilstand |
| `/api/village/workers` | POST | Oppdater arbeiderfordeling |
| `/api/village/build` | POST | Start byggeprosjekt |
| `/api/village/research` | POST | Start forskning |
| `/api/expedition` | POST | Start ekspedisjon |
| `/api/expedition/:id` | GET | Hent ekspedisjonsstatus |
| `/api/market` | GET | Hent markedspriser |
| `/api/events` | GET | Hent hendelser siden sist |

## Klient-arkitektur

### Tilstandshåndtering

Klienten cacher lokal kopi av spilltilstanden:
- Synkroniserer med server ved oppstart
- Mottar push-oppdateringer via WebSocket
- Optimistisk UI for umiddelbar respons

### Visning

```
HOVEDVISNING
├── Landsbyoversikt (kart/diorama)
├── Ressurspanel (topp)
├── Arbeiderfordeling (side)
├── Byggemeny (side)
├── Ekspedisjoner (panel)
└── Hendelseslogg (bunn)
```

## Teknologivalg (forslag)

### Backend
- **Språk:** TypeScript (Node.js) eller Rust
- **Database:** PostgreSQL (relasjonell, ACID)
- **Cache:** Redis (session, hurtig data)
- **Meldingskø:** Bull/BullMQ eller liknende for tick-jobber

### Frontend
- **Web:** React + TypeScript
- **State:** Zustand eller Redux
- **Grafikk:** Canvas/WebGL eller SVG

### Infrastruktur
- **Hosting:** Cloud (AWS, GCP, Azure)
- **CI/CD:** GitHub Actions
- **Monitorering:** Prometheus + Grafana

## Skalerbarhet

### Horisontal skalering

For å håndtere mange spillere:
- Shard landsbyer på flere tick-workers
- Hver worker håndterer et sett med landsbyer
- Database-sharding om nødvendig

### Tick-optimalisering

```
STRATEGI: Batch-prosessering

I stedet for å prosessere én landsby om gangen:
1. Last alle aktive landsbyer i minnet
2. Beregn alle produksjonsendringer parallelt
3. Batch-skriv til database
4. Publiser events
```

## Sikkerhet

### Autentisering
- OAuth2/OpenID Connect
- JWT-tokens
- Refresh-token rotasjon

### Autorisasjon
- Spillere kan bare endre egen landsby
- Rate limiting på alle endepunkter
- Input-validering

### Anti-juks
- All spillogikk kjører på server
- Klient kan ikke manipulere tilstand
- Logging av mistenkelig aktivitet
