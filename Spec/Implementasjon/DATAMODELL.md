# Datamodell

## Hovedentiteter

### Village (Landsby)

```typescript
interface Village {
  id: string;
  ownerId: string;
  name: string;
  
  // Tid
  createdAt: Date;
  currentYear: number;          // Spillår (starter ~500)
  currentSeason: Season;        // VÅR, SOMMER, HØST, VINTER
  lastTickProcessed: number;    // Tick-nummer
  
  // Ressurser
  resources: ResourceStorage;
  
  // Befolkning
  population: Population;
  workerAssignments: WorkerAssignments;
  
  // Bygninger
  buildings: Building[];
  buildQueue: BuildProject[];
  
  // Skip
  ships: Ship[];
  shipyard: ShipProject | null;
  
  // Teknologi
  technologies: TechnologyState;
  researchQueue: ResearchProject | null;
  
  // Ekspedisjoner
  activeExpeditions: Expedition[];
  
  // Statistikk
  stats: VillageStats;
}
```

### ResourceStorage

```typescript
interface ResourceStorage {
  // Primære
  timber_softwood: number;
  timber_hardwood: number;  // Eik
  stone: number;
  iron: number;
  silver: number;
  
  // Mat
  fish: number;
  grain: number;
  meat: number;
  vegetables: number;
  
  // Foredlede
  planks: number;
  nails: number;
  rope: number;
  wool: number;
  yarn: number;
  sailcloth: number;
  tar: number;
  
  // Kapasiteter
  storageCapacity: StorageCapacity;
}

interface StorageCapacity {
  food: number;
  timber: number;
  stone: number;
  iron: number;
  general: number;
}
```

### Population

```typescript
interface Population {
  total: number;
  
  // Etter alder
  children: number;      // 0-12
  youth: number;         // 12-16
  adults: number;        // 16-50
  elderly: number;       // 50+
  
  // Arbeidsføre
  availableWorkers: number;
  
  // Tilstand
  morale: number;        // 0-100
  health: number;        // 0-100
  
  // Vekst
  births: number;        // Siste år
  deaths: number;        // Siste år
  immigrants: number;    // Siste år
}

interface WorkerAssignments {
  lumberjacks: number;
  miners: number;
  fishers: number;
  farmers: number;
  herders: number;
  hunters: number;
  gatherers: number;
  builders: number;
  smiths: number;
  carpenters: number;
  spinners: number;
  weavers: number;
  ropemakers: number;
  tarburners: number;
  idle: number;
}
```

### Building

```typescript
interface Building {
  id: string;
  type: BuildingType;
  level: number;
  
  // Tilstand
  wear: number;          // 0-100 (slitasje)
  damage: number;        // 0-100 (skade)
  
  // Produksjon
  efficiency: number;    // Beregnet fra wear/damage
  
  // Metadata
  builtAt: Date;
  lastRepaired: Date;
}

enum BuildingType {
  HUT = 'hut',
  LONGHOUSE = 'longhouse',
  GREAT_HALL = 'great_hall',
  SMITHY = 'smithy',
  WEAVING_HUT = 'weaving_hut',
  SPINNING_HUT = 'spinning_hut',
  BOATHOUSE = 'boathouse',
  GRANARY = 'granary',
  STOREHOUSE = 'storehouse',
  TEMPLE = 'temple',
  DOCK = 'dock',
  // ... flere
}
```

### Ship

```typescript
interface Ship {
  id: string;
  name: string;
  type: ShipType;
  
  // Kvalitet
  quality: ShipQuality;
  
  // Tilstand
  wear: number;
  
  // Kapasitet
  crewCapacity: number;
  cargoCapacity: number;
  
  // Status
  status: ShipStatus;
  currentExpedition: string | null;
}

enum ShipType {
  DUGOUT = 'dugout',
  ROWBOAT = 'rowboat',
  FAERING = 'faering',
  KNARR = 'knarr',
  SNEKKJA = 'snekkja',
  SKEID = 'skeid',
  DRAKKAR = 'drakkar',
}

interface ShipQuality {
  durability: number;    // 0-100
  speed: number;         // 0-100
  seaworthiness: number; // 0-100
  maneuverability: number; // 0-100
}

enum ShipStatus {
  DOCKED = 'docked',
  AT_SEA = 'at_sea',
  UNDER_REPAIR = 'under_repair',
  UNDER_CONSTRUCTION = 'under_construction',
}
```

### Expedition

