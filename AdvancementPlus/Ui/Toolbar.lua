-- Toolbar: the row under the header. Talent search (name or tooltip text) with a match count.
local _, ns = ...
local T = ns.Theme
local Toolbar = {}
ns.Toolbar = Toolbar

Toolbar.HEIGHT = 44
local ToolbarMixin = {}

function Toolbar.Create(parent)
    local self = setmetatable({}, { __index = ToolbarMixin })
    local f = T.Panel(parent, T.c.surface, T.c.border, 1)
    f:SetHeight(Toolbar.HEIGHT)
    self.frame = f

    local box = T.EditBox(f, 320, 30, "Search talents (name or tooltip text)")
    box:SetPoint("LEFT", 20, 0)
    box:SetTextInsets(30, 28, 0, 0)
    box.placeholder:ClearAllPoints()
    box.placeholder:SetPoint("LEFT", 30, 0)
    local glass = box:CreateTexture(nil, "OVERLAY")
    glass:SetSize(14, 14)
    glass:SetPoint("LEFT", 10, -1)
    glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
    glass:SetVertexColor(T.c.muted[1], T.c.muted[2], T.c.muted[3])
    self.box = box

    local clear = CreateFrame("Button", nil, box)
    clear:SetSize(20, 20)
    clear:SetPoint("RIGHT", -5, 0)
    clear.text = T.Text(clear, 12, T.c.light, T.font.bold)
    clear.text:SetPoint("CENTER", 0, 0)
    clear.text:SetText("x")
    clear:SetScript("OnEnter", function(b) T.SetTextColor(b.text, T.c.bright) end)
    clear:SetScript("OnLeave", function(b) T.SetTextColor(b.text, T.c.light) end)
    clear:SetScript("OnClick", function()
        box:SetText("")
        box:ClearFocus()
    end)
    clear:Hide()
    self.clear = clear

    box:SetScript("OnTextChanged", function(e)
        e:UpdatePlaceholder()
        T.Shown(clear, e:GetText() ~= "")
        ns.UI:SetSearch(e:GetText())
    end)
    box:SetScript("OnEscapePressed", function(e)
        if e:GetText() ~= "" then e:SetText("") end
        e:ClearFocus()
    end)

    self.info = T.Text(f, 12, T.c.muted, T.font.body)
    self.info:SetPoint("LEFT", box, "RIGHT", 14, 0)
    return self
end

-- enabled: search only works on the talent screen. hits: number of matches, or nil without a search.
function ToolbarMixin:Render(enabled, query, hits)
    local box = self.box
    box:EnableMouse(enabled)
    box:SetAlpha(enabled and 1 or 0.45)
    if not enabled and box.hasFocus then box:ClearFocus() end
    box.highlightBorder = query and T.c.bright or nil
    if not box.hasFocus then
        local b = box.highlightBorder or T.c.border2
        box:SetBackdropBorderColor(b[1], b[2], b[3], 1)
    end

    if not enabled then
        self.info:SetText("Search works on the talent screen")
        T.SetTextColor(self.info, T.c.muted)
    elseif not query then
        self.info:SetText(box:GetText() ~= "" and "Type at least 2 letters" or "Try \"bleed\", \"stun\" or \"crit\"")
        T.SetTextColor(self.info, T.c.muted)
    elseif hits > 0 then
        self.info:SetText(hits == 1 and "1 talent matches" or string.format("%d talents match", hits))
        T.SetTextColor(self.info, T.c.bright)
    else
        self.info:SetText("No talents match")
        T.SetTextColor(self.info, T.c.muted)
    end
end
