local _, FH = ...

local SPELLS = FH.SPELLS
local CONFIG = FH.CONFIG

local COLORS = {
    HOLD_ASCENDANCE = { 1.00, 0.78, 0.20 }, -- Amber gold
    SPEND_MOTE      = { 1.00, 0.45, 0.15 }, -- Flame orange
    MAELSTROM_CAP   = { 0.20, 0.72, 1.00 }, -- Electric blue
    FLAME_SHOCK     = { 0.96, 0.36, 0.22 }, -- Ember red-orange
    LVB_CAPPED      = { 0.95, 0.25, 0.25 }, -- Crimson coral
}

local function HasAttackableTarget()
    return UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target")
end

local function IsTargetBoss()
    if UnitLevel then
        local level = UnitLevel("target")
        if not FH.IsSecret(level) and level == -1 then
            return true
        end
    end
    if UnitClassification then
        local classification = UnitClassification("target")
        if not FH.IsSecret(classification) and classification == "worldboss" then
            return true
        end
    end
    return false
end

--- Resolves the active rotation mode ("st" or "aoe").
--- In "auto" mode, switches to "aoe" inside 5-man dungeons / Mythic+ and "st" elsewhere.
function FH.GetEffectiveMode()
    local configured = (FH.db and FH.db.mode) or "auto"
    if configured == "st" or configured == "aoe" then
        return configured
    end

    if C_ChallengeMode and C_ChallengeMode.IsChallengeModeActive and C_ChallengeMode.IsChallengeModeActive() then
        return "aoe"
    end

    if IsInInstance then
        local inInstance, instanceType = IsInInstance()
        if inInstance and instanceType == "party" then
            return "aoe"
        end
    end

    return "st"
end

--- Evaluates compound Farseer rules in priority order.
--- Returns the highest-priority active alert table, or nil if none apply.
function FH.EvaluateAlerts()
    local isAoE = (FH.GetEffectiveMode() == "aoe")
    local ascReadySoon = false

    -- 1. Cooldown Alignment: Hold Ascendance for Stormkeeper
    if FH.IsSpellKnown(SPELLS.ASCENDANCE) then
        local ascRem, _, ascSecret = FH.GetSpellCooldownRemaining(SPELLS.ASCENDANCE)
        if not ascSecret and ascRem and ascRem < CONFIG.ASCENDANCE_READY_WINDOW then
            ascReadySoon = true
        end

        if ascReadySoon and FH.IsSpellKnown(SPELLS.STORMKEEPER) then
            local skRem, skOnCD, skSecret = FH.GetSpellCooldownRemaining(SPELLS.STORMKEEPER)
            if not skSecret and skRem and skOnCD and skRem <= CONFIG.STORMKEEPER_HOLD_WINDOW then
                return {
                    id = "HOLD_ASCENDANCE",
                    text = string.format("Hold Ascendance for Stormkeeper (%.1fs)", skRem),
                    color = COLORS.HOLD_ASCENDANCE,
                    icon = FH.GetSpellTextureSafe(SPELLS.STORMKEEPER),
                }
            end
        end
    end

    -- 2. Master of the Elements (MotE) Overwrite Protection
    local moteActive, _, moteSecret = FH.HasPlayerBuffSafe(SPELLS.MASTER_OF_THE_ELEMENTS)

    if moteActive then
        return {
            id = "SPEND_MOTE",
            text = isAoE and "Spend MotE (Earthquake)" or "Spend MotE (Earth Shock / Earthquake)",
            color = COLORS.SPEND_MOTE,
            icon = FH.GetSpellTextureSafe(SPELLS.MASTER_OF_THE_ELEMENTS),
        }
    end

    -- 3. Dynamic Maelstrom Cap Alert (respects Primordial Capacity & any max cap changes)
    local curMaelstrom, maxMaelstrom, msSecret = FH.GetMaelstromSafe()
    if not msSecret and curMaelstrom and maxMaelstrom and maxMaelstrom > 0 then
        if (maxMaelstrom - curMaelstrom) <= CONFIG.MAELSTROM_CAP_BUFFER then
            local text = isAoE
                and string.format("Maelstrom Cap — Earthquake (%d/%d)", curMaelstrom, maxMaelstrom)
                or string.format("Maelstrom Near Cap (%d/%d)", curMaelstrom, maxMaelstrom)
            return {
                id = "MAELSTROM_CAP",
                text = text,
                color = COLORS.MAELSTROM_CAP,
                icon = FH.GetSpellTextureSafe(SPELLS.ASCENDANCE),
            }
        end
    end

    -- 4. Target Flame Shock Missing / Refresh (<= 6s)
    -- In AoE/M+ mode, only flag pre-Ascendance or on boss targets so tab-kicking trash doesn't nag.
    if HasAttackableTarget() and FH.IsSpellKnown(SPELLS.FLAME_SHOCK) then
        local checkFlameShock = (not isAoE) or ascReadySoon or IsTargetBoss()
        if checkFlameShock then
            local fsActive, fsRem, fsSecret = FH.GetTargetDebuffSafe(SPELLS.FLAME_SHOCK)
            if not fsSecret then
                if not fsActive then
                    local text = ascReadySoon and "Apply Flame Shock (Pre-Ascendance)" or "Apply Flame Shock"
                    return {
                        id = "FLAME_SHOCK_MISSING",
                        text = text,
                        color = COLORS.FLAME_SHOCK,
                        icon = FH.GetSpellTextureSafe(SPELLS.FLAME_SHOCK),
                    }
                elseif fsRem and fsRem <= CONFIG.FLAME_SHOCK_REFRESH then
                    local text = ascReadySoon
                        and string.format("Refresh Flame Shock before Ascendance (%.1fs)", fsRem)
                        or string.format("Refresh Flame Shock (%.1fs)", fsRem)
                    return {
                        id = "FLAME_SHOCK_REFRESH",
                        text = text,
                        color = COLORS.FLAME_SHOCK,
                        icon = FH.GetSpellTextureSafe(SPELLS.FLAME_SHOCK),
                    }
                end
            end
        end
    end

    -- 5. Lava Burst Capped (ST only, and ONLY when MotE is confirmed NOT active)
    if not isAoE and not moteSecret then
        local curCharges, maxCharges, lvbSecret = FH.GetSpellChargesSafe(SPELLS.LAVA_BURST)
        if not lvbSecret and curCharges and maxCharges and maxCharges > 0 and curCharges >= maxCharges then
            return {
                id = "LVB_CAPPED",
                text = "Lava Burst Capped",
                color = COLORS.LVB_CAPPED,
                icon = FH.GetSpellTextureSafe(SPELLS.LAVA_BURST),
            }
        end
    end

    return nil
