--!strict
-- Formatters: Shared number formatting utilities for currency and statistics.

local Suffixes = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc" }

local Formatters = {}

-- Format a number as currency, e.g. 1_234_567 -> "$1.23M"
function Formatters.formatCash(value: number): string
    if value < 1000 then
        return "$" .. string.format("%.0f", value)
    end

    local index = 1
    local scaled = value
    while scaled >= 1000 and index < #Suffixes do
        scaled /= 1000
        index += 1
    end

    return string.format("$%.2f%s", scaled, Suffixes[index])
end

-- Format compact without the $ sign, e.g. 4_200 -> "4.2K"
function Formatters.formatCompact(value: number): string
    local text = Formatters.formatCash(value)
    return string.sub(text, 2)
end

-- Format as income per second, e.g. 35.6 -> "$35.6/s"
function Formatters.formatRate(value: number): string
    if value < 1000 then
        return string.format("$%.1f/s", value)
    end
    return Formatters.formatCash(value) .. "/s"
end

-- Format large integers with separators, e.g. 1234567 -> "1,234,567"
function Formatters.formatWithCommas(value: number): string
    local formatted = tostring(math.floor(value))
    while true do
        local replaced
        formatted, replaced = string.gsub(formatted, "^(-?%d+)(%d%d%d)", "%1,%2")
        if replaced == 0 then
            break
        end
    end
    return formatted
end

-- Format time remaining in mm:ss
function Formatters.formatClock(seconds: number): string
    local total = math.max(0, math.floor(seconds))
    local minutes = math.floor(total / 60)
    local secs = total % 60
    return string.format("%02d:%02d", minutes, secs)
end

return table.freeze(Formatters)
