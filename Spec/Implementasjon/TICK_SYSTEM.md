# Tick-system

## Oversikt

Tick-systemet er hjertet av FJORD. Det sikrer at spillet kjører kontinuerlig, uavhengig av om spilleren er online.

## Tick-definisjon

| Parameter | Verdi | Merknad |
|-----------|-------|---------|
| **Tick-intervall** | 1 time realtime | Konfigurerbart |
| **Spilltid per tick** | 1 uke | Konfigurerbart |
| **Ticks per sesong** | ~13 | 3 måneder |
| **Ticks per år** | ~52 | 1 år |

## Tick-prosessering

### Hovedloop

```typescript
async function processTick(tickNumber: number): Promise<void> {
  const startTime = Date.now();
  
  // 1. Hent alle landsbyer som trenger oppdatering
  const villages = await getActiveVillages();
  
  // 2. Prosesser hver landsby
  for (const village of villages) {
    await processVillageTick(village, tickNumber);
  }
  
  // 3. Prosesser globale systemer
  await processMarkets(tickNumber);
  await processExpeditions(tickNumber);
  
  // 4. Logg statistikk
  const duration = Date.now() - startTime;
  logTickStats(tickNumber, villages.length, duration);
}
```

### Landsby-tick

```typescript
async function processVillageTick(
  village: Village, 
  tickNumber: number
): Promise<void> {
  
  // Beregn hvor mange ticks som har passert
  const ticksMissed = tickNumber - village.lastTickProcessed;
  
  // Catchup: prosesser hver tick sekvensielt
  for (let i = 0; i < ticksMissed; i++) {
    await processSingleTick(village);
  }
  
  // Oppdater siste prosesserte tick
  village.lastTickProcessed = tickNumber;
  await saveVillage(village);
}
```

### Enkelt tick-prosessering

```typescript
async function processSingleTick(village: Village): Promise<void> {
  
  // 1. PRODUKSJON
  const production = calculateProduction(village);
  applyProduction(village, production);
  
  // 2. FORBRUK
  const consumption = calculateConsumption(village);
  applyConsumption(village, consumption);
  
  // 3. BYGGING
  progressBuildProjects(village);
  
  // 4. FORSKNING
  progressResearch(village);
  
  // 5. VEDLIKEHOLD
  applyWear(village);
  
  // 6. BEFOLKNING
  updatePopulation(village);
  
  // 7. MORAL
  updateMorale(village);
  
  // 8. SESONG
  advanceSeason(village);
  
  // 9. HENDELSER
  generateEvents(village);
}
```

## Produksjonsberegning

```typescript
function calculateProduction(village: Village): Production {
  const season = village.currentSeason;
  const assignments = village.workerAssignments;
  const buildings = village.buildings;
  
  const production: Production = {};
  
  // Tømmer
  const lumberjacks = assignments.lumberjacks;
  const axeBonus = hasTechnology(village, 'iron_axe') ? 1.5 : 1.0;
  const seasonMod = SEASON_MODIFIERS[season].logging;
  production.timber = lumberjacks * BASE_RATES.lumber * axeBonus * seasonMod;
  
  // Fiske
  const fishers = assignments.fishers;
  const boatBonus = countBoats(village) > 0 ? 1.5 : 1.0;
  production.fish = fishers * BASE_RATES.fishing * boatBonus * SEASON_MODIFIERS[season].fishing;
  
  // ... andre ressurser
  
  return production;
}
```

## Forbruksberegning

```typescript
function calculateConsumption(village: Village): Consumption {
  const pop = village.population;
  const season = village.currentSeason;
  
  const consumption: Consumption = {
    // Mat: alle må spise
    food: pop.total * CONSUMPTION_RATES.food,
    
    // Brensel: kun om vinteren
    fuel: season === 'WINTER' 
      ? countHouseholds(village) * CONSUMPTION_RATES.winterFuel 
      : 0,
    
    // Vedlikehold (abstrakt)
    maintenance: countBuildings(village) * CONSUMPTION_RATES.maintenance,
  };
  
  return consumption;
}
```

