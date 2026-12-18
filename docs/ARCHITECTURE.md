# Multiverse Empire Tycoon - System Architecture

## Overview
**Multiverse Empire Tycoon** is an enterprise-grade, server-authoritative multiplayer business empire simulation built for Roblox Studio using Luau and Rojo. The game blends high-engagement tycoon mechanics with deep tycoon-simulator strategy, featuring modular city plots, 8 progressive business industries, hybrid physical/grid building customization, server-authoritative economy simulation, dynamic employee automation, and robust session-locked DataStore persistence.

## Architectural Layers

```
+-------------------------------------------------------------+
|                  ReplicatedFirst (Client)                   |
|  - Client/ClientMain (Bootstrap LocalScript)                |
|  - Client/Controllers: UI, Building, Plot, Economy, Modals  |
+-------------------------------------------------------------+
                              |
                     RemoteEvents / Remotes
                              v
+-------------------------------------------------------------+
|                     ReplicatedStorage                       |
|  - Shared Config: GameConfig, IndustriesConfig, Catalog     |
|  - Shared Modules: Signal, Formatters, Network              |
+-------------------------------------------------------------+
                              ^
                              |
+-------------------------------------------------------------+
|                    ServerScriptService                      |
|  - ServerMain (Bootstrap)                                   |
|  - Core Services:                                           |
|      * DataService (Session locking, retry, backup)         |
|      * PlotService (Plot assignment, boundary enforcement)  |
|      * EconomyService (Server authority, ticks, offline)    |
|      * BusinessService (Industries, revenue, reputation)    |
|      * BuildingService (Hybrid placement, server check)     |
|      * UpgradeService (Multipliers, tiers, prestige)        |
|      * EmployeeService (Automation, salaries, efficiency)   |
|      * CityEnvironmentService (Procedural modern city map)  |
|      * LeaderboardService (Global/server statistics)        |
|      * MonetizationService (Ethical passes, boosts)         |
+-------------------------------------------------------------+
```

## Security & Server Authority Model
1. **Zero Client Trust on Finances**: The client never tells the server how much money it has or how much income to add. The server calculates all income per second via `EconomyService` and `BusinessService` delta-time ticks.
2. **Boundary & Collision Validation**: The building system validates all placement vectors on the server. Buildings must strictly lie within the player's claimed plot bounding box and cannot overlap existing placed structures.
3. **Data Integrity & Session Locking**: DataStore uses strict session-locking keys to prevent item/money duplication across simultaneous server joins. All saving includes retry backoff and fallback data safety.
4. **Rate Limiting & Remote Sanitization**: All network triggers check request validity, ownership, and rate limits to prevent exploit engine spam.

## Folder Structure
- `src/ReplicatedStorage/Shared/Config/` - Game constants, industry specs, upgrade matrices, building definitions.
- `src/ReplicatedStorage/Shared/Modules/` - Utilities (Formatters, Signal, Network wrapper).
- `src/ServerScriptService/` - Server bootloader and service singletons.
- `src/ReplicatedFirst/Client/` - Client bootloader (ClientMain LocalScript), UI controllers, holographic building controller. Runs early on the client, independent of StarterPlayerScripts.
- `src/Workspace/` - Base map anchors and plot markers.
- `tests/` - Automated unit and configuration verification tests.
- `docs/` - System architecture, development log, and economy model documentation.
