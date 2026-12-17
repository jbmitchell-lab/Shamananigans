local _, FH = ...

local UI = {}
FH.UI = UI

local DEFAULT_POSITION = {
    point = "CENTER",
    relativePoint = "CENTER",
    x = 0,
    y = 140,
}

local ALERT_HEIGHT = 32
local STATUS_HEIGHT = 20
local STATUS_GAP = 2
local MIN_WIDTH = 240
local ICON_SIZE = 22
local ACCENT_WIDTH = 3
local UNLOCKED_COLOR = { 0.35, 0.65, 1.00 }

local container
local alertBar
local statusBar

local function CreateFlatBackdrop(parent, bgAlpha)
    local border = parent:CreateTexture(nil, "BACKGROUND", nil, -2)
    border:SetPoint("TOPLEFT", -1, 1)
    border:SetPoint("BOTTOMRIGHT", 1, -1)
    border:SetColorTexture(0, 0, 0, 0.90)

    local bg = parent:CreateTexture(nil, "BACKGROUND", nil, -1)
    bg:SetAllPoints()
    bg:SetColorTexture(0.05, 0.05, 0.07, bgAlpha)
    return bg
end

local function FormatStatusSegments(segments)
    if not segments or #segments == 0 then
        return ""
    end

    local parts = {}
    for i = 1, #segments do
        local seg = segments[i]
        local c = seg.color or { 0.85, 0.87, 0.92 }
        local hex = string.format("%02x%02x%02x",
            math.floor(c[1] * 255 + 0.5),
            math.floor(c[2] * 255 + 0.5),
            math.floor(c[3] * 255 + 0.5)
        )
        parts[i] = string.format("|cff8b92a0%s|r |cff%s%s|r", seg.label, hex, seg.value)
    end
    return table.concat(parts, "   |cff3d424d||r   ")
end

function UI:Init()
    if container then
        return
    end

    -- Invisible anchor container holding both alertBar and statusBar so dragging moves both together
    container = CreateFrame("Frame", "FarseerHelperFrame", UIParent)
    container:SetSize(MIN_WIDTH, ALERT_HEIGHT + STATUS_GAP + STATUS_HEIGHT)
    container:SetFrameStrata("HIGH")
    container:SetClampedToScreen(true)
    container:SetMovable(true)
    container:EnableMouse(false)

    -- Top banner: high-priority compound alert
    alertBar = CreateFrame("Frame", nil, container)
    alertBar:SetPoint("TOP", container, "TOP", 0, 0)
    alertBar:SetSize(MIN_WIDTH, ALERT_HEIGHT)
    alertBar.bg = CreateFlatBackdrop(alertBar, 0.84)

    local accent = alertBar:CreateTexture(nil, "ARTWORK")
    accent:SetPoint("TOPLEFT", 0, 0)
    accent:SetPoint("BOTTOMLEFT", 0, 0)
    accent:SetWidth(ACCENT_WIDTH)
    accent:SetColorTexture(1, 1, 1, 1)
    alertBar.accent = accent

    local icon = alertBar:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON_SIZE, ICON_SIZE)
    icon:SetPoint("LEFT", accent, "RIGHT", 8, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    alertBar.icon = icon

    local text = alertBar:CreateFontString(nil, "OVERLAY")
    text:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
    text:SetPoint("LEFT", icon, "RIGHT", 8, 0)
    text:SetJustifyH("LEFT")
    text:SetTextColor(0.95, 0.96, 0.98, 1)
    alertBar.text = text

    alertBar:Hide()

    -- Bottom compact strip: Ancestral Influence / Stormkeeper / Ancestral Swiftness
    statusBar = CreateFrame("Frame", nil, container)
    statusBar:SetPoint("TOP", alertBar, "BOTTOM", 0, -STATUS_GAP)
    statusBar:SetSize(MIN_WIDTH, STATUS_HEIGHT)
    statusBar.bg = CreateFlatBackdrop(statusBar, 0.76)

    local statusText = statusBar:CreateFontString(nil, "OVERLAY")
    statusText:SetFont(STANDARD_TEXT_FONT, 11, "OUTLINE")
    statusText:SetPoint("CENTER", statusBar, "CENTER", 0, 0)
    statusText:SetJustifyH("CENTER")
    statusBar.text = statusText

    statusBar:Hide()

    container:SetScript("OnDragStart", function(self)
        if not FH.db.locked then
            self:StartMoving()
        end
    end)

    container:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, relativePoint, x, y = self:GetPoint(1)
        FH.db.position = {
            point = point or DEFAULT_POSITION.point,
            relativePoint = relativePoint or DEFAULT_POSITION.relativePoint,
            x = math.floor((x or 0) + 0.5),
            y = math.floor((y or 0) + 0.5),
        }
    end)

    container:Show()
    self:ApplyPosition()
    self:SetLocked(FH.db.locked)