end

--- Builds the compact status strip segments:
--- Mode (ST/AoE), Ancestral Influence stacks, Stormkeeper charges/CD, and Ancestral Swiftness CD.
--- @return table[] segments List of { label = string, value = string, color = {r,g,b} }
function FH.EvaluateStatus()
    local segments = {}

    local effectiveMode = FH.GetEffectiveMode()
    if effectiveMode == "aoe" then
        segments[#segments + 1] = { label = "Mode", value = "AoE", color = { 0.40, 0.78, 1.00 } }
    else
        segments[#segments + 1] = { label = "Mode", value = "ST", color = { 0.75, 0.78, 0.84 } }
    end

    -- Ancestral Influence (active Ancestors)
    local ancActive, ancStacks, _, ancSecret = FH.GetPlayerBuffInfoSafe(nil, SPELLS.ANCESTRAL_INFLUENCE_NAME)
    if ancSecret then
        segments[#segments + 1] = { label = "Anc", value = "?", color = { 0.60, 0.62, 0.68 } }
    elseif ancActive then
        local count = (ancStacks and ancStacks > 0) and ancStacks or 1
        segments[#segments + 1] = { label = "Anc", value = tostring(count), color = { 0.45, 0.90, 0.85 } }
    else
        segments[#segments + 1] = { label = "Anc", value = "0", color = { 0.50, 0.52, 0.58 } }
    end

    -- Stormkeeper buff charges (supports 2 or 3 charges with S2 4-piece) or cooldown
    if FH.IsSpellKnown(SPELLS.STORMKEEPER) then
        local skBuff, skStacks, _, skBuffSecret = FH.GetPlayerBuffInfoSafe(SPELLS.STORMKEEPER)
        if skBuff and not skBuffSecret then
            local charges = (skStacks and skStacks > 0) and skStacks or 1
            segments[#segments + 1] = { label = "SK", value = charges .. "x", color = { 0.35, 0.82, 1.00 } }
        else
            local skRem, skOnCD, skCDSecret = FH.GetSpellCooldownRemaining(SPELLS.STORMKEEPER)
            if skCDSecret or skBuffSecret then
                segments[#segments + 1] = { label = "SK", value = "?", color = { 0.60, 0.62, 0.68 } }
            elseif skOnCD and skRem then
                segments[#segments + 1] = { label = "SK", value = string.format("%.0fs", skRem), color = { 0.68, 0.72, 0.78 } }
            else
                segments[#segments + 1] = { label = "SK", value = "RDY", color = { 0.40, 0.92, 0.55 } }
            end
        end
    end

    -- Ancestral Swiftness cooldown
    if FH.IsSpellKnown(SPELLS.ANCESTRAL_SWIFTNESS) then
        local asRem, asOnCD, asSecret = FH.GetSpellCooldownRemaining(SPELLS.ANCESTRAL_SWIFTNESS)
        if asSecret then
            segments[#segments + 1] = { label = "AS", value = "?", color = { 0.60, 0.62, 0.68 } }
        elseif asOnCD and asRem then
            segments[#segments + 1] = { label = "AS", value = string.format("%.0fs", asRem), color = { 0.68, 0.72, 0.78 } }
        else
            segments[#segments + 1] = { label = "AS", value = "RDY", color = { 0.40, 0.92, 0.55 } }
        end
    end

    return segments
end

--- Returns true when any active timer/cooldown requires periodic OnUpdate ticks.
function FH.NeedsTicker()
    if FH.IsSpellKnown(SPELLS.ASCENDANCE) then
        local _, ascOnCD, ascSecret = FH.GetSpellCooldownRemaining(SPELLS.ASCENDANCE)
        if not ascSecret and ascOnCD then
            return true
        end
    end

    if FH.IsSpellKnown(SPELLS.STORMKEEPER) then
        local _, skOnCD, skSecret = FH.GetSpellCooldownRemaining(SPELLS.STORMKEEPER)
        if not skSecret and skOnCD then
            return true
        end
    end

    if HasAttackableTarget() and FH.IsSpellKnown(SPELLS.FLAME_SHOCK) then
        local fsActive, _, fsSecret = FH.GetTargetDebuffSafe(SPELLS.FLAME_SHOCK)
        if not fsSecret and fsActive then
            return true
        end
    end

    if FH.db and FH.db.showStatus and FH.IsSpellKnown(SPELLS.ANCESTRAL_SWIFTNESS) then
        local _, asOnCD, asSecret = FH.GetSpellCooldownRemaining(SPELLS.ANCESTRAL_SWIFTNESS)
        if not asSecret and asOnCD then
            return true
        end
    end

    return false
end

--- Preview alerts used by `/fh test`.
function FH.GetTestAlerts()
    return {
        {
            id = "HOLD_ASCENDANCE",
            text = "Hold Ascendance for Stormkeeper (6.4s)",
            color = COLORS.HOLD_ASCENDANCE,
            icon = FH.GetSpellTextureSafe(SPELLS.STORMKEEPER),
        },
        {
            id = "SPEND_MOTE",
            text = "Spend MotE (Earth Shock / Earthquake)",
            color = COLORS.SPEND_MOTE,
            icon = FH.GetSpellTextureSafe(SPELLS.MASTER_OF_THE_ELEMENTS),
        },
        {
            id = "MAELSTROM_CAP",
            text = "Maelstrom Near Cap (112/125)",
            color = COLORS.MAELSTROM_CAP,
            icon = FH.GetSpellTextureSafe(SPELLS.ASCENDANCE),
        },
        {
            id = "FLAME_SHOCK_REFRESH",
            text = "Refresh Flame Shock before Ascendance (4.2s)",
            color = COLORS.FLAME_SHOCK,
            icon = FH.GetSpellTextureSafe(SPELLS.FLAME_SHOCK),
        },
        {
            id = "LVB_CAPPED",
            text = "Lava Burst Capped",
            color = COLORS.LVB_CAPPED,
            icon = FH.GetSpellTextureSafe(SPELLS.LAVA_BURST),
        },
    }
end

--- Preview status strip used during `/fh test` and `/fh unlock`.
function FH.GetTestStatus()
    local effectiveMode = FH.GetEffectiveMode()
    return {
        {
            label = "Mode",
            value = effectiveMode == "aoe" and "AoE" or "ST",
            color = effectiveMode == "aoe" and { 0.40, 0.78, 1.00 } or { 0.75, 0.78, 0.84 },
        },
        { label = "Anc", value = "2", color = { 0.45, 0.90, 0.85 } },
        { label = "SK", value = "3x", color = { 0.35, 0.82, 1.00 } },
        { label = "AS", value = "RDY", color = { 0.40, 0.92, 0.55 } },
    }
end
