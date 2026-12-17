local addonName, FH = ...

local driver = CreateFrame("Frame")
local isActive = false
local testIndex = 0
local elapsedSinceUpdate = 0

local function Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff4da6ffFarseerHelper:|r " .. tostring(msg))
end

local function InitDB()
    FarseerHelperDB = FarseerHelperDB or {}
    if FarseerHelperDB.locked == nil then
        FarseerHelperDB.locked = true
    end
    if FarseerHelperDB.showStatus == nil then
        FarseerHelperDB.showStatus = true
    end
    if FarseerHelperDB.mode == nil then
        FarseerHelperDB.mode = "auto"
    end
    FH.db = FarseerHelperDB
end

local function IsElementalShaman()
    local _, classFile = UnitClass("player")
    if classFile ~= "SHAMAN" then
        return false
    end
    local specIndex = GetSpecialization and GetSpecialization()
    if not specIndex then
        return false
    end
    local specID = GetSpecializationInfo(specIndex)
    return specID == FH.SPEC_ELEMENTAL
end

local function ShouldShowAlerts()
    if InCombatLockdown() then
        return true
    end
    if UnitExists("target") and UnitCanAttack("player", "target") and not UnitIsDead("target") then
        return true
    end
    return false
end

local function OnUpdate(_, elapsed)
    elapsedSinceUpdate = elapsedSinceUpdate + elapsed
    if elapsedSinceUpdate < FH.CONFIG.UPDATE_THROTTLE then
        return
    end
    elapsedSinceUpdate = 0
    FH.Refresh()
end

local function SetTickerEnabled(enabled)
    if enabled then
        if not driver:GetScript("OnUpdate") then
            elapsedSinceUpdate = 0
            driver:SetScript("OnUpdate", OnUpdate)
        end
    else
        if driver:GetScript("OnUpdate") then
            driver:SetScript("OnUpdate", nil)
        end
    end
end

function FH.Refresh()
    if not FH.db or not FH.db.locked then
        SetTickerEnabled(false)
        return
    end

    if testIndex > 0 then
        SetTickerEnabled(false)
        return
    end

    if not isActive or not ShouldShowAlerts() then
        FH.UI:HideAlert()
        FH.UI:HideStatus()
        SetTickerEnabled(false)
        return
    end

    local alert = FH.EvaluateAlerts()
    if alert then
        FH.UI:ShowAlert(alert)
    else
        FH.UI:HideAlert()
    end

    if FH.db.showStatus then
        FH.UI:ShowStatus(FH.EvaluateStatus())
    else
        FH.UI:HideStatus()
    end

    SetTickerEnabled(FH.NeedsTicker())
end

local function UpdateSpecActivation()
    local shouldBeActive = IsElementalShaman()
    if shouldBeActive == isActive then
        FH.Refresh()
        return
    end

    isActive = shouldBeActive
    if isActive then
        driver:RegisterUnitEvent("UNIT_AURA", "player", "target")
        driver:RegisterUnitEvent("UNIT_POWER_UPDATE", "player")
        driver:RegisterUnitEvent("UNIT_MAXPOWER", "player")
        driver:RegisterEvent("SPELL_UPDATE_COOLDOWN")
        driver:RegisterEvent("SPELL_UPDATE_CHARGES")
        driver:RegisterEvent("SPELLS_CHANGED")
        driver:RegisterEvent("PLAYER_REGEN_DISABLED")
        driver:RegisterEvent("PLAYER_REGEN_ENABLED")
        driver:RegisterEvent("PLAYER_TARGET_CHANGED")
        driver:RegisterEvent("CHALLENGE_MODE_START")
        driver:RegisterEvent("ZONE_CHANGED_NEW_AREA")
    else
        driver:UnregisterEvent("UNIT_AURA")
        driver:UnregisterEvent("UNIT_POWER_UPDATE")
        driver:UnregisterEvent("UNIT_MAXPOWER")
        driver:UnregisterEvent("SPELL_UPDATE_COOLDOWN")
        driver:UnregisterEvent("SPELL_UPDATE_CHARGES")
        driver:UnregisterEvent("SPELLS_CHANGED")
        driver:UnregisterEvent("PLAYER_REGEN_DISABLED")
        driver:UnregisterEvent("PLAYER_REGEN_ENABLED")
        driver:UnregisterEvent("PLAYER_TARGET_CHANGED")
        driver:UnregisterEvent("CHALLENGE_MODE_START")
        driver:UnregisterEvent("ZONE_CHANGED_NEW_AREA")
        SetTickerEnabled(false)
        FH.UI:HideAlert()
        FH.UI:HideStatus()
    end

    FH.Refresh()
end

