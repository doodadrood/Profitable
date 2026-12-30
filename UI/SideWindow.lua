local PF = _G.PF or {}
_G.PF = PF
_G.Profitable = PF

PF.SideWindow = {}

local sideFrame = nil
local onboardingFrame = nil
local settingsFrame = nil
local snoozedFrame = nil
local ahToggleButton = nil
local minimapButton = nil
local minimapUsesLibDBIcon = false
local eventFrame = CreateFrame("Frame")
local playButtons = {}
local hmButtons = {}
local levelingPlayButtons = {}
local repCurrencyButtons = {}
local repTurnInButtons = {}
local activeSideTab = "PROFIT"
local filterTagButtons = {}
local settingsCheckRows = {}
local priceSourceButtons = {}
local snoozedRows = {}
local TOP_ROWS = 5
local HM_ROWS = 2
local REP_TOP_ROWS = 2
local MAX_SNOOZED_ROWS = 12

local LEVELING_RECOVERY_CYCLE = { "VENDOR", "AH", "DE", "NONE" }
local LEVELING_RECOVERY_LABELS = {
    VENDOR = "Recovery: Vendor",
    AH     = "Recovery: AH",
    DE     = "Recovery: DE",
    NONE   = "Recovery: None",
}

local FILTER_TAGS = {
    {
        key = "assumeCanDisenchant",
        frameName = "PF_FilterTag_Disenchant",
        label = "DE",
        width = 44,
        defaultVal = true,
        tooltipTitle = "Disenchant Plays ([Buy and DE] / [Craft and DE])",
        tooltipDesc = "Toggle showing plays that require disenchanting uncommon/rare/epic gear. Turn OFF on non-enchanter characters if you don't want to disenchant.",
    },
    {
        key = "showCraftPlays",
        frameName = "PF_FilterTag_Craft",
        label = "Craft",
        width = 58,
        defaultVal = true,
        tooltipTitle = "Crafting Plays ([Craft and AH] / [Craft and Vendor])",
        tooltipDesc = "Toggle showing profession crafting plays.",
    },
    {
        key = "showVendorPlays",
        frameName = "PF_FilterTag_Vendor",
        label = "Vendor",
        width = 66,
        defaultVal = true,
        tooltipTitle = "Direct Vendor Flips ([Vendor])",
        tooltipDesc = "Toggle showing items listed on the Auction House below their NPC vendor sell price.",
    },
    {
        key = "buyoutOnly",
        frameName = "PF_FilterTag_BuyoutOnly",
        label = "Buyout",
        width = 72,
        defaultVal = true,
        tooltipTitle = "Buyout Only (Exclude Bid-Only Auctions)",
        tooltipDesc = "When ON, strictly excludes AH listings that only have a bid option and no instant buyout price.",
    },
    {
        key = "includeAllCharRecipes",
        frameName = "PF_FilterTag_AllKnown",
        label = "All Known",
        width = 96,
        defaultVal = false,
        tooltipTitle = "All Known Recipes (Same Realm & Faction)",
        tooltipDesc = "When ON, includes crafting recipes remembered from your other same-realm, same-faction characters so you can buy mats on one character (e.g. a bank alt) and mail them to your crafter.",
    },
}

local SETTINGS_OPTIONS = {
    {
        key = "showSideWindow",
        frameName = "PF_SettingRow_AutoOpen",
        label = "Auto-Open Side Window at Auction House",
        desc = "Uncheck to keep Profitable hidden at the AH until you click the Profitable button or /pf.",
        defaultVal = true,
    },
    {
        key = "showMinimapButton",
        frameName = "PF_SettingRow_Minimap",
        label = "Show Minimap Button (OneForAll / LibDBIcon Compatible)",
        desc = "Show a circular minimap button that collapses cleanly into button-collector addons.",
        defaultVal = true,
    },
    {
        key = "autoSnoozeOnCraft",
        frameName = "PF_SettingRow_AutoSnoozeCraft",
        label = "Auto-Snooze Crafted Plays (12 Hours)",
        desc = "Automatically hide a crafting play for 12h after you craft it so Top 5 rotates fresh plays.",
        defaultVal = true,
    },
    {
        key = "buyoutOnly",
        frameName = "PF_SettingRow_BuyoutOnly",
        label = "Buyout Only (Exclude Bid-Only Auctions)",
        desc = "Ignore AH listings that only have a bid option and no buyout price.",
        defaultVal = true,
    },
    {
        key = "assumeCanDisenchant",
        frameName = "PF_SettingRow_Disenchant",
        label = "Include Disenchant Plays (Buy & DE / Craft & DE)",
        desc = "Uncheck on non-enchanter characters to hide all disenchant plays.",
        defaultVal = true,
    },
    {
        key = "showDisenchantTooltip",
        frameName = "PF_SettingRow_DETooltip",
        label = "Show Disenchant Value & Materials on Tooltips",
        desc = "Show average DE price, best action (DE/AH/Vendor), and drop odds beneath AH Price.",
        defaultVal = true,
    },
    {
        key = "showWritCrateTooltip",
        frameName = "PF_SettingRow_WritCrateTooltip",
        label = "Show Writ & Waylaid Crate Tooltips",
        desc = "Show fill cost, efficiency, bag readiness, and FILL/BUY/OK/SKIP verdict on Crates & Writs.",
        defaultVal = true,
    },
    {
        key = "showSupplyMatTooltip",
        frameName = "PF_SettingRow_SupplyMatTooltip",
        label = "Show Supply Material Reverse-Lookup Tooltips",
        desc = "Show a subtle hint on materials used in Waylaid Crates or Craftsman's Writs (Shift for all).",
        defaultVal = true,
    },
    {
        key = "showCraftPlays",
        frameName = "PF_SettingRow_Craft",
        label = "Include Crafting Plays (Craft & AH / Craft & Vendor)",
        desc = "Include profitable crafting plays from your professions.",
        defaultVal = true,
    },
    {
        key = "showVendorPlays",
        frameName = "PF_SettingRow_Vendor",
        label = "Include Direct Vendor Flips (Buy AH -> Sell to NPC)",
        desc = "Include items listed on the AH below their NPC vendor sell price.",
        defaultVal = true,
    },
    {
        key = "includeTrainerRecommendations",
        frameName = "PF_SettingRow_Trainer",
        label = "Include Trainer / Vendor Recipe Recommendations (+25 Skill)",
        desc = "Surface profitable recipes you can learn at a trainer or vendor.",
        defaultVal = true,
    },
    {
        key = "includeAllCharRecipes",
        frameName = "PF_SettingRow_Alts",
        label = "Include All Characters' Known Recipes (All Known)",
        desc = "Use scanned recipes from all same-realm, same-faction alts (quick-toggle via [All Known]).",
        defaultVal = false,
    },
    {
        key = "useHistoricalSpikeGuard",
        frameName = "PF_SettingRow_SpikeGuard",
        label = "Historical Spike Protection (14-Day Median Cap)",
        desc = "Cap spiked exit prices when MarketFeed 14-day history is present.",
        defaultVal = true,
    },
    {
        key = "profitSkillUpsOnly",
        frameName = "PF_SettingRow_ProfitSkillUps",
        label = "Profit Tab: Only Show Crafts That Grant Skill-Ups",
        desc = "Filter Profit tab plays down to profitable recipes that also level your character's profession.",
        defaultVal = false,
    },
    {
        key = "includeTrainerRecipes",
        frameName = "PF_SettingRow_LevelingTrainer",
        label = "Leveling Tab: Include Verified Trainer Lookahead",
        desc = "Include unlearned recipes verified at a WoW: Forever Profession Trainer when planning leveling paths.",
        defaultVal = true,
    },
}

local PRICE_SOURCE_CHOICES = {
    { key = "AUTO",        label = "Auto (Freshest)", frameName = "PF_SettingSource_Auto" },
    { key = "PCF",         label = "PCF Scan",        frameName = "PF_SettingSource_PCF" },
    { key = "AUCTIONATOR", label = "Auctionator",     frameName = "PF_SettingSource_Auctionator" },
}

local function SetBackdropSafe(frame, bgR, bgG, bgB, bgA)
    if not frame then return end
    if frame.CreateTexture and not frame._pfBg then
        local bg = frame:CreateTexture(nil, "BACKGROUND")
        if bg.SetAllPoints then bg:SetAllPoints(frame) end
        if bg.SetColorTexture then
            bg:SetColorTexture(bgR or 0.05, bgG or 0.06, bgB or 0.08, bgA or 0.94)
        elseif bg.SetTexture then
            bg:SetTexture(bgR or 0.05, bgG or 0.06, bgB or 0.08, bgA or 0.94)
        end
        frame._pfBg = bg
    end
end

local function SetBtnBgColor(frame, r, g, b, a)
    if not frame or not frame._pfBg then return end
    if frame._pfBg.SetColorTexture then
        frame._pfBg:SetColorTexture(r, g, b, a)
    elseif frame._pfBg.SetTexture then
        frame._pfBg:SetTexture(r, g, b, a)
    end
end

local function IsPCFScannerRunning()
    local btn = _G.PCF and _G.PCF.Scanner and _G.PCF.Scanner.scanButton
    if btn and btn.GetText and btn:GetText() == "Stop Scan" then
        return true
    end
    return false
end

local hookedPCFScanButtons = setmetatable({}, { __mode = "k" })

local function HookPCFScanButtonIfAvailable()
    local btn = _G.PCF and _G.PCF.Scanner and _G.PCF.Scanner.scanButton
    if not btn or hookedPCFScanButtons[btn] or type(btn.SetText) ~= "function" then
        return
    end
    hookedPCFScanButtons[btn] = true
    local function onSetText()
        if sideFrame and (not sideFrame.IsShown or sideFrame:IsShown()) then
            PF.SideWindow.Refresh()
        elseif onboardingFrame and (not onboardingFrame.IsShown or onboardingFrame:IsShown()) then
            PF.SideWindow.RefreshOnboardingPopup()
        end
    end
    if _G.hooksecurefunc then
        pcall(_G.hooksecurefunc, btn, "SetText", onSetText)
    else
        local origSetText = btn.SetText
        btn.SetText = function(self, text, ...)
            local res = origSetText(self, text, ...)
            onSetText()
            return res
        end
    end
end

function PF.SideWindow.SnoozeOpportunity(opp, isPermanent)
    if type(opp) ~= "table" or not PF.SnoozePlay then
        return nil
    end
    local dur = isPermanent and 0 or nil
    local reason = isPermanent and "permanent" or "manual"
    local entry = PF.SnoozePlay(opp, dur, reason)
    if entry then
        local durSec = entry.durationSeconds or 86400
        local durLabel
        if isPermanent then
            durLabel = "permanently"
        elseif durSec == 86400 then
            durLabel = "for 24h"
        elseif durSec == 43200 then
            durLabel = "for 12h"
        else
            durLabel = "for " .. PF.FormatAgeShort(durSec)
        end
        local dispName = entry.itemLink or entry.itemName or entry.key
        print(string.format(
            "|cff00ff88[Profitable]|r Hidden %s %s. (Restore anytime in Options -> Snoozed Plays or /pf unhide)",
            dispName,
            durLabel
        ))
        PF.SideWindow.ApplySnoozeChange()
    end
    return entry
end

function PF.SideWindow.SnoozeLevelingPlay(play, isPermanent)
    if type(play) ~= "table" or not PF.SnoozeLevelingPlay then
        return nil
    end
    local dur = isPermanent and 0 or nil
    local reason = isPermanent and "permanent" or "manual"
    local entry = PF.SnoozeLevelingPlay(play, dur, reason)
    if entry then
        local durSec = entry.durationSeconds or 86400
        local durLabel = isPermanent and "permanently" or ((durSec == 86400) and "for 24h" or ("for " .. PF.FormatAgeShort(durSec)))
        local dispName = entry.itemLink or entry.itemName or entry.key
        print(string.format(
            "|cff00ccff[Profitable]|r Hidden %s from Leveling Top 5 %s (still usable in Milestone Path; restore in Options or /pf unhide).",
            dispName,
            durLabel
        ))
        PF.SideWindow.ApplySnoozeChange()
    end
    return entry
end

local function CreateOpportunityButton(parent, frameName, yOffset, bgR, bgG, bgB)
    local btn = CreateFrame("Button", frameName, parent)
    if btn.SetSize then btn:SetSize(336, 46) end
    if btn.SetPoint then
        btn:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, yOffset)
    end
    if btn.RegisterForClicks then
        pcall(btn.RegisterForClicks, btn, "LeftButtonUp", "RightButtonUp")
    end
    SetBackdropSafe(btn, bgR or 0.11, bgG or 0.13, bgB or 0.16, 0.92)

    local mainText = btn.CreateFontString and btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if mainText then
        if mainText.SetPoint then mainText:SetPoint("TOPLEFT", btn, "TOPLEFT", 8, -6) end
        if mainText.SetWidth then mainText:SetWidth(298) end
        if mainText.SetJustifyH then mainText:SetJustifyH("LEFT") end
        if mainText.SetWordWrap then pcall(mainText.SetWordWrap, mainText, false) end
    end

    local subText = btn.CreateFontString and btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if subText then
        if subText.SetPoint then subText:SetPoint("TOPLEFT", mainText, "BOTTOMLEFT", 0, -4) end
        if subText.SetWidth then subText:SetWidth(318) end
        if subText.SetJustifyH then subText:SetJustifyH("LEFT") end
        if subText.SetWordWrap then pcall(subText.SetWordWrap, subText, false) end
    end

    local snoozeBtn = CreateFrame("Button", frameName .. "_Snooze", btn)
    if snoozeBtn.SetSize then snoozeBtn:SetSize(18, 18) end
    if snoozeBtn.SetPoint then snoozeBtn:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -4, -4) end
    SetBackdropSafe(snoozeBtn, 0.22, 0.14, 0.16, 0.85)
    local snoozeText = snoozeBtn.CreateFontString and snoozeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if snoozeText then
        if snoozeText.SetPoint then snoozeText:SetPoint("CENTER", snoozeBtn, "CENTER", 0, 0) end
        if snoozeText.SetText then snoozeText:SetText("|cffff9999x|r") end
    end
    snoozeBtn:SetScript("OnClick", function()
        if btn._opportunity then
            local isPerm = (_G.IsShiftKeyDown and _G.IsShiftKeyDown()) == true
            PF.SideWindow.SnoozeOpportunity(btn._opportunity, isPerm)
        end
    end)
    snoozeBtn:SetScript("OnEnter", function(self)
        if not _G.GameTooltip then return end
        _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        _G.GameTooltip:AddLine("Snooze / Hide Play", 0, 1, 0.5)
        _G.GameTooltip:AddLine("Click: Snooze this play for 24 hours.", 1, 1, 1, true)
        _G.GameTooltip:AddLine("Shift-Click: Hide permanently (restore in Options).", 0.7, 0.85, 1, true)
        _G.GameTooltip:Show()
    end)
    snoozeBtn:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)
    snoozeBtn:Hide()

    btn:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" and btn._opportunity then
            local isPerm = (_G.IsShiftKeyDown and _G.IsShiftKeyDown()) == true
            PF.SideWindow.SnoozeOpportunity(btn._opportunity, isPerm)
            return
        end
        if btn._opportunity then
            PF.DetailWindow.ShowOpportunity(btn._opportunity)
        elseif btn._needsAHScan then
            PF.SideWindow.TriggerAHScan()
        end
    end)

    btn:SetScript("OnEnter", function(self)
        if not _G.GameTooltip then return end
        if btn._opportunity then
            local opp = btn._opportunity
            _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            _G.GameTooltip:AddLine(opp.summaryLine or opp.itemName, 0, 1, 0.5)
            if opp.explanation then
                _G.GameTooltip:AddLine(opp.explanation, 1, 1, 1, true)
            end
            _G.GameTooltip:AddLine(" ")
            _G.GameTooltip:AddLine("|cff00ff88Left-Click:|r Open Shopping List & Breakdown", 0.2, 1, 0.6)
            _G.GameTooltip:AddLine("|cffaaaaaaRight-Click (or 'x'): Snooze for 24h (Shift for permanent)|r", 0.75, 0.75, 0.75)
            _G.GameTooltip:Show()
        elseif btn._needsAHScan then
            _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            _G.GameTooltip:AddLine("Auction House Scan Required", 1, 0.8, 0.2)
            _G.GameTooltip:AddLine("Profitable needs fresh Auction House price data (via PCF Scan or Auctionator) before it can calculate profitable plays.", 1, 1, 1, true)
            _G.GameTooltip:AddLine(" ")
            if PF.AHVerifier and PF.AHVerifier.IsAuctionHouseOpen and PF.AHVerifier.IsAuctionHouseOpen() then
                _G.GameTooltip:AddLine("|cff00ff88Click to start an Auction House scan now|r", 0.2, 1, 0.6)
            else
                _G.GameTooltip:AddLine("|cffffcc00Open the Auction House at any Auctioneer to scan|r", 1, 0.8, 0.2)
            end
            _G.GameTooltip:Show()
        end
    end)

    btn:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)

    btn.mainText = mainText
    btn.subText = subText
    btn.snoozeBtn = snoozeBtn
    return btn
end

local function AnchorToAuctionHouse()
    if not sideFrame or not sideFrame.SetPoint then return end
    local ahParent = _G.AuctionHouseFrame or _G.AuctionFrame
    if ahParent and (not ahParent.IsShown or ahParent:IsShown()) then
        if sideFrame.ClearAllPoints then sideFrame:ClearAllPoints() end
        sideFrame:SetPoint("TOPLEFT", ahParent, "TOPRIGHT", 6, 0)
    end
end

local function EnsureOnboardingPopup()
    if onboardingFrame then
        return onboardingFrame
    end

    onboardingFrame = CreateFrame("Frame", "PF_OnboardingPopup", _G.UIParent)
    if onboardingFrame.SetSize then onboardingFrame:SetSize(440, 260) end
    if onboardingFrame.SetPoint then onboardingFrame:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 60) end
    if onboardingFrame.SetFrameStrata then onboardingFrame:SetFrameStrata("DIALOG") end
    if onboardingFrame.SetToplevel then onboardingFrame:SetToplevel(true) end
    if onboardingFrame.SetMovable then onboardingFrame:SetMovable(true) end
    if onboardingFrame.EnableMouse then onboardingFrame:EnableMouse(true) end
    if onboardingFrame.RegisterForDrag then onboardingFrame:RegisterForDrag("LeftButton") end
    onboardingFrame:SetScript("OnDragStart", function(self)
        if self.StartMoving then self:StartMoving() end
    end)
    onboardingFrame:SetScript("OnDragStop", function(self)
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
    end)

    SetBackdropSafe(onboardingFrame, 0.05, 0.06, 0.09, 0.97)

    local title = onboardingFrame.CreateFontString and onboardingFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    if title then
        if title.SetPoint then title:SetPoint("TOPLEFT", onboardingFrame, "TOPLEFT", 16, -14) end
        if title.SetText then title:SetText("|cff00ff88Welcome to Profitable!|r — AH Scan Required") end
    end

    local closeBtn = CreateFrame("Button", "PF_OnboardingCloseButton", onboardingFrame, "UIPanelCloseButton")
    if closeBtn.SetPoint then closeBtn:SetPoint("TOPRIGHT", onboardingFrame, "TOPRIGHT", -4, -4) end
    closeBtn:SetScript("OnClick", function()
        onboardingFrame:Hide()
    end)

    local bodyText = onboardingFrame.CreateFontString and onboardingFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    if bodyText then
        if bodyText.SetPoint then bodyText:SetPoint("TOPLEFT", onboardingFrame, "TOPLEFT", 16, -44) end
        if bodyText.SetWidth then bodyText:SetWidth(408) end
        if bodyText.SetJustifyH then bodyText:SetJustifyH("LEFT") end
        if bodyText.SetJustifyV then bodyText:SetJustifyV("TOP") end
        if bodyText.SetText then
            bodyText:SetText(
                "|cffffcc00Profitable needs Auction House price data to calculate plays.|r\n\n"
                .. "|cff00ff881.|r Visit any Auctioneer and open the |cffffd100Auction House|r.\n"
                .. "|cff00ff882.|r Click |cff00ff88Scan AH Now|r (or |cff00ff88PCF Scan|r) — OR if you already use |cffffd100Auctionator|r, run an Auctionator Full Scan (no duplicate scan needed!).\n"
                .. "|cff00ff883.|r Open your profession windows once to scan recipes, then click |cff00ff88Find Top 5 Plays|r (or click the |cff00ff88Profitable|r AH / Minimap button)."
            )
        end
    end

    local statusText = onboardingFrame.CreateFontString and onboardingFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if statusText then
        if statusText.SetPoint then statusText:SetPoint("BOTTOMLEFT", onboardingFrame, "BOTTOMLEFT", 16, 48) end
        if statusText.SetWidth then statusText:SetWidth(408) end
        if statusText.SetJustifyH then statusText:SetJustifyH("LEFT") end
    end

    local acceptBtn = CreateFrame("Button", "PF_OnboardingAcceptButton", onboardingFrame, "UIPanelButtonTemplate")
    if acceptBtn.SetSize then acceptBtn:SetSize(210, 26) end
    if acceptBtn.SetPoint then acceptBtn:SetPoint("BOTTOM", onboardingFrame, "BOTTOM", 0, 14) end
    if acceptBtn.SetText then acceptBtn:SetText("OK, Got It! (Don't Show Again)") end
    acceptBtn:SetScript("OnClick", function()
        PF.SideWindow.DismissOnboardingPopup()
    end)

    onboardingFrame.title = title
    onboardingFrame.bodyText = bodyText
    onboardingFrame.statusText = statusText
    onboardingFrame.acceptBtn = acceptBtn
    onboardingFrame.closeBtn = closeBtn

    onboardingFrame:Hide()
    PF.SideWindow.onboardingFrame = onboardingFrame
    return onboardingFrame
end

function PF.SideWindow.RefreshOnboardingPopup()
    if not onboardingFrame then return end
    local status, info = "NO_DATA", { itemCount = 0, ageText = "never" }
    if PF.GetAHDataStatus then
        status, info = PF.GetAHDataStatus()
    end
    if onboardingFrame.statusText then
        if status == "NO_DATA" then
            onboardingFrame.statusText:SetText("|cffff5555Current Status: No Auction House scan data found yet (0 items).|r")
        elseif status == "STALE" then
            onboardingFrame.statusText:SetText(string.format("|cffff9900Current Status: Auction House data is stale (%s old — please rescan at the AH).|r", info.ageText or "24h+"))
        else
            local srcLabel = (info.activeSource and info.activeSource ~= "None") and (" via " .. info.activeSource) or ""
            onboardingFrame.statusText:SetText(string.format("|cff00ff88Current Status: Auction House data ready (%d items%s, %s old).|r", info.itemCount or 0, srcLabel, info.ageText or "0m"))
        end
    end