## Sesong-progresjon

```typescript
const TICKS_PER_SEASON = 13;

function advanceSeason(village: Village): void {
  village.ticksInSeason = (village.ticksInSeason || 0) + 1;
  
  if (village.ticksInSeason >= TICKS_PER_SEASON) {
    village.ticksInSeason = 0;
    
    const seasons: Season[] = ['SPRING', 'SUMMER', 'FALL', 'WINTER'];
    const currentIndex = seasons.indexOf(village.currentSeason);
    const nextIndex = (currentIndex + 1) % 4;
    
    village.currentSeason = seasons[nextIndex];
    
    // Nytt år?
    if (nextIndex === 0) {
      village.currentYear += 1;
      generateYearlyReport(village);
    }
    
    // Sesong-hendelser
    generateSeasonEvents(village);
  }
}
```

## Catch-up mekanikk

Når en spiller logger inn etter lang tid:

```typescript
async function handlePlayerLogin(villageId: string): Promise<LoginReport> {
  const village = await getVillage(villageId);
  const currentTick = getCurrentTickNumber();
  const ticksMissed = currentTick - village.lastTickProcessed;
  
  // Prosesser alle ticks
  // (kan optimaliseres for store catch-ups)
  for (let i = 0; i < ticksMissed; i++) {
    await processSingleTick(village);
  }
  
  // Generer rapport
  const report = generateLoginReport(village, ticksMissed);
  
  return report;
}
```

### Optimalisering for lang fravær

```typescript
const MAX_DETAILED_TICKS = 168; // 1 uke realtime

async function processLongAbsence(village: Village, ticks: number): Promise<void> {
  if (ticks <= MAX_DETAILED_TICKS) {
    // Prosesser normalt
    for (let i = 0; i < ticks; i++) {
      await processSingleTick(village);
    }
  } else {
    // Forenklet prosessering for lange perioder
    const summary = calculateAbsenceSummary(village, ticks);
    applyAbsenceSummary(village, summary);
  }
}
```

## Hendelser

```typescript
interface GameEvent {
  type: EventType;
  tick: number;
  severity: 'info' | 'warning' | 'critical';
  message: string;
  data: Record<string, any>;
}

enum EventType {
  RESOURCE_DEPLETED = 'resource_depleted',
  BUILDING_COMPLETE = 'building_complete',
  SHIP_COMPLETE = 'ship_complete',
  EXPEDITION_RETURNED = 'expedition_returned',
  BIRTH = 'birth',
  DEATH = 'death',
  FAMINE = 'famine',
  DISEASE = 'disease',
  IMMIGRATION = 'immigration',
  TECHNOLOGY_UNLOCKED = 'technology_unlocked',
  SEASON_CHANGE = 'season_change',
  YEAR_CHANGE = 'year_change',
}

function generateEvents(village: Village): GameEvent[] {
  const events: GameEvent[] = [];
  
  // Sjekk kritiske tilstander
  if (village.resources.food <= 0) {
    events.push({
      type: EventType.FAMINE,
      tick: village.lastTickProcessed,
      severity: 'critical',
      message: 'Landsbyen sulter! Folk dør.',
      data: { population: village.population.total }
    });
  }
  
  // ... andre hendelser
  
  return events;
}
```

## Scheduling

### Cron-basert (enkel)

```
# Kjør tick-prosessering hver time
0 * * * * /usr/bin/node /app/scripts/process-tick.js
```

### Queue-basert (skalerbar)

```typescript
// Bull queue oppsett
const tickQueue = new Bull('tick-processing', {
  redis: REDIS_URL,
  defaultJobOptions: {
    attempts: 3,
    backoff: {
      type: 'exponential',
      delay: 1000,
    },
  },
});

// Scheduler
tickQueue.add(
  'process-tick',
  { tickNumber: getCurrentTick() },
  { repeat: { cron: '0 * * * *' } }
);

// Worker
tickQueue.process('process-tick', async (job) => {
  await processTick(job.data.tickNumber);
});
```