end

function UI:ApplyPosition()
    if not container then
        return
    end
    local pos = (FH.db and FH.db.position) or DEFAULT_POSITION
    container:ClearAllPoints()
    container:SetPoint(pos.point, UIParent, pos.relativePoint, pos.x, pos.y)
end

function UI:ResetPosition()
    FH.db.position = {
        point = DEFAULT_POSITION.point,
        relativePoint = DEFAULT_POSITION.relativePoint,
        x = DEFAULT_POSITION.x,
        y = DEFAULT_POSITION.y,
    }
    self:ApplyPosition()
end

function UI:SetLocked(locked)
    FH.db.locked = locked and true or false
    if not container then
        return
    end

    if FH.db.locked then
        container:EnableMouse(false)
        container:RegisterForDrag()
        alertBar:Hide()
        statusBar:Hide()
    else
        container:EnableMouse(true)
        container:RegisterForDrag("LeftButton")
        self:ShowAlert({
            text = "FarseerHelper — Drag to move (/fh lock)",
            color = UNLOCKED_COLOR,
            icon = FH.GetSpellTextureSafe(FH.SPELLS.ASCENDANCE),
        })
        if FH.db.showStatus then
            self:ShowStatus(FH.GetTestStatus())
        else
            statusBar:Hide()
        end
    end
end

function UI:ShowAlert(alert)
    if not alertBar or not alert then
        return
    end

    local color = alert.color or UNLOCKED_COLOR
    alertBar.accent:SetColorTexture(color[1], color[2], color[3], 1)
    alertBar.icon:SetTexture(alert.icon or 134400)
    alertBar.text:SetText(alert.text or "")

    local textWidth = alertBar.text:GetStringWidth() or 0
    local targetWidth = math.max(MIN_WIDTH, ACCENT_WIDTH + 8 + ICON_SIZE + 8 + textWidth + 14)
    alertBar:SetWidth(targetWidth)
    container:SetWidth(math.max(targetWidth, statusBar:GetWidth() or MIN_WIDTH))
    alertBar:Show()
end

function UI:HideAlert()
    if not alertBar then
        return
    end
    if FH.db and not FH.db.locked then
        return
    end
    alertBar:Hide()
end

function UI:ShowStatus(segments)
    if not statusBar then
        return
    end
    local formatted = FormatStatusSegments(segments)
    if formatted == "" then
        statusBar:Hide()
        return
    end

    statusBar.text:SetText(formatted)
    local textWidth = statusBar.text:GetStringWidth() or 0
    local targetWidth = math.max(MIN_WIDTH, textWidth + 24)
    statusBar:SetWidth(targetWidth)
    if not alertBar:IsShown() then
        container:SetWidth(targetWidth)
    end
    statusBar:Show()
end

function UI:HideStatus()
    if not statusBar then
        return
    end
    if FH.db and not FH.db.locked then
        return
    end
    statusBar:Hide()
end
