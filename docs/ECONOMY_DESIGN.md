# Multiverse Empire Tycoon - Economy & Progression Model

## Core Philosophy
The progression curve follows an exponential yet rewarding power curve:
`EARN → INVEST → BUILD → UPGRADE → EXPAND → DOMINATE`

Starting Balance: **$1,000**
Tick Rate: **1.0 second server cycle**

## The 8 Progressive Business Industries

| Index | Industry | Unlock Cost | Base Revenue/sec | Prestige Tier Required | Theme & Speciality |
|---|---|---|---|---|---|
| 1 | Fashion & Clothing | $0 (Starter) | $15 / sec | 0 | Boutique, apparel racks, VIP fitting rooms |
| 2 | Restaurants & Cafes | $12,500 | $90 / sec | 0 | Artisan espresso, fine dining, drive-thrus |
| 3 | Shopping Malls | $75,000 | $450 / sec | 0 | Multi-level retail complexes, anchor tenants |
| 4 | Hotels & Luxury Resorts | $350,000 | $1,800 / sec | 1 | Penthouse suites, infinity pools, concierge |
| 5 | Modern Manufacturing | $1,500,000 | $7,200 / sec | 1 | Robotic assembly lines, automated packaging |
| 6 | Automobile Companies | $7,500,000 | $32,000 / sec | 2 | Showrooms, EV supercharging, hypercar displays |
| 7 | Commercial Real Estate | $35,000,000 | $140,000 / sec | 2 | High-rise skyscrapers, corporate headquarters |
| 8 | Quantum Tech Companies | $180,000,000 | $650,000 / sec | 3 | Server farms, AI labs, satellite communications |

## Upgrade Mathematics

For any building or business tier `n`:
- **Upgrade Cost**: `Cost(n) = BaseCost * (1.18 ^ n)`
- **Revenue Multiplier**: `Multiplier(n) = 1 + (n * 0.25) + Floor(n / 10) * 0.50`
- **Employee Efficiency**:
  - Cashier / Worker: Reduces collection delay by 15%
  - Floor Manager: Automates customer throughput (+20% gross revenue)
  - Executive Director: +50% total business revenue, cuts maintenance by 10%
  - **Employee Wages**: 4% to 8% of gross business revenue deducted hourly/per tick to balance passive idle gameplay.

## Reputation & Prestige Mechanics
- **Reputation**: Accrues at `1 Rep per $1,000 earned`. Unlocks aesthetic plot themes, luxury vehicle props, and prestigious titles.
- **Prestige Formula**:
  - Requires: Minimum $1,000,000 lifetime net worth.
  - Formula: `PrestigePoints = Floor(10 * Sqrt(LifetimeEarnings / 1,000,000))`
  - Each Prestige Point confers a permanent **+5% Global Income Multiplier** and unlocks advanced industries (Hotels at Tier 1, Auto/Real Estate at Tier 2, Tech at Tier 3).