local function PrintDebug()
    local ascRem, ascOnCD, ascSecret = FH.GetSpellCooldownRemaining(FH.SPELLS.ASCENDANCE)
    local skRem, skOnCD, skSecret = FH.GetSpellCooldownRemaining(FH.SPELLS.STORMKEEPER)
    local skBuff, skStacks, _, skBuffSecret = FH.GetPlayerBuffInfoSafe(FH.SPELLS.STORMKEEPER)
    local asRem, asOnCD, asSecret = FH.GetSpellCooldownRemaining(FH.SPELLS.ANCESTRAL_SWIFTNESS)
    local moteActive, _, moteSecret = FH.HasPlayerBuffSafe(FH.SPELLS.MASTER_OF_THE_ELEMENTS)
    local lvbCur, lvbMax, lvbSecret = FH.GetSpellChargesSafe(FH.SPELLS.LAVA_BURST)
    local msCur, msMax, msSecret = FH.GetMaelstromSafe()
    local fsActive, fsRem, fsSecret = FH.GetTargetDebuffSafe(FH.SPELLS.FLAME_SHOCK)
    local ancActive, ancStacks, _, ancSecret = FH.GetPlayerBuffInfoSafe(nil, FH.SPELLS.ANCESTRAL_INFLUENCE_NAME)

    Print(string.format(
        "Active=%s | Mode=%s(%s) | ShowContext=%s | Combat=%s | StatusStrip=%s",
        tostring(isActive),
        tostring(FH.db and FH.db.mode),
        tostring(FH.GetEffectiveMode()),
        tostring(ShouldShowAlerts()),
        tostring(InCombatLockdown()),
        tostring(FH.db and FH.db.showStatus)
    ))
    Print(string.format(
        "Ascendance: rem=%s onCD=%s secret=%s | Stormkeeper: rem=%s onCD=%s buff=%s(%s) secret=%s/%s",
        ascRem and string.format("%.1fs", ascRem) or "nil",
        tostring(ascOnCD),
        tostring(ascSecret),
        skRem and string.format("%.1fs", skRem) or "nil",
        tostring(skOnCD),
        tostring(skBuff),
        tostring(skStacks),
        tostring(skSecret),
        tostring(skBuffSecret)
    ))
    Print(string.format(
        "MotE: active=%s secret=%s | Lava Burst: %s/%s secret=%s | Maelstrom: %s/%s secret=%s",
        tostring(moteActive),
        tostring(moteSecret),
        tostring(lvbCur),
        tostring(lvbMax),
        tostring(lvbSecret),
        tostring(msCur),
        tostring(msMax),
        tostring(msSecret)
    ))
    Print(string.format(
        "Flame Shock (target): active=%s rem=%s secret=%s | Ancestors: active=%s stacks=%s secret=%s | AS: rem=%s onCD=%s secret=%s",
        tostring(fsActive),
        fsRem and string.format("%.1fs", fsRem) or "nil",
        tostring(fsSecret),
        tostring(ancActive),
        tostring(ancStacks),
        tostring(ancSecret),
        asRem and string.format("%.1fs", asRem) or "nil",
        tostring(asOnCD),
        tostring(asSecret)
    ))
end

driver:RegisterEvent("ADDON_LOADED")
driver:RegisterEvent("PLAYER_ENTERING_WORLD")
driver:RegisterEvent("PLAYER_SPECIALIZATION_CHANGED")

driver:SetScript("OnEvent", function(_, event, arg1)
    if event == "ADDON_LOADED" then
        if arg1 ~= addonName then
            return
        end
        InitDB()
        FH.UI:Init()
        driver:UnregisterEvent("ADDON_LOADED")
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_SPECIALIZATION_CHANGED" then
        UpdateSpecActivation()
    else
        FH.Refresh()
    end
end)

SLASH_FARSEERHELPER1 = "/fh"
SLASH_FARSEERHELPER2 = "/farseerhelper"

SlashCmdList["FARSEERHELPER"] = function(msg)
    local trimmed = string.lower(strtrim(msg or ""))
    local cmd, arg = trimmed:match("^(%S+)%s*(.-)$")
    cmd = cmd or ""

    if cmd == "unlock" then
        testIndex = 0
        FH.UI:SetLocked(false)
        Print("Frame unlocked. Drag to reposition, then run /fh lock.")
    elseif cmd == "lock" then
        testIndex = 0
        FH.UI:SetLocked(true)
        FH.Refresh()
        Print("Frame locked.")
    elseif cmd == "reset" then
        FH.UI:ResetPosition()
        Print("Frame position reset to default.")
    elseif cmd == "status" then
        FH.db.showStatus = not FH.db.showStatus
        if FH.db.locked then
            FH.Refresh()
        else
            FH.UI:SetLocked(false)
        end
        Print("Compact status strip: " .. (FH.db.showStatus and "ON" or "OFF"))
    elseif cmd == "mode" then
        if arg == "st" or arg == "aoe" or arg == "auto" then
            FH.db.mode = arg
        elseif arg == "" then
            local cycle = { auto = "st", st = "aoe", aoe = "auto" }
            FH.db.mode = cycle[FH.db.mode] or "auto"
        else
            Print("Usage: /fh mode st | aoe | auto")
            return
        end
        if FH.db.locked then
            FH.Refresh()
        else
            FH.UI:SetLocked(false)
        end
        Print(string.format("Mode set to %s (effective: %s).", string.upper(FH.db.mode), string.upper(FH.GetEffectiveMode())))
    elseif cmd == "test" then
        if not FH.db.locked then
            FH.UI:SetLocked(true)
        end
        local tests = FH.GetTestAlerts()
        testIndex = (testIndex + 1) % (#tests + 1)
        if testIndex == 0 then
            FH.UI:HideAlert()
            FH.UI:HideStatus()
            FH.Refresh()
            Print("Test preview cleared.")
        else
            local alert = tests[testIndex]
            FH.UI:ShowAlert(alert)
            if FH.db.showStatus then
                FH.UI:ShowStatus(FH.GetTestStatus())
            end
            Print(string.format("Test preview (%d/%d): %s", testIndex, #tests, alert.text))
        end
    elseif cmd == "debug" then
        PrintDebug()
    else
        Print("Commands: /fh unlock | /fh lock | /fh reset | /fh mode [st|aoe|auto] | /fh status | /fh test | /fh debug")
    end
end
