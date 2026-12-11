-- Core: addon table, event dispatch, saved variables, slash command.
local ADDON, ns = ...
AdvancementPlus = ns
ns.name = ADDON
ns.version = "0.9.11"

BINDING_HEADER_COAPLANNER = "Advancement Plus"
BINDING_NAME_COAPLANNER_TOGGLE = "Toggle Advancement Plus"
BINDING_NAME_COAPLANNER_VANITY = "Advancement Plus: Vanity tab"

local DEFAULTS = {
    scale = 0.9,
    point = nil,          -- { point, relativePoint, x, y }
    replaceDefault = false,
    replaceAsked = false, -- the welcome dialog offering "replace" was answered
    welcomeShown = false, -- the welcome screen was shown once
    rememberFilters = false, -- keep Vanity / Wardrobe filters and search when the window reopens
}

local eventFrame = CreateFrame("Frame")
local handlers = {}

local function Dispatch(event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        -- one failing handler must not stop the others for the same event (BAG_UPDATE feeds several pages)
        local ok, err = pcall(list[i], event, ...)
        if not ok then geterrorhandler()(err) end
    end
end

-- Register fn(event, ...) for an event. Several handlers per event are allowed.
-- Game events go through a frame; the client's custom events (e.g. ASCENSION_STORE_COLLECTION_ITEM_LEARNED)
-- are not frame events and are delivered through C_Hook, which accepts registrations from addons.
function ns.On(event, fn)
    local list = handlers[event]
    if not list then
        list = {}
        handlers[event] = list
        local ok = pcall(eventFrame.RegisterEvent, eventFrame, event)
        if not ok and C_Hook and C_Hook.Register then
            C_Hook:Register(handlers, event, function(...) Dispatch(event, ...) end)
        end
    end
    list[#list + 1] = fn
end

-- Client custom events only (never frame events), e.g. ASCENSION_STORE_COLLECTION_ITEM_LEARNED.
local custom = {}
function ns.OnCustom(event, fn)
    if not (C_Hook and C_Hook.Register) then return end
    local list = custom[event]
    if not list then
        list = {}
        custom[event] = list
        C_Hook:Register(custom, event, function(...)
            for i = 1, #list do list[i](event, ...) end
        end)
    end
    list[#list + 1] = fn
end

eventFrame:SetScript("OnEvent", function(_, event, ...) Dispatch(event, ...) end)

function ns.Print(msg)
    DEFAULT_CHAT_FRAME:AddMessage("|cff35eebbAdvancement Plus:|r " .. tostring(msg))
end

ns.On("ADDON_LOADED", function(_, name)
    if name ~= ADDON then return end
    AdvancementPlusDB = AdvancementPlusDB or {}
    for key, value in pairs(DEFAULTS) do
        if AdvancementPlusDB[key] == nil then
            AdvancementPlusDB[key] = value
        end
    end
    ns.db = AdvancementPlusDB
end)

local function ShowHelp()
    ns.Print("/adv - open or close the window")
    ns.Print("/adv scale <0.5-1.5> - window scale (now " .. tostring(ns.db and ns.db.scale) .. ")")
    ns.Print("/adv replace on|off - open this window with the Talents key instead of the default one")
    ns.Print("/adv vanity - open the Vanity collection")
    ns.Print("/adv wardrobe - open the Wardrobe")
    ns.Print("/adv vanitydump - save the raw Vanity data for troubleshooting (/adv vanitydump clear removes it)")
    ns.Print("/adv wardrobedump - save the raw Wardrobe data for troubleshooting (/adv wardrobedump clear removes it)")
    ns.Print("/adv welcome - show the welcome screen again")
    ns.Print("/adv classic - open the default Character Advancement window")
    ns.Print("/adv debug - print what the addon reads from the game")
end

SLASH_COAPLANNER1 = "/adv"
SLASH_COAPLANNER2 = "/advplus"
SlashCmdList.COAPLANNER = function(msg)
    local command, arg = strmatch(strlower(msg or ""), "^%s*(%S*)%s*(.-)%s*$")
    if command == "" then
        ns.UI:Toggle()
    elseif command == "scale" then
        local value = tonumber(arg)
        if value and value >= 0.5 and value <= 1.5 then
            ns.db.scale = value
            ns.UI:ApplyScale()
        else
            ns.Print("Usage: /adv scale 0.9")
        end
    elseif command == "replace" then
        if arg == "on" or arg == "off" then
            ns.UI:SetReplaceDefault(arg == "on")
            ns.Print("Talents key opens " .. (ns.db.replaceDefault and "this window." or "the default window."))
        else
            ns.Print("Usage: /adv replace on|off")
        end
    elseif command == "welcome" then
        ns.UI:ShowWelcome()
    elseif command == "vanity" then
        ns.VanityUI:Toggle()
    elseif command == "wardrobe" then
        ns.WardrobeUI:Toggle()
    elseif command == "vanitydump" then
        if arg == "clear" then
            ns.db.vanityDump = nil
            ns.Print("Vanity dump removed from the saved settings.")
        else
            if not ns.VanityData.IsLoaded() then ns.VanityData.Load() end
            local dump, err = ns.VanityData.Dump()
            if dump then
                ns.Print(string.format("Vanity dump saved: %d items, %d fields. Type /reload to write it to disk.",
                    dump.count, #dump.fields))
            else
                ns.Print(err)
            end
        end
    elseif command == "wardrobedump" then
        if arg == "clear" then
            ns.db.wardrobeDump = nil
            ns.Print("Wardrobe dump removed from the saved settings.")
        else
            local dump, err = ns.WardrobeData.Dump()
            if dump then
                ns.Print(string.format("Wardrobe dump saved: %d categories, %d appearances. Type /reload to write it to disk.",
                    #dump.categories, dump.count))
            else
                ns.Print(err)
            end
        end
    elseif command == "classic" then
        ns.UI:OpenClassic()
    elseif command == "debug" then
        ns.State.Debug()
    else
        ShowHelp()
    end
end