end

function PF.SideWindow.ShowOnboardingPopup(forceShow)
    if not forceShow and Profitable_DB and Profitable_DB.settings and Profitable_DB.settings.onboardingDismissed == true then
        return false
    end
    local popup = EnsureOnboardingPopup()
    PF.SideWindow.RefreshOnboardingPopup()
    popup:Show()
    return true
end

function PF.SideWindow.DismissOnboardingPopup()
    if Profitable_DB and Profitable_DB.settings then
        Profitable_DB.settings.onboardingDismissed = true
    end
    if onboardingFrame then
        onboardingFrame:Hide()
    end
end

function PF.SideWindow.TriggerAHScan()
    local mode = (PF.GetPriceSourceMode and PF.GetPriceSourceMode()) or "AUTO"
    local ahOpen = PF.AHVerifier and PF.AHVerifier.IsAuctionHouseOpen and PF.AHVerifier.IsAuctionHouseOpen()
    if mode == "AUCTIONATOR" then
        print("|cffffcc00[Profitable]|r Price Source is set to Auctionator. Run an Auctionator Full Scan at the Auction House (or switch Price Source to Auto/PCF in Options).")
        return false
    end
    if not ahOpen then
        PF.SideWindow.ShowOnboardingPopup(true)
        print("|cffffcc00[Profitable]|r You must open the Auction House at an Auctioneer first, then click 'Scan AH Now' (or run an Auctionator Full Scan).")
        return false
    end

    if _G.PCF_DB and type(_G.PCF_DB.settings) == "table" then
        _G.PCF_DB.settings.showScanButton = true
    end

    if _G.PCF and _G.PCF.Scanner and type(_G.PCF.Scanner.StartScan) == "function" then
        _G.PCF.Scanner.StartScan()
        HookPCFScanButtonIfAvailable()
        PF.SideWindow.Refresh()
        return true
    end

    print("|cffff5555[Profitable]|r PriceCheckerForever scanner is not ready. Try /reload.")
    return false
end

local function GetSettingBool(key, defaultVal)
    local s = Profitable_DB and Profitable_DB.settings
    if key == "showMinimapButton" then
        if s and type(s.minimap) == "table" and s.minimap.hide ~= nil then
            return s.minimap.hide ~= true
        end
        return defaultVal == true
    end
    if not s or s[key] == nil then
        return defaultVal == true
    end
    return s[key] == true
end

local function SetTagButtonVisual(btn, label, isEnabled)
    if not btn then return end
    if btn._pfBg then
        if isEnabled then
            if btn._pfBg.SetColorTexture then
                btn._pfBg:SetColorTexture(0.08, 0.34, 0.22, 0.95)
            elseif btn._pfBg.SetTexture then
                btn._pfBg:SetTexture(0.08, 0.34, 0.22, 0.95)
            end
        else
            if btn._pfBg.SetColorTexture then
                btn._pfBg:SetColorTexture(0.14, 0.14, 0.16, 0.85)
            elseif btn._pfBg.SetTexture then
                btn._pfBg:SetTexture(0.14, 0.14, 0.16, 0.85)
            end
        end
    end
    local formatted = isEnabled
        and string.format("|cff00ff88[%s]|r", label)
        or string.format("|cff777777[%s]|r", label)
    if btn.SetText then
        btn:SetText(formatted)
    end
    if btn.labelText and btn.labelText.SetText then
        btn.labelText:SetText(formatted)
    end
end

local function SyncPCFScanButtonForPriceSource()
    if not (_G.PCF_DB and type(_G.PCF_DB.settings) == "table") then
        return
    end
    if _G.PCF_DB.settings.userSetScanButton then
        return
    end
    local mode = (PF.GetPriceSourceMode and PF.GetPriceSourceMode()) or "AUTO"
    local desired = (mode ~= "AUCTIONATOR")
    if _G.PCF_DB.settings.showScanButton ~= desired then
        _G.PCF_DB.settings.showScanButton = desired
        if _G.PCF and _G.PCF.Scanner and type(_G.PCF.Scanner.UpdateVisibility) == "function" then
            _G.PCF.Scanner.UpdateVisibility()
        end
    end
    if PF.SideWindow and PF.SideWindow.UpdateAHToggleButtonAnchor then
        PF.SideWindow.UpdateAHToggleButtonAnchor()
    end
end

function PF.SideWindow.SetPriceSource(modeInput, quiet)
    if type(modeInput) ~= "string" then
        return false, PF.GetPriceSourceMode()
    end
    local normalized = modeInput:upper():match("^%s*(.-)%s*$") or ""
    if normalized == "ATR" or normalized == "AUCTIONATOR" then
        normalized = "AUCTIONATOR"
    elseif normalized == "PCF" or normalized == "SCAN" then
        normalized = "PCF"
    elseif normalized == "AUTO" or normalized == "BOTH" or normalized == "FRESHEST" then
        normalized = "AUTO"
    else
        if not quiet then
            print("|cffff5555[Profitable]|r Invalid price source. Use 'auto', 'pcf', or 'auctionator'.")
        end
        return false, PF.GetPriceSourceMode()
    end

    Profitable_DB = Profitable_DB or {}
    Profitable_DB.settings = Profitable_DB.settings or {}
    Profitable_DB.settings.priceSource = normalized
    SyncPCFScanButtonForPriceSource()
    PF.SideWindow.ApplyFilterChange()

    if not quiet then
        local labels = {
            AUTO = "Auto (Freshest of PCF / Auctionator / Feed)",
            PCF = "PCF Scan Only",
            AUCTIONATOR = "Auctionator Only",
        }
        print(string.format("|cff00ff88[Profitable]|r Price Data Source set to: %s.", labels[normalized] or normalized))
    end
    return true, normalized
end

function PF.SideWindow.SetMinimapButtonShown(shown)
    Profitable_DB = Profitable_DB or {}
    Profitable_DB.settings = Profitable_DB.settings or {}
    Profitable_DB.settings.minimap = (type(Profitable_DB.settings.minimap) == "table" and Profitable_DB.settings.minimap) or { hide = false, minimapPos = 220 }
    local shouldShow = (shown == true)
    Profitable_DB.settings.minimap.hide = not shouldShow

    if minimapUsesLibDBIcon and _G.LibStub then
        local ok, ldbIcon = pcall(_G.LibStub, "LibDBIcon-1.0", true)
        if ok and ldbIcon then
            if shouldShow and ldbIcon.Show then
                pcall(ldbIcon.Show, ldbIcon, "Profitable")
            elseif not shouldShow and ldbIcon.Hide then
                pcall(ldbIcon.Hide, ldbIcon, "Profitable")
            end
        end
    elseif minimapButton then
        if shouldShow then
            minimapButton:Show()
        else
            minimapButton:Hide()
        end
    end

    PF.SideWindow.RefreshFilterControls()
    return shouldShow
end

function PF.SideWindow.RefreshFilterControls()
    for _, tag in ipairs(FILTER_TAGS) do
        local btn = filterTagButtons[tag.key]
        if btn then
            local enabled = GetSettingBool(tag.key, tag.defaultVal)
            SetTagButtonVisual(btn, tag.label, enabled)
        end
    end

    if not settingsFrame then
        return
    end

    for _, opt in ipairs(SETTINGS_OPTIONS) do
        local row = settingsCheckRows[opt.key]
        if row then
            local enabled = GetSettingBool(opt.key, opt.defaultVal)
            local box = enabled and "|cff00ff88[ON]|r" or "|cff777777[OFF]|r"
            local text = string.format("%s  %s", box, opt.label)
            if row.SetText then row:SetText(text) end
            if row.titleText and row.titleText.SetText then
                row.titleText:SetText(text)
            end
            if row._pfBg then
                local r, g, b = enabled and 0.10 or 0.12, enabled and 0.22 or 0.13, enabled and 0.16 or 0.15
                if row._pfBg.SetColorTexture then
                    row._pfBg:SetColorTexture(r, g, b, 0.92)
                elseif row._pfBg.SetTexture then
                    row._pfBg:SetTexture(r, g, b, 0.92)
                end
            end
        end
    end

    local activeMode = (PF.GetPriceSourceMode and PF.GetPriceSourceMode()) or "AUTO"
    for _, choice in ipairs(PRICE_SOURCE_CHOICES) do
        local btn = priceSourceButtons[choice.key]
        if btn then
            local selected = (activeMode == choice.key)
            if btn._pfBg then
                local r, g, b = selected and 0.08 or 0.14, selected and 0.36 or 0.15, selected and 0.22 or 0.18
                if btn._pfBg.SetColorTexture then
                    btn._pfBg:SetColorTexture(r, g, b, 0.95)
                elseif btn._pfBg.SetTexture then
                    btn._pfBg:SetTexture(r, g, b, 0.95)
                end
            end
            local txt = selected
                and string.format("|cff00ff88[%s]|r", choice.label)
                or string.format("|cffaaaaaa%s|r", choice.label)
            if btn.SetText then btn:SetText(txt) end
            if btn.labelText and btn.labelText.SetText then
                btn.labelText:SetText(txt)
            end
        end
    end
    if settingsFrame and settingsFrame.sourceTitleText then
        local status, info = "NO_DATA", {}
        if PF.GetAHDataStatus then
            status, info = PF.GetAHDataStatus()
        end
        local atrLoaded = PF.AuctionatorSource and PF.AuctionatorSource.IsAvailable and PF.AuctionatorSource.IsAvailable()
        local activeNote
        if status == "FRESH" then
            activeNote = string.format("|cff00ff88Active: %s (%d items)|r", info.activeSource or "PCF", info.itemCount or 0)
        elseif status == "STALE" then
            activeNote = string.format("|cffff9900Stale: %s (%s old)|r", info.activeSource or "PCF", info.ageText or "24h+")
        else
            activeNote = atrLoaded and "|cffffcc00No scan data yet (run PCF or Auctionator scan)|r" or "|cffffcc00No scan data yet|r"
        end
        settingsFrame.sourceTitleText:SetText("Price Data Source:  " .. activeNote)
    end

    if settingsFrame and settingsFrame.budgetTitleText then
        local effectiveBudget, isCapped, playerGold, customCap = PF.GetEffectiveBudget()
        if isCapped then
            local extraNote = (playerGold < customCap)
                and string.format(" |cffffcc00(using %s — wallet limit)|r", PF.Formatter.FormatMoneyShort(effectiveBudget))
                or string.format(" |cffaaaaaa(Wallet: %s)|r", PF.Formatter.FormatMoneyShort(playerGold))
            settingsFrame.budgetTitleText:SetText(string.format(
                "Max Spending Budget: |cff00ff88%s Cap|r%s",
                PF.Formatter.FormatMoneyShort(customCap),
                extraNote
            ))
        else
            settingsFrame.budgetTitleText:SetText(string.format(
                "Max Spending Budget: |cffffd100All Gold (%s)|r",
                PF.Formatter.FormatMoneyShort(playerGold)
            ))
        end
        if settingsFrame.budgetInput and not (settingsFrame.budgetInput.HasFocus and settingsFrame.budgetInput:HasFocus()) then
            settingsFrame.budgetInput:SetText(isCapped and PF.Formatter.FormatMoneyShort(customCap) or "")
        end
    end

    if settingsFrame and settingsFrame.legacyTitleText then
        local dip = (PF.GetLegacyDiplomatPercent and PF.GetLegacyDiplomatPercent()) or 0
        local perf = (PF.GetLegacyPerformanceBonusPercent and PF.GetLegacyPerformanceBonusPercent()) or 0
        if dip > 0 or perf > 0 then
            settingsFrame.legacyTitleText:SetText(string.format(
                "Legacy Tree Perks: |cff00ff88Diplomat +%g%%|r  |  |cff00ccffPerf. Bonus +%g%%|r",
                dip, perf
            ))
        else
            settingsFrame.legacyTitleText:SetText("Legacy Tree Perks: |cffaaaaaa0% (enter Diplomat / Perf. Bonus % for WoW: Forever)|r")
        end
        if settingsFrame.diplomatInput and not (settingsFrame.diplomatInput.HasFocus and settingsFrame.diplomatInput:HasFocus()) then
            settingsFrame.diplomatInput:SetText(tostring(dip))
        end
        if settingsFrame.perfBonusInput and not (settingsFrame.perfBonusInput.HasFocus and settingsFrame.perfBonusInput:HasFocus()) then
            settingsFrame.perfBonusInput:SetText(tostring(perf))
        end
    end

    if settingsFrame and settingsFrame.snoozedTitleText then
        local snoozed = (PF.GetActiveSnoozedPlays and PF.GetActiveSnoozedPlays()) or {}
        if #snoozed > 0 then
            settingsFrame.snoozedTitleText:SetText(string.format(
                "Snoozed / Hidden Plays: |cffffd100%d active|r |cffaaaaaa(Right-click or 'x' any row to snooze 24h)|r",
                #snoozed
            ))
        else
            settingsFrame.snoozedTitleText:SetText("Snoozed / Hidden Plays: |cffaaaaaaNone — right-click or click 'x' on any play to hide 24h|r")
        end
    end
end

function PF.SideWindow.SetCustomBudget(inputValue, quiet)
    local copper = PF.ParseGoldToCopper(inputValue)
    if copper == nil then
        if not quiet then
            print("|cffff5555[Profitable]|r Invalid budget. Enter gold like '10', '10g', '10g 50s', or 'auto' for all gold.")
        end
        return false, nil
    end

    Profitable_DB = Profitable_DB or {}
    Profitable_DB.settings = Profitable_DB.settings or {}
    Profitable_DB.settings.customBudgetCopper = copper
    PF.SideWindow.ApplyFilterChange()

    if not quiet then
        if copper > 0 then
            local eff, _, playerGold = PF.GetEffectiveBudget()
            if playerGold < copper then
                print(string.format(
                    "|cff00ff88[Profitable]|r Spending budget cap set to %s (effective: %s based on current wallet).",
                    PF.Formatter.FormatMoney(copper), PF.Formatter.FormatMoney(eff)
                ))
            else
                print(string.format(
                    "|cff00ff88[Profitable]|r Spending budget cap set to %s (Wallet: %s).",
                    PF.Formatter.FormatMoney(copper), PF.Formatter.FormatMoney(playerGold)
                ))
            end
        else
            print(string.format(
                "|cff00ff88[Profitable]|r Spending budget reset to All Gold (%s).",
                PF.Formatter.FormatMoney(PF.Formatter.GetPlayerGold())
            ))
        end
    end
    return true, copper
end

function PF.SideWindow.SetLegacyPerks(diplomatPct, perfPct, quiet)
    local d = tonumber(diplomatPct)
    local p = tonumber(perfPct)
    if d == nil or d ~= d or d < 0 or d >= math.huge then
        d = 0
    end
    if p == nil or p ~= p or p < 0 or p >= math.huge then
        p = 0
    end
    d = math.max(0, math.min(100, d))
    p = math.max(0, math.min(200, p))

    Profitable_DB = Profitable_DB or {}
    Profitable_DB.settings = Profitable_DB.settings or {}
    Profitable_DB.settings.legacyDiplomatPercent = d
    Profitable_DB.settings.legacyPerformanceBonusPercent = p

    if PF.ReputationEngine and PF.ReputationEngine.InvalidateTooltipCache then
        PF.ReputationEngine.InvalidateTooltipCache()
    end
    PF.SideWindow.ApplyFilterChange()

    if not quiet then
        print(string.format(
            "|cff00ff88[Profitable]|r Legacy Tree Perks updated: Diplomat +%g%% Rep, Performance Bonus +%g%% Favor.",
            d, p
        ))
    end
    return true, d, p
end

