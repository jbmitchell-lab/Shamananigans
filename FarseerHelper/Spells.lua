local _, FH = ...

FH.SPEC_ELEMENTAL = 262

FH.SPELLS = {
    ASCENDANCE = 114050,
    STORMKEEPER = 191634,
    MASTER_OF_THE_ELEMENTS = 260734,
    LAVA_BURST = 51505,
    FLAME_SHOCK = 188389,
    ANCESTRAL_SWIFTNESS = 443454,
    ANCESTRAL_INFLUENCE_NAME = "Ancestral Influence",
}

FH.CONFIG = {
    ASCENDANCE_READY_WINDOW = 2.0,   -- Hold Ascendance when ready or <2s remaining
    STORMKEEPER_HOLD_WINDOW = 10.0,  -- Hold Ascendance when Stormkeeper has <=10s remaining
    MAELSTROM_CAP_BUFFER = 20,       -- Alert when within 20 of dynamic Maelstrom cap (e.g. >=105/125)
    FLAME_SHOCK_REFRESH = 6.0,       -- Flag target Flame Shock when missing or <=6s remaining
    GCD_THRESHOLD = 1.6,             -- Ignore plain GCDs when checking spell cooldowns
    UPDATE_THROTTLE = 0.1,           -- Seconds between OnUpdate ticks when tracking timers
}

local issecretvalue = issecretvalue
local issecrettable = issecrettable
local GetTime = GetTime
local UnitPower = UnitPower
local UnitPowerMax = UnitPowerMax
local Enum = Enum
local C_Spell = C_Spell
local C_SpellBook = C_SpellBook
local C_UnitAuras = C_UnitAuras

--- Returns true if a value or table is a WoW 12.0+ Secret Value.
function FH.IsSecret(value)
    if value == nil then
        return false
    end
    if issecretvalue and issecretvalue(value) then
        return true
    end
    if issecrettable and issecrettable(value) then
        return true
    end
    return false
end

--- Checks whether the player currently knows a spell.
function FH.IsSpellKnown(spellID)
    if not spellID then
        return false
    end
    if C_SpellBook and C_SpellBook.IsSpellKnown then
        return C_SpellBook.IsSpellKnown(spellID)
    end
    if IsPlayerSpell then
        return IsPlayerSpell(spellID)
    end
    return false
end

--- Secret-safe wrapper around C_Spell.GetSpellCooldown.
--- @return number|nil remaining Seconds remaining (0 if ready or on GCD), nil if secret
--- @return boolean isOnCooldown True if on a real cooldown (longer than GCD)
--- @return boolean isSecret True if the client returned a secret value
function FH.GetSpellCooldownRemaining(spellID)
    if not (C_Spell and C_Spell.GetSpellCooldown) then
        return 0, false, false
    end

    local info = C_Spell.GetSpellCooldown(spellID)
    if not info then
        return 0, false, false
    end
    if FH.IsSecret(info) then
        return nil, false, true
    end

    local startTime = info.startTime
    local duration = info.duration
    local isOnGCD = info.isOnGCD

    if FH.IsSecret(startTime) or FH.IsSecret(duration) or FH.IsSecret(isOnGCD) then
        return nil, false, true
    end

    if isOnGCD or not startTime or not duration or startTime == 0 or duration == 0 then
        return 0, false, false
    end

    if duration <= FH.CONFIG.GCD_THRESHOLD then
        return 0, false, false
    end

    local remaining = (startTime + duration) - GetTime()
    if remaining <= 0 then
        return 0, false, false
    end

    return remaining, true, false
end

--- Secret-safe wrapper around C_Spell.GetSpellCharges.
--- @return number|nil currentCharges
--- @return number|nil maxCharges
--- @return boolean isSecret
function FH.GetSpellChargesSafe(spellID)
    if not (C_Spell and C_Spell.GetSpellCharges) then
        return nil, nil, false
    end

    local info = C_Spell.GetSpellCharges(spellID)
    if not info then
        return nil, nil, false
    end
    if FH.IsSecret(info) then
        return nil, nil, true
    end

    local currentCharges = info.currentCharges
    local maxCharges = info.maxCharges
    if FH.IsSecret(currentCharges) or FH.IsSecret(maxCharges) then
        return nil, nil, true
    end

    return currentCharges, maxCharges, false