```typescript
interface Expedition {
  id: string;
  shipId: string;
  type: ExpeditionType;
  
  // Reise
  destination: Destination;
  departedAt: number;      // Tick-nummer
  estimatedReturn: number; // Tick-nummer
  
  // Mannskap
  crewCount: number;
  warriors: number;
  
  // Last
  outgoingCargo: Cargo;
  
  // Status
  status: ExpeditionStatus;
  
  // Resultat (fylles inn ved retur)
  result: ExpeditionResult | null;
}

enum ExpeditionType {
  TRADE = 'trade',
  FISHING = 'fishing',
  EXPLORATION = 'exploration',
  RAID = 'raid',
}

enum ExpeditionStatus {
  OUTBOUND = 'outbound',
  AT_DESTINATION = 'at_destination',
  RETURNING = 'returning',
  COMPLETED = 'completed',
  LOST = 'lost',
}
```

### TechnologyState

```typescript
interface TechnologyState {
  unlocked: string[];           // Liste av opplåste teknologier
  inProgress: ResearchProject | null;
  experience: TechExperience;   // Erfaring per kategori
}

interface ResearchProject {
  technologyId: string;
  progress: number;             // 0-100
  workersAssigned: number;
  startedAt: number;            // Tick
}

interface TechExperience {
  woodworking: number;
  metalworking: number;
  textiles: number;
  shipbuilding: number;
  farming: number;
  sailing: number;
}
```

## Database-skjema (PostgreSQL)

```sql
-- Hovedtabeller
CREATE TABLE users (
  id UUID PRIMARY KEY,
  email VARCHAR(255) UNIQUE NOT NULL,
  created_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE villages (
  id UUID PRIMARY KEY,
  owner_id UUID REFERENCES users(id),
  name VARCHAR(100) NOT NULL,
  created_at TIMESTAMP DEFAULT NOW(),
  current_year INT DEFAULT 500,
  current_season VARCHAR(20) DEFAULT 'SPRING',
  last_tick INT DEFAULT 0,
  resources JSONB NOT NULL DEFAULT '{}',
  population JSONB NOT NULL DEFAULT '{}',
  worker_assignments JSONB NOT NULL DEFAULT '{}',
  technology_state JSONB NOT NULL DEFAULT '{}'
);

CREATE TABLE buildings (
  id UUID PRIMARY KEY,
  village_id UUID REFERENCES villages(id),
  type VARCHAR(50) NOT NULL,
  level INT DEFAULT 1,
  wear INT DEFAULT 0,
  damage INT DEFAULT 0,
  built_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE ships (
  id UUID PRIMARY KEY,
  village_id UUID REFERENCES villages(id),
  name VARCHAR(100),
  type VARCHAR(50) NOT NULL,
  quality JSONB NOT NULL,
  wear INT DEFAULT 0,
  status VARCHAR(50) DEFAULT 'docked'
);

CREATE TABLE expeditions (
  id UUID PRIMARY KEY,
  village_id UUID REFERENCES villages(id),
  ship_id UUID REFERENCES ships(id),
  type VARCHAR(50) NOT NULL,
  destination JSONB NOT NULL,
  departed_at INT NOT NULL,
  estimated_return INT NOT NULL,
  status VARCHAR(50) DEFAULT 'outbound',
  crew_count INT NOT NULL,
  outgoing_cargo JSONB,
  result JSONB
);

CREATE TABLE events (
  id UUID PRIMARY KEY,
  village_id UUID REFERENCES villages(id),
  tick INT NOT NULL,
  type VARCHAR(50) NOT NULL,
  data JSONB,
  created_at TIMESTAMP DEFAULT NOW()
);

-- Indekser
CREATE INDEX idx_villages_owner ON villages(owner_id);
CREATE INDEX idx_buildings_village ON buildings(village_id);
CREATE INDEX idx_expeditions_village ON expeditions(village_id);
CREATE INDEX idx_expeditions_status ON expeditions(status);
CREATE INDEX idx_events_village_tick ON events(village_id, tick);
```

## Konfigurasjon

All balansering lagres i konfigurasjonsfiler:

```typescript
// config/gameplay.json
{
  "tick": {
    "intervalMs": 3600000,  // 1 time
    "gameWeeksPerTick": 1
  },
  "production": {
    "lumberjack": {
      "base": 2,
      "perLevel": 0.5
    },
    // ...
  },
  "consumption": {
    "foodPerPerson": 1,
    "fuelPerHouseholdWinter": 2
  },
  // ...
}
```