function PF.SideWindow.ApplySnoozeChange()
    local status = (PF.GetAHDataStatus and PF.GetAHDataStatus()) or "FRESH"
    if status == "FRESH" and not PF.AHVerifier.IsRunning() then
        if PF.AHVerifier.RefreshForSnoozeChange then
            PF.AHVerifier.RefreshForSnoozeChange()
        elseif PF.AHVerifier.RecalculateFromCache then
            PF.AHVerifier.RecalculateFromCache()
        end
        if (activeSideTab == "LEVELING" or (Profitable_DB and Profitable_DB.lastLevelingPlays and #Profitable_DB.lastLevelingPlays > 0))
            and PF.AHVerifier.RefreshLevelingForSnoozeChange then
            local activeProf = PF.RecipeScanner and PF.RecipeScanner.GetActiveProfession and PF.RecipeScanner.GetActiveProfession()
            local scanStatus = activeProf and PF.RecipeScanner.GetProfessionScanStatus and PF.RecipeScanner.GetProfessionScanStatus(activeProf.skillLine)
            if scanStatus == "READY" then
                PF.AHVerifier.RefreshLevelingForSnoozeChange(activeProf.skillLine)
            end
        end
    end
    if sideFrame and (not sideFrame.IsShown or sideFrame:IsShown()) then
        if activeSideTab == "LEVELING" then
            PF.SideWindow.Refresh()
        else
            PF.SideWindow.RefreshRows()
            if not PF.AHVerifier.IsRunning() and sideFrame.statusText and status == "FRESH" then
                local count = (Profitable_DB and Profitable_DB.lastTopPlays and #Profitable_DB.lastTopPlays) or 0
                sideFrame.statusText:SetText(string.format("Top %d Ready", count))
            end
        end
    end
    if settingsFrame and settingsFrame.legacyTitleText then
        local dip = (PF.GetLegacyDiplomatPercent and PF.GetLegacyDiplomatPercent()) or 0
        local perf = (PF.GetLegacyPerformanceBonusPercent and PF.GetLegacyPerformanceBonusPercent()) or 0
        if dip > 0 or perf > 0 then
            settingsFrame.legacyTitleText:SetText(string.format(
                "Legacy Tree Perks: |cff00ff88Diplomat +%g%%|r  |  |cff00ccffPerf. Bonus +%g%%|r",
                dip, perf
            ))
        else
            settingsFrame.legacyTitleText:SetText("Legacy Tree Perks: |cffaaaaaa0% (enter Diplomat / Perf. Bonus % for WoW: Forever)|r")
        end
        if settingsFrame.diplomatInput and not (settingsFrame.diplomatInput.HasFocus and settingsFrame.diplomatInput:HasFocus()) then
            settingsFrame.diplomatInput:SetText(tostring(dip))
        end
        if settingsFrame.perfBonusInput and not (settingsFrame.perfBonusInput.HasFocus and settingsFrame.perfBonusInput:HasFocus()) then
            settingsFrame.perfBonusInput:SetText(tostring(perf))
        end
    end

    if settingsFrame and settingsFrame.snoozedTitleText then
        local snoozed = (PF.GetActiveSnoozedPlays and PF.GetActiveSnoozedPlays()) or {}
        if #snoozed > 0 then
            settingsFrame.snoozedTitleText:SetText(string.format(
                "Snoozed / Hidden Plays: |cffffd100%d active|r |cffaaaaaa(Right-click or 'x' any row to snooze 24h)|r",
                #snoozed
            ))
        else
            settingsFrame.snoozedTitleText:SetText("Snoozed / Hidden Plays: |cffaaaaaaNone — right-click or click 'x' on any play to hide 24h|r")
        end
    end
    if PF.DetailWindow and PF.DetailWindow.RefreshIfShown then
        PF.DetailWindow.RefreshIfShown()
    end
    if snoozedFrame and (not snoozedFrame.IsShown or snoozedFrame:IsShown()) and PF.SideWindow.RefreshSnoozedWindow then
        PF.SideWindow.RefreshSnoozedWindow()
    end
end

function PF.SideWindow.ApplyFilterChange()
    if PF.RecipeScanner and PF.RecipeScanner.InvalidateCache then
        PF.RecipeScanner.InvalidateCache()
    end
    if PF.AHVerifier and PF.AHVerifier.InvalidateEvaluatedPool then
        PF.AHVerifier.InvalidateEvaluatedPool()
    end
    if PF.InvalidateAHStatusCache then
        PF.InvalidateAHStatusCache()
    end
    local status = (PF.GetAHDataStatus and PF.GetAHDataStatus()) or "FRESH"
    if status == "FRESH" and not PF.AHVerifier.IsRunning() then
        if PF.AHVerifier.RecalculateFromCache then
            PF.AHVerifier.RecalculateFromCache()
        end
        if activeSideTab == "LEVELING" and PF.AHVerifier.RecalculateLevelingFromCache then
            local activeProf = PF.RecipeScanner and PF.RecipeScanner.GetActiveProfession and PF.RecipeScanner.GetActiveProfession()
            local scanStatus = activeProf and PF.RecipeScanner.GetProfessionScanStatus and PF.RecipeScanner.GetProfessionScanStatus(activeProf.skillLine)
            if scanStatus == "READY" then
                PF.AHVerifier.RecalculateLevelingFromCache(activeProf.skillLine)
            end
        elseif activeSideTab == "REPUTATION" and PF.ReputationEngine and PF.ReputationEngine.FindTopPlaysForProvider then
            local provId = (Profitable_DB and Profitable_DB.settings and Profitable_DB.settings.repSelectedProvider) or "SUPPLY_FACTION"
            PF.ReputationEngine.FindTopPlaysForProvider(provId, { enforceBudget = true })
        end
    end
    if sideFrame and (not sideFrame.IsShown or sideFrame:IsShown()) then
        PF.SideWindow.Refresh()
    else
        PF.SideWindow.RefreshFilterControls()
    end
    if PF.DetailWindow and PF.DetailWindow.RefreshIfShown then
        PF.DetailWindow.RefreshIfShown()
    end
    if snoozedFrame and (not snoozedFrame.IsShown or snoozedFrame:IsShown()) and PF.SideWindow.RefreshSnoozedWindow then
        PF.SideWindow.RefreshSnoozedWindow()
    end
end

function PF.SideWindow.ToggleSetting(key, defaultVal)
    Profitable_DB = Profitable_DB or {}
    Profitable_DB.settings = Profitable_DB.settings or {}
    if key == "showMinimapButton" then
        local cur = GetSettingBool("showMinimapButton", defaultVal)
        return PF.SideWindow.SetMinimapButtonShown(not cur)
    end
    local cur = GetSettingBool(key, defaultVal)
    Profitable_DB.settings[key] = not cur
    if key == "includeAllCharRecipes" and Profitable_DB.settings[key] == true and Profitable_DB.settings.showCraftPlays == false then
        Profitable_DB.settings.showCraftPlays = true
    end
    if key == "showDisenchantTooltip" or key == "showWritCrateTooltip" or key == "showSupplyMatTooltip" then
        if PF.ReputationEngine and PF.ReputationEngine.InvalidateTooltipCache then
            PF.ReputationEngine.InvalidateTooltipCache()
        end
        PF.SideWindow.RefreshFilterControls()
        return Profitable_DB.settings[key]
    end
    PF.SideWindow.ApplyFilterChange()
    return Profitable_DB.settings[key]
end

local function EnsureSnoozedWindow()
    if snoozedFrame then
        return snoozedFrame
    end

    snoozedFrame = CreateFrame("Frame", "PF_SnoozedPlaysWindow", _G.UIParent)
    if snoozedFrame.SetSize then snoozedFrame:SetSize(400, 380) end
    if snoozedFrame.SetPoint then snoozedFrame:SetPoint("CENTER", _G.UIParent, "CENTER", 140, 20) end
    if snoozedFrame.SetFrameStrata then snoozedFrame:SetFrameStrata("DIALOG") end
    if snoozedFrame.SetToplevel then snoozedFrame:SetToplevel(true) end
    if snoozedFrame.SetMovable then snoozedFrame:SetMovable(true) end
    if snoozedFrame.EnableMouse then snoozedFrame:EnableMouse(true) end
    if snoozedFrame.RegisterForDrag then snoozedFrame:RegisterForDrag("LeftButton") end
    snoozedFrame:SetScript("OnDragStart", function(self)
        if self.StartMoving then self:StartMoving() end
    end)
    snoozedFrame:SetScript("OnDragStop", function(self)
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
    end)
    SetBackdropSafe(snoozedFrame, 0.05, 0.06, 0.09, 0.97)

    local title = snoozedFrame.CreateFontString and snoozedFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    if title then
        if title.SetPoint then title:SetPoint("TOPLEFT", snoozedFrame, "TOPLEFT", 14, -12) end
        if title.SetText then title:SetText("|cff00ff88Profitable|r — Snoozed / Hidden Plays") end
    end

    local closeBtn = CreateFrame("Button", "PF_SnoozedCloseButton", snoozedFrame, "UIPanelCloseButton")
    if closeBtn.SetPoint then closeBtn:SetPoint("TOPRIGHT", snoozedFrame, "TOPRIGHT", -4, -4) end
    closeBtn:SetScript("OnClick", function()
        snoozedFrame:Hide()
    end)

    local emptyText = snoozedFrame.CreateFontString and snoozedFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    if emptyText then
        if emptyText.SetPoint then emptyText:SetPoint("TOPLEFT", snoozedFrame, "TOPLEFT", 16, -46) end
        if emptyText.SetWidth then emptyText:SetWidth(368) end
        if emptyText.SetJustifyH then emptyText:SetJustifyH("LEFT") end
        if emptyText.SetText then emptyText:SetText("|cffaaaaaaNo snoozed or hidden plays right now.|r") end
    end

    for i = 1, MAX_SNOOZED_ROWS do
        local yOff = -44 - ((i - 1) * 24)
        local row = CreateFrame("Frame", "PF_SnoozedRow" .. i, snoozedFrame)
        if row.SetSize then row:SetSize(372, 22) end
        if row.SetPoint then row:SetPoint("TOPLEFT", snoozedFrame, "TOPLEFT", 14, yOff) end
        SetBackdropSafe(row, 0.11, 0.13, 0.16, 0.92)

        local label = row.CreateFontString and row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        if label then
            if label.SetPoint then label:SetPoint("LEFT", row, "LEFT", 6, 0) end
            if label.SetWidth then label:SetWidth(292) end
            if label.SetJustifyH then label:SetJustifyH("LEFT") end
            if label.SetWordWrap then pcall(label.SetWordWrap, label, false) end
        end

        local unhideBtn = CreateFrame("Button", "PF_SnoozedUnhideBtn" .. i, row, "UIPanelButtonTemplate")
        if unhideBtn.SetSize then unhideBtn:SetSize(64, 18) end
        if unhideBtn.SetPoint then unhideBtn:SetPoint("RIGHT", row, "RIGHT", -4, 0) end
        if unhideBtn.SetText then unhideBtn:SetText("Unhide") end
        unhideBtn:SetScript("OnClick", function()
            if row._snoozeKey and PF.UnsnoozePlay then
                local removed, entry = PF.UnsnoozePlay(row._snoozeKey)
                if removed then
                    print(string.format("|cff00ff88[Profitable]|r Restored %s to your opportunity list.", (entry and (entry.itemLink or entry.itemName)) or row._snoozeKey))
                    PF.SideWindow.ApplySnoozeChange()
                end
            end
        end)

        row.label = label
        row.unhideBtn = unhideBtn
        row:Hide()
        snoozedRows[i] = row
    end

    local clearAllBtn = CreateFrame("Button", "PF_SnoozedClearAllButton", snoozedFrame, "UIPanelButtonTemplate")
    if clearAllBtn.SetSize then clearAllBtn:SetSize(140, 24) end
    if clearAllBtn.SetPoint then clearAllBtn:SetPoint("BOTTOMLEFT", snoozedFrame, "BOTTOMLEFT", 14, 12) end
    if clearAllBtn.SetText then clearAllBtn:SetText("Clear All Hidden") end
    clearAllBtn:SetScript("OnClick", function()
        local cleared = (PF.ClearAllSnoozedPlays and PF.ClearAllSnoozedPlays()) or 0
        if cleared > 0 then
            print(string.format("|cff00ff88[Profitable]|r Restored all %d snoozed/hidden plays.", cleared))
            PF.SideWindow.ApplySnoozeChange()
        end
    end)

    local closeFooterBtn = CreateFrame("Button", "PF_SnoozedDoneButton", snoozedFrame, "UIPanelButtonTemplate")
    if closeFooterBtn.SetSize then closeFooterBtn:SetSize(100, 24) end
    if closeFooterBtn.SetPoint then closeFooterBtn:SetPoint("BOTTOMRIGHT", snoozedFrame, "BOTTOMRIGHT", -14, 12) end
    if closeFooterBtn.SetText then closeFooterBtn:SetText("Close") end
    closeFooterBtn:SetScript("OnClick", function()
        snoozedFrame:Hide()
    end)

    snoozedFrame.emptyText = emptyText
    snoozedFrame.rows = snoozedRows
    snoozedFrame.clearAllBtn = clearAllBtn
    snoozedFrame:Hide()
    PF.SideWindow.snoozedFrame = snoozedFrame
    return snoozedFrame
end

function PF.SideWindow.RefreshSnoozedWindow()
    if not snoozedFrame then return end
    local list = (PF.GetActiveSnoozedPlays and PF.GetActiveSnoozedPlays()) or {}
    if snoozedFrame.emptyText then
        if #list == 0 then
            snoozedFrame.emptyText:Show()
        else
            snoozedFrame.emptyText:Hide()
        end
    end
    for i = 1, MAX_SNOOZED_ROWS do
        local row = snoozedRows[i]
        local entry = list[i]
        if entry then
            row._snoozeKey = entry.key
            local tag
            if entry.isPermanent then
                tag = "|cffff7777[Permanent]|r"
            elseif entry.reason == "crafted" then
                tag = string.format("|cff00ccff[Crafted: %s left]|r", entry.remainingText)
            else
                tag = string.format("|cffffd100[%s left]|r", entry.remainingText)
            end
            if row.label then
                row.label:SetText(string.format("%s  %s", entry.itemLink or entry.itemName or entry.key, tag))
            end
            row:Show()
        else
            row._snoozeKey = nil
            row:Hide()
        end
    end
end

function PF.SideWindow.ToggleSnoozedWindow()
    local frame = EnsureSnoozedWindow()
    if frame.IsShown and frame:IsShown() then
        frame:Hide()
    else
        PF.SideWindow.RefreshSnoozedWindow()
        frame:Show()
        if frame.Raise then frame:Raise() end
    end
end

local function EnsureSettingsWindow()
    if settingsFrame then
        return settingsFrame
    end

    local rowHeight = 31
    local rowPitch = 34
    local listStartY = -52
    local afterListY = listStartY - (#SETTINGS_OPTIONS * rowPitch) - 4
    local sourceCardHeight = 52
    local budgetCardHeight = 62
    local legacyCardHeight = 58
    local snoozedCardHeight = 50
    local totalHeight = math.abs(afterListY) + sourceCardHeight + 6 + budgetCardHeight + 6 + legacyCardHeight + 6 + snoozedCardHeight + 46

    settingsFrame = CreateFrame("Frame", "PF_SettingsWindow", _G.UIParent)
    if settingsFrame.SetSize then settingsFrame:SetSize(430, totalHeight) end
    if settingsFrame.SetPoint then settingsFrame:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 10) end
    if settingsFrame.SetFrameStrata then settingsFrame:SetFrameStrata("MEDIUM") end
    if settingsFrame.SetToplevel then settingsFrame:SetToplevel(true) end
    if settingsFrame.SetMovable then settingsFrame:SetMovable(true) end
    if settingsFrame.EnableMouse then settingsFrame:EnableMouse(true) end
    if settingsFrame.RegisterForDrag then settingsFrame:RegisterForDrag("LeftButton") end
    settingsFrame:SetScript("OnDragStart", function(self)
        if self.StartMoving then self:StartMoving() end
    end)
    settingsFrame:SetScript("OnDragStop", function(self)
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
    end)

    SetBackdropSafe(settingsFrame, 0.05, 0.06, 0.09, 0.97)

    local title = settingsFrame.CreateFontString and settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    if title then
        if title.SetPoint then title:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 14, -12) end
        if title.SetText then title:SetText("|cff00ff88Profitable|r — Filter & Play Options") end
    end

    local closeBtn = CreateFrame("Button", "PF_SettingsCloseButton", settingsFrame, "UIPanelCloseButton")
    if closeBtn.SetPoint then closeBtn:SetPoint("TOPRIGHT", settingsFrame, "TOPRIGHT", -4, -4) end
    closeBtn:SetScript("OnClick", function()
        settingsFrame:Hide()
    end)

    local subtitle = settingsFrame.CreateFontString and settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if subtitle then
        if subtitle.SetPoint then subtitle:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 14, -33) end
        if subtitle.SetText then subtitle:SetText("Click any option below to toggle window behavior, filters, or auto-snooze:") end
    end

    for idx, opt in ipairs(SETTINGS_OPTIONS) do
        local yOff = listStartY - ((idx - 1) * rowPitch)
        local row = CreateFrame("Button", opt.frameName, settingsFrame)
        if row.SetSize then row:SetSize(402, rowHeight) end
        if row.SetPoint then row:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 14, yOff) end
        SetBackdropSafe(row, 0.11, 0.13, 0.16, 0.92)

        local titleText = row.CreateFontString and row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        if titleText then
            if titleText.SetPoint then titleText:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -3) end
            if titleText.SetWidth then titleText:SetWidth(386) end
            if titleText.SetJustifyH then titleText:SetJustifyH("LEFT") end
        end

        local descText = row.CreateFontString and row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        if descText then
            if descText.SetPoint then descText:SetPoint("TOPLEFT", titleText, "BOTTOMLEFT", 0, -1) end
            if descText.SetWidth then descText:SetWidth(386) end
            if descText.SetJustifyH then descText:SetJustifyH("LEFT") end
            if descText.SetWordWrap then pcall(descText.SetWordWrap, descText, false) end
            if descText.SetText then descText:SetText("|cffaaaaaa" .. opt.desc .. "|r") end
        end

        row:SetScript("OnClick", function()
            PF.SideWindow.ToggleSetting(opt.key, opt.defaultVal)
        end)

        row.titleText = titleText
        row.descText = descText
        settingsCheckRows[opt.key] = row
    end

    -- Price Data Source Card (Auto / PCF Scan / Auctionator)
    local sourceYOff = afterListY
    local sourceCard = CreateFrame("Frame", "PF_SettingsSourceCard", settingsFrame)
    if sourceCard.SetSize then sourceCard:SetSize(402, sourceCardHeight) end
    if sourceCard.SetPoint then sourceCard:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 14, sourceYOff) end
    SetBackdropSafe(sourceCard, 0.10, 0.13, 0.18, 0.94)

    local sourceTitleText = sourceCard.CreateFontString and sourceCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    if sourceTitleText then
        if sourceTitleText.SetPoint then sourceTitleText:SetPoint("TOPLEFT", sourceCard, "TOPLEFT", 8, -6) end
        if sourceTitleText.SetWidth then sourceTitleText:SetWidth(386) end
        if sourceTitleText.SetJustifyH then sourceTitleText:SetJustifyH("LEFT") end
    end

    for idx, choice in ipairs(PRICE_SOURCE_CHOICES) do
        local btn = CreateFrame("Button", choice.frameName, sourceCard)
        if btn.SetSize then btn:SetSize(124, 22) end
        if btn.SetPoint then
            btn:SetPoint("BOTTOMLEFT", sourceCard, "BOTTOMLEFT", 8 + ((idx - 1) * 131), 6)
        end
        SetBackdropSafe(btn, 0.14, 0.15, 0.18, 0.95)
        local labelText = btn.CreateFontString and btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        if labelText then
            if labelText.SetPoint then labelText:SetPoint("CENTER", btn, "CENTER", 0, 0) end
        end
        btn.labelText = labelText
        btn:SetScript("OnClick", function()
            PF.SideWindow.SetPriceSource(choice.key)
        end)
        priceSourceButtons[choice.key] = btn
    end

    settingsFrame.sourceCard = sourceCard
    settingsFrame.sourceTitleText = sourceTitleText
    settingsFrame.priceSourceButtons = priceSourceButtons

    -- Max Spending Budget Cap Section (Defaults to full character gold when blank/0)
    local budgetYOff = sourceYOff - sourceCardHeight - 6
    local budgetCard = CreateFrame("Frame", "PF_SettingsBudgetCard", settingsFrame)
    if budgetCard.SetSize then budgetCard:SetSize(402, budgetCardHeight) end
    if budgetCard.SetPoint then budgetCard:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 14, budgetYOff) end
    SetBackdropSafe(budgetCard, 0.10, 0.13, 0.18, 0.94)

    local budgetTitleText = budgetCard.CreateFontString and budgetCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    if budgetTitleText then
        if budgetTitleText.SetPoint then budgetTitleText:SetPoint("TOPLEFT", budgetCard, "TOPLEFT", 8, -5) end
        if budgetTitleText.SetWidth then budgetTitleText:SetWidth(386) end
        if budgetTitleText.SetJustifyH then budgetTitleText:SetJustifyH("LEFT") end
    end

    local budgetDescText = budgetCard.CreateFontString and budgetCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if budgetDescText then
        if budgetDescText.SetPoint then budgetDescText:SetPoint("TOPLEFT", budgetTitleText, "BOTTOMLEFT", 0, -2) end
        if budgetDescText.SetWidth then budgetDescText:SetWidth(386) end
        if budgetDescText.SetJustifyH then budgetDescText:SetJustifyH("LEFT") end
        if budgetDescText.SetText then
            budgetDescText:SetText("|cffaaaaaaLimit gold spent per play (e.g. 10, 10g 50s, or blank for All Gold):|r")
        end
    end

    local budgetInput = CreateFrame("EditBox", "PF_SettingsBudgetInput", budgetCard, "InputBoxTemplate")
    if budgetInput.SetSize then budgetInput:SetSize(136, 20) end
    if budgetInput.SetPoint then budgetInput:SetPoint("BOTTOMLEFT", budgetCard, "BOTTOMLEFT", 14, 6) end
    if budgetInput.SetAutoFocus then pcall(budgetInput.SetAutoFocus, budgetInput, false) end
    if budgetInput.SetMaxLetters then pcall(budgetInput.SetMaxLetters, budgetInput, 20) end

    local function CommitBudgetInput()
        local raw = (budgetInput.GetText and budgetInput:GetText()) or ""
        if budgetInput.ClearFocus then pcall(budgetInput.ClearFocus, budgetInput) end
        PF.SideWindow.SetCustomBudget(raw)
    end

    budgetInput:SetScript("OnEnterPressed", CommitBudgetInput)
    budgetInput:SetScript("OnEscapePressed", function(self)
        if self.ClearFocus then pcall(self.ClearFocus, self) end
        PF.SideWindow.RefreshFilterControls()
    end)

    local budgetApplyBtn = CreateFrame("Button", "PF_SettingsBudgetApplyButton", budgetCard, "UIPanelButtonTemplate")
    if budgetApplyBtn.SetSize then budgetApplyBtn:SetSize(74, 22) end
    if budgetApplyBtn.SetPoint then budgetApplyBtn:SetPoint("LEFT", budgetInput, "RIGHT", 10, 0) end
    if budgetApplyBtn.SetText then budgetApplyBtn:SetText("Apply") end
    budgetApplyBtn:SetScript("OnClick", CommitBudgetInput)

    local budgetAutoBtn = CreateFrame("Button", "PF_SettingsBudgetAutoButton", budgetCard, "UIPanelButtonTemplate")
    if budgetAutoBtn.SetSize then budgetAutoBtn:SetSize(112, 22) end
    if budgetAutoBtn.SetPoint then budgetAutoBtn:SetPoint("LEFT", budgetApplyBtn, "RIGHT", 8, 0) end
    if budgetAutoBtn.SetText then budgetAutoBtn:SetText("Use All Gold") end
    budgetAutoBtn:SetScript("OnClick", function()
        if budgetInput.ClearFocus then pcall(budgetInput.ClearFocus, budgetInput) end
        if budgetInput.SetText then budgetInput:SetText("") end
        PF.SideWindow.SetCustomBudget(0)
    end)

    settingsFrame.budgetCard = budgetCard
    settingsFrame.budgetTitleText = budgetTitleText
    settingsFrame.budgetInput = budgetInput
    settingsFrame.budgetApplyBtn = budgetApplyBtn
    settingsFrame.budgetAutoBtn = budgetAutoBtn

    -- Legacy Tree Perks Card (Diplomat Rep % & Performance Bonus Favor %)
    local legacyYOff = budgetYOff - budgetCardHeight - 6
    local legacyCard = CreateFrame("Frame", "PF_SettingsLegacyCard", settingsFrame)
    if legacyCard.SetSize then legacyCard:SetSize(402, legacyCardHeight) end
    if legacyCard.SetPoint then legacyCard:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 14, legacyYOff) end
    SetBackdropSafe(legacyCard, 0.10, 0.13, 0.18, 0.94)

    local legacyTitleText = legacyCard.CreateFontString and legacyCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    if legacyTitleText then
        if legacyTitleText.SetPoint then legacyTitleText:SetPoint("TOPLEFT", legacyCard, "TOPLEFT", 8, -5) end
        if legacyTitleText.SetWidth then legacyTitleText:SetWidth(386) end
        if legacyTitleText.SetJustifyH then legacyTitleText:SetJustifyH("LEFT") end
    end

    local dipLabel = legacyCard.CreateFontString and legacyCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if dipLabel then
        if dipLabel.SetPoint then dipLabel:SetPoint("BOTTOMLEFT", legacyCard, "BOTTOMLEFT", 8, 10) end
        if dipLabel.SetText then dipLabel:SetText("Diplomat %:") end
    end

    local diplomatInput = CreateFrame("EditBox", "PF_SettingsDiplomatInput", legacyCard, "InputBoxTemplate")
    if diplomatInput.SetSize then diplomatInput:SetSize(46, 20) end
    if diplomatInput.SetPoint then diplomatInput:SetPoint("LEFT", dipLabel, "RIGHT", 8, 0) end
    if diplomatInput.SetAutoFocus then pcall(diplomatInput.SetAutoFocus, diplomatInput, false) end
    if diplomatInput.SetMaxLetters then pcall(diplomatInput.SetMaxLetters, diplomatInput, 6) end

    local perfLabel = legacyCard.CreateFontString and legacyCard:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if perfLabel then
        if perfLabel.SetPoint then perfLabel:SetPoint("LEFT", diplomatInput, "RIGHT", 14, 0) end
        if perfLabel.SetText then perfLabel:SetText("Perf. Bonus %:") end
    end

    local perfBonusInput = CreateFrame("EditBox", "PF_SettingsPerfBonusInput", legacyCard, "InputBoxTemplate")
    if perfBonusInput.SetSize then perfBonusInput:SetSize(46, 20) end
    if perfBonusInput.SetPoint then perfBonusInput:SetPoint("LEFT", perfLabel, "RIGHT", 8, 0) end
    if perfBonusInput.SetAutoFocus then pcall(perfBonusInput.SetAutoFocus, perfBonusInput, false) end
    if perfBonusInput.SetMaxLetters then pcall(perfBonusInput.SetMaxLetters, perfBonusInput, 6) end

    local function CommitLegacyPerks()
        local rawDip = (diplomatInput.GetText and diplomatInput:GetText()) or "0"
        local rawPerf = (perfBonusInput.GetText and perfBonusInput:GetText()) or "0"
        if diplomatInput.ClearFocus then pcall(diplomatInput.ClearFocus, diplomatInput) end
        if perfBonusInput.ClearFocus then pcall(perfBonusInput.ClearFocus, perfBonusInput) end
        PF.SideWindow.SetLegacyPerks(rawDip, rawPerf)
    end

    diplomatInput:SetScript("OnEnterPressed", CommitLegacyPerks)
    perfBonusInput:SetScript("OnEnterPressed", CommitLegacyPerks)
    diplomatInput:SetScript("OnEscapePressed", function(self)
        if self.ClearFocus then pcall(self.ClearFocus, self) end
        PF.SideWindow.RefreshFilterControls()
    end)
    perfBonusInput:SetScript("OnEscapePressed", function(self)
        if self.ClearFocus then pcall(self.ClearFocus, self) end
        PF.SideWindow.RefreshFilterControls()
    end)

    local legacyApplyBtn = CreateFrame("Button", "PF_SettingsLegacyApplyButton", legacyCard, "UIPanelButtonTemplate")
    if legacyApplyBtn.SetSize then legacyApplyBtn:SetSize(74, 22) end
    if legacyApplyBtn.SetPoint then legacyApplyBtn:SetPoint("BOTTOMRIGHT", legacyCard, "BOTTOMRIGHT", -8, 8) end
    if legacyApplyBtn.SetText then legacyApplyBtn:SetText("Apply") end
    legacyApplyBtn:SetScript("OnClick", CommitLegacyPerks)

    settingsFrame.legacyCard = legacyCard
    settingsFrame.legacyTitleText = legacyTitleText
    settingsFrame.diplomatInput = diplomatInput
    settingsFrame.perfBonusInput = perfBonusInput
    settingsFrame.legacyApplyBtn = legacyApplyBtn

    -- Snoozed / Hidden Plays Management Card
    local snoozedYOff = legacyYOff - legacyCardHeight - 6
    local snoozedCard = CreateFrame("Frame", "PF_SettingsSnoozedCard", settingsFrame)
    if snoozedCard.SetSize then snoozedCard:SetSize(402, snoozedCardHeight) end
    if snoozedCard.SetPoint then snoozedCard:SetPoint("TOPLEFT", settingsFrame, "TOPLEFT", 14, snoozedYOff) end
    SetBackdropSafe(snoozedCard, 0.10, 0.13, 0.18, 0.94)

    local snoozedTitleText = snoozedCard.CreateFontString and snoozedCard:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    if snoozedTitleText then
        if snoozedTitleText.SetPoint then snoozedTitleText:SetPoint("TOPLEFT", snoozedCard, "TOPLEFT", 8, -5) end
        if snoozedTitleText.SetWidth then snoozedTitleText:SetWidth(386) end
        if snoozedTitleText.SetJustifyH then snoozedTitleText:SetJustifyH("LEFT") end
    end

    local manageSnoozedBtn = CreateFrame("Button", "PF_SettingsManageSnoozedButton", snoozedCard, "UIPanelButtonTemplate")
    if manageSnoozedBtn.SetSize then manageSnoozedBtn:SetSize(170, 22) end
    if manageSnoozedBtn.SetPoint then manageSnoozedBtn:SetPoint("BOTTOMLEFT", snoozedCard, "BOTTOMLEFT", 8, 6) end
    if manageSnoozedBtn.SetText then manageSnoozedBtn:SetText("Manage Snoozed Plays") end
    manageSnoozedBtn:SetScript("OnClick", function()
        PF.SideWindow.ToggleSnoozedWindow()
    end)

    local clearSnoozedBtn = CreateFrame("Button", "PF_SettingsClearSnoozedButton", snoozedCard, "UIPanelButtonTemplate")
    if clearSnoozedBtn.SetSize then clearSnoozedBtn:SetSize(130, 22) end
    if clearSnoozedBtn.SetPoint then clearSnoozedBtn:SetPoint("LEFT", manageSnoozedBtn, "RIGHT", 10, 0) end
    if clearSnoozedBtn.SetText then clearSnoozedBtn:SetText("Clear All Hidden") end
    clearSnoozedBtn:SetScript("OnClick", function()
        local cleared = (PF.ClearAllSnoozedPlays and PF.ClearAllSnoozedPlays()) or 0
        if cleared > 0 then
            print(string.format("|cff00ff88[Profitable]|r Restored all %d snoozed/hidden plays.", cleared))
            PF.SideWindow.ApplySnoozeChange()
        else
            print("|cff00ff88[Profitable]|r No snoozed/hidden plays to clear.")
        end
    end)

    settingsFrame.snoozedCard = snoozedCard
    settingsFrame.snoozedTitleText = snoozedTitleText
    settingsFrame.manageSnoozedBtn = manageSnoozedBtn
    settingsFrame.clearSnoozedBtn = clearSnoozedBtn

    local resetBtn = CreateFrame("Button", "PF_SettingsResetButton", settingsFrame, "UIPanelButtonTemplate")
    if resetBtn.SetSize then resetBtn:SetSize(160, 24) end
    if resetBtn.SetPoint then resetBtn:SetPoint("BOTTOMLEFT", settingsFrame, "BOTTOMLEFT", 14, 12) end
    if resetBtn.SetText then resetBtn:SetText("Reset Filter Defaults") end
    resetBtn:SetScript("OnClick", function()
        Profitable_DB = Profitable_DB or {}
        Profitable_DB.settings = Profitable_DB.settings or {}
        for _, opt in ipairs(SETTINGS_OPTIONS) do
            if opt.key == "showMinimapButton" then
                PF.SideWindow.SetMinimapButtonShown(opt.defaultVal)
            else
                Profitable_DB.settings[opt.key] = opt.defaultVal
            end
        end
        Profitable_DB.settings.priceSource = "AUTO"
        Profitable_DB.settings.customBudgetCopper = 0
        Profitable_DB.settings.legacyDiplomatPercent = 0
        Profitable_DB.settings.legacyPerformanceBonusPercent = 0
        if PF.ReputationEngine and PF.ReputationEngine.InvalidateTooltipCache then
            PF.ReputationEngine.InvalidateTooltipCache()
        end
        SyncPCFScanButtonForPriceSource()
        if budgetInput.ClearFocus then pcall(budgetInput.ClearFocus, budgetInput) end
        if budgetInput.SetText then budgetInput:SetText("") end
        if diplomatInput.ClearFocus then pcall(diplomatInput.ClearFocus, diplomatInput) end
        if diplomatInput.SetText then diplomatInput:SetText("0") end
        if perfBonusInput.ClearFocus then pcall(perfBonusInput.ClearFocus, perfBonusInput) end
        if perfBonusInput.SetText then perfBonusInput:SetText("0") end
        PF.SideWindow.ApplyFilterChange()
    end)

    local doneBtn = CreateFrame("Button", "PF_SettingsDoneButton", settingsFrame, "UIPanelButtonTemplate")
    if doneBtn.SetSize then doneBtn:SetSize(110, 24) end
    if doneBtn.SetPoint then doneBtn:SetPoint("BOTTOMRIGHT", settingsFrame, "BOTTOMRIGHT", -14, 12) end
    if doneBtn.SetText then doneBtn:SetText("Done") end
    doneBtn:SetScript("OnClick", function()
        settingsFrame:Hide()
    end)

    settingsFrame:Hide()
    PF.SideWindow.settingsFrame = settingsFrame
    PF.SideWindow.RefreshFilterControls()
    return settingsFrame
