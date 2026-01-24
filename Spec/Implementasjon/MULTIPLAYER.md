# Multiplayer-arkitektur

## Oversikt

FJORD har en **indirekte** multiplayer-modell. Spillere interagerer ikke direkte med hverandre, men påvirker samme verden gjennom markeder og ekspedisjoner.

## Designprinsipper

### Ingen direkte konflikt
- Ingen angrep på andre spilleres landsbyer
- Ingen sanntids-PvP
- Ingen chat (reduserer toksisitet)

### Delt økonomi
- Felles markeder med tilbud/etterspørsel
- Spilleres handelsaktivitet påvirker priser
- Indirekte konkurranse

### Asynkron interaksjon
- Spillere trenger ikke være online samtidig
- Alt skjer gjennom game ticks
- Ingen ventetid på andre spillere

## Markeder

### Markedsmekanikk

```typescript
interface Market {
  id: string;
  name: string;
  location: string;
  
  // Priser oppdateres hver tick
  prices: MarketPrices;
  
  // Historikk
  priceHistory: PriceHistory[];
  
  // Tilgjengelig volum
  supply: SupplyLevels;
  demand: DemandLevels;
}

interface MarketPrices {
  [resourceId: string]: {
    buyPrice: number;   // Pris for å kjøpe
    sellPrice: number;  // Pris du får for å selge
    spread: number;     // Forskjell (markedsmargin)
  };
}
```

### Prisberegning

```typescript
function calculateMarketPrices(market: Market): MarketPrices {
  const prices: MarketPrices = {};
  
  for (const resource of TRADEABLE_RESOURCES) {
    const supply = market.supply[resource];
    const demand = market.demand[resource];
    
    // Grunnpris
    const basePrice = BASE_PRICES[resource];
    
    // Justert pris basert på tilbud/etterspørsel
    const ratio = demand / Math.max(supply, 1);
    const adjustedPrice = basePrice * Math.pow(ratio, 0.3);
    
    // Markedsmargin
    const spread = adjustedPrice * MARKET_SPREAD;
    
    prices[resource] = {
      buyPrice: adjustedPrice + spread,
      sellPrice: adjustedPrice - spread,
      spread: spread * 2,
    };
  }
  
  return prices;
}
```

### Handelseffekt

Når spillere handler, påvirkes markedet:

```typescript
async function executeTrade(
  market: Market,
  trade: TradeOrder
): Promise<TradeResult> {
  
  // Oppdater supply/demand
  if (trade.type === 'sell') {
    market.supply[trade.resource] += trade.quantity;
  } else {
    market.demand[trade.resource] += trade.quantity;
    market.supply[trade.resource] -= trade.quantity;
  }
  
  // Priser oppdateres ved neste tick
  
  return { success: true, executedPrice: currentPrice };
}
```

## Raid-mål

### NPC-lokasjoner

De fleste raid-mål er NPC-styrte:

```typescript
interface RaidTarget {
  id: string;
  name: string;
  type: TargetType;
  
  // Vanskelighetsgrad
  difficulty: 'easy' | 'medium' | 'hard' | 'legendary';
  
  // Potensiell belønning
  lootTable: LootTable;
  
  // Forsvar
  defenseLevel: number;
  
  // Gjenoppbygging
  lastRaided: number;  // Tick
  recoveryRate: number;
}

enum TargetType {
  MONASTERY = 'monastery',    // Rikt, svakt forsvar
  TRADING_POST = 'trading_post',
  VILLAGE = 'village',
  TOWN = 'town',
  FORTRESS = 'fortress',      // Vanskelig, stor belønning
}
```

### Spillergenererte mål

Forlatte spillerlandsbyer kan bli raid-mål:

```typescript
// Landsby blir "forlatt" etter lang inaktivitet
const ABANDONMENT_THRESHOLD = 168 * 4; // 4 uker uten innlogging

async function checkForAbandonedVillages(): Promise<void> {
  const abandoned = await findAbandonedVillages(ABANDONMENT_THRESHOLD);
  
  for (const village of abandoned) {
    await convertToRaidTarget(village);
  }
}
```

## Leaderboards

### Rangeringskategorier

```typescript
interface Leaderboards {
  wealth: LeaderboardEntry[];       // Total ressursverdi
  population: LeaderboardEntry[];   // Befolkningsstørrelse
  ships: LeaderboardEntry[];        // Antall/kvalitet skip
  expeditions: LeaderboardEntry[]; // Vellykkede ekspedisjoner
  raiding: LeaderboardEntry[];      // Raid-bytte
  trading: LeaderboardEntry[];      // Handelsvolum
  technology: LeaderboardEntry[];   // Opplåste teknologier
}

interface LeaderboardEntry {
  villageId: string;
  villageName: string;
  playerName: string;
  score: number;
  rank: number;
}
```

### Oppdatering

```typescript
// Oppdater leaderboards periodisk (ikke hver tick)
const LEADERBOARD_UPDATE_INTERVAL = 24; // Hver 24. tick (daglig)

async function updateLeaderboards(): Promise<void> {
  const villages = await getAllVillages();
  
  // Beregn scores
  const wealthScores = villages.map(v => ({
    villageId: v.id,
    score: calculateWealthScore(v),
  }));
  
  // Sorter og lagre
  await saveLeaderboard('wealth', wealthScores.sort((a, b) => b.score - a.score));
  
  // ... andre kategorier
}
```

## Allianser (fremtidig)

### Klan-konsept

```typescript
interface Clan {
  id: string;
  name: string;
  
  // Medlemmer
  members: ClanMember[];
  leader: string;  // villageId
  
  // Felles prosjekter
  sharedProjects: SharedProject[];
  
  // Statistikk
  totalWealth: number;
  totalPopulation: number;
}

interface ClanMember {
  villageId: string;
  role: 'leader' | 'elder' | 'member';
  joinedAt: Date;
  contributions: number;
}
```

### Felles prosjekter

```typescript
interface SharedProject {
  id: string;
  type: 'great_ship' | 'monument' | 'expedition';
  
  // Krav
  resourcesRequired: ResourceCost;
  resourcesContributed: ResourceCost;
  
  // Bidragsytere
  contributions: Contribution[];
  
  // Status
  status: 'active' | 'completed' | 'abandoned';
}
```

## Kommunikasjon

### Ingen chat

I stedet for chat, brukes forhåndsdefinerte meldinger:

```typescript
const PREDEFINED_MESSAGES = [
  { id: 'need_timber', text: 'Vi trenger mer tømmer!' },
  { id: 'need_iron', text: 'Vi trenger jern!' },
  { id: 'good_job', text: 'Godt jobbet!' },
  { id: 'ship_ready', text: 'Skipet er sjøklart!' },
  { id: 'raid_soon', text: 'Raid-sesong nærmer seg!' },
  { id: 'winter_coming', text: 'Vinteren kommer!' },
  // ...
];
```

### Hendelsesstrøm

Spillere kan se hva som skjer i klan/verden:

```typescript
interface WorldEvent {
  timestamp: Date;
  type: WorldEventType;
  message: string;
  
  // Anonymisert eller navngitt
  visibility: 'anonymous' | 'public';
}

// Eksempler:
// "En landsby i nord fullførte sitt første langskip"
// "Markedet i Birka har overskudd av jern"
// "Et vellykket raid mot Lindisfarne!"
```
