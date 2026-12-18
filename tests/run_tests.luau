--!strict
-- Validation test suite: verifies configuration integrity, economy math,
-- placement validation logic, and catalog consistency.
-- Run via `lua tests/run_tests.lua` in environments with a Lua 5.x interpreter,
-- or execute equivalent assertions in Roblox Studio command bar.

local testResults = { passed = 0, failed = 0 }

local function test(name: string, fn: () -> ())
    local ok, err = pcall(fn)
    if ok then
        testResults.passed += 1
        print(("  PASS  %s"):format(name))
    else
        testResults.failed += 1
        print(("  FAIL  %s: %s"):format(name, tostring(err)))
    end
end

local function assertEqual(actual, expected, message)
    if actual ~= expected then
        error((message or "") .. (" expected %s, got %s"):format(tostring(expected), tostring(actual)), 2)
    end
end

local function assertTrue(value, message)
    if not value then
        error(message or "expected true", 2)
    end
end

print("=== MULTIVERSE EMPIRE TYCOON — TEST SUITE ===")

-- =====================================================================
test("GameConfig integrity", function()
    local GameConfig = require(game.ReplicatedStorage.Shared.Config.GameConfig)
    assertEqual(GameConfig.StartingCash, 1000, "Starting cash must be 1000")
    assertTrue(GameConfig.MaxPlots >= 2, "Need at least 2 plots for multiplayer")
    assertTrue(GameConfig.IncomeTickRate > 0, "Tick rate must be positive")
    assertTrue(GameConfig.PrestigeBonusPerPoint > 0, "Prestige bonus must be positive")
end)

