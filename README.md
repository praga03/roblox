# Multiverse Empire Tycoon

**Build Your Dream. Own The World.**

A server-authoritative multiplayer business empire simulator for Roblox, built with Luau + Rojo 7.8.0.

## Features
- 8 progressive industries (Fashion → Quantum Tech)
- 8-player shared city with individual claimable plots
- Hybrid building system: catalog purchase + grid-snapped placement with ghost preview
- Server-authoritative economy (clients can never submit currency values)
- Upgrades (1.18^n cost curve), employees with wages & revenue bonuses
- Reputation, Prestige with permanent income bonuses
- DataStore persistence with session-lock, retry backoff, and crash-safe load guards
- Modern UI: animated HUD, toast notifications, modals for Empire/Upgrades/Staff/Prestige
- Physical server leaderboard board in the city center

## Development

```bash
rojo build -o "MultiverseEmpire.rbxlx"
rojo serve
```

Open `MultiverseEmpire.rbxlx` in Roblox Studio, connect the Rojo plugin to port 34872.

## Structure

- `src/ReplicatedStorage/Shared/Config` — game constants, industries, building catalog
- `src/ReplicatedStorage/Shared/Modules` — shared utilities (Network, Signal, Formatters, PlacementValidator)
- `src/ServerScriptService/Services` — authoritative gameplay services
- `src/StarterPlayer/StarterPlayerScripts/Controllers` — client UI & placement controllers
- `docs/` — architecture, economy design, devlog
- `tests/` — validation test suite

See `docs/ARCHITECTURE.md` for the full system design and `docs/ECONOMY_DESIGN.md` for balance math.
