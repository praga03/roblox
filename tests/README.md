# Test Suite

Validation tests for Multiverse Empire Tycoon systems.

## Running in Roblox Studio

Open the Command Bar and run:

```lua
require(game.ServerScriptService.Tests.run_tests)()
```

(Rojo maps `tests/` to `ServerScriptService.Tests` if configured; alternatively paste
the test file contents directly into the command bar.)

## Covered Systems

| Suite | What it verifies |
|---|---|
| GameConfig integrity | Starting cash, plot counts, tick rates |
| IndustriesConfig completeness | 8 industries, ascending costs, 3+ buildings & employees each |
| BuildingCatalog consistency | 24 buildings, valid industry references, ROI sanity bounds |
| Upgrade cost curve | 1.18^n exponential pricing, level multipliers |
| Placement validation | Plot bounds, AABB collision detection |
| Formatter correctness | $/K/M/B suffix math |
| Prestige math | sqrt-based point curve |

All tests must pass before committing to main.
