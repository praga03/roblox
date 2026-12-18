# Multiverse Empire Tycoon - Development Log

## Phase Tracking & Milestones

### Phase 1: Project Architecture and Configuration
- [x] Initialized Git repository and connected remote origin
- [x] Configured Rojo `default.project.json` mapping for ReplicatedStorage, ServerScriptService, StarterPlayerScripts, StarterGui, and Workspace
- [x] Established documentation: Architecture, Economy Design, and DevLog
- [x] Implemented Shared Configuration modules: `GameConfig`, `IndustriesConfig`, `BuildingCatalog`
- [x] Implemented Shared Utilities: `Formatters`, `Signal`, `Network`, `PlacementValidator`
- [x] Committed and pushed to `origin/main`

### Phase 2: City Environment and Plot System
- [x] Procedural Modern City generator: Asphalt avenues, sidewalks, realistic streetlights with point lights, landscaped trees, skyline backdrop towers
- [x] Modular Player Plots with physical foundations, claiming pads (ProximityPrompt), owner floating billboards, and SelectionBox borders
- [x] Server-side PlotService managing plot allocation (8 plots), reclamation on player leave, and plot-local coordinate conversion

### Phase 3: Economy and Currency
- [x] Server-authoritative EconomyService managing balances, starting cash ($1,000), revenue delta ticks, and employee wage expenses
- [x] Dynamic prestige calculations and net worth tracking (lifetime earnings, reputation accrual)
- [x] Server-to-client network synchronization with zero client trust (clients never submit balances)

### Phase 4: First Playable Business (Fashion & Clothing)
- [x] Procedural 3D building generator (body, glass upper, roof, door, neon trims, animated business signs) — no external model dependencies
- [x] Fashion Boutique obtainable from day one at $250 with $15/s revenue

### Phase 5: Purchasing and Building Systems
- [x] Hybrid building system: catalog purchase modal + freeform grid-snapped placement mode
- [x] Client holographic ghost preview (green valid / red invalid, ForceField material)
- [x] Server placement validation (ownership guard, plot bounds, AABB collision, industry unlock, affordability)
- [x] Rotation input (R key) and cancel (X key); rate-limited purchase requests

### Phase 6: Upgrades and Employees
- [x] UpgradeService with dynamic pricing formula `BaseCost * (1.18 ^ n)`, max level 25, revenue multiplier `1 + n*0.25 + floor(n/10)*0.5`
- [x] EmployeeService: 3 role tiers per industry (Worker/Manager/Director style) with passive revenue bonuses and per-tick wage deductions
- [x] Business level progression reflected in income calculations

### Phase 7: Multiple Industries
- [x] Full definition and unlock progression for all 8 industries:
  1. Fashion & Clothing (free starter)
  2. Restaurants & Cafes ($12.5K)
  3. Shopping Malls ($75K)
  4. Hotels & Resorts ($350K, Prestige 1)
  5. Manufacturing ($1.5M, Prestige 1)
  6. Automobile Companies ($7.5M, Prestige 2)
  7. Real Estate ($35M, Prestige 2)
  8. Technology Companies ($180M, Prestige 3)
- [x] 24 total buildings (3 per industry) with distinct palettes and descriptions
- [x] Empire modal with progressive unlock tree UI

### Phase 8: UI and Animations
- [x] Modern high-tech HUD: Cash pill (top), income per second, bottom nav bar (Build/Empire/Upgrades/Staff/Prestige)
- [x] Animated slide-in toast notifications with severity colors and Back easing
- [x] Modal windows: Building Catalog, Industries, Upgrades, Staff, Prestige — with hover animations, UICorner, UIStroke
- [x] Refresh-on-action modal pattern (data re-fetches after purchases)

### Phase 9: Data Persistence
- [x] DataService with DataStoreService, retry backoff (4 attempts, escalating delays), auto-save (120s cycle), BindToClose flush
- [x] Session protection: load failure NEVER overwrites data with defaults; player kicked after grace period instead
- [x] Schema migration support: missing fields merged from default profile on load
- [x] ProfileService RemoteFunction for client state reads

### Phase 10: Multiplayer Testing and Optimization
- [x] Plot isolation & ownership guards on all server mutations
- [x] Physical in-city leaderboard board updating every 30s + global OrderedDataStore net-worth reporting
- [x] Automated test suite (`tests/run_tests.luau`): 7 suites covering config integrity, economy curves, placement math, formatting, prestige math

### Phase 11: Monetization
- [x] Ethical MonetizationService: VIP pass detection, cash pack dev products via ProcessReceipt
- [x] Zero-ID passes safely skipped; no fake purchases; no pay-to-win mechanics

### Phase 12: Final Quality Assurance
- [x] Server bootstrap ordering (11 services), client bootstrap ordering (4 controllers)
- [x] Strict typing annotations across all modules
- [x] Pushed to GitHub `origin/main` (commit e061eba)
- [ ] In-Studio playtest pass (requires Roblox Studio — instructions in README)

### Playtest Debug Notes
- Root cause of "no HUD / no client output" in Studio: the long-lived Studio session was live-synced via `rojo serve` + Rojo plugin, which synced ServerScriptService and ReplicatedStorage but never delivered the client scripts under StarterPlayerScripts (that container was empty in the open session). The server booted; the client had nothing to run.
- Fix: client bootstrap and controllers moved to `src/ReplicatedFirst/Client/` (mapped to ReplicatedFirst). ClientMain is a LocalScript there and runs as soon as ReplicatedFirst replicates, independent of StarterPlayerScripts.
- Network now resolves the Remotes folder lazily (waits for the server-created folder on the client) because ReplicatedFirst scripts run before ReplicatedStorage children finish replicating.
- PlotController race-guard now retries GetProfileState for up to 20s in case PlotAssigned fired before the early client connected.
- Server logs [EconomyService] ClientReady from <name> on handshake and warns after 8s if the client never connects.

### Feature Update: One Store of Each Kind + Physical MULTIPLY Pad
- Placement now allows only ONE store of each building kind per player; duplicate purchases are rejected server-side ("You already own this store - step on its MULTIPLY pad to upgrade it").
- Existing saves with duplicate buildings are migrated on load: duplicates are merged into levels of the first copy (DataService.normalizeOwnedBusinesses).
- Each constructed store spawns a green neon MULTIPLY pad in front of its door (clamped inside the plot). Stepping on it (Touched) calls UpgradeService.handleUpgrade server-side with a 0.9s per-player cooldown: deducts the upgrade cost, increments Level, raises the revenue multiplier, regenerates the store taller with a floating "Lv.X • xN.NN income" badge, updates the pad label/cost, and fires the new BusinessUpgraded remote.
- BUILD catalog now refreshes from GetProfileState on every open and shows OWNED Lv.X instead of BUY for stores already built (first-open invisibility bug also fixed).
- UPGRADES modal: multiplier formula synced with server (1 + Lv*0.25 + floor(Lv/10)*0.5), MAX LEVEL (25) handling, and tip pointing to the in-world pad.
