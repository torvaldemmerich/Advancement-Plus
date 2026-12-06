-- Theme: palette (user's Omarchy theme), fonts and small widget factories.
local _, ns = ...
local T = {}
ns.Theme = T

local function hex(h)
    return { tonumber(h:sub(1, 2), 16) / 255, tonumber(h:sub(3, 4), 16) / 255, tonumber(h:sub(5, 6), 16) / 255 }
end

local function lighten(c, f)
    return { c[1] + (1 - c[1]) * f, c[2] + (1 - c[2]) * f, c[3] + (1 - c[3]) * f }
end

local function darken(c, f)
    return { c[1] * (1 - f), c[2] * (1 - f), c[3] * (1 - f) }
end
T.lighten, T.darken = lighten, darken

T.c = {
    -- surfaces
    window   = hex("090b18"),   -- dark_background
    surface  = hex("0d1020"),   -- background
    card     = hex("1e2338"),   -- lighter_background
    deep     = hex("05060f"),   -- darker_background
    border   = hex("1e2338"),
    border2  = hex("2c3350"),
    -- text
    text     = hex("dde4f5"),   -- foreground
    light    = hex("bfc8de"),   -- light_foreground
    muted    = hex("78859f"),   -- dark_foreground
    bright   = hex("ffffff"),
    -- accent
    accent   = hex("8b75d9"),
    accentHi = hex("a594e6"),
    selection = hex("302954"),
    -- node states
    learned  = hex("8b75d9"), learnedBg = hex("1f1a3a"),
    available = hex("4fd6a8"), availableBg = hex("0f241f"),
    added    = hex("6fe9f5"), addedBg = hex("0e2730"),
    removed  = hex("e8566b"), removedBg = hex("2e1219"),
    locked   = hex("2a3048"), lockedFg = hex("5c6486"),
    -- misc
    line     = hex("1e2338"),
    lineOn   = hex("7a66c9"),
    gate     = hex("e08b72"),   -- orange
    rune     = hex("dfe08a"),   -- yellow
    danger   = hex("ff7a8d"), dangerBg = hex("2a1119"), dangerBorder = hex("5a2430"),
    good     = hex("74e8c1"),
}

-- Role aliases used across the UI.
T.c.bg = T.c.window
T.c.dark = T.c.deep
T.c.gold = T.c.accent
T.c.goldBg = T.c.selection
T.c.goldText = T.c.accentHi
T.c.green = T.c.available
T.c.blue = T.c.added
T.c.orange = T.c.gate

-- Cinzel for titles, Inter for everything else (both SIL OFL, licenses in Fonts\).
local FONT_DIR = "Interface\\AddOns\\AdvancementPlus\\Fonts\\"
T.font = {
    head = FONT_DIR .. "Cinzel-Bold.ttf",
    body = FONT_DIR .. "Inter-Regular.ttf",
    bold = FONT_DIR .. "Inter-SemiBold.ttf",
}
local FALLBACK = {
    [T.font.head] = "Fonts\\FRIZQT__.TTF",
    [T.font.body] = "Fonts\\ARIALN.TTF",
    [T.font.bold] = "Fonts\\ARIALN.TTF",
}

-- SetFont returns nil when the file cannot be loaded; fall back to a game font then.
function T.SetFont(region, font, size, flags)
    if not region:SetFont(font, size, flags) then
        region:SetFont(FALLBACK[font] or "Fonts\\FRIZQT__.TTF", size, flags)
    end
end

T.size = {
    node = 38,
    step = 52,
    half = 18,
    choice = 34,     -- each side of a side-by-side choice
    choiceGap = 16,  -- room for the "or" pill between them
    railGap = 26,
}

T.WHITE = "Interface\\Buttons\\WHITE8X8"

-- Square 1px / 2px borders (nodes, chips) and soft rounded borders (panels, buttons).
local SQUARE1 = { bgFile = T.WHITE, edgeFile = T.WHITE, edgeSize = 1, insets = { left = 1, right = 1, top = 1, bottom = 1 } }
local SQUARE2 = { bgFile = T.WHITE, edgeFile = T.WHITE, edgeSize = 2, insets = { left = 2, right = 2, top = 2, bottom = 2 } }
local ROUND = {
    bgFile = T.WHITE, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 12,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
}

-- kind: nil/1 = square 1px, 2 = square 2px, "round" = rounded.
function T.Paint(frame, bg, border, kind)
    local backdrop = (kind == "round" and ROUND) or ((kind == 2 or kind == true) and SQUARE2) or SQUARE1
    if frame.backdropKind ~= backdrop then
        frame:SetBackdrop(backdrop)
        frame.backdropKind = backdrop
    end
    frame:SetBackdropColor(bg[1], bg[2], bg[3], 1)
    local b = border or bg
    frame:SetBackdropBorderColor(b[1], b[2], b[3], 1)
end

function T.Panel(parent, bg, border, kind)
    local f = CreateFrame("Frame", nil, parent)
    T.Paint(f, bg or T.c.surface, border or T.c.border, kind or "round")
    return f
end

function T.Text(parent, size, color, font, layer)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    T.SetFont(fs, font or T.font.body, size or 13)
    local col = color or T.c.text
    fs:SetTextColor(col[1], col[2], col[3])
    fs:SetJustifyH("LEFT")
    return fs
end

function T.SetTextColor(fs, color)
    fs:SetTextColor(color[1], color[2], color[3])
end

function T.Shown(region, shown)
    if shown then region:Show() else region:Hide() end
end

function T.Rect(parent, color, layer)
    local tex = parent:CreateTexture(nil, layer or "ARTWORK")
    tex:SetTexture(color[1], color[2], color[3], 1)
    return tex
end

-- Vertical sheen inside a rounded frame: lighter at the top, base colour at the bottom.
function T.Sheen(frame)
    local tex = frame:CreateTexture(nil, "BORDER")
    tex:SetPoint("TOPLEFT", 3, -3)
    tex:SetPoint("BOTTOMRIGHT", -3, 3)
    tex:SetTexture(T.WHITE)
    frame.sheen = tex
    return tex
end

function T.SetSheen(frame, base, amount)
    local top = lighten(base, amount or 0.10)
    frame.sheen:SetGradientAlpha("VERTICAL", base[1], base[2], base[3], 1, top[1], top[2], top[3], 1)
end

-- Buttons ---------------------------------------------------------------------
-- primary: filled accent. accent: tinted accent outline. secondary: neutral. danger: red tint.
local STYLES = {
    primary   = { bg = "accent", border = "accentHi", fg = "bright", hover = "bright" },
    accent    = { bg = "selection", border = "accent", fg = "text", hover = "accentHi" },
    secondary = { bg = "card", border = "border2", fg = "text", hover = "accent" },
    danger    = { bg = "dangerBg", border = "dangerBorder", fg = "danger", hover = "danger" },
}

local function IsEnabled(button)
    local e = button:IsEnabled()
    return e == 1 or e == true
end

local function ButtonPaint(button)
    local style = STYLES[button.style] or STYLES.secondary
    local enabled = IsEnabled(button)
    local base, border, fg = T.c[style.bg], T.c[style.border], T.c[style.fg]
    if not enabled then
        base, border, fg = T.c.surface, T.c.border, T.c.lockedFg
    elseif button.pressed then
        base = darken(base, 0.18)
    elseif button.hover then
        base = lighten(base, 0.06)
        border = T.c[style.hover]
    end
    T.Paint(button, base, border, "round")
    T.SetSheen(button, base, enabled and 0.12 or 0.03)
    button.label:SetTextColor(fg[1], fg[2], fg[3])
    if button.arrow then
        button.arrow:SetVertexColor(fg[1], fg[2], fg[3])
    end
    button.label:ClearAllPoints()
    local dx = button.arrow and -7 or 0
    if button.pressed and enabled then
        button.label:SetPoint("CENTER", dx + 1, -1)
    else
        button.label:SetPoint("CENTER", dx, 0)
    end
end

function T.Button(parent, width, height, label, style)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    b.style = style or "secondary"
    T.Sheen(b)
    b.label = T.Text(b, 13, nil, T.font.bold)
    b.label:SetText(label)
    b.Repaint = ButtonPaint
    b:SetScript("OnEnter", function(self)
        self.hover = true
        ButtonPaint(self)
        if self.tooltipTitle then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(self.tooltipTitle, 1, 1, 1)
            if self.tooltipText then
                GameTooltip:AddLine(self.tooltipText, nil, nil, nil, true)
            end
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        self.hover, self.pressed = false, false
        ButtonPaint(self)
        GameTooltip:Hide()
    end)
    b:SetScript("OnMouseDown", function(self) self.pressed = true ButtonPaint(self) end)
    b:SetScript("OnMouseUp", function(self) self.pressed = false ButtonPaint(self) end)
    b:SetScript("OnEnable", ButtonPaint)
    b:SetScript("OnDisable", ButtonPaint)
    ButtonPaint(b)
    return b
end

-- A small down-chevron on the right side of a button (for drop-down style buttons).
function T.AddArrow(button)
    local arrow = button:CreateTexture(nil, "OVERLAY")
    arrow:SetSize(16, 16)
    arrow:SetPoint("RIGHT", -10, 0)
    arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    -- the texture points right; rotate it 90 degrees clockwise so it points down
    arrow:SetTexCoord(0, 1, 1, 1, 0, 0, 1, 0)
    button.arrow = arrow
    ButtonPaint(button)
end

function T.SetButtonEnabled(button, enabled)
    if enabled then button:Enable() else button:Disable() end
    ButtonPaint(button)
end

-- A small flat button for rows inside menus (Armory, Import, rename).
function T.SmallButton(parent, width, label, style)
    local b = T.Button(parent, width, 24, label, style)
    T.SetFont(b.label, T.font.bold, 11)
    return b
end

-- Drop-down panel shown under a button. Closed by its button, by opening another one or when the window hides.
function T.Popover(parent, width)
    local p = CreateFrame("Frame", nil, parent)
    p:SetWidth(width)
    p:SetFrameStrata("DIALOG")
    p:SetToplevel(true)
    p:EnableMouse(true)
    T.Paint(p, T.c.card, T.c.accent, "round")
    p:Hide()
    return p
end

-- Single-line text field with a placeholder.
function T.EditBox(parent, width, height, placeholder)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(width, height)
    e:SetAutoFocus(false)
    e:SetTextInsets(10, 10, 0, 0)
    T.SetFont(e, T.font.body, 13)
    e:SetTextColor(T.c.text[1], T.c.text[2], T.c.text[3])
    T.Paint(e, T.c.window, T.c.border2, "round")
    e.placeholder = T.Text(e, 13, T.c.muted, T.font.body)
    e.placeholder:SetPoint("LEFT", 10, 0)
    e.placeholder:SetText(placeholder or "")
    local function UpdatePlaceholder(self)
        T.Shown(self.placeholder, self:GetText() == "" and not self.hasFocus)
    end
    e:SetScript("OnEditFocusGained", function(self)
        self.hasFocus = true
        UpdatePlaceholder(self)
        self:SetBackdropBorderColor(T.c.accent[1], T.c.accent[2], T.c.accent[3], 1)
    end)
    e:SetScript("OnEditFocusLost", function(self)
        self.hasFocus = false
        UpdatePlaceholder(self)
        local b = self.highlightBorder or T.c.border2
        self:SetBackdropBorderColor(b[1], b[2], b[3], 1)
    end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    e.UpdatePlaceholder = UpdatePlaceholder
    return e
end

-- Pill-shaped toggle (filter chips). chip:SetOn(bool); chip.label; optional chip.count text.
local function ChipPaint(chip)
    local on, c = chip.on, T.c
    local accent = chip.accent or c.accent
    local bg = on and c.selection or (chip.hover and c.card or c.surface)
    local border = on and accent or (chip.hover and c.accent or c.border2)
    T.Paint(chip, bg, border, "round")
    T.SetTextColor(chip.label, on and c.bright or (chip.fg or c.light))
end

function T.Chip(parent, text, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(height or 26)
    b.label = T.Text(b, 12, T.c.light, T.font.bold)
    b.label:SetPoint("LEFT", 11, 0)
    b.count = T.Text(b, 11, T.c.muted, T.font.body)
    b.count:SetPoint("LEFT", b.label, "RIGHT", 5, 0)
    b.SetOn = function(self, on)
        self.on = on and true or false
        ChipPaint(self)
    end
    b.SetText2 = function(self, label, count)
        self.label:SetText(label)
        self.count:SetText(count or "")
        local w = self.label:GetStringWidth() + 22 + (count and count ~= "" and (self.count:GetStringWidth() + 5) or 0)
        self:SetWidth(w)
    end
    b:SetScript("OnEnter", function(self)
        self.hover = true
        ChipPaint(self)
        if self.tooltipTitle then
            GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
            GameTooltip:SetText(self.tooltipTitle, 1, 1, 1)
            if self.tooltipText then GameTooltip:AddLine(self.tooltipText, nil, nil, nil, true) end
            GameTooltip:Show()
        end
    end)
    b:SetScript("OnLeave", function(self)
        self.hover = false
        ChipPaint(self)
        GameTooltip:Hide()
    end)
    b:SetText2(text or "")
    b:SetOn(false)
    return b
end

-- Small checkbox with a label. box:SetChecked(bool); box.onChange(checked).
function T.Check(parent, text)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(18)
    b.box = T.Panel(b, T.c.window, T.c.border2, 1)
    b.box:SetSize(14, 14)
    b.box:SetPoint("LEFT", 0, 0)
    b.mark = T.Rect(b.box, T.c.accent, "OVERLAY")
    b.mark:SetPoint("TOPLEFT", 3, -3)
    b.mark:SetPoint("BOTTOMRIGHT", -3, 3)
    b.label = T.Text(b, 11, T.c.light, T.font.body)
    b.label:SetPoint("LEFT", b.box, "RIGHT", 6, 0)
    b.label:SetText(text or "")
    b:SetWidth(b.label:GetStringWidth() + 22)
    b.SetChecked = function(self, on)
        self.checked = on and true or false
        T.Shown(self.mark, self.checked)
    end
    b:SetScript("OnClick", function(self)
        self:SetChecked(not self.checked)
        if self.onChange then self.onChange(self.checked) end
    end)
    b:SetChecked(false)
    return b
end