end

function PF.SideWindow.ToggleSettingsWindow()
    local frame = EnsureSettingsWindow()
    if frame.IsShown and frame:IsShown() then
        frame:Hide()
    else
        PF.SideWindow.RefreshFilterControls()
        frame:Show()
        if frame.Raise then frame:Raise() end
    end
end

local function CreateLevelingPlayButton(parent, frameName, yOffset)
    local btn = CreateFrame("Button", frameName, parent)
    if btn.SetSize then btn:SetSize(352, 50) end
    if btn.SetPoint then btn:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, yOffset) end
    if btn.RegisterForClicks then
        pcall(btn.RegisterForClicks, btn, "LeftButtonUp", "RightButtonUp")
    end
    SetBackdropSafe(btn, 0.10, 0.13, 0.18, 0.94)

    local mainText = btn.CreateFontString and btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if mainText then
        if mainText.SetPoint then mainText:SetPoint("TOPLEFT", btn, "TOPLEFT", 8, -6) end
        if mainText.SetWidth then mainText:SetWidth(312) end
        if mainText.SetJustifyH then mainText:SetJustifyH("LEFT") end
        if mainText.SetWordWrap then pcall(mainText.SetWordWrap, mainText, false) end
    end

    local subText = btn.CreateFontString and btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if subText then
        if subText.SetPoint then subText:SetPoint("TOPLEFT", mainText, "BOTTOMLEFT", 0, -4) end
        if subText.SetWidth then subText:SetWidth(332) end
        if subText.SetJustifyH then subText:SetJustifyH("LEFT") end
        if subText.SetWordWrap then pcall(subText.SetWordWrap, subText, false) end
    end

    local snoozeBtn = CreateFrame("Button", frameName .. "_Snooze", btn)
    if snoozeBtn.SetSize then snoozeBtn:SetSize(18, 18) end
    if snoozeBtn.SetPoint then snoozeBtn:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -4, -4) end
    SetBackdropSafe(snoozeBtn, 0.22, 0.14, 0.16, 0.85)
    local snoozeText = snoozeBtn.CreateFontString and snoozeBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if snoozeText then
        if snoozeText.SetPoint then snoozeText:SetPoint("CENTER", snoozeBtn, "CENTER", 0, 0) end
        if snoozeText.SetText then snoozeText:SetText("|cffff8888x|r") end
    end
    snoozeBtn:SetScript("OnClick", function()
        if btn._levelingPlay then
            local isPerm = (_G.IsShiftKeyDown and _G.IsShiftKeyDown()) == true
            PF.SideWindow.SnoozeLevelingPlay(btn._levelingPlay, isPerm)
        end
    end)

    btn:SetScript("OnClick", function(self, mouseButton)
        if self._needsAHScan then
            PF.SideWindow.TriggerAHScan()
        elseif self._needsProfScan then
            PF.SideWindow.TriggerProfessionScan()
        elseif self._levelingPlay then
            if mouseButton == "RightButton" then
                local isPerm = (_G.IsShiftKeyDown and _G.IsShiftKeyDown()) == true
                PF.SideWindow.SnoozeLevelingPlay(self._levelingPlay, isPerm)
            elseif PF.DetailWindow and PF.DetailWindow.ShowPlay then
                PF.DetailWindow.ShowPlay(self._levelingPlay)
            end
        end
    end)

    btn.mainText = mainText
    btn.subText = subText
    btn.snoozeBtn = snoozeBtn
    return btn
end

local function CreateRepPlayButton(parent, frameName, yOffset, bgR, bgG, bgB)
    local btn = CreateFrame("Button", frameName, parent)
    if btn.SetSize then btn:SetSize(352, 60) end
    if btn.SetPoint then btn:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, yOffset) end
    SetBackdropSafe(btn, bgR or 0.10, bgG or 0.14, bgB or 0.18, 0.94)

    local mainText = btn.CreateFontString and btn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if mainText then
        if mainText.SetPoint then mainText:SetPoint("TOPLEFT", btn, "TOPLEFT", 8, -6) end
        if mainText.SetWidth then mainText:SetWidth(336) end
        if mainText.SetJustifyH then mainText:SetJustifyH("LEFT") end
        if mainText.SetWordWrap then pcall(mainText.SetWordWrap, mainText, false) end
    end

    local subText = btn.CreateFontString and btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if subText then
        if subText.SetPoint then subText:SetPoint("TOPLEFT", mainText, "BOTTOMLEFT", 0, -4) end
        if subText.SetWidth then subText:SetWidth(336) end
        if subText.SetJustifyH then subText:SetJustifyH("LEFT") end
        if subText.SetWordWrap then pcall(subText.SetWordWrap, subText, false) end
    end

    local subText2 = btn.CreateFontString and btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if subText2 then
        if subText2.SetPoint then subText2:SetPoint("TOPLEFT", subText, "BOTTOMLEFT", 0, -2) end
        if subText2.SetWidth then subText2:SetWidth(336) end
        if subText2.SetJustifyH then subText2:SetJustifyH("LEFT") end
        if subText2.SetWordWrap then pcall(subText2.SetWordWrap, subText2, false) end
    end

    btn:SetScript("OnClick", function(self)
        if self._needsAHScan then
            PF.SideWindow.TriggerAHScan()
        elseif self._repPlay and PF.DetailWindow and PF.DetailWindow.ShowPlay then
            PF.DetailWindow.ShowPlay(self._repPlay)
        end
    end)

    btn.mainText = mainText
    btn.subText = subText
    btn.subText2 = subText2
    return btn
end