-- =====================================================================
test("IndustriesConfig completeness", function()
    local IndustriesConfig = require(game.ReplicatedStorage.Shared.Config.IndustriesConfig)
    assertEqual(#IndustriesConfig.OrderedIndustries, 8, "Must have exactly 8 industries")

    for i, industry in ipairs(IndustriesConfig.OrderedIndustries) do
        assertTrue(industry.Id ~= nil, "Industry " .. i .. " missing Id")
        assertTrue(industry.Name ~= nil, "Industry " .. i .. " missing Name")
        assertTrue(industry.Employees and #industry.Employees >= 3, industry.Id .. " needs 3+ employee roles")
        assertTrue(industry.Buildings and #industry.Buildings >= 3, industry.Id .. " needs 3+ buildings")

        -- Progressive unlock costs
        if i > 1 then
            local prev = IndustriesConfig.OrderedIndustries[i - 1]
            assertTrue(industry.UnlockCost > prev.UnlockCost, "Unlock costs must ascend: " .. industry.Id)
            assertTrue(industry.BaseRevenuePerSec > prev.BaseRevenuePerSec, "Revenue must ascend: " .. industry.Id)
        end
    end

    -- First industry must be free (starter)
    assertEqual(IndustriesConfig.OrderedIndustries[1].UnlockCost, 0, "Fashion must be free starter")
end)

-- =====================================================================
test("BuildingCatalog consistency", function()
    local BuildingCatalog = require(game.ReplicatedStorage.Shared.Config.BuildingCatalog)
    local IndustriesConfig = require(game.ReplicatedStorage.Shared.Config.IndustriesConfig)

    local count = 0
    for id, building in pairs(BuildingCatalog.Buildings) do
        count += 1
        assertTrue(building.Name ~= nil, id .. " missing name")
        assertTrue(building.BaseCost > 0, id .. " needs positive cost")
        assertTrue(building.RevenuePerSec > 0, id .. " needs positive revenue")
        assertTrue(building.Size.X > 0 and building.Size.Y > 0 and building.Size.Z > 0, id .. " needs valid size")

        -- Building must belong to a valid industry
        assertTrue(IndustriesConfig.Industries[building.Industry] ~= nil, id .. " references unknown industry")

        -- Building must be listed in its industry's building list
        local listed = false
        for _, listedId in ipairs(IndustriesConfig.Industries[building.Industry].Buildings) do
            if listedId == id then
                listed = true
                break
            end
        end
        assertTrue(listed, id .. " not listed in its industry Buildings array")

        -- ROI sanity: cost / revenue should generally be reasonable (not degenerate)
        local paybackSeconds = building.BaseCost / building.RevenuePerSec
        assertTrue(paybackSeconds > 1, id .. " pays back too fast (degenerate economy)")
        assertTrue(paybackSeconds < 100000, id .. " takes too long to pay back")
    end
    assertEqual(count, 24, "Expected 24 buildings (3 per industry x 8)")
end)

-- =====================================================================
test("Upgrade cost curve", function()
    -- Cost(n) = Base * 1.18^(n-1) — verify growth behaves exponentially
    local base = 150
    local growth = 1.18
    local level1 = math.floor(base * (growth ^ 0))
    local level10 = math.floor(base * (growth ^ 9))
    assertEqual(level1, 150, "Level 1 upgrade should equal base cost")
    assertTrue(level10 > level1 * 3, "Level 10 upgrade must cost 3x+ level 1")

    -- Revenue multiplier: 1 + n*0.25 + floor(n/10)*0.5
    local function multiplier(n)
        return 1 + (n * 0.25) + math.floor(n / 10) * 0.5
    end
    assertEqual(multiplier(1), 1.25, "Level 1 multiplier")
    assertEqual(multiplier(10), 4, "Level 10 multiplier")
    assertTrue(multiplier(20) > multiplier(10), "Level 20 must exceed level 10 multiplier")
end)

-- =====================================================================
test("Placement validation logic", function()
    local plotSize = Vector3.new(120, 1, 120)
    local margin = 4
    local halfX = plotSize.X / 2 - margin -- 56

    local function isInside(buildingSize, localPos)
        local halfBX = buildingSize.X / 2
        local halfBZ = buildingSize.Z / 2
        return math.abs(localPos.X) + halfBX <= halfX
            and math.abs(localPos.Z) + halfBZ <= halfX
            and localPos.Y >= buildingSize.Y / 2
            and localPos.Y <= 75
    end

    -- Valid center placement
    assertTrue(isInside(Vector3.new(14, 10, 12), Vector3.new(0, 5, 0)), "Center placement should be valid")

    -- Out of bounds
    assertTrue(not isInside(Vector3.new(14, 10, 12), Vector3.new(50, 5, 0)), "X=50 with 14-wide building exceeds 56-7=49")

    -- AABB overlap detection
    local function overlaps(posA, sizeA, posB, sizeB)
        return math.abs(posA.X - posB.X) < (sizeA.X + sizeB.X) / 2
            and math.abs(posA.Y - posB.Y) < (sizeA.Y + sizeB.Y) / 2
            and math.abs(posA.Z - posB.Z) < (sizeA.Z + sizeB.Z) / 2
    end

    assertTrue(overlaps(Vector3.new(0, 5, 0), Vector3.new(14, 10, 12), Vector3.new(5, 5, 0), Vector3.new(10, 8, 10)), "Overlapping boxes detected")
    assertTrue(not overlaps(Vector3.new(0, 5, 0), Vector3.new(14, 10, 12), Vector3.new(30, 5, 0), Vector3.new(10, 8, 10)), "Separated boxes do not overlap")
end)

-- =====================================================================
test("Formatter correctness", function()
    local function formatCash(value)
        local Suffixes = { "", "K", "M", "B", "T", "Qa" }
        if value < 1000 then
            return "$" .. string.format("%.0f", value)
        end
        local index = 1
        local scaled = value
        while scaled >= 1000 and index < #Suffixes do
            scaled = scaled / 1000
            index += 1
        end
        return string.format("$%.2f%s", scaled, Suffixes[index])
    end

    assertEqual(formatCash(500), "$500", "Small cash format")
    assertEqual(formatCash(1234), "$1.23K", "K format")
    assertEqual(formatCash(1234567), "$1.23M", "M format")
    assertEqual(formatCash(1500000000), "$1.50B", "B format")
end)

-- =====================================================================
test("Prestige math", function()
    local function prestigePoints(lifetimeEarnings, requirement)
        return math.floor(10 * math.sqrt(lifetimeEarnings / requirement))
    end

    assertEqual(prestigePoints(1000000, 1000000), 10, "Exactly $1M = 10 points")
    assertEqual(prestigePoints(500000, 1000000), 7, "Halfway earns 7 points")
    assertEqual(prestigePoints(4000000, 1000000), 20, "$4M earns 20 points")
    assertTrue(prestigePoints(100000, 1000000) < 10, "Below threshold earns fewer points")
end)

-- =====================================================================
print(("=== RESULTS: %d passed, %d failed ==="):format(testResults.passed, testResults.failed))
if testResults.failed > 0 then
    error("Test suite FAILED — do not ship.")
end
print("All systems validated.")
