-- SharePopup: the link strip under the header, and the import dialog.
local _, ns = ...
local T = ns.Theme
local SharePopup = {}
ns.SharePopup = SharePopup

local HEIGHT = 46
local Strip = {}

function SharePopup.Create(parent)
    local self = setmetatable({}, { __index = Strip })
    local f = T.Panel(parent, T.c.card, T.c.border)
    f:SetHeight(HEIGHT)
    f:Hide()
    self.frame = f

    local label = T.Text(f, 13, T.c.muted, T.font.body)
    label:SetPoint("LEFT", 20, 0)
    label:SetText("coa-core.org link")

    self.status = T.Text(f, 13, T.c.green, T.font.body)
    self.status:SetPoint("RIGHT", -20, 0)
    self.status:SetJustifyH("RIGHT")

    local box = CreateFrame("EditBox", nil, f)
    box:SetHeight(30)
    box:SetPoint("LEFT", label, "RIGHT", 12, 0)
    box:SetPoint("RIGHT", self.status, "LEFT", -12, 0)
    box:SetAutoFocus(false)
    T.SetFont(box, T.font.body, 13)
    box:SetTextColor(T.c.text[1], T.c.text[2], T.c.text[3])
    box:SetTextInsets(8, 8, 0, 0)
    T.Paint(box, T.c.bg, T.c.border2)
    box:SetScript("OnEscapePressed", function(b) b:ClearFocus() end)
    box:SetScript("OnEditFocusGained", function(b) b:HighlightText() end)
    -- Read-only: put the link back if the player types into it.
    box:SetScript("OnTextChanged", function(b, userInput)
        if userInput and self.url then
            b:SetText(self.url)
            b:HighlightText()
        end
    end)
    self.box = box
    return self
end

function Strip:Open(url)
    self.url = url or ""
    self.box:SetText(self.url)
    self.frame:Show()
    if ns.Share.Copy(self.url) then
        self.status:SetText("Copied to clipboard")
        T.SetTextColor(self.status, T.c.green)
    else
        self.status:SetText("Press Ctrl+C to copy")
        T.SetTextColor(self.status, T.c.muted)
        self.box:SetFocus()
        self.box:HighlightText()
    end
end

function Strip:Close()
    self.box:ClearFocus()
    self.frame:Hide()
end

function Strip:IsOpen()
    return self.frame:IsShown()
end

function Strip:Update(url)
    if self:IsOpen() and url ~= self.url then
        self.url = url or ""
        self.box:SetText(self.url)
        self.status:SetText("Link updated")
        T.SetTextColor(self.status, T.c.muted)
    end
end

StaticPopupDialogs["COAPLANNER_IMPORT"] = {
    text = "Paste a coa-core.org talent link. It replaces your staged changes; nothing is learned until you click Apply.",
    button1 = "Import",
    button2 = CANCEL,
    hasEditBox = true,
    hasWideEditBox = 1,
    maxLetters = 2048,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    OnShow = function(self)
        local box = self.wideEditBox or self.editBox
        box:SetText("")
        box:SetFocus()
    end,
    OnAccept = function(self)
        local box = self.wideEditBox or self.editBox
        ns.UI:Import(box:GetText())
    end,
    EditBoxOnEnterPressed = function(self)
        local parent = self:GetParent()
        ns.UI:Import(self:GetText())
        parent:Hide()
    end,
    EditBoxOnEscapePressed = function(self)
        self:GetParent():Hide()
    end,
}

StaticPopupDialogs["COAPLANNER_UNSAVED"] = {
    text = "You have talent changes that are not applied.",
    button1 = APPLY or "Apply",
    button2 = DISCARD or "Discard",
    button3 = GO_BACK or "Go back",
    timeout = 0,
    whileDead = true,
    noCancelOnEscape = true, -- ESC must not run button2 (Discard)
    OnButton1 = function() ns.Api.Apply() end,
    OnButton2 = function() ns.Api.Undo() end,
    OnButton3 = function() ns.UI:Show() end,
    OnShow = function(self)
        local info = ns.Api.ApplyInfo()
        if info.ok then self.button1:Enable() else self.button1:Disable() end
    end,
}