local function CycleLevelingProfession()
    local charProfs = PF.RecipeScanner and PF.RecipeScanner.GetCharacterProfessions and PF.RecipeScanner.GetCharacterProfessions() or {}
    local choices = (#charProfs > 0) and charProfs or PF.RecipeDatabase.GetSupportedProfessions()
    if #choices == 0 then return end
    local active = PF.RecipeScanner.GetActiveProfession()
    local curIdx = 1
    for i, p in ipairs(choices) do
        if p.skillLine == active.skillLine then
            curIdx = i
            break
        end
    end
    local nextProf = choices[(curIdx % #choices) + 1]
    Profitable_DB = Profitable_DB or {}
    Profitable_DB.settings = Profitable_DB.settings or {}
    Profitable_DB.settings.levelingSelectedProfession = nextProf.skillLine
    if PF.SyncActivePlayWithGoal then PF.SyncActivePlayWithGoal() end
    PF.SideWindow.RunLevelingSearch()
end

local function CycleLevelingRecovery()
    Profitable_DB = Profitable_DB or {}
    Profitable_DB.settings = Profitable_DB.settings or {}
    local cur = (Profitable_DB.settings.levelingRecoveryMode or "VENDOR"):upper()
    local nextMode = "VENDOR"
    for i, m in ipairs(LEVELING_RECOVERY_CYCLE) do
        if m == cur then
            nextMode = LEVELING_RECOVERY_CYCLE[(i % #LEVELING_RECOVERY_CYCLE) + 1]
            break
        end
    end
    Profitable_DB.settings.levelingRecoveryMode = nextMode
    PF.SideWindow.RunLevelingSearch()
end

local function CycleRepProvider()
    local providers = PF.ReputationDatabase and PF.ReputationDatabase.GetProviders and PF.ReputationDatabase.GetProviders() or {}
    local ids = {}
    for _, p in ipairs(providers) do
        table.insert(ids, p.id)
    end
    if #ids > 1 then
        table.insert(ids, "ALL")
    end
    if #ids == 0 then return end

    Profitable_DB = Profitable_DB or {}
    Profitable_DB.settings = Profitable_DB.settings or {}
    local cur = (Profitable_DB.settings.repSelectedProvider or ids[1]):upper()
    local nextId = ids[1]
    for i, id in ipairs(ids) do
        if id == cur then
            nextId = ids[(i % #ids) + 1]
            break
        end
    end
    Profitable_DB.settings.repSelectedProvider = nextId
    PF.SideWindow.RunReputationSearch(nextId)
end

local function EnsureSideWindow()
    if sideFrame then
        AnchorToAuctionHouse()
        return sideFrame
    end

    if Profitable_DB and Profitable_DB.settings and type(Profitable_DB.settings.activeTab) == "string" then
        local savedTab = Profitable_DB.settings.activeTab:upper()
        if savedTab == "PROFIT" or savedTab == "LEVELING" or savedTab == "REPUTATION" then
            activeSideTab = savedTab
        end
    end

    sideFrame = CreateFrame("Frame", "PF_AuctionSideWindow", _G.UIParent)
    if sideFrame.SetSize then sideFrame:SetSize(376, 560) end
    if sideFrame.SetPoint then sideFrame:SetPoint("TOPLEFT", _G.UIParent, "TOPLEFT", 850, -100) end
    if sideFrame.SetFrameStrata then sideFrame:SetFrameStrata("MEDIUM") end
    if sideFrame.SetToplevel then sideFrame:SetToplevel(true) end
    if sideFrame.SetMovable then sideFrame:SetMovable(true) end
    if sideFrame.EnableMouse then sideFrame:EnableMouse(true) end
    if sideFrame.RegisterForDrag then sideFrame:RegisterForDrag("LeftButton") end
    sideFrame:SetScript("OnDragStart", function(self)
        if self.StartMoving then self:StartMoving() end
    end)
    sideFrame:SetScript("OnDragStop", function(self)
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
    end)

    SetBackdropSafe(sideFrame, 0.05, 0.06, 0.08, 0.95)

    -- Header Title
    local title = sideFrame.CreateFontString and sideFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    if title then
        if title.SetPoint then title:SetPoint("TOPLEFT", sideFrame, "TOPLEFT", 12, -8) end
        if title.SetText then title:SetText("|cff00ff88Profitable|r — Plays & Leveling") end
    end

    local closeBtn = CreateFrame("Button", "PF_SideWindowCloseButton", sideFrame, "UIPanelCloseButton")
    if closeBtn.SetPoint then closeBtn:SetPoint("TOPRIGHT", sideFrame, "TOPRIGHT", -2, -2) end
    closeBtn:SetScript("OnClick", function()
        sideFrame:Hide()
    end)

    local settingsBtn = CreateFrame("Button", "PF_SideWindowSettingsButton", sideFrame, "UIPanelButtonTemplate")
    if settingsBtn.SetSize then settingsBtn:SetSize(64, 20) end
    if settingsBtn.SetPoint then settingsBtn:SetPoint("TOPRIGHT", sideFrame, "TOPRIGHT", -30, -7) end
    if settingsBtn.SetText then settingsBtn:SetText("Options") end
    settingsBtn:SetScript("OnClick", function()
        PF.SideWindow.ToggleSettingsWindow()
    end)
    settingsBtn:SetScript("OnEnter", function(self)
        if not _G.GameTooltip then return end
        _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        _G.GameTooltip:AddLine("Profitable Options", 0, 1, 0.5)
        _G.GameTooltip:AddLine("Configure Price Source, Spending Budget, Buyout-Only filtering, Skill-Up filters, and Snoozed Plays.", 1, 1, 1, true)
        _G.GameTooltip:Show()
    end)
    settingsBtn:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)

    -- ========================================================================
    -- 3-Tab Split Header Bar: [Profit] | [Leveling] | [Rep / Currency]
    -- ========================================================================
    local tabProfitBtn = CreateFrame("Button", "PF_SideTabProfit", sideFrame)
    if tabProfitBtn.SetSize then tabProfitBtn:SetSize(112, 22) end
    if tabProfitBtn.SetPoint then tabProfitBtn:SetPoint("TOPLEFT", sideFrame, "TOPLEFT", 12, -32) end
    SetBackdropSafe(tabProfitBtn, 0.08, 0.34, 0.22, 0.95)
    local tabProfitText = tabProfitBtn.CreateFontString and tabProfitBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if tabProfitText then
        if tabProfitText.SetPoint then tabProfitText:SetPoint("CENTER", tabProfitBtn, "CENTER", 0, 0) end
        tabProfitBtn.labelText = tabProfitText
    end
    tabProfitBtn:SetScript("OnClick", function()
        PF.SideWindow.SetTab("PROFIT")
    end)

    local tabLevelingBtn = CreateFrame("Button", "PF_SideTabLeveling", sideFrame)
    if tabLevelingBtn.SetSize then tabLevelingBtn:SetSize(112, 22) end
    if tabLevelingBtn.SetPoint then tabLevelingBtn:SetPoint("LEFT", tabProfitBtn, "RIGHT", 6, 0) end
    SetBackdropSafe(tabLevelingBtn, 0.14, 0.16, 0.20, 0.92)
    local tabLevelingText = tabLevelingBtn.CreateFontString and tabLevelingBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if tabLevelingText then
        if tabLevelingText.SetPoint then tabLevelingText:SetPoint("CENTER", tabLevelingBtn, "CENTER", 0, 0) end
        tabLevelingBtn.labelText = tabLevelingText
    end
    tabLevelingBtn:SetScript("OnClick", function()
        PF.SideWindow.SetTab("LEVELING")
    end)

    local tabRepBtn = CreateFrame("Button", "PF_SideTabReputation", sideFrame)
    if tabRepBtn.SetSize then tabRepBtn:SetSize(116, 22) end
    if tabRepBtn.SetPoint then tabRepBtn:SetPoint("LEFT", tabLevelingBtn, "RIGHT", 6, 0) end
    SetBackdropSafe(tabRepBtn, 0.14, 0.16, 0.20, 0.92)
    local tabRepText = tabRepBtn.CreateFontString and tabRepBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if tabRepText then
        if tabRepText.SetPoint then tabRepText:SetPoint("CENTER", tabRepBtn, "CENTER", 0, 0) end
        tabRepBtn.labelText = tabRepText
    end
    tabRepBtn:SetScript("OnClick", function()
        PF.SideWindow.SetTab("REPUTATION")
    end)

    -- ========================================================================
    -- TAB 1: PROFIT PANEL (Preserves 100% of Profitable's exact controls)
    -- ========================================================================
    local profitPanel = CreateFrame("Frame", "PF_SideProfitPanel", sideFrame)
    if profitPanel.SetPoint then
        profitPanel:SetPoint("TOPLEFT", sideFrame, "TOPLEFT", 0, -28)
        profitPanel:SetPoint("BOTTOMRIGHT", sideFrame, "BOTTOMRIGHT", 0, 0)
    end

    -- Gold & Known Recipes info line
    local infoText = profitPanel.CreateFontString and profitPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if infoText then
        if infoText.SetPoint then infoText:SetPoint("TOPLEFT", profitPanel, "TOPLEFT", 12, -32) end
    end

    -- Primary Run / Stop / Scan Button
    local findBtn = CreateFrame("Button", "PF_FindOpportunitiesButton", profitPanel, "UIPanelButtonTemplate")
    if findBtn.SetSize then findBtn:SetSize(172, 24) end
    if findBtn.SetPoint then findBtn:SetPoint("TOPLEFT", profitPanel, "TOPLEFT", 12, -52) end
    if findBtn.SetText then findBtn:SetText("Find Top 5 Plays") end
    findBtn:SetScript("OnClick", function()
        if PF.AHVerifier.IsRunning() then
            PF.AHVerifier.Stop("USER_ACCEPTED_TOP5")
            return
        end
        local forceLive = (_G.IsShiftKeyDown and _G.IsShiftKeyDown()) == true
        local status = (PF.GetAHDataStatus and PF.GetAHDataStatus()) or "FRESH"
        if status == "NO_DATA" or (status == "STALE" and not forceLive) then
            PF.SideWindow.TriggerAHScan()
            return
        end
        PF.SideWindow.RunSearch(forceLive)
    end)
    findBtn:SetScript("OnEnter", function(self)
        if not _G.GameTooltip then return end
        local status, info = "FRESH", nil
        if PF.GetAHDataStatus then
            status, info = PF.GetAHDataStatus()
        end
        _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if status == "NO_DATA" then
            _G.GameTooltip:AddLine("Auction House Scan Required", 1, 0.8, 0.2)
            _G.GameTooltip:AddLine("No Auction House price data is cached yet. Click to start an AH scan while at the Auction House.", 1, 1, 1, true)
        elseif status == "STALE" then
            _G.GameTooltip:AddLine(string.format("Auction House Data Stale (%s old)", (info and info.ageText) or "24h+"), 1, 0.6, 0.2)
            _G.GameTooltip:AddLine("Click: Start a fresh Auction House scan so plays use current prices.", 1, 1, 1, true)
            _G.GameTooltip:AddLine("Shift-Click: Force live AH verification using existing candidates.", 0.7, 0.85, 1, true)
        else
            _G.GameTooltip:AddLine("Find Top 5 Plays", 0, 1, 0.5)
            _G.GameTooltip:AddLine("Click: Calculate and verify the Top 5 plays on the live Auction House.", 1, 1, 1, true)
            _G.GameTooltip:AddLine("Shift-Click: Force live AH verification queries for all candidates.", 0.7, 0.85, 1, true)
        end
        _G.GameTooltip:Show()
    end)
    findBtn:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)

    -- Status / Progress Bar
    local statusBar = CreateFrame("StatusBar", "PF_SideWindowProgressBar", profitPanel)
    if statusBar.SetSize then statusBar:SetSize(172, 20) end
    if statusBar.SetPoint then statusBar:SetPoint("LEFT", findBtn, "RIGHT", 6, 0) end
    if statusBar.SetStatusBarTexture then
        statusBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    end
    if statusBar.SetMinMaxValues then
        statusBar:SetMinMaxValues(0, 1)
        statusBar:SetValue(0)
    end
    if statusBar.SetStatusBarColor then
        statusBar:SetStatusBarColor(0.12, 0.65, 0.40, 0.90)
    end

    local statusText = statusBar.CreateFontString and statusBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if statusText then
        if statusText.SetPoint then statusText:SetPoint("CENTER", statusBar, "CENTER", 0, 0) end
        if statusText.SetWidth then statusText:SetWidth(166) end
        if statusText.SetWordWrap then pcall(statusText.SetWordWrap, statusText, false) end
        if statusText.SetText then statusText:SetText("Ready") end
    end

    -- Quick-Toggle Filter Tag Bubbles Bar ([DE] [Craft] [Vendor] [Buyout] [All Known])
    local nextPillX = 12
    for _, tag in ipairs(FILTER_TAGS) do
        local pillWidth = tag.width or 84
        local pill = CreateFrame("Button", tag.frameName, profitPanel)
        if pill.SetSize then pill:SetSize(pillWidth, 20) end
        if pill.SetPoint then pill:SetPoint("TOPLEFT", profitPanel, "TOPLEFT", nextPillX, -80) end
        nextPillX = nextPillX + pillWidth + 4
        SetBackdropSafe(pill, 0.08, 0.34, 0.22, 0.95)

        local labelText = pill.CreateFontString and pill:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        if labelText then
            if labelText.SetPoint then labelText:SetPoint("CENTER", pill, "CENTER", 0, 0) end
        end
        pill.labelText = labelText

        pill:SetScript("OnClick", function()
            PF.SideWindow.ToggleSetting(tag.key, tag.defaultVal)
        end)
        pill:SetScript("OnEnter", function(self)
            if not _G.GameTooltip then return end
            local enabled = GetSettingBool(tag.key, tag.defaultVal)
            _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            _G.GameTooltip:AddLine(tag.tooltipTitle, 0, 1, 0.5)
            _G.GameTooltip:AddLine(tag.tooltipDesc, 1, 1, 1, true)
            if tag.key == "includeAllCharRecipes" and PF.RecipeScanner and PF.RecipeScanner.GetRememberedCharactersSummary then
                local chars, totalUnique, altOnlyCount = PF.RecipeScanner.GetRememberedCharactersSummary()
                _G.GameTooltip:AddLine(" ")
                _G.GameTooltip:AddLine("Remembered Characters (Same Realm & Faction):", 1, 0.82, 0.2)
                for idx, c in ipairs(chars or {}) do
                    if idx > 10 then
                        _G.GameTooltip:AddLine(string.format("  ...and %d more characters", #chars - 10), 0.7, 0.7, 0.7)
                        break
                    end
                    local youTag = c.isCurrent and " (You)" or ""
                    local profStr = (#c.professions > 0) and (" — " .. table.concat(c.professions, ", ")) or ""
                    _G.GameTooltip:AddLine(string.format("  %s%s: %d recipes%s", c.name, youTag, c.recipeCount or 0, profStr), 0.9, 0.9, 0.9, true)
                end
                if altOnlyCount and altOnlyCount > 0 then
                    _G.GameTooltip:AddLine(string.format("Total: %d unique recipes (%d alt-only).", totalUnique or 0, altOnlyCount), 0.4, 1, 0.7)
                end
                _G.GameTooltip:AddLine("Tip: Log into an alt and open its profession windows once so Profitable remembers its recipes.", 0.7, 0.85, 1, true)
            end
            _G.GameTooltip:AddLine(" ")
            _G.GameTooltip:AddLine(string.format("Current: %s — |cff00ff88Click to toggle|r", enabled and "|cff00ff00ON|r" or "|cffff5555OFF|r"), 0.8, 0.8, 0.8)
            _G.GameTooltip:Show()
        end)
        pill:SetScript("OnLeave", function()
            if _G.GameTooltip then _G.GameTooltip:Hide() end
        end)

        filterTagButtons[tag.key] = pill
    end

    local subBanner = profitPanel.CreateFontString and profitPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    if subBanner then
        if subBanner.SetPoint then subBanner:SetPoint("TOPLEFT", profitPanel, "TOPLEFT", 12, -106) end
        if subBanner.SetText then subBanner:SetText("Top 5 Plays (1 per end-result market — click to expand):") end
    end

    for i = 1, TOP_ROWS do
        local yOff = -126 - ((i - 1) * 50)
        playButtons[i] = CreateOpportunityButton(profitPanel, "PF_SideWindowPlayButton" .. i, yOff, 0.11, 0.13, 0.16)
        if playButtons[i].SetSize then playButtons[i]:SetSize(352, 46) end
    end

    local hmHeader = profitPanel.CreateFontString and profitPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    if hmHeader then
        if hmHeader.SetPoint then hmHeader:SetPoint("TOPLEFT", profitPanel, "TOPLEFT", 12, -384) end
        if hmHeader.SetText then
            hmHeader:SetText("|cffffd100Honorable Mentions (Best Craft & Vendor Plays):|r")
        end
    end

    for i = 1, HM_ROWS do
        local yOff = -404 - ((i - 1) * 50)
        hmButtons[i] = CreateOpportunityButton(profitPanel, "PF_SideWindowHMButton" .. i, yOff, 0.13, 0.11, 0.15)
        if hmButtons[i].SetSize then hmButtons[i]:SetSize(352, 46) end
    end

    -- ========================================================================
    -- TAB 2: LEVELING PANEL (Profession Leveling + Profitable-Only Checkbox)
    -- ========================================================================
    local levelingPanel = CreateFrame("Frame", "PF_SideLevelingPanel", sideFrame)
    if levelingPanel.SetPoint then
        levelingPanel:SetPoint("TOPLEFT", sideFrame, "TOPLEFT", 0, -28)
        levelingPanel:SetPoint("BOTTOMRIGHT", sideFrame, "BOTTOMRIGHT", 0, 0)
    end

    local lvlProfBtn = CreateFrame("Button", "PF_LevelingProfBtn", levelingPanel, "UIPanelButtonTemplate")
    if lvlProfBtn.SetSize then lvlProfBtn:SetSize(214, 24) end
    if lvlProfBtn.SetPoint then lvlProfBtn:SetPoint("TOPLEFT", levelingPanel, "TOPLEFT", 12, -34) end
    lvlProfBtn:SetScript("OnClick", CycleLevelingProfession)

    local lvlRecoveryBtn = CreateFrame("Button", "PF_LevelingRecoveryBtn", levelingPanel, "UIPanelButtonTemplate")
    if lvlRecoveryBtn.SetSize then lvlRecoveryBtn:SetSize(132, 24) end
    if lvlRecoveryBtn.SetPoint then lvlRecoveryBtn:SetPoint("LEFT", lvlProfBtn, "RIGHT", 6, 0) end
    lvlRecoveryBtn:SetScript("OnClick", CycleLevelingRecovery)

    local lvlTargetPlus5Btn = CreateFrame("Button", "PF_LevelingTargetPlus5Btn", levelingPanel)
    if lvlTargetPlus5Btn.SetSize then lvlTargetPlus5Btn:SetSize(64, 22) end
    if lvlTargetPlus5Btn.SetPoint then lvlTargetPlus5Btn:SetPoint("TOPLEFT", levelingPanel, "TOPLEFT", 12, -64) end
    SetBackdropSafe(lvlTargetPlus5Btn, 0.14, 0.16, 0.20, 0.92)
    local plus5Text = lvlTargetPlus5Btn.CreateFontString and lvlTargetPlus5Btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if plus5Text then
        if plus5Text.SetPoint then plus5Text:SetPoint("CENTER", lvlTargetPlus5Btn, "CENTER", 0, 0) end
        lvlTargetPlus5Btn.labelText = plus5Text
    end
    lvlTargetPlus5Btn:SetScript("OnClick", function()
        Profitable_DB.settings.levelingTargetMode = "PLUS5"
        Profitable_DB.settings.levelingTargetSkillRank = 0
        if PF.SyncActivePlayWithGoal then PF.SyncActivePlayWithGoal() end
        PF.SideWindow.RunLevelingSearch()
    end)

    local lvlTargetMilestoneBtn = CreateFrame("Button", "PF_LevelingTargetMilestoneBtn", levelingPanel)
    if lvlTargetMilestoneBtn.SetSize then lvlTargetMilestoneBtn:SetSize(96, 22) end
    if lvlTargetMilestoneBtn.SetPoint then lvlTargetMilestoneBtn:SetPoint("LEFT", lvlTargetPlus5Btn, "RIGHT", 5, 0) end
    SetBackdropSafe(lvlTargetMilestoneBtn, 0.10, 0.30, 0.42, 0.95)
    local milestoneText = lvlTargetMilestoneBtn.CreateFontString and lvlTargetMilestoneBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if milestoneText then
        if milestoneText.SetPoint then milestoneText:SetPoint("CENTER", lvlTargetMilestoneBtn, "CENTER", 0, 0) end
        lvlTargetMilestoneBtn.labelText = milestoneText
    end
    lvlTargetMilestoneBtn:SetScript("OnClick", function()
        Profitable_DB.settings.levelingTargetMode = "MILESTONE"
        Profitable_DB.settings.levelingTargetSkillRank = 0
        if PF.SyncActivePlayWithGoal then PF.SyncActivePlayWithGoal() end
        PF.SideWindow.RunLevelingSearch()
    end)

    local lvlTargetInput = CreateFrame("EditBox", "PF_LevelingTargetInput", levelingPanel, "InputBoxTemplate")
    if lvlTargetInput.SetSize then lvlTargetInput:SetSize(44, 20) end
    if lvlTargetInput.SetPoint then lvlTargetInput:SetPoint("LEFT", lvlTargetMilestoneBtn, "RIGHT", 8, 0) end
    if lvlTargetInput.SetAutoFocus then lvlTargetInput:SetAutoFocus(false) end
    lvlTargetInput:SetScript("OnEnterPressed", function(self)
        local n = tonumber(self.GetText and self:GetText() or "")
        if n and n >= 2 then
            local clamped = math.max(2, math.min(300, math.floor(n)))
            Profitable_DB.settings.levelingTargetMode = "CUSTOM"
            Profitable_DB.settings.levelingCustomTargetSkill = clamped
            Profitable_DB.settings.levelingTargetSkillRank = clamped
            if PF.SyncActivePlayWithGoal then PF.SyncActivePlayWithGoal(clamped) end
            PF.SideWindow.RunLevelingSearch()
        end
        if self.ClearFocus then pcall(self.ClearFocus, self) end
    end)

    -- Checkbox: "Profitable Only" (plays that earn gold or break even while adding skill levels!)
    local lvlProfitCheck = CreateFrame("CheckButton", "PF_LevelingProfitableOnlyCheck", levelingPanel, "UICheckButtonTemplate")
    if lvlProfitCheck.SetSize then lvlProfitCheck:SetSize(22, 22) end
    if lvlProfitCheck.SetPoint then lvlProfitCheck:SetPoint("LEFT", lvlTargetInput, "RIGHT", 6, 0) end
    local lvlProfitLabel = lvlProfitCheck.CreateFontString and lvlProfitCheck:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if lvlProfitLabel then
        if lvlProfitLabel.SetPoint then lvlProfitLabel:SetPoint("LEFT", lvlProfitCheck, "RIGHT", 2, 0) end
        if lvlProfitLabel.SetText then lvlProfitLabel:SetText("|cff00ff88Profitable Only|r") end
    end
    lvlProfitCheck:SetScript("OnClick", function(self)
        local checked = (self.GetChecked and self:GetChecked()) == true
        Profitable_DB = Profitable_DB or {}
        Profitable_DB.settings = Profitable_DB.settings or {}
        Profitable_DB.settings.levelingProfitableOnly = checked
        PF.SideWindow.RunLevelingSearch()
    end)
    lvlProfitCheck:SetScript("OnEnter", function(self)
        if not _G.GameTooltip then return end
        _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        _G.GameTooltip:AddLine("Profitable Leveling Plays Only", 0, 1, 0.5)
        _G.GameTooltip:AddLine("Only show recipes that grant profession skill-ups AND make a profit (or break even) after Vendor / AH / DE recovery.", 1, 1, 1, true)
        _G.GameTooltip:Show()
    end)
    lvlProfitCheck:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)

    local lvlFindBtn = CreateFrame("Button", "PF_LevelingFindBtn", levelingPanel, "UIPanelButtonTemplate")
    if lvlFindBtn.SetSize then lvlFindBtn:SetSize(172, 24) end
    if lvlFindBtn.SetPoint then lvlFindBtn:SetPoint("TOPLEFT", levelingPanel, "TOPLEFT", 12, -92) end
    if lvlFindBtn.SetText then lvlFindBtn:SetText("Find Leveling Plays") end
    lvlFindBtn:SetScript("OnClick", function()
        if PF.AHVerifier.IsRunning() then
            PF.AHVerifier.Stop("USER_STOPPED")
            return
        end
        local active = PF.RecipeScanner.GetActiveProfession()
        local scanStatus = PF.RecipeScanner.GetProfessionScanStatus and PF.RecipeScanner.GetProfessionScanStatus(active.skillLine) or "READY"
        if scanStatus ~= "READY" then
            PF.SideWindow.TriggerProfessionScan()
            return
        end
        local dataStatus = (PF.GetAHDataStatus and PF.GetAHDataStatus()) or "FRESH"
        if dataStatus == "NO_DATA" or dataStatus == "STALE" then
            PF.SideWindow.TriggerAHScan()
            return
        end
        PF.SideWindow.RunLevelingSearch((_G.IsShiftKeyDown and _G.IsShiftKeyDown()) == true)
    end)

    local lvlRoadmapBtn = CreateFrame("Button", "PF_LevelingRoadmapBtn", levelingPanel, "UIPanelButtonTemplate")
    if lvlRoadmapBtn.SetSize then lvlRoadmapBtn:SetSize(174, 24) end
    if lvlRoadmapBtn.SetPoint then lvlRoadmapBtn:SetPoint("LEFT", lvlFindBtn, "RIGHT", 6, 0) end
    if lvlRoadmapBtn.SetText then lvlRoadmapBtn:SetText("Plan Milestone Roadmap") end
    lvlRoadmapBtn:SetScript("OnClick", function()
        PF.SideWindow.PlanRoadmap()
    end)

    local lvlProgressBar = CreateFrame("StatusBar", "PF_LevelingProgressBar", levelingPanel)
    if lvlProgressBar.SetSize then lvlProgressBar:SetSize(352, 18) end
    if lvlProgressBar.SetPoint then lvlProgressBar:SetPoint("TOPLEFT", levelingPanel, "TOPLEFT", 12, -121) end
    if lvlProgressBar.SetStatusBarTexture then
        lvlProgressBar:SetStatusBarTexture("Interface\\TargetingFrame\\UI-StatusBar")
    end
    if lvlProgressBar.SetMinMaxValues then
        lvlProgressBar:SetMinMaxValues(0, 1)
        lvlProgressBar:SetValue(0)
    end
    if lvlProgressBar.SetStatusBarColor then
        lvlProgressBar:SetStatusBarColor(0.10, 0.55, 0.78, 0.90)
    end
    SetBackdropSafe(lvlProgressBar, 0.08, 0.10, 0.14, 0.92)

    local lvlProgressText = lvlProgressBar.CreateFontString and lvlProgressBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if lvlProgressText then
        if lvlProgressText.SetPoint then lvlProgressText:SetPoint("CENTER", lvlProgressBar, "CENTER", 0, 0) end
        if lvlProgressText.SetWidth then lvlProgressText:SetWidth(344) end
        if lvlProgressText.SetWordWrap then pcall(lvlProgressText.SetWordWrap, lvlProgressText, false) end
        if lvlProgressText.SetText then lvlProgressText:SetText("Ready") end
    end

    local lvlStatusText = levelingPanel.CreateFontString and levelingPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if lvlStatusText then
        if lvlStatusText.SetPoint then lvlStatusText:SetPoint("TOPLEFT", levelingPanel, "TOPLEFT", 12, -144) end
        if lvlStatusText.SetWidth then lvlStatusText:SetWidth(352) end
        if lvlStatusText.SetJustifyH then lvlStatusText:SetJustifyH("LEFT") end
    end

    for i = 1, TOP_ROWS do
        local yOff = -162 - ((i - 1) * 54)
        levelingPlayButtons[i] = CreateLevelingPlayButton(levelingPanel, "PF_LevelingPlayButton" .. i, yOff)
    end

    local lvlFooter = levelingPanel.CreateFontString and levelingPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if lvlFooter then
        if lvlFooter.SetPoint then lvlFooter:SetPoint("BOTTOMLEFT", levelingPanel, "BOTTOMLEFT", 12, 12) end
        if lvlFooter.SetWidth then lvlFooter:SetWidth(352) end
        if lvlFooter.SetJustifyH then lvlFooter:SetJustifyH("LEFT") end
        if lvlFooter.SetText then
            lvlFooter:SetText("|cff88aaccTip:|r Recovery cycles Vendor -> AH -> DE -> None. Right-click or 'x' snoozes 24h.")
        end
    end

    -- ========================================================================
    -- TAB 3: REPUTATION & CURRENCY PANEL (Extensible Provider Registry)
    -- ========================================================================
    local reputationPanel = CreateFrame("Frame", "PF_SideReputationPanel", sideFrame)
    if reputationPanel.SetPoint then
        reputationPanel:SetPoint("TOPLEFT", sideFrame, "TOPLEFT", 0, -28)
        reputationPanel:SetPoint("BOTTOMRIGHT", sideFrame, "BOTTOMRIGHT", 0, 0)
    end

    local repProviderBtn = CreateFrame("Button", "PF_RepProviderBtn", reputationPanel, "UIPanelButtonTemplate")
    if repProviderBtn.SetSize then repProviderBtn:SetSize(248, 24) end
    if repProviderBtn.SetPoint then repProviderBtn:SetPoint("TOPLEFT", reputationPanel, "TOPLEFT", 12, -34) end
    repProviderBtn:SetScript("OnClick", CycleRepProvider)

    local repRefreshBtn = CreateFrame("Button", "PF_RepRefreshBtn", reputationPanel, "UIPanelButtonTemplate")
    if repRefreshBtn.SetSize then repRefreshBtn:SetSize(98, 24) end
    if repRefreshBtn.SetPoint then repRefreshBtn:SetPoint("LEFT", repProviderBtn, "RIGHT", 6, 0) end
    if repRefreshBtn.SetText then repRefreshBtn:SetText("Recalculate") end
    repRefreshBtn:SetScript("OnClick", function()
        PF.SideWindow.RunReputationSearch()
    end)

    local repInfoText = reputationPanel.CreateFontString and reputationPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if repInfoText then
        if repInfoText.SetPoint then repInfoText:SetPoint("TOPLEFT", reputationPanel, "TOPLEFT", 12, -64) end
        if repInfoText.SetWidth then repInfoText:SetWidth(352) end
        if repInfoText.SetJustifyH then repInfoText:SetJustifyH("LEFT") end
    end

    -- Custom Rep / Currency Goal Bar: Goal: [Amount] [Currency / Reputation] [Plan Goal]
    local repGoalLabel = reputationPanel.CreateFontString and reputationPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    if repGoalLabel then
        if repGoalLabel.SetPoint then repGoalLabel:SetPoint("TOPLEFT", reputationPanel, "TOPLEFT", 12, -88) end
        if repGoalLabel.SetText then repGoalLabel:SetText("Goal:") end
    end

    local repGoalAmountInput = CreateFrame("EditBox", "PF_RepGoalAmountInput", reputationPanel, "InputBoxTemplate")
    if repGoalAmountInput.SetSize then repGoalAmountInput:SetSize(64, 20) end
    if repGoalAmountInput.SetPoint then repGoalAmountInput:SetPoint("LEFT", repGoalLabel, "RIGHT", 8, 0) end
    if repGoalAmountInput.SetAutoFocus then repGoalAmountInput:SetAutoFocus(false) end

    local repGoalKindBtn = CreateFrame("Button", "PF_RepGoalKindBtn", reputationPanel)
    if repGoalKindBtn.SetSize then repGoalKindBtn:SetSize(112, 22) end
    if repGoalKindBtn.SetPoint then repGoalKindBtn:SetPoint("LEFT", repGoalAmountInput, "RIGHT", 6, 0) end
    SetBackdropSafe(repGoalKindBtn, 0.08, 0.28, 0.42, 0.95)
    local repGoalKindText = repGoalKindBtn.CreateFontString and repGoalKindBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if repGoalKindText then
        if repGoalKindText.SetPoint then repGoalKindText:SetPoint("CENTER", repGoalKindBtn, "CENTER", 0, 0) end
        repGoalKindBtn.labelText = repGoalKindText
    end

    local function ExecuteRepGoalPlan()
        Profitable_DB = Profitable_DB or {}
        Profitable_DB.settings = Profitable_DB.settings or {}
        local kind = (Profitable_DB.settings.repGoalKind or "REPUTATION"):upper()
        local raw = repGoalAmountInput.GetText and repGoalAmountInput:GetText() or ""
        local parsed = tonumber((raw:gsub("[^%d]", "")))
        local fallback = (kind == "CURRENCY")
            and (tonumber(Profitable_DB.settings.repCurrencyGoal) or 50)
            or (tonumber(Profitable_DB.settings.repReputationGoal) or 500)
        local amount = (parsed and parsed > 0) and math.floor(parsed) or fallback
        if kind == "CURRENCY" then
            Profitable_DB.settings.repCurrencyGoal = amount
        else
            Profitable_DB.settings.repReputationGoal = amount
        end
        if repGoalAmountInput.ClearFocus then pcall(repGoalAmountInput.ClearFocus, repGoalAmountInput) end

        local provId = Profitable_DB.settings.repSelectedProvider or "SUPPLY_FACTION"
        local plan = PF.ReputationEngine and PF.ReputationEngine.PlanGoal and PF.ReputationEngine.PlanGoal(provId, kind, amount)
        if plan and PF.DetailWindow and PF.DetailWindow.ShowPlay then
            PF.DetailWindow.ShowPlay(plan)
            return plan
        else
            print(string.format("|cffffcc00[Profitable]|r No priced %s plays available to build a +%d goal plan yet.", kind:lower(), amount))
            return nil
        end
    end

    repGoalAmountInput:SetScript("OnEnterPressed", function()
        ExecuteRepGoalPlan()
    end)

    repGoalKindBtn:SetScript("OnClick", function()
        Profitable_DB = Profitable_DB or {}
        Profitable_DB.settings = Profitable_DB.settings or {}
        local cur = (Profitable_DB.settings.repGoalKind or "REPUTATION"):upper()
        local nextKind = (cur == "CURRENCY") and "REPUTATION" or "CURRENCY"
        Profitable_DB.settings.repGoalKind = nextKind
        local nextVal = (nextKind == "CURRENCY")
            and (tonumber(Profitable_DB.settings.repCurrencyGoal) or 50)
            or (tonumber(Profitable_DB.settings.repReputationGoal) or 500)
        if repGoalAmountInput.SetText then
            repGoalAmountInput:SetText(tostring(nextVal))
        end
        PF.SideWindow.Refresh()
    end)
    repGoalKindBtn:SetScript("OnEnter", function(self)
        if not _G.GameTooltip then return end
        _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        _G.GameTooltip:AddLine("Goal Type Toggle (Currency / Reputation)", 1, 0.85, 0.2)
        _G.GameTooltip:AddLine("Click to switch between planning for Currency (e.g. Merchant's Favor) and Reputation.", 1, 1, 1, true)
        _G.GameTooltip:Show()
    end)
    repGoalKindBtn:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)

    local repPlanGoalBtn = CreateFrame("Button", "PF_RepPlanGoalBtn", reputationPanel, "UIPanelButtonTemplate")
    if repPlanGoalBtn.SetSize then repPlanGoalBtn:SetSize(116, 22) end
    if repPlanGoalBtn.SetPoint then repPlanGoalBtn:SetPoint("LEFT", repGoalKindBtn, "RIGHT", 6, 0) end
    if repPlanGoalBtn.SetText then repPlanGoalBtn:SetText("Plan Goal") end
    repPlanGoalBtn:SetScript("OnClick", ExecuteRepGoalPlan)
    repPlanGoalBtn:SetScript("OnEnter", function(self)
        if not _G.GameTooltip then return end
        _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        _G.GameTooltip:AddLine("Plan Custom Reputation / Currency Goal", 0, 1, 0.5)
        _G.GameTooltip:AddLine("Calculates the exact number of cheapest turn-ins, total gold, and combined shopping list to reach your typed goal.", 1, 1, 1, true)
        _G.GameTooltip:Show()
    end)
    repPlanGoalBtn:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)

    local repCurrencyHeader = reputationPanel.CreateFontString and reputationPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    if repCurrencyHeader then
        if repCurrencyHeader.SetPoint then repCurrencyHeader:SetPoint("TOPLEFT", reputationPanel, "TOPLEFT", 12, -114) end
        if repCurrencyHeader.SetText then repCurrencyHeader:SetText("|cff00ff88Top Waylaid Crates (Merchant's Favor / Cost):|r") end
    end

    for i = 1, REP_TOP_ROWS do
        local yOff = -132 - ((i - 1) * 66)
        repCurrencyButtons[i] = CreateRepPlayButton(reputationPanel, "PF_RepCurrencyButton" .. i, yOff, 0.08, 0.16, 0.14)
    end

    local repTurnInHeader = reputationPanel.CreateFontString and reputationPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    if repTurnInHeader then
        if repTurnInHeader.SetPoint then repTurnInHeader:SetPoint("TOPLEFT", reputationPanel, "TOPLEFT", 12, -274) end
        if repTurnInHeader.SetText then repTurnInHeader:SetText("|cff00ccffTop Craftsman's Writs (Reputation / Cost):|r") end
    end

    for i = 1, REP_TOP_ROWS do
        local yOff = -292 - ((i - 1) * 66)
        repTurnInButtons[i] = CreateRepPlayButton(reputationPanel, "PF_RepTurnInButton" .. i, yOff, 0.09, 0.13, 0.20)
    end

    local repFooter = reputationPanel.CreateFontString and reputationPanel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if repFooter then
        if repFooter.SetPoint then repFooter:SetPoint("BOTTOMLEFT", reputationPanel, "BOTTOMLEFT", 12, 12) end
        if repFooter.SetWidth then repFooter:SetWidth(352) end
        if repFooter.SetJustifyH then repFooter:SetJustifyH("LEFT") end
        if repFooter.SetText then
            repFooter:SetText("|cffaaaaaaConversion: Forged Delivery Receipt = 15 Favor -> 50 Rep (Friendly+).\nClick any play to open its AH/Vendor shopping list.|r")
        end
    end

    sideFrame.tabProfitBtn = tabProfitBtn
    sideFrame.tabLevelingBtn = tabLevelingBtn
    sideFrame.tabRepBtn = tabRepBtn
    sideFrame.profitPanel = profitPanel
    sideFrame.levelingPanel = levelingPanel
    sideFrame.reputationPanel = reputationPanel
    sideFrame.infoText = infoText
    sideFrame.findBtn = findBtn
    sideFrame.settingsBtn = settingsBtn
    sideFrame.statusBar = statusBar
    sideFrame.statusText = statusText
    sideFrame.subBanner = subBanner
    sideFrame.playButtons = playButtons
    sideFrame.hmHeader = hmHeader
    sideFrame.hmButtons = hmButtons
    sideFrame.filterTagButtons = filterTagButtons

    -- Leveling panel references
    sideFrame.lvlProfBtn = lvlProfBtn
    sideFrame.lvlRecoveryBtn = lvlRecoveryBtn
    sideFrame.lvlTargetPlus5Btn = lvlTargetPlus5Btn
    sideFrame.lvlTargetMilestoneBtn = lvlTargetMilestoneBtn
    sideFrame.lvlTargetInput = lvlTargetInput
    sideFrame.lvlProfitCheck = lvlProfitCheck
    sideFrame.lvlFindBtn = lvlFindBtn
    sideFrame.lvlRoadmapBtn = lvlRoadmapBtn
    sideFrame.lvlProgressBar = lvlProgressBar
    sideFrame.lvlProgressText = lvlProgressText
    sideFrame.lvlStatusText = lvlStatusText
    sideFrame.levelingPlayButtons = levelingPlayButtons

    -- Reputation panel references
    sideFrame.repProviderBtn = repProviderBtn
    sideFrame.repRefreshBtn = repRefreshBtn
    sideFrame.repInfoText = repInfoText
    sideFrame.repGoalAmountInput = repGoalAmountInput
    sideFrame.repGoalKindBtn = repGoalKindBtn
    sideFrame.repPlanGoalBtn = repPlanGoalBtn
    sideFrame.repCurrencyHeader = repCurrencyHeader
    sideFrame.repTurnInHeader = repTurnInHeader
    sideFrame.repCurrencyButtons = repCurrencyButtons
    sideFrame.repTurnInButtons = repTurnInButtons
    sideFrame.repFooter = repFooter

    PF.SideWindow.RefreshFilterControls()
    AnchorToAuctionHouse()
    PF.SideWindow.frame = sideFrame
    return sideFrame
end

local function PopulateRowButton(btn, opp, rankOrPrefix)
    btn._opportunity = opp
    btn._needsAHScan = false
    btn:Show()
    if btn.snoozeBtn then
        btn.snoozeBtn:Show()
    end
    local line1
    if type(rankOrPrefix) == "number" then
        line1 = PF.OpportunityEngine.FormatOpportunityLine(rankOrPrefix, opp)
    else
        line1 = PF.OpportunityEngine.FormatOpportunityLine(nil, opp, rankOrPrefix)
    end
    local verTag = opp.verified and "|cff00ff00[Verified]|r" or "|cffffcc00[Cached]|r"
    local altTag = (opp.isAltRecipe and opp.crafterName)
        and string.format(" |cff66ccff[Alt: %s]|r", opp.crafterName)
        or ""
    local spikeTag = opp.spikeInfo and " |cffff6600[Spike Cap]|r" or ""
    local skillTag = (opp.givesSkillUp and opp.skillUpDifficulty and PF.Formatter and PF.Formatter.GetDifficultyColor)
        and string.format(" %s[+Skill]|r", PF.Formatter.GetDifficultyColor(opp.skillUpDifficulty))
        or ""
    local recTag = (opp.recipe and opp.recipe.isTrainerRecommendation)
        and string.format(" |cff00ccff[%s]|r", opp.recipe.sourceHint or "Trainer")
        or ""
    local line2 = string.format(
        "   Qty: %dx  |  ROI: %d%%  |  %s%s%s%s%s  —  |cff88ccffClick to expand|r",
        opp.quantity or 1, opp.roiPercent or 0, verTag, altTag, spikeTag, skillTag, recTag
    )
    if btn.mainText then btn.mainText:SetText(line1) end
    if btn.subText then btn.subText:SetText(line2) end
end

function PF.SideWindow.UpdateProgress(currentIdx, totalCount, targetItem)
    if not sideFrame then return end
    if sideFrame.findBtn then
        sideFrame.findBtn:SetText("Accept Top 5 / Stop")
    end
    if sideFrame.statusBar and totalCount and totalCount > 0 then
        sideFrame.statusBar:SetMinMaxValues(0, totalCount)
        sideFrame.statusBar:SetValue(currentIdx)
    end
    if sideFrame.statusText then
        local name = (targetItem and targetItem.name) or "AH"
        local tag = targetItem and targetItem.strategyTag
        if tag and tag ~= "" then
            sideFrame.statusText:SetText(string.format("%d/%d [%s]: %s", currentIdx or 0, totalCount or 0, tag, name))
        else
            sideFrame.statusText:SetText(string.format("Verifying %d/%d: %s", currentIdx or 0, totalCount or 0, name))
        end
    end
end

function PF.SideWindow.RefreshRows()
    if not sideFrame then return end

    local effectiveBudget, isCapped = PF.GetEffectiveBudget()
    local recipeCount = (PF.RecipeScanner.GetKnownRecipeCount and PF.RecipeScanner.GetKnownRecipeCount())
        or #PF.RecipeScanner.GetKnownRecipes()
    local dataStatus, dataInfo = "FRESH", { itemCount = 0, pcfItems = 0, ageText = "0m" }
    if PF.GetAHDataStatus then
        dataStatus, dataInfo = PF.GetAHDataStatus()
    end
    local pcfItems = dataInfo.itemCount or 0

    if sideFrame.infoText then
        local feedAgeSec = PF.MarketFeed and PF.MarketFeed.GetFeedAgeSeconds and PF.MarketFeed.GetFeedAgeSeconds()
        local feedNote = ""
        if type(feedAgeSec) == "number" then
            local mins = math.floor(feedAgeSec / 60)
            local ageLabel = (mins >= 60) and string.format("%dh", math.floor(mins / 60)) or string.format("%dm", mins)
            feedNote = string.format("  |  |cff00ff88Feed: %s|r", ageLabel)
        end
        local itemsLabel
        if dataStatus == "NO_DATA" then
            itemsLabel = "|cffff55550 (No Scan)|r"
        elseif dataStatus == "STALE" then
            itemsLabel = string.format("|cffff9900%d (Stale: %s)|r", pcfItems, dataInfo.ageText or "24h+")
        elseif dataInfo.activeSource == "Auctionator" then
            itemsLabel = string.format("|cff00ccff%d (Atr)|r", pcfItems)
        else
            itemsLabel = string.format("|cff00ccff%d|r", pcfItems)
        end
        local budgetLabel = isCapped
            and string.format("|cff00ff88%s (Cap)|r", PF.Formatter.FormatMoneyShort(effectiveBudget))
            or string.format("|cffffd100%s|r", PF.Formatter.FormatMoney(effectiveBudget))
        local allKnownActive = Profitable_DB and Profitable_DB.settings and Profitable_DB.settings.includeAllCharRecipes == true
        local recipeFmt = allKnownActive and "|cff00ff88%d (All)|r" or "|cff00ff88%d|r"
        sideFrame.infoText:SetText(string.format(
            "Budget: %s  |  Recipes: " .. recipeFmt .. "  |  Items: %s%s",
            budgetLabel, recipeCount, itemsLabel, feedNote
        ))
    end

    -- When AH data is missing or very stale (>24h), do NOT display old/stale plays;
    -- instead direct the user to run an AH scan first.
    if dataStatus == "NO_DATA" or dataStatus == "STALE" then
        local ahOpen = PF.AHVerifier and PF.AHVerifier.IsAuctionHouseOpen and PF.AHVerifier.IsAuctionHouseOpen()
        local pcfScanning = IsPCFScannerRunning()
        local sourceMode = (PF.GetPriceSourceMode and PF.GetPriceSourceMode()) or "AUTO"

        if sideFrame.subBanner then
            if dataStatus == "NO_DATA" then
                sideFrame.subBanner:SetText("|cffffcc00Auction House Scan Required Before Calculating Plays:|r")
            else
                sideFrame.subBanner:SetText(string.format("|cffff9900Auction House Data Is Stale (%s old) — Rescan Required:|r", dataInfo.ageText or "24h+"))
            end
        end

        local btn1 = playButtons[1]
        if btn1 then
            btn1._opportunity = nil
            btn1._needsAHScan = true
            btn1:Show()
            if btn1.snoozeBtn then btn1.snoozeBtn:Hide() end
            if pcfScanning then
                if btn1.mainText then
                    btn1.mainText:SetText("|cff00ccffAuction House Scan in Progress...|r")
                end
                if btn1.subText then
                    btn1.subText:SetText("Wait for PCF Scan to reach 100%, then click 'Find Top 5 Plays'.")
                end
            elseif sourceMode == "AUCTIONATOR" then
                if btn1.mainText then
                    if dataStatus == "NO_DATA" then
                        btn1.mainText:SetText("|cffffcc00Auctionator Data Required: No Scan Found!|r")
                    else
                        btn1.mainText:SetText(string.format("|cffff9900Auctionator Data is Stale (%s old)|r", dataInfo.ageText or "24h+"))
                    end
                end
                if btn1.subText then
                    btn1.subText:SetText("Run an Auctionator Full Scan at the AH (or switch Price Source in Options).")
                end
            elseif dataStatus == "NO_DATA" then
                if btn1.mainText then
                    btn1.mainText:SetText("|cffffcc00Scan Required: No Auction House Data Found!|r")
                end
                if btn1.subText then
                    if ahOpen then
                        btn1.subText:SetText("Click here or 'Scan AH Now' above (or run an Auctionator Full Scan).")
                    else
                        btn1.subText:SetText("Open the Auction House at an Auctioneer and click 'Scan AH Now'.")
                    end
                end
            else
                if btn1.mainText then
                    btn1.mainText:SetText(string.format("|cffff9900AH Data is Stale (%s old) — Old Plays Hidden|r", dataInfo.ageText or "24h+"))
                end
                if btn1.subText then
                    if ahOpen then
                        btn1.subText:SetText("Click here or 'Scan AH Now' above (or run an Auctionator scan) to refresh.")
                    else
                        btn1.subText:SetText("Open the Auction House at an Auctioneer and run a fresh scan.")
                    end
                end
            end
        end

        for i = 2, TOP_ROWS do
            if playButtons[i] then
                playButtons[i]._opportunity = nil
                playButtons[i]._needsAHScan = false
                if playButtons[i].snoozeBtn then playButtons[i].snoozeBtn:Hide() end
                playButtons[i]:Hide()
            end
        end

        if sideFrame.hmHeader and sideFrame.hmHeader.Hide then
            sideFrame.hmHeader:Hide()
        end
        for i = 1, HM_ROWS do
            if hmButtons[i] then
                hmButtons[i]._opportunity = nil
                hmButtons[i]._needsAHScan = false
                if hmButtons[i].snoozeBtn then hmButtons[i].snoozeBtn:Hide() end
                hmButtons[i]:Hide()
            end
        end
        return
    end

    if sideFrame.subBanner then
        sideFrame.subBanner:SetText("Top 5 Plays (click to expand; right-click or 'x' to snooze 24h):")
    end

    local plays = (Profitable_DB and Profitable_DB.lastTopPlays) or {}
    local hms = (Profitable_DB and Profitable_DB.lastHonorableMentions) or {}

    for i = 1, TOP_ROWS do
        local btn = playButtons[i]
        local opp = plays[i]
        if opp then
            PopulateRowButton(btn, opp, i)
        else
            btn._opportunity = nil
            btn._needsAHScan = false
            if btn.snoozeBtn then btn.snoozeBtn:Hide() end
            if i == 1 and #plays == 0 then
                btn:Show()
                if btn.mainText then
                    btn.mainText:SetText("|cffaaaaaaNo profitable plays calculated yet.|r")
                end
                if btn.subText then
                    btn.subText:SetText("Click 'Find Top 5 Plays' above to calculate your best plays.")
                end
            else
                btn:Hide()
            end
        end
    end

    if sideFrame.hmHeader then
        if #hms > 0 then
            if sideFrame.hmHeader.Show then sideFrame.hmHeader:Show() end
        else
            if sideFrame.hmHeader.Hide then sideFrame.hmHeader:Hide() end
        end
    end

    for i = 1, HM_ROWS do
        local btn = hmButtons[i]
        local opp = hms[i]
        if opp then
            local prefix = (opp.hmCategory == "Top Craft") and "|cff00ccff[Craft]|r" or "|cffffd100[Vendor]|r"
            PopulateRowButton(btn, opp, prefix)
        else
            btn._opportunity = nil
            btn._needsAHScan = false
            if btn.snoozeBtn then btn.snoozeBtn:Hide() end
            btn:Hide()
        end
    end
end

function PF.SideWindow.GetTab()
    return activeSideTab
end

function PF.SideWindow.SetTab(tabName)
    local normalized = (type(tabName) == "string" and tabName:upper()) or "PROFIT"
    if normalized == "LEVEL" or normalized == "LEVELING" or normalized == "PROFESSIONS" or normalized == "PROF" then
        activeSideTab = "LEVELING"
    elseif normalized == "REP" or normalized == "REPUTATION" or normalized == "CURRENCY" or normalized == "SUPPLY" or normalized == "CRATES" or normalized == "WRITS" or normalized == "FACTION" then
        activeSideTab = "REPUTATION"
    else
        activeSideTab = "PROFIT"
    end

    if Profitable_DB and Profitable_DB.settings then
        Profitable_DB.settings.activeTab = activeSideTab
    end

    EnsureSideWindow()
    if activeSideTab == "LEVELING" then
        local active = PF.RecipeScanner and PF.RecipeScanner.GetActiveProfession and PF.RecipeScanner.GetActiveProfession()
        local scanStatus = active and PF.RecipeScanner.GetProfessionScanStatus and PF.RecipeScanner.GetProfessionScanStatus(active.skillLine) or "READY"
        local dataStatus = (PF.GetAHDataStatus and PF.GetAHDataStatus()) or "FRESH"
        if scanStatus == "READY" and dataStatus == "FRESH" and (not Profitable_DB.lastLevelingPlays or #Profitable_DB.lastLevelingPlays == 0) then
            PF.AHVerifier.RecalculateLevelingFromCache(active.skillLine)
        elseif scanStatus ~= "READY" and Profitable_DB and Profitable_DB.settings and Profitable_DB.settings.autoScanProfession ~= false then
            PF.RecipeScanner.SyncProfessionRecipes(active.skillLine, {
                allowOpenWindow = true,
                closeAfterScan = true,
                quiet = true,
                onComplete = function()
                    PF.SideWindow.OnProfessionWindowScanned()
                end,
            })
        end
    elseif activeSideTab == "REPUTATION" then
        local dataStatus = (PF.GetAHDataStatus and PF.GetAHDataStatus()) or "FRESH"
        if dataStatus == "FRESH" and PF.ReputationEngine and PF.ReputationEngine.FindTopPlaysForProvider then
            local provId = (Profitable_DB and Profitable_DB.settings and Profitable_DB.settings.repSelectedProvider) or "SUPPLY_FACTION"
            PF.ReputationEngine.FindTopPlaysForProvider(provId, { enforceBudget = true })
        end
    end

    PF.SideWindow.Refresh()
    return activeSideTab
end

function PF.SideWindow.TriggerProfessionScan()
    local active = PF.RecipeScanner and PF.RecipeScanner.GetActiveProfession and PF.RecipeScanner.GetActiveProfession()
    if not active then return false end
    local ok, state = PF.RecipeScanner.SyncProfessionRecipes(active.skillLine, {
        allowOpenWindow = true,
        userClickedScan = true,
        closeAfterScan = false,
        onComplete = function()
            PF.SideWindow.OnProfessionWindowScanned()
        end,
    })
    if state == "READY" then
        PF.SideWindow.OnProfessionWindowScanned()
    end
    return ok, state
end

function PF.SideWindow.OnProfessionWindowScanned()
    local active = PF.RecipeScanner and PF.RecipeScanner.GetActiveProfession and PF.RecipeScanner.GetActiveProfession()
    if not active then return end
    local dataStatus = (PF.GetAHDataStatus and PF.GetAHDataStatus()) or "FRESH"
    if dataStatus == "FRESH" and PF.AHVerifier and PF.AHVerifier.RecalculateLevelingFromCache then
        PF.AHVerifier.RecalculateLevelingFromCache(active.skillLine)
    end
    if sideFrame and (not sideFrame.IsShown or sideFrame:IsShown()) then
        PF.SideWindow.Refresh()
    end
end

function PF.SideWindow.UpdateLevelingProgress(currentIdx, totalCount, targetItem)
    if not sideFrame then return end
    if sideFrame.lvlFindBtn then
        sideFrame.lvlFindBtn:SetText("Stop / Accept")
    end
    if sideFrame.lvlProgressBar and totalCount and totalCount > 0 then
        sideFrame.lvlProgressBar:SetMinMaxValues(0, totalCount)
        sideFrame.lvlProgressBar:SetValue(currentIdx or 0)
        if sideFrame.lvlProgressBar.SetStatusBarColor then
            sideFrame.lvlProgressBar:SetStatusBarColor(0.12, 0.68, 0.90, 0.95)
        end
    end
    if sideFrame.lvlProgressText then
        local name = (targetItem and targetItem.name) or "reagents"
        sideFrame.lvlProgressText:SetText(string.format("Verifying AH %d/%d: %s", currentIdx or 0, totalCount or 0, name))
    end
end

function PF.SideWindow.RunLevelingSearch(forceLiveVerify)
    EnsureSideWindow()
    sideFrame:Show()
    activeSideTab = "LEVELING"
    if Profitable_DB and Profitable_DB.settings then
        Profitable_DB.settings.activeTab = "LEVELING"
    end

    if sideFrame.lvlProgressBar then
        sideFrame.lvlProgressBar:SetMinMaxValues(0, 1)
        sideFrame.lvlProgressBar:SetValue(0.25)
    end
    if sideFrame.lvlProgressText then
        sideFrame.lvlProgressText:SetText("Checking profession & AH prices...")
    end

    local active = PF.RecipeScanner.GetActiveProfession()
    local scanStatus = PF.RecipeScanner.GetProfessionScanStatus and PF.RecipeScanner.GetProfessionScanStatus(active.skillLine) or "READY"
    if scanStatus ~= "READY" then
        if Profitable_DB and Profitable_DB.settings and Profitable_DB.settings.autoScanProfession ~= false then
            if sideFrame.lvlProgressText then
                sideFrame.lvlProgressText:SetText(string.format("Scanning %s recipes...", active.name or "profession"))
            end
            local ok, state = PF.RecipeScanner.SyncProfessionRecipes(active.skillLine, {
                allowOpenWindow = true,
                closeAfterScan = true,
                quiet = true,
                onComplete = function()
                    PF.SideWindow.OnProfessionWindowScanned()
                end,
            })
            if state == "READY" then
                scanStatus = "READY"
            end
        end
    end

    if scanStatus ~= "READY" then
        if Profitable_DB then Profitable_DB.lastLevelingPlays = {} end
        PF.SideWindow.Refresh()
        return {}
    end

    local dataStatus = (PF.GetAHDataStatus and PF.GetAHDataStatus()) or "FRESH"
    if dataStatus == "NO_DATA" or (dataStatus == "STALE" and not forceLiveVerify) then
        if Profitable_DB then Profitable_DB.lastLevelingPlays = {} end
        PF.SideWindow.Refresh()
        return {}
    end

    if sideFrame.lvlFindBtn then sideFrame.lvlFindBtn:SetText("Stop / Accept") end
    if sideFrame.lvlProgressText then sideFrame.lvlProgressText:SetText("Calculating cheapest leveling plays...") end

    local plays = PF.AHVerifier.StartLevelingVerification(active.skillLine, {
        forceLiveVerify = (forceLiveVerify == true),
        onUpdate = function(idx, total, target)
            PF.SideWindow.UpdateLevelingProgress(idx, total, target)
        end,
        onFinish = function()
            PF.SideWindow.Refresh()
        end,
    })
    if not PF.AHVerifier.IsRunning() then
        PF.SideWindow.Refresh()
    end
    return plays
end

function PF.SideWindow.PlanRoadmap(customTarget)
    local active = PF.RecipeScanner.GetActiveProfession()
    local scanStatus = PF.RecipeScanner.GetProfessionScanStatus and PF.RecipeScanner.GetProfessionScanStatus(active.skillLine) or "READY"
    if scanStatus ~= "READY" then
        print(string.format("|cffffcc00[Profitable]|r Open %s first to scan live recipes before planning a Milestone Roadmap.", active.name or "Profession"))
        PF.SideWindow.TriggerProfessionScan()
        return nil
    end
    local goal = PF.GetTargetSkill(active.rank, active.maxRank, customTarget)
    local roadmap = PF.LevelingEngine.PlanMilestonePath(active.skillLine, active.rank, goal)
    if Profitable_DB then
        Profitable_DB.lastRoadmap = roadmap
    end
    if PF.DetailWindow and PF.DetailWindow.ShowRoadmap then
        PF.DetailWindow.ShowRoadmap(roadmap)
    end
    return roadmap
end

function PF.SideWindow.RunReputationSearch(providerIdOverride)
    EnsureSideWindow()
    sideFrame:Show()
    activeSideTab = "REPUTATION"
    if Profitable_DB and Profitable_DB.settings then
        Profitable_DB.settings.activeTab = "REPUTATION"
    end

    local provId = providerIdOverride
        or (Profitable_DB and Profitable_DB.settings and Profitable_DB.settings.repSelectedProvider)
        or "SUPPLY_FACTION"
    local result = PF.ReputationEngine.FindTopPlaysForProvider(provId, { enforceBudget = true })
    PF.SideWindow.Refresh()
    return result
end

local function RefreshLevelingRows()
    if not sideFrame then return end
    local settings = (Profitable_DB and Profitable_DB.settings) or {}
    local active = PF.RecipeScanner.GetActiveProfession()
    local targetSkill = PF.GetTargetSkill(active.rank, active.maxRank)

    if sideFrame.lvlProfBtn then
        sideFrame.lvlProfBtn:SetText(string.format("%s (%d/%d)", active.name or "Profession", active.rank or 1, active.maxRank or 75))
    end
    if sideFrame.lvlRecoveryBtn then
        local rMode = (settings.levelingRecoveryMode or "VENDOR"):upper()
        sideFrame.lvlRecoveryBtn:SetText(LEVELING_RECOVERY_LABELS[rMode] or "Recovery: Vendor")
    end

    local tMode = settings.levelingTargetMode or "MILESTONE"
    if sideFrame.lvlTargetPlus5Btn then
        local txt = (tMode == "PLUS5") and "|cff00ff88+5 pts|r" or "|cffaaaaaa+5 pts|r"
        if sideFrame.lvlTargetPlus5Btn.labelText then sideFrame.lvlTargetPlus5Btn.labelText:SetText(txt) end
        SetBtnBgColor(sideFrame.lvlTargetPlus5Btn, (tMode == "PLUS5") and 0.08 or 0.14, (tMode == "PLUS5") and 0.30 or 0.16, (tMode == "PLUS5") and 0.42 or 0.20, 0.95)
    end
    if sideFrame.lvlTargetMilestoneBtn then
        local nextM = PF.GetNextMilestone(active.rank, active.maxRank)
        local lbl = string.format("Next (%d)", nextM)
        local txt = (tMode == "MILESTONE") and ("|cff00ff88" .. lbl .. "|r") or ("|cffaaaaaa" .. lbl .. "|r")
        if sideFrame.lvlTargetMilestoneBtn.labelText then sideFrame.lvlTargetMilestoneBtn.labelText:SetText(txt) end
        SetBtnBgColor(sideFrame.lvlTargetMilestoneBtn, (tMode == "MILESTONE") and 0.08 or 0.14, (tMode == "MILESTONE") and 0.30 or 0.16, (tMode == "MILESTONE") and 0.42 or 0.20, 0.95)
    end
    if sideFrame.lvlTargetInput and not (sideFrame.lvlTargetInput.HasFocus and sideFrame.lvlTargetInput:HasFocus()) then
        sideFrame.lvlTargetInput:SetText(tostring(targetSkill))
    end
    if sideFrame.lvlProfitCheck and sideFrame.lvlProfitCheck.SetChecked then
        sideFrame.lvlProfitCheck:SetChecked(settings.levelingProfitableOnly == true)
    end

    local scanStatus, scanInfo = PF.RecipeScanner.GetProfessionScanStatus(active.skillLine)
    local dataStatus, dataInfo = (PF.GetAHDataStatus and PF.GetAHDataStatus()) or "FRESH", {}

    if sideFrame.lvlFindBtn then
        if PF.AHVerifier.IsRunning() then
            sideFrame.lvlFindBtn:SetText("Stop / Accept")
        elseif scanStatus ~= "READY" then
            sideFrame.lvlFindBtn:SetText("Open " .. (active.name or "Prof") .. " to Scan")
        elseif dataStatus == "NO_DATA" or dataStatus == "STALE" then
            sideFrame.lvlFindBtn:SetText("Scan AH Now")
        else
            sideFrame.lvlFindBtn:SetText("Find Leveling Plays")
        end
    end

    if not PF.AHVerifier.IsRunning() and sideFrame.lvlProgressBar and sideFrame.lvlProgressText then
        sideFrame.lvlProgressBar:SetMinMaxValues(0, 1)
        if scanStatus ~= "READY" then
            sideFrame.lvlProgressBar:SetValue(0)
            if sideFrame.lvlProgressBar.SetStatusBarColor then sideFrame.lvlProgressBar:SetStatusBarColor(0.75, 0.55, 0.12, 0.90) end
            sideFrame.lvlProgressText:SetText("Open " .. (active.name or "Profession") .. " to Scan Recipes")
        elseif dataStatus == "NO_DATA" then
            sideFrame.lvlProgressBar:SetValue(0)
            if sideFrame.lvlProgressBar.SetStatusBarColor then sideFrame.lvlProgressBar:SetStatusBarColor(0.75, 0.25, 0.20, 0.90) end
            sideFrame.lvlProgressText:SetText("AH Scan Needed")
        elseif dataStatus == "STALE" then
            sideFrame.lvlProgressBar:SetValue(0)
            if sideFrame.lvlProgressBar.SetStatusBarColor then sideFrame.lvlProgressBar:SetStatusBarColor(0.80, 0.50, 0.12, 0.90) end
            sideFrame.lvlProgressText:SetText("AH Data Stale (" .. (dataInfo.ageText or "24h+") .. ")")
        else
            local playList = (Profitable_DB and Profitable_DB.lastLevelingPlays) or {}
            local anyVerified = playList[1] and playList[1].verified == true
            sideFrame.lvlProgressBar:SetValue(#playList > 0 and 1 or 0)
            if sideFrame.lvlProgressBar.SetStatusBarColor then
                sideFrame.lvlProgressBar:SetStatusBarColor(0.10, 0.58, 0.72, 0.90)
            end
            if #playList > 0 then
                sideFrame.lvlProgressText:SetText(string.format(
                    "Top %d Ready (%s — %s)",
                    #playList,
                    anyVerified and "Live AH Verified" or (dataInfo.activeSource or "Cached Scan"),
                    active.name or "Profession"
                ))
            else
                sideFrame.lvlProgressText:SetText("Ready — Click 'Find Leveling Plays'")
            end
        end
    end

    if scanStatus ~= "READY" then
        if sideFrame.lvlStatusText then
            local msg = (scanStatus == "NEEDS_RESCAN")
                and string.format("|cffffcc00%s changed (%s -> %d) — open window to refresh recipes:|r", active.name, tostring(scanInfo.scannedRank or "?"), active.rank or 1)
                or string.format("|cffffcc00Open %s once so Profitable can scan live recipes:|r", active.name or "Profession")
            sideFrame.lvlStatusText:SetText(msg)
        end
        local b1 = levelingPlayButtons[1]
        if b1 then
            b1._levelingPlay = nil
            b1._needsAHScan = false
            b1._needsProfScan = true
            b1:Show()
            if b1.snoozeBtn then b1.snoozeBtn:Hide() end
            if b1.mainText then b1.mainText:SetText(string.format("|cffffcc00Open %s to Calculate Plays|r", active.name or "Profession")) end
            if b1.subText then b1.subText:SetText("Click here to open your crafting window & scan live orange/yellow/green recipes.") end
        end
        for i = 2, TOP_ROWS do
            if levelingPlayButtons[i] then levelingPlayButtons[i]:Hide() end
        end
        return
    end

    if dataStatus == "NO_DATA" or dataStatus == "STALE" then
        if sideFrame.lvlStatusText then
            sideFrame.lvlStatusText:SetText("|cffffcc00Auction House scan required before calculating leveling plays:|r")
        end
        local b1 = levelingPlayButtons[1]
        if b1 then
            b1._levelingPlay = nil
            b1._needsAHScan = true
            b1._needsProfScan = false
            b1:Show()
            if b1.snoozeBtn then b1.snoozeBtn:Hide() end
            if b1.mainText then b1.mainText:SetText("|cffffcc00Scan AH Required (" .. (dataInfo.ageText or "No Data") .. ")|r") end
            if b1.subText then b1.subText:SetText("Open the Auction House and click 'Scan AH Now' to fetch live prices.") end
        end
        for i = 2, TOP_ROWS do
            if levelingPlayButtons[i] then levelingPlayButtons[i]:Hide() end
        end
        return
    end

    local plays = (Profitable_DB and Profitable_DB.lastLevelingPlays) or {}
    local profOnlyNote = (settings.levelingProfitableOnly == true) and " |cff00ff88[Profitable Only]|r" or ""
    if sideFrame.lvlStatusText then
        sideFrame.lvlStatusText:SetText(string.format(
            "Goal: |cff00ccff%d -> %d|r  |  Top %d plays%s:",
            active.rank or 1, targetSkill, #plays, profOnlyNote
        ))
    end

    for i = 1, TOP_ROWS do
        local btn = levelingPlayButtons[i]
        local play = plays[i]
        if play then
            btn._levelingPlay = play
            btn._needsAHScan = false
            btn._needsProfScan = false
            btn:Show()
            if btn.snoozeBtn then btn.snoozeBtn:Show() end
            local badge = PF.Formatter.FormatDifficultyBadge(play.startDifficulty, play.endDifficulty)
            local profitTag = (play.netCost and play.netCost < 0) and " |cff00ff00[Profit!]|r" or ""
            local trTag = play.needsTrainer and " |cffffcc00[Trainer]|r" or ""
            if btn.mainText then
                btn.mainText:SetText(string.format("#%d %s%s%s %s", i, play.outputLink or play.recipeName or "Recipe", trTag, profitTag, badge))
            end
            local cpspStr = (play.cpspRounded and play.cpspRounded < 0)
                and string.format("|cff00ff00+%s/pt|r", PF.Formatter.FormatMoneyColored(math.abs(play.cpspRounded), true))
                or string.format("%s/pt", PF.Formatter.FormatMoneyColored(play.cpspRounded or 0, true))
            if btn.subText then
                btn.subText:SetText(string.format(
                    "   Craft %dx (%d->%d)  |  %s  |  Net: %s",
                    play.expectedCrafts or 0,
                    play.startSkill or 0,
                    play.targetSkill or 0,
                    cpspStr,
                    PF.Formatter.FormatNetCost(play.netCost, true)
                ))
            end
        else
            btn._levelingPlay = nil
            btn._needsAHScan = false
            btn._needsProfScan = false
            if btn.snoozeBtn then btn.snoozeBtn:Hide() end
            if i == 1 and #plays == 0 then
                btn:Show()
                if btn.mainText then
                    if settings.levelingProfitableOnly then
                        btn.mainText:SetText("|cffffcc00No profitable skill-up plays found for current settings.|r")
                    else
                        btn.mainText:SetText("|cffaaaaaaNo leveling plays calculated yet.|r")
                    end
                end
                if btn.subText then
                    if settings.levelingProfitableOnly then
                        btn.subText:SetText("Try switching Recovery to AH or DE, or uncheck 'Profitable Only'.")
                    else
                        btn.subText:SetText("Click 'Find Leveling Plays' above to optimize your profession path.")
                    end
                end
            else
                btn:Hide()
            end
        end
    end
end

local function RefreshReputationRows()
    if not sideFrame then return end
    local settings = (Profitable_DB and Profitable_DB.settings) or {}
    local provId = settings.repSelectedProvider or "SUPPLY_FACTION"
    local result = Profitable_DB and Profitable_DB.lastReputationPlays
    local dataStatus = (PF.GetAHDataStatus and PF.GetAHDataStatus()) or "FRESH"

    if not result and dataStatus == "FRESH" and PF.ReputationEngine and PF.ReputationEngine.FindTopPlaysForProvider then
        result = PF.ReputationEngine.FindTopPlaysForProvider(provId, { enforceBudget = true })
    end

    local providerName = (result and result.providerName)
        or (PF.ReputationDatabase and PF.ReputationDatabase.GetPlayerFactionInfo().name)
        or "Reputation & Currency"
    if sideFrame.repProviderBtn then
        sideFrame.repProviderBtn:SetText(providerName)
    end

    if sideFrame.repInfoText then
        local npc = result and result.faction and result.faction.npc
        local loc = result and result.faction and result.faction.location
        local standingNote = ""
        if result and result.standing then
            standingNote = string.format("  |  |cff00ff88%d/%d|r", result.standing.currentInStanding or 0, result.standing.maxInStanding or 3000)
        end
        if npc and npc ~= "" then
            sideFrame.repInfoText:SetText(string.format("|cffffd100Turn-in:|r %s — %s%s", npc, loc or "", standingNote))
        else
            sideFrame.repInfoText:SetText("|cffaaaaaaSelect a faction or currency hub above to compare turn-in costs.|r")
        end
    end

    local goalKind = (settings.repGoalKind or "REPUTATION"):upper()
    local isCurrGoal = (goalKind == "CURRENCY")
    local goalAmt = isCurrGoal
        and (tonumber(settings.repCurrencyGoal) or 50)
        or (tonumber(settings.repReputationGoal) or 500)
    if sideFrame.repGoalAmountInput and not (sideFrame.repGoalAmountInput.HasFocus and sideFrame.repGoalAmountInput:HasFocus()) then
        sideFrame.repGoalAmountInput:SetText(tostring(goalAmt))
    end
    if sideFrame.repGoalKindBtn then
        local currShort = (result and result.provider and result.provider.currencyName == "Merchant's Favor") and "Favor" or "Currency"
        local kindTxt = isCurrGoal
            and string.format("|cff00ff88%s|r", currShort)
            or "|cff00ccffReputation|r"
        if sideFrame.repGoalKindBtn.SetText then sideFrame.repGoalKindBtn:SetText(kindTxt) end
        if sideFrame.repGoalKindBtn.labelText then sideFrame.repGoalKindBtn.labelText:SetText(kindTxt) end
        SetBtnBgColor(sideFrame.repGoalKindBtn, isCurrGoal and 0.08 or 0.08, isCurrGoal and 0.34 or 0.26, isCurrGoal and 0.22 or 0.42, 0.95)
    end
    if sideFrame.repPlanGoalBtn then
        sideFrame.repPlanGoalBtn:SetText(isCurrGoal and "Plan Currency" or "Plan Rep Goal")
    end

    if sideFrame.repCurrencyHeader then
        sideFrame.repCurrencyHeader:SetText("|cff00ff88" .. ((result and result.currencySectionTitle) or "Top Currency Plays") .. ":|r")
    end
    if sideFrame.repTurnInHeader then
        sideFrame.repTurnInHeader:SetText("|cff00ccff" .. ((result and result.repSectionTitle) or "Top Reputation Plays") .. ":|r")
    end

    local currencyPlays = (result and (result.currencyPlays or result.crates)) or {}
    local repPlays = (result and (result.repPlays or result.writs)) or {}
    local fmt = PF.Formatter.FormatMoneyColored or PF.Formatter.FormatMoney

    for i = 1, REP_TOP_ROWS do
        local btn = repCurrencyButtons[i]
        local play = currencyPlays[i]
        if play then
            btn._repPlay = play
            btn._needsAHScan = false
            btn:Show()
            local rewardLabel = play.currencyName or "Favor"
            local readyTag = (PF.ReputationEngine and PF.ReputationEngine.IsPlayReadyInBags and PF.ReputationEngine.IsPlayReadyInBags(play))
                and " |cff00ff00[Ready]|r"
                or ""
            if btn.mainText then
                btn.mainText:SetText(string.format("#%d %s  |cff00ff88+%d %s|r%s", i, play.crateName or play.playTitle or "Crate", play.favorReward or play.rewardAmount or 0, rewardLabel, readyTag))
            end
            if btn.subText then
                if play.bestFill then
                    btn.subText:SetText(string.format(
                        "   Fill: %dx %s (%s)  |  Crate: %s",
                        play.bestFill.quantity or 1,
                        play.bestFill.name or "?",
                        fmt(play.fillCost, true),
                        fmt(play.crateCost, true)
                    ))
                else
                    btn.subText:SetText("   " .. (play.subtitle or "Standard Turn-In"))
                end
            end
            if btn.subText2 then
                btn.subText2:SetText(string.format(
                    "   |cff00ff88%s/ea|r (%.1f/g)  |  Total: %s  —  |cff88ccffClick for list|r",
                    fmt(play.costPerFavorRounded or play.costPerUnitRounded or play.costPerUnit, true),
                    play.favorPerGold or play.rewardPerGold or 0,
                    fmt(play.totalCost, true)
                ))
            end
        else
            btn._repPlay = nil
            btn._needsAHScan = (dataStatus ~= "FRESH")
            if i == 1 then
                btn:Show()
                if btn.mainText then
                    btn.mainText:SetText(dataStatus ~= "FRESH" and "|cffffcc00AH Scan Needed for Crate Prices|r" or "|cffaaaaaaNo priced currency plays in current AH scan.|r")
                end
                if btn.subText then btn.subText:SetText("Run a PCF or Auctionator scan at the AH, then click Recalculate.") end
                if btn.subText2 then btn.subText2:SetText("") end
            else
                btn:Hide()
            end
        end
    end

    for i = 1, REP_TOP_ROWS do
        local btn = repTurnInButtons[i]
        local play = repPlays[i]
        if play then
            btn._repPlay = play
            btn._needsAHScan = false
            btn:Show()
            local skillTag = play.givesSkillUp and " |cff00ff00[+Skill]|r" or ""
            local readyTag = (PF.ReputationEngine and PF.ReputationEngine.IsPlayReadyInBags and PF.ReputationEngine.IsPlayReadyInBags(play))
                and " |cff00ff00[Ready]|r"
                or ""
            if btn.mainText then
                btn.mainText:SetText(string.format("#%d %s  |cff00ccff+%d Rep|r%s%s", i, play.writName or play.playTitle or "Writ", play.repReward or play.rewardAmount or 0, skillTag, readyTag))
            end
            if btn.subText then
                if play.targetItemName then
                    local method = (play.acquireMethod == "CRAFT") and "|cff00ff88Craft|r" or "|cffffcc00Buy|r"
                    btn.subText:SetText(string.format(
                        "   %s %dx %s (%s)  |  Writ: %s",
                        method, play.quantity or 1, play.targetItemName,
                        fmt(play.itemCost, true), fmt(play.writCost, true)
                    ))
                else
                    btn.subText:SetText("   " .. (play.subtitle or "Reputation Turn-In"))
                end
            end
            if btn.subText2 then
                btn.subText2:SetText(string.format(
                    "   |cff00ccff%s/Rep|r (%.1f Rep/g)  |  Total: %s  —  |cff88ccffClick for list|r",
                    fmt(play.costPerRepRounded or play.costPerUnitRounded or play.costPerUnit, true),
                    play.repPerGold or play.rewardPerGold or 0,
                    fmt(play.totalCost, true)
                ))
            end
        else
            btn._repPlay = nil
            btn._needsAHScan = (dataStatus ~= "FRESH")
            if i == 1 then
                btn:Show()
                if btn.mainText then
                    btn.mainText:SetText(dataStatus ~= "FRESH" and "|cffffcc00AH Scan Needed for Writ Prices|r" or "|cffaaaaaaNo priced reputation plays in current AH scan.|r")
                end
                if btn.subText then btn.subText:SetText("Run a PCF or Auctionator scan at the AH, then click Recalculate.") end
                if btn.subText2 then btn.subText2:SetText("") end
            else
                btn:Hide()
            end
        end
    end
end

local function RefreshTabsAndPanels()
    if not sideFrame then return end
    local isProfit = (activeSideTab == "PROFIT")
    local isLeveling = (activeSideTab == "LEVELING")
    local isRep = (activeSideTab == "REPUTATION")

    if sideFrame.tabProfitBtn then
        local txt = isProfit and "|cff00ff88Profit Plays|r" or "|cffaaaaaaProfit Plays|r"
        if sideFrame.tabProfitBtn.SetText then sideFrame.tabProfitBtn:SetText(txt) end
        if sideFrame.tabProfitBtn.labelText then sideFrame.tabProfitBtn.labelText:SetText(txt) end
        SetBtnBgColor(sideFrame.tabProfitBtn, isProfit and 0.08 or 0.14, isProfit and 0.34 or 0.16, isProfit and 0.22 or 0.20, 0.95)
    end
    if sideFrame.tabLevelingBtn then
        local txt = isLeveling and "|cff00ccffLeveling|r" or "|cffaaaaaaLeveling|r"
        if sideFrame.tabLevelingBtn.SetText then sideFrame.tabLevelingBtn:SetText(txt) end
        if sideFrame.tabLevelingBtn.labelText then sideFrame.tabLevelingBtn.labelText:SetText(txt) end
        SetBtnBgColor(sideFrame.tabLevelingBtn, isLeveling and 0.08 or 0.14, isLeveling and 0.28 or 0.16, isLeveling and 0.42 or 0.20, 0.95)
    end
    if sideFrame.tabRepBtn then
        local txt = isRep and "|cffffd100Rep / Currency|r" or "|cffaaaaaaRep / Currency|r"
        if sideFrame.tabRepBtn.SetText then sideFrame.tabRepBtn:SetText(txt) end
        if sideFrame.tabRepBtn.labelText then sideFrame.tabRepBtn.labelText:SetText(txt) end
        SetBtnBgColor(sideFrame.tabRepBtn, isRep and 0.34 or 0.14, isRep and 0.24 or 0.16, isRep and 0.08 or 0.20, 0.95)
    end

    if sideFrame.profitPanel then
        if isProfit then sideFrame.profitPanel:Show() else sideFrame.profitPanel:Hide() end
    end
    if sideFrame.levelingPanel then
        if isLeveling then sideFrame.levelingPanel:Show() else sideFrame.levelingPanel:Hide() end
    end
    if sideFrame.reputationPanel then
        if isRep then sideFrame.reputationPanel:Show() else sideFrame.reputationPanel:Hide() end
    end

    if isLeveling then
        RefreshLevelingRows()
    elseif isRep then
        RefreshReputationRows()
    end
end

function PF.SideWindow.RefreshIfShown()
    if sideFrame and (not sideFrame.IsShown or sideFrame:IsShown()) then
        PF.SideWindow.Refresh()
    end
end

function PF.SideWindow.Refresh()
    local frame = EnsureSideWindow()
    HookPCFScanButtonIfAvailable()
    PF.SideWindow.RefreshFilterControls()

    if PF.AHVerifier.IsRunning() then
        if frame.findBtn then frame.findBtn:SetText("Accept Top 5 / Stop") end
    else
        local dataStatus, dataInfo = "FRESH", { ageText = "0m" }
        if PF.GetAHDataStatus then
            dataStatus, dataInfo = PF.GetAHDataStatus()
        end
        local ahOpen = PF.AHVerifier and PF.AHVerifier.IsAuctionHouseOpen and PF.AHVerifier.IsAuctionHouseOpen()
        local pcfScanning = IsPCFScannerRunning()

        if pcfScanning then
            if frame.findBtn then frame.findBtn:SetText("Scanning AH...") end
            if frame.statusBar then
                frame.statusBar:SetMinMaxValues(0, 1)
                frame.statusBar:SetValue(0)
            end
            if frame.statusText then
                frame.statusText:SetText("PCF Scan Running")
            end
        elseif dataStatus == "NO_DATA" then
            if frame.findBtn then
                frame.findBtn:SetText(ahOpen and "Scan AH Now" or "AH Scan Needed")
            end
            if frame.statusBar then
                frame.statusBar:SetMinMaxValues(0, 1)
                frame.statusBar:SetValue(0)
            end
            if frame.statusText then
                frame.statusText:SetText("No AH Data")
            end
        elseif dataStatus == "STALE" then
            if frame.findBtn then
                frame.findBtn:SetText(ahOpen and "Scan AH Now" or "AH Data Stale")
            end
            if frame.statusBar then
                frame.statusBar:SetMinMaxValues(0, 1)
                frame.statusBar:SetValue(0)
            end
            if frame.statusText then
                frame.statusText:SetText("Stale (" .. (dataInfo.ageText or "24h+") .. ")")
            end
        else
            if frame.findBtn then frame.findBtn:SetText("Find Top 5 Plays") end
            if frame.statusBar then
                frame.statusBar:SetMinMaxValues(0, 1)
                frame.statusBar:SetValue(1)
            end
            if frame.statusText then
                local count = (Profitable_DB and Profitable_DB.lastTopPlays and #Profitable_DB.lastTopPlays) or 0
                frame.statusText:SetText(string.format("Top %d Ready", count))
            end
        end
    end
    PF.SideWindow.RefreshRows()
    RefreshTabsAndPanels()
    if onboardingFrame and (not onboardingFrame.IsShown or onboardingFrame:IsShown()) then
        PF.SideWindow.RefreshOnboardingPopup()
    end
end

function PF.SideWindow.RunSearch(forceLiveVerify)
    EnsureSideWindow()
    sideFrame:Show()

    local dataStatus, dataInfo = "FRESH", { ageText = "0m" }
    if PF.GetAHDataStatus then
        dataStatus, dataInfo = PF.GetAHDataStatus()
    end

    if dataStatus == "NO_DATA" then
        if Profitable_DB then
            Profitable_DB.lastTopPlays = {}
            Profitable_DB.lastHonorableMentions = {}
        end
        PF.SideWindow.Refresh()
        PF.SideWindow.ShowOnboardingPopup(false)
        print("|cffffcc00[Profitable]|r Cannot calculate plays yet: No Auction House price data found! Visit an Auctioneer, open the AH, and click 'Scan AH Now' (or 'PCF Scan') first.")
        return {}
    elseif dataStatus == "STALE" and not forceLiveVerify then
        if Profitable_DB then
            Profitable_DB.lastTopPlays = {}
            Profitable_DB.lastHonorableMentions = {}
        end
        PF.SideWindow.Refresh()
        print(string.format("|cffff9900[Profitable]|r Auction House data is stale (%s old). Open the Auction House and click 'Scan AH Now' (or 'PCF Scan') to refresh prices first.", dataInfo.ageText or "24h+"))
        return {}
    end

    if sideFrame.findBtn then sideFrame.findBtn:SetText("Accept Top 5 / Stop") end
    if sideFrame.statusText then sideFrame.statusText:SetText("Calculating plays...") end

    local plays = PF.AHVerifier.StartDiscoveryAndVerification({
        forceLiveVerify = (forceLiveVerify == true),
        onUpdate = function(idx, total, target)
            PF.SideWindow.UpdateProgress(idx, total, target)
        end,
        onFinish = function()
            PF.SideWindow.Refresh()
        end,
    })
    PF.SideWindow.Refresh()
    return plays
end

function PF.SideWindow.Toggle()
    local frame = EnsureSideWindow()
    if frame.IsShown and frame:IsShown() then
        frame:Hide()
    else
        AnchorToAuctionHouse()
        frame:Show()
        if frame.Raise then frame:Raise() end
        PF.SideWindow.Refresh()
        local dataStatus, dataInfo = "FRESH", nil
        if PF.GetAHDataStatus then
            dataStatus, dataInfo = PF.GetAHDataStatus()
        end
        if dataStatus == "NO_DATA" then
            print("|cffffcc00[Profitable]|r No Auction House price data found yet. Visit an Auctioneer, open the AH, and click 'Scan AH Now' (or 'PCF Scan') to get started.")
        elseif dataStatus == "STALE" then
            print(string.format("|cffff9900[Profitable]|r Your Auction House scan data is stale (%s old). Visit the Auction House and click 'Scan AH Now' for fresh plays.", (dataInfo and dataInfo.ageText) or "24h+"))
        end
    end
end

local function GetActiveAuctionHouseFrame()
    if _G.AuctionHouseFrame and (not _G.AuctionHouseFrame.IsShown or _G.AuctionHouseFrame:IsShown()) then
        return _G.AuctionHouseFrame
    end
    if _G.AuctionFrame and (not _G.AuctionFrame.IsShown or _G.AuctionFrame:IsShown()) then
        return _G.AuctionFrame
    end
    return _G.AuctionHouseFrame or _G.AuctionFrame
end

function PF.SideWindow.UpdateAHToggleButtonAnchor()
    if not ahToggleButton or not ahToggleButton.SetPoint then return end
    local parent = (ahToggleButton.GetParent and ahToggleButton:GetParent()) or GetActiveAuctionHouseFrame()
    if not parent then return end

    local pcfBtn = _G.PCF_AuctionScanButton or (_G.PCF and _G.PCF.Scanner and _G.PCF.Scanner.scanButton)
    local pcfVisibleOnSameParent = pcfBtn
        and (not pcfBtn.GetParent or pcfBtn:GetParent() == parent)
        and (not pcfBtn.IsShown or pcfBtn:IsShown())

    if ahToggleButton.ClearAllPoints then
        ahToggleButton:ClearAllPoints()
    end
    if pcfVisibleOnSameParent then
        ahToggleButton:SetPoint("RIGHT", pcfBtn, "LEFT", -4, 0)
    else
        local isLegacyFrame = (_G.AuctionFrame ~= nil and parent == _G.AuctionFrame)
        local offsetX = isLegacyFrame and -34 or -30
        local offsetY = isLegacyFrame and -13 or -3
        ahToggleButton:SetPoint("TOPRIGHT", parent, "TOPRIGHT", offsetX, offsetY)
    end
end

function PF.SideWindow.EnsureAHToggleButton()
    local parent = GetActiveAuctionHouseFrame()
    if not parent then return nil end

    if ahToggleButton then
        if ahToggleButton.GetParent and ahToggleButton:GetParent() ~= parent and ahToggleButton.SetParent then
            ahToggleButton:SetParent(parent)
        end
        PF.SideWindow.UpdateAHToggleButtonAnchor()
        ahToggleButton:Show()
        return ahToggleButton
    end

    ahToggleButton = CreateFrame("Button", "PF_AuctionToggleButton", parent, "UIPanelButtonTemplate")
    if ahToggleButton.SetSize then ahToggleButton:SetSize(78, 20) end
    if ahToggleButton.SetFrameStrata then ahToggleButton:SetFrameStrata("HIGH") end
    if ahToggleButton.SetText then ahToggleButton:SetText("Profitable") end
    if ahToggleButton.RegisterForClicks then
        pcall(ahToggleButton.RegisterForClicks, ahToggleButton, "LeftButtonUp", "RightButtonUp")
    end

    ahToggleButton:SetScript("OnClick", function(_, mouseButton)
        if mouseButton == "RightButton" then
            PF.SideWindow.ToggleSettingsWindow()
        else
            PF.SideWindow.Toggle()
        end
    end)
    ahToggleButton:SetScript("OnEnter", function(self)
        if not _G.GameTooltip then return end
        _G.GameTooltip:SetOwner(self, "ANCHOR_BOTTOMRIGHT")
        _G.GameTooltip:AddLine("|cff00ff88Profitable (PF)|r", 1, 1, 1)
        _G.GameTooltip:AddLine("|cff00ff88Left-Click:|r Show / Hide the Top 5 Plays side window.", 1, 1, 1, true)
        _G.GameTooltip:AddLine("|cff88ccffRight-Click:|r Open Filter, Price Source & Snooze Options.", 0.8, 0.9, 1, true)
        _G.GameTooltip:Show()
    end)
    ahToggleButton:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)

    PF.SideWindow.UpdateAHToggleButtonAnchor()
    ahToggleButton:Show()
    PF.SideWindow.ahToggleButton = ahToggleButton
    return ahToggleButton
end

local function PopulateMinimapTooltip(tooltip)
    if not tooltip or not tooltip.AddLine then return end
    tooltip:AddLine("|cff00ff88Profitable (PF)|r", 1, 1, 1)
    local status, info = "NO_DATA", {}
    if PF.GetAHDataStatus then
        status, info = PF.GetAHDataStatus()
    end
    if status == "FRESH" then
        tooltip:AddLine(string.format("Data: |cff00ff88%d items (%s, %s old)|r", info.itemCount or 0, info.activeSource or "PCF", info.ageText or "0m"), 0.85, 0.85, 0.85)
    elseif status == "STALE" then
        tooltip:AddLine(string.format("Data: |cffff9900Stale (%s old)|r", info.ageText or "24h+"), 1, 0.65, 0.2)
    else
        tooltip:AddLine("Data: |cffff5555No AH scan data yet|r", 1, 0.4, 0.4)
    end
    local snoozedCount = PF.GetActiveSnoozedPlays and #PF.GetActiveSnoozedPlays() or 0
    if snoozedCount > 0 then
        tooltip:AddLine(string.format("Snoozed Plays: |cffffd100%d|r", snoozedCount), 0.85, 0.85, 0.85)
    end
    tooltip:AddLine(" ")
    tooltip:AddLine("|cff00ff88Left-Click:|r Toggle Profitable Window", 0.9, 0.9, 0.9)
    tooltip:AddLine("|cff88ccffRight-Click:|r Open Options", 0.9, 0.9, 0.9)
    tooltip:AddLine("|cffffd100Shift-Left-Click:|r Find Top 5 Plays", 0.9, 0.9, 0.9)
    tooltip:AddLine("|cffaaaaaaDrag:|r Move around Minimap", 0.7, 0.7, 0.7)
end

local function OnMinimapButtonClick(_, mouseButton)
    if mouseButton == "RightButton" then
        PF.SideWindow.ToggleSettingsWindow()
    elseif _G.IsShiftKeyDown and _G.IsShiftKeyDown() then
        PF.SideWindow.RunSearch()
    else
        PF.SideWindow.Toggle()
    end
end

local function PositionMinimapButtonByAngle(btn, angleDeg)
    if not btn or not btn.SetPoint or not _G.Minimap then return end
    local rad = math.rad(tonumber(angleDeg) or 220)
    local radius = 80
    local x = math.cos(rad) * radius
    local y = math.sin(rad) * radius
    if btn.ClearAllPoints then btn:ClearAllPoints() end
    btn:SetPoint("CENTER", _G.Minimap, "CENTER", x, y)
end

function PF.SideWindow.InitMinimapButton()
    if minimapButton then
        return minimapButton
    end

    Profitable_DB = Profitable_DB or {}
    Profitable_DB.settings = Profitable_DB.settings or {}
    if type(Profitable_DB.settings.minimap) ~= "table" then
        Profitable_DB.settings.minimap = { hide = false, minimapPos = 220 }
    end
    local minimapDB = Profitable_DB.settings.minimap
    if minimapDB.minimapPos == nil then
        minimapDB.minimapPos = 220
    end

    local dataObject = {
        type = "launcher",
        label = "Profitable",
        text = "Profitable",
        icon = "Interface\\Icons\\INV_Misc_Coin_02",
        OnClick = OnMinimapButtonClick,
        OnTooltipShow = PopulateMinimapTooltip,
    }

    -- 1. If LibDataBroker-1.1 + LibDBIcon-1.0 are already loaded (e.g., via Auctionator/TSM/etc.),
    -- register natively so OneForAll / MBB / HidingBar / ElvUI manage it automatically.
    if _G.LibStub then
        local okLDB, ldb = pcall(_G.LibStub, "LibDataBroker-1.1", true)
        local okIcon, ldbIcon = pcall(_G.LibStub, "LibDBIcon-1.0", true)
        if okLDB and ldb and okIcon and ldbIcon and type(ldb.NewDataObject) == "function" and type(ldbIcon.Register) == "function" then
            local registeredObj = (ldb.GetDataObjectByName and ldb:GetDataObjectByName("Profitable"))
                or ldb:NewDataObject("Profitable", dataObject)
            if registeredObj then
                local alreadyReg = ldbIcon.IsRegistered and ldbIcon:IsRegistered("Profitable")
                if not alreadyReg then
                    pcall(ldbIcon.Register, ldbIcon, "Profitable", registeredObj, minimapDB)
                end
                minimapUsesLibDBIcon = true
                minimapButton = (ldbIcon.GetMinimapButton and ldbIcon:GetMinimapButton("Profitable"))
                    or _G["LibDBIcon10_Profitable"]
                if minimapDB.hide and ldbIcon.Hide then
                    pcall(ldbIcon.Hide, ldbIcon, "Profitable")
                elseif not minimapDB.hide and ldbIcon.Show then
                    pcall(ldbIcon.Show, ldbIcon, "Profitable")
                end
                PF.SideWindow.minimapButton = minimapButton
                return minimapButton
            end
        end
    end

    -- 2. Standalone LibDBIcon-1.0-compatible button ("LibDBIcon10_Profitable" parented to Minimap).
    -- Uses exact LibDBIcon frame naming, sizing, textures, and .dataObject layout, and only sets
    -- its point on creation/drag so minimap button collectors (OneForAll, MBB, HidingBar) can
    -- cleanly reparent and collapse it without fighting position updates.
    local parent = _G.Minimap or _G.UIParent
    local btn = CreateFrame("Button", "LibDBIcon10_Profitable", parent)
    if btn.SetSize then btn:SetSize(31, 31) end
    if btn.SetFrameStrata then btn:SetFrameStrata("MEDIUM") end
    if btn.SetFrameLevel then pcall(btn.SetFrameLevel, btn, 8) end
    if btn.SetMovable then btn:SetMovable(true) end
    if btn.EnableMouse then btn:EnableMouse(true) end
    if btn.RegisterForClicks then
        pcall(btn.RegisterForClicks, btn, "LeftButtonUp", "RightButtonUp")
    end
    if btn.RegisterForDrag then
        pcall(btn.RegisterForDrag, btn, "LeftButton")
    end
    if btn.SetHighlightTexture then
        pcall(btn.SetHighlightTexture, btn, "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    end

    if btn.CreateTexture then
        local overlay = btn:CreateTexture(nil, "OVERLAY")
        if overlay then
            if overlay.SetSize then overlay:SetSize(53, 53) end
            if overlay.SetTexture then overlay:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder") end
            if overlay.SetPoint then overlay:SetPoint("TOPLEFT", btn, "TOPLEFT", 0, 0) end
            btn.overlay = overlay
        end

        local background = btn:CreateTexture(nil, "BACKGROUND")
        if background then
            if background.SetSize then background:SetSize(20, 20) end
            if background.SetTexture then background:SetTexture("Interface\\Minimap\\UI-Minimap-Background") end
            if background.SetPoint then background:SetPoint("TOPLEFT", btn, "TOPLEFT", 7, -5) end
            btn.background = background
        end

        local icon = btn:CreateTexture(nil, "ARTWORK")
        if icon then
            if icon.SetSize then icon:SetSize(17, 17) end
            if icon.SetTexture then icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_02") end
            if icon.SetPoint then icon:SetPoint("CENTER", btn, "CENTER", 0, 0) end
            if icon.SetTexCoord then pcall(icon.SetTexCoord, icon, 0.05, 0.95, 0.05, 0.95) end
            btn.icon = icon
        end
    end

    btn.dataObject = dataObject
    btn.db = minimapDB

    btn:SetScript("OnClick", OnMinimapButtonClick)
    btn:SetScript("OnEnter", function(self)
        if not _G.GameTooltip then return end
        _G.GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        PopulateMinimapTooltip(_G.GameTooltip)
        _G.GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)
    btn:SetScript("OnDragStart", function(self)
        if self.GetParent and _G.Minimap and self:GetParent() ~= _G.Minimap then
            -- Managed inside a minimap collector frame (e.g. OneForAll); do not hijack its position.
            return
        end
        if self.SetScript then
            self:SetScript("OnUpdate", function(frame)
                if not _G.Minimap or not _G.GetCursorPosition or not _G.Minimap.GetCenter then
                    return
                end
                local mx, my = _G.Minimap:GetCenter()
                local cx, cy = _G.GetCursorPosition()
                local scale = (_G.Minimap.GetEffectiveScale and _G.Minimap:GetEffectiveScale()) or 1
                cx, cy = cx / scale, cy / scale
                if mx and my then
                    local angle = math.deg(math.atan2(cy - my, cx - mx))
                    minimapDB.minimapPos = angle
                    PositionMinimapButtonByAngle(frame, angle)
                end
            end)
        end
    end)
    btn:SetScript("OnDragStop", function(self)
        if self.SetScript then
            self:SetScript("OnUpdate", nil)
        end
    end)

    PositionMinimapButtonByAngle(btn, minimapDB.minimapPos)
    if minimapDB.hide then
        btn:Hide()
    else
        btn:Show()
    end

    minimapButton = btn
    PF.SideWindow.minimapButton = minimapButton
    return minimapButton
end

function PF.SideWindow.Init()
    if PF.SideWindow._initialized then return end
    PF.SideWindow._initialized = true

    PF.SideWindow.InitMinimapButton()

    if eventFrame.RegisterEvent then
        pcall(eventFrame.RegisterEvent, eventFrame, "AUCTION_HOUSE_SHOW")
        pcall(eventFrame.RegisterEvent, eventFrame, "AUCTION_HOUSE_CLOSED")
        pcall(eventFrame.RegisterEvent, eventFrame, "PLAYER_MONEY")
        eventFrame:SetScript("OnEvent", function(_, event)
            if event == "AUCTION_HOUSE_SHOW" then
                HookPCFScanButtonIfAvailable()
                PF.SideWindow.EnsureAHToggleButton()
                if _G.C_Timer and _G.C_Timer.After then
                    _G.C_Timer.After(0, function()
                        HookPCFScanButtonIfAvailable()
                        PF.SideWindow.UpdateAHToggleButtonAnchor()
                    end)
                end
                if not Profitable_DB or not Profitable_DB.settings or Profitable_DB.settings.showSideWindow ~= false then
                    local frame = EnsureSideWindow()
                    AnchorToAuctionHouse()
                    frame:Show()
                    PF.SideWindow.Refresh()
                end
            elseif event == "AUCTION_HOUSE_CLOSED" then
                if PF.AHVerifier.IsRunning() then
                    PF.AHVerifier.Stop("AH_CLOSED")
                end
                if sideFrame then
                    sideFrame:Hide()
                end
            elseif event == "PLAYER_MONEY" then
                if sideFrame and (not sideFrame.IsShown or sideFrame:IsShown()) then
                    PF.SideWindow.RefreshRows()
                end
                if settingsFrame and (not settingsFrame.IsShown or settingsFrame:IsShown()) then
                    PF.SideWindow.RefreshFilterControls()
                end
            end
        end)
    end
    PF.SideWindow.eventFrame = eventFrame
end