end

--- Secret-safe wrapper around player buff lookup (by spellID, or fallback spell name).
--- @return boolean active
--- @return number|nil applications Stack count (0 if non-stacking), nil if secret
--- @return number|nil expirationTime
--- @return boolean isSecret
function FH.GetPlayerBuffInfoSafe(spellID, fallbackName)
    if not C_UnitAuras then
        return false, 0, 0, false
    end

    local aura
    if spellID and C_UnitAuras.GetPlayerAuraBySpellID then
        aura = C_UnitAuras.GetPlayerAuraBySpellID(spellID)
    elseif fallbackName and C_UnitAuras.GetAuraDataBySpellName then
        aura = C_UnitAuras.GetAuraDataBySpellName("player", fallbackName, "HELPFUL")
    end

    if not aura then
        return false, 0, 0, false
    end
    if FH.IsSecret(aura) then
        return false, nil, nil, true
    end

    local applications = aura.applications
    local expirationTime = aura.expirationTime
    local appsSecret = FH.IsSecret(applications)
    local expSecret = FH.IsSecret(expirationTime)

    return true,
        appsSecret and nil or (applications or 0),
        expSecret and nil or (expirationTime or 0),
        appsSecret or expSecret
end

--- Convenience wrapper for boolean player buff checks.
function FH.HasPlayerBuffSafe(spellID)
    local active, _, expirationTime, isSecret = FH.GetPlayerBuffInfoSafe(spellID)
    return active, expirationTime, isSecret
end

--- Secret-safe lookup for a player-cast debuff on "target".
--- @return boolean active
--- @return number|nil remaining Seconds remaining (0 if missing or permanent), nil if secret
--- @return boolean isSecret
function FH.GetTargetDebuffSafe(spellID)
    if not (C_UnitAuras and C_UnitAuras.GetAuraDataByIndex) then
        return false, 0, false
    end

    local sawSecret = false
    for i = 1, 40 do
        local aura = C_UnitAuras.GetAuraDataByIndex("target", i, "HARMFUL|PLAYER")
        if not aura then
            break
        end

        if FH.IsSecret(aura) then
            sawSecret = true
        else
            local auraSpellID = aura.spellId
            if FH.IsSecret(auraSpellID) then
                sawSecret = true
            elseif auraSpellID == spellID then
                local expTime = aura.expirationTime
                if FH.IsSecret(expTime) then
                    return true, nil, true
                end
                if not expTime or expTime == 0 then
                    return true, 0, false
                end
                local remaining = expTime - GetTime()
                if remaining < 0 then
                    remaining = 0
                end
                return true, remaining, false
            end
        end
    end

    if sawSecret then
        return false, nil, true
    end
    return false, 0, false
end

--- Secret-safe dynamic Maelstrom query (respects Primordial Capacity and any max changes).
--- @return number|nil current
--- @return number|nil maxPower
--- @return boolean isSecret
function FH.GetMaelstromSafe()
    local powerType = (Enum and Enum.PowerType and Enum.PowerType.Maelstrom) or 11
    local current = UnitPower("player", powerType)
    local maxPower = UnitPowerMax("player", powerType)

    if FH.IsSecret(current) or FH.IsSecret(maxPower) then
        return nil, nil, true
    end

    return current or 0, maxPower or 0, false
end

--- Returns the icon fileID/path for a spell, or a fallback question mark.
function FH.GetSpellTextureSafe(spellID)
    if C_Spell and C_Spell.GetSpellTexture then
        local icon = C_Spell.GetSpellTexture(spellID)
        if icon and not FH.IsSecret(icon) then
            return icon
        end
    end
    return 134400 -- INV_Misc_QuestionMark
end
