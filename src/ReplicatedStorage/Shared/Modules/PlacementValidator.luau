--!strict
-- PlacementValidator: Shared placement math used by BOTH the client preview
-- (for instant feedback) and the server (for authoritative validation).
-- Keeping this on the shared layer guarantees identical results on both sides.

local GameConfig = require(script.Parent.Parent.Config.GameConfig)

local PlacementValidator = {}

-- Returns true when a local position (relative to the plot origin center)
-- fits inside the plot's buildable area with the plot margin applied.
function PlacementValidator.isInsidePlotBounds(
    plotSize: Vector3,
    buildingSize: Vector3,
    localPosition: Vector3
): boolean
    local halfX = plotSize.X / 2 - GameConfig.PlotMargin
    local halfZ = plotSize.Z / 2 - GameConfig.PlotMargin

    -- localPosition is the building's BASE (ground contact point), not its center.
    -- Base may sit on/just above the plot surface; the top must stay under the
    -- build height limit.
    if localPosition.Y < -0.5 then
        return false
    end
    if localPosition.Y + buildingSize.Y > GameConfig.BuildHeightLimit then
        return false
    end

    return math.abs(localPosition.X) + buildingSize.X / 2 <= halfX
        and math.abs(localPosition.Z) + buildingSize.Z / 2 <= halfZ
end

-- Axis-Aligned Bounding Box overlap test between two positioned boxes.
function PlacementValidator.aabbOverlaps(
    posA: Vector3, sizeA: Vector3,
    posB: Vector3, sizeB: Vector3
): boolean
    return math.abs(posA.X - posB.X) < (sizeA.X + sizeB.X) / 2
        and math.abs(posA.Y - posB.Y) < (sizeA.Y + sizeB.Y) / 2
        and math.abs(posA.Z - posB.Z) < (sizeA.Z + sizeB.Z) / 2
end

-- Full validity check against a list of existing placed buildings.
-- existingBuildings: array of { position: Vector3, size: Vector3 }
-- Returns: isValid, reason
function PlacementValidator.validatePlacement(
    plotSize: Vector3,
    buildingSize: Vector3,
    localPosition: Vector3,
    existingBuildings: { { position: Vector3, size: Vector3 } }
): (boolean, string?)
    if not PlacementValidator.isInsidePlotBounds(plotSize, buildingSize, localPosition) then
        return false, "Outside your plot boundary"
    end

    for _, existing in ipairs(existingBuildings) do
        if PlacementValidator.aabbOverlaps(localPosition, buildingSize, existing.position, existing.size) then
            return false, "Overlaps an existing building"
        end
    end

    return true
end

-- Snap a world position to the placement grid.
function PlacementValidator.snapToGrid(worldPosition: Vector3): Vector3
    local snap = GameConfig.GridSnapSize
    return Vector3.new(
        math.floor(worldPosition.X / snap + 0.5) * snap,
        worldPosition.Y,
        math.floor(worldPosition.Z / snap + 0.5) * snap
    )
end

-- Snap a Y rotation (radians) to the configured rotation increment.
function PlacementValidator.snapRotation(angle: number): number
    local step = math.rad(GameConfig.RotationSnapDegrees)
    return math.floor(angle / step + 0.5) * step
end

return table.freeze(PlacementValidator)
