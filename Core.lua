local addonName = ...
local PF = _G.PF or {}
_G.PF = PF
_G.Profitable = PF

PF_API = _G.PF_API or {}
_G.PF_API = PF_API
_G.Profitable_API = PF_API

function PF_API.FindTopOpportunities(budgetOverride, customOrderBooks, limitOverride)
    return PF.OpportunityEngine.FindTopOpportunities(budgetOverride, customOrderBooks, limitOverride)
end

function PF_API.FindTopLevelingPlays(professionOrLine, currentSkill, targetSkill, options)
    return PF.LevelingEngine and PF.LevelingEngine.FindTopPlays(professionOrLine, currentSkill, targetSkill, options)
end

function PF_API.PlanMilestonePath(professionOrLine, startSkill, targetSkill, options)
    return PF.LevelingEngine and PF.LevelingEngine.PlanMilestonePath(professionOrLine, startSkill, targetSkill, options)
end

function PF_API.FindTopReputationPlays(providerId, options)
    return PF.ReputationEngine and PF.ReputationEngine.FindTopPlaysForProvider(providerId, options)
end

function PF_API.FindTopSupplyPlays(options)
    return PF.ReputationEngine and PF.ReputationEngine.FindTopSupplyPlays(options)
end

function PF_API.FindTopWaylaidCrates(options)
    return PF.ReputationEngine and PF.ReputationEngine.FindTopWaylaidCrates(options)
end

function PF_API.FindTopCraftsmanWrits(options)
    return PF.ReputationEngine and PF.ReputationEngine.FindTopCraftsmanWrits(options)
end

function PF_API.PlanReputationGoal(providerId, goalKind, targetAmount, options)
    return PF.ReputationEngine and PF.ReputationEngine.PlanGoal(providerId, goalKind, targetAmount, options)
end

function PF_API.RegisterReputationProvider(providerDef)
    return PF.ReputationDatabase and PF.ReputationDatabase.RegisterProvider(providerDef)
end

function PF_API.SetTab(tabName)
    return PF.SideWindow and PF.SideWindow.SetTab(tabName)
end

function PF_API.RunSearch()
    return PF.SideWindow.RunSearch()
end

function PF_API.ShowOpportunity(indexOrOpp)
    if type(indexOrOpp) == "number" then
        local plays = Profitable_DB and Profitable_DB.lastTopPlays
        local opp = plays and plays[indexOrOpp]
        if opp then
            PF.DetailWindow.ShowOpportunity(opp)
            return true
        end
        return false
    elseif type(indexOrOpp) == "table" then
        PF.DetailWindow.ShowOpportunity(indexOrOpp)
        return true
    end
    return false
end

function PF_API.EvaluateDisenchant(itemId, itemLink)
    return PF.DisenchantDatabase.EvaluateDisenchant(itemId, itemLink, PF.OpportunityEngine.ResolveAHPrice)
end

function PF_API.IsReady()
    return _G.PF_INITIALIZED == true
        and type(Profitable_DB) == "table"
        and type(PF.OpportunityEngine) == "table"
end

local function RegisterSlashCommands()
    SLASH_PROFITABLE1 = "/pf"
    SLASH_PROFITABLE2 = "/profitable"
    SlashCmdList["PROFITABLE"] = function(msg)
        local cmd, arg = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
        if cmd == "" or cmd == "toggle" or cmd == "show" then
            if not (Profitable_DB and Profitable_DB.settings and Profitable_DB.settings.onboardingDismissed == true) then
                PF.SideWindow.ShowOnboardingPopup(false)
            end
            PF.SideWindow.Toggle()
        elseif cmd == "scan" then
            local status = (PF.GetAHDataStatus and PF.GetAHDataStatus()) or "FRESH"
            local ahOpen = PF.AHVerifier and PF.AHVerifier.IsAuctionHouseOpen and PF.AHVerifier.IsAuctionHouseOpen()
            if (status == "NO_DATA" or status == "STALE") and ahOpen then
                PF.SideWindow.TriggerAHScan()
            else
                local plays = PF.SideWindow.RunSearch()
                if status == "FRESH" then
                    print(string.format("|cff00ff88[Profitable]|r Found %d profitable plays:", #(plays or {})))
                    for i, opp in ipairs(plays or {}) do
                        print("  " .. (opp.summaryLine or PF.OpportunityEngine.FormatOpportunityLine(i, opp)))
                    end
                end
            end
        elseif cmd == "run" or cmd == "find" then
            local status = (PF.GetAHDataStatus and PF.GetAHDataStatus()) or "FRESH"
            local plays = PF.SideWindow.RunSearch()
            if status == "FRESH" then
                print(string.format("|cff00ff88[Profitable]|r Found %d profitable plays:", #(plays or {})))
                for i, opp in ipairs(plays or {}) do
                    print("  " .. (opp.summaryLine or PF.OpportunityEngine.FormatOpportunityLine(i, opp)))
                end
            end
        elseif cmd == "welcome" or cmd == "guide" or cmd == "onboarding" then
            PF.SideWindow.ShowOnboardingPopup(true)
        elseif cmd == "detail" or tonumber(cmd) then
            local idx = tonumber(cmd) or tonumber(arg) or 1
            local status = (PF.GetAHDataStatus and PF.GetAHDataStatus()) or "FRESH"
            if status == "NO_DATA" then
                PF.SideWindow.ShowOnboardingPopup(false)
                print("|cffffcc00[Profitable]|r No Auction House scan data found yet. Open the Auction House and click 'Scan AH Now' (or 'PCF Scan') first.")
            elseif not PF_API.ShowOpportunity(idx) then
                print(string.format("|cffff5555[Profitable]|r Opportunity #%d not found. Run /pf run first.", idx))
            end
        elseif cmd == "de" then
            Profitable_DB.settings.assumeCanDisenchant = not Profitable_DB.settings.assumeCanDisenchant
            if PF.SideWindow and PF.SideWindow.ApplyFilterChange then
                PF.SideWindow.ApplyFilterChange()
            end
            print(string.format("|cff00ff88[Profitable]|r Disenchant Plays: %s", Profitable_DB.settings.assumeCanDisenchant and "ON" or "OFF"))
        elseif cmd == "alts" then
            Profitable_DB.settings.includeAllCharRecipes = not Profitable_DB.settings.includeAllCharRecipes
            if PF.SideWindow and PF.SideWindow.ApplyFilterChange then
                PF.SideWindow.ApplyFilterChange()
            end
            print(string.format("|cff00ff88[Profitable]|r Include All Characters' Recipes: %s", Profitable_DB.settings.includeAllCharRecipes and "ON" or "OFF"))
        elseif cmd == "buyout" or cmd == "buyoutonly" then
            Profitable_DB.settings.buyoutOnly = not (Profitable_DB.settings.buyoutOnly ~= false)
            if PF.SideWindow and PF.SideWindow.ApplyFilterChange then
                PF.SideWindow.ApplyFilterChange()
            end
            print(string.format("|cff00ff88[Profitable]|r Buyout Only (Exclude Bid-Only Auctions): %s", Profitable_DB.settings.buyoutOnly and "ON" or "OFF"))
        elseif cmd == "options" or cmd == "settings" or cmd == "config" then
            if PF.SideWindow and PF.SideWindow.ToggleSettingsWindow then
                PF.SideWindow.ToggleSettingsWindow()
            end
        elseif cmd == "autoopen" then
            Profitable_DB.settings.showSideWindow = not (Profitable_DB.settings.showSideWindow ~= false)
            if PF.SideWindow and PF.SideWindow.RefreshFilterControls then
                PF.SideWindow.RefreshFilterControls()
            end
            print(string.format("|cff00ff88[Profitable]|r Auto-Open Side Window at AH: %s", Profitable_DB.settings.showSideWindow and "ON" or "OFF"))
        elseif cmd == "minimap" then
            local curHidden = Profitable_DB.settings.minimap and Profitable_DB.settings.minimap.hide == true
            if PF.SideWindow and PF.SideWindow.SetMinimapButtonShown then
                local nowShown = PF.SideWindow.SetMinimapButtonShown(curHidden)
                print(string.format("|cff00ff88[Profitable]|r Minimap Button: %s", nowShown and "SHOWN" or "HIDDEN"))
            end
        elseif cmd == "source" or cmd == "pricesource" then
            if arg == nil or arg == "" then
                local mode = (PF.GetPriceSourceMode and PF.GetPriceSourceMode()) or "AUTO"
                local _, info = PF.GetAHDataStatus()
                print(string.format(
                    "|cff00ff88[Profitable]|r Price Data Source: %s (Active: %s, %d items). Use '/pf source auto', '/pf source pcf', or '/pf source auctionator'.",
                    mode, (info and info.activeSource) or "None", (info and info.itemCount) or 0
                ))
            elseif PF.SideWindow and PF.SideWindow.SetPriceSource then
                PF.SideWindow.SetPriceSource(arg)
            end
        elseif cmd == "snooze" or cmd == "hidden" or cmd == "snoozed" then
            if PF.SideWindow and PF.SideWindow.ToggleSnoozedWindow then
                PF.SideWindow.ToggleSnoozedWindow()
            end
        elseif cmd == "autosnooze" then
            Profitable_DB.settings.autoSnoozeOnCraft = not (Profitable_DB.settings.autoSnoozeOnCraft ~= false)
            if PF.SideWindow and PF.SideWindow.RefreshFilterControls then
                PF.SideWindow.RefreshFilterControls()
            end
            print(string.format("|cff00ff88[Profitable]|r Auto-Snooze Crafted Plays (12h): %s", Profitable_DB.settings.autoSnoozeOnCraft and "ON" or "OFF"))
        elseif cmd == "clearhidden" or cmd == "clearsnooze" then
            local cleared = (PF.ClearAllSnoozedPlays and PF.ClearAllSnoozedPlays()) or 0
            if PF.SideWindow and PF.SideWindow.ApplySnoozeChange then
                PF.SideWindow.ApplySnoozeChange()
            elseif PF.SideWindow and PF.SideWindow.ApplyFilterChange then
                PF.SideWindow.ApplyFilterChange()
            end
            print(string.format("|cff00ff88[Profitable]|r Restored %d snoozed/hidden plays.", cleared))
        elseif cmd == "unhide" or cmd == "unsnooze" then
            if arg == nil or arg == "" or arg == "all" then
                local cleared = (PF.ClearAllSnoozedPlays and PF.ClearAllSnoozedPlays()) or 0
                if PF.SideWindow and PF.SideWindow.ApplySnoozeChange then
                    PF.SideWindow.ApplySnoozeChange()
                elseif PF.SideWindow and PF.SideWindow.ApplyFilterChange then
                    PF.SideWindow.ApplyFilterChange()
                end
                print(string.format("|cff00ff88[Profitable]|r Restored %d snoozed/hidden plays.", cleared))
            else
                local removed, entry = false, nil
                if PF.UnsnoozePlay then
                    removed, entry = PF.UnsnoozePlay(arg)
                end
                if removed then
                    if PF.SideWindow and PF.SideWindow.ApplySnoozeChange then
                        PF.SideWindow.ApplySnoozeChange()
                    elseif PF.SideWindow and PF.SideWindow.ApplyFilterChange then
                        PF.SideWindow.ApplyFilterChange()
                    end
                    print(string.format("|cff00ff88[Profitable]|r Restored %s.", (entry and (entry.itemLink or entry.itemName)) or arg))
                else
                    print(string.format("|cffff9900[Profitable]|r No snoozed play matched '%s'. Use '/pf hidden' to view or '/pf unhide all'.", arg))
                end
            end
        elseif cmd == "budget" then
            if arg == nil or arg == "" then
                local eff, isCapped, playerGold, customCap = PF.GetEffectiveBudget()
                if isCapped then
                    print(string.format(
                        "|cff00ff88[Profitable]|r Budget Cap: %s (Effective: %s, Wallet: %s). Use '/pf budget <amount>' or '/pf budget auto'.",
                        PF.Formatter.FormatMoney(customCap), PF.Formatter.FormatMoney(eff), PF.Formatter.FormatMoney(playerGold)
                    ))
                else
                    print(string.format(
                        "|cff00ff88[Profitable]|r Budget: All Gold (%s). Use '/pf budget 10g' to cap or '/pf budget auto' to reset.",
                        PF.Formatter.FormatMoney(playerGold)
                    ))
                end
            elseif PF.SideWindow and PF.SideWindow.SetCustomBudget then
                PF.SideWindow.SetCustomBudget(arg)
            end
        elseif cmd == "profit" then
            PF.SideWindow.SetTab("PROFIT")
            if PF.SideWindow.frame and PF.SideWindow.frame.Show then PF.SideWindow.frame:Show() end
        elseif cmd == "level" or cmd == "leveling" or cmd == "prof" or cmd == "profession" then
            if arg and arg ~= "" then
                local skillLine = PF.RecipeDatabase.ResolveSkillLineId(arg)
                if skillLine then
                    Profitable_DB.settings.levelingSelectedProfession = skillLine
                    if PF.SyncActivePlayWithGoal then PF.SyncActivePlayWithGoal() end
                    print(string.format("|cff00ccff[Profitable]|r Selected leveling profession: %s.", PF.RecipeDatabase.GetProfessionName(skillLine)))
                else
                    print("|cffff5555[Profitable]|r Unknown profession. Try: blacksmithing, tailoring, leatherworking, alchemy, engineering, cooking, enchanting, first aid.")
                    return
                end
            end
            PF.SideWindow.SetTab("LEVELING")
            local plays = PF.SideWindow.RunLevelingSearch()
            if #(plays or {}) > 0 then
                print(string.format("|cff00ccff[Profitable]|r Top %d cheapest leveling plays:", #(plays or {})))
                for i, p in ipairs(plays or {}) do
                    print("  " .. (p.summaryLine or PF.LevelingEngine.FormatPlaySummary(i, p)))
                end
            end
        elseif cmd == "roadmap" or cmd == "plan" then
            PF.SideWindow.SetTab("LEVELING")
            local customGoal = tonumber(arg)
            local roadmap = PF.SideWindow.PlanRoadmap(customGoal)
            if roadmap then
                print(string.format(
                    "|cff00ccff[Profitable]|r %s Roadmap (%d -> %d): %d steps, Est. Net Cost: %s",
                    roadmap.profession, roadmap.startSkill, roadmap.reachedSkill, #(roadmap.steps or {}),
                    PF.Formatter.FormatNetCost(roadmap.totalNetCost)
                ))
            end
        elseif cmd == "target" then
            if arg == "+5" or arg == "plus5" then
                Profitable_DB.settings.levelingTargetMode = "PLUS5"
                Profitable_DB.settings.levelingTargetSkillRank = 0
                if PF.SyncActivePlayWithGoal then PF.SyncActivePlayWithGoal() end
                print("|cff00ccff[Profitable]|r Leveling target set to +5 skill points.")
                PF.SideWindow.RunLevelingSearch()
            elseif arg == "+10" or arg == "plus10" then
                Profitable_DB.settings.levelingTargetMode = "PLUS10"
                Profitable_DB.settings.levelingTargetSkillRank = 0
                if PF.SyncActivePlayWithGoal then PF.SyncActivePlayWithGoal() end
                print("|cff00ccff[Profitable]|r Leveling target set to +10 skill points.")
                PF.SideWindow.RunLevelingSearch()
            elseif arg == "milestone" or arg == "next" then
                Profitable_DB.settings.levelingTargetMode = "MILESTONE"
                Profitable_DB.settings.levelingTargetSkillRank = 0
                if PF.SyncActivePlayWithGoal then PF.SyncActivePlayWithGoal() end
                print("|cff00ccff[Profitable]|r Leveling target set to Next Milestone (75/150/225/300).")
                PF.SideWindow.RunLevelingSearch()
            elseif tonumber(arg) then
                local n = math.max(2, math.min(300, math.floor(tonumber(arg))))
                Profitable_DB.settings.levelingTargetMode = "CUSTOM"
                Profitable_DB.settings.levelingCustomTargetSkill = n
                Profitable_DB.settings.levelingTargetSkillRank = n
                if PF.SyncActivePlayWithGoal then PF.SyncActivePlayWithGoal(n) end
                print(string.format("|cff00ccff[Profitable]|r Leveling target skill set to %d.", n))
                PF.SideWindow.RunLevelingSearch()
            else
                print("|cffffcc00[Profitable]|r Usage: /pf target <+5|+10|milestone|NUMBER>")
            end
        elseif cmd == "recovery" then
            local m = (arg or ""):upper()
            if m == "VENDOR" or m == "AH" or m == "DE" or m == "NONE" then
                Profitable_DB.settings.levelingRecoveryMode = m
                print(string.format("|cff00ccff[Profitable]|r Leveling recovery mode set to %s.", m))
                PF.SideWindow.RunLevelingSearch()
            else
                print("|cffffcc00[Profitable]|r Usage: /pf recovery <vendor|ah|de|none>")
            end
        elseif cmd == "profonly" or cmd == "profitableonly" then
            Profitable_DB.settings.levelingProfitableOnly = not (Profitable_DB.settings.levelingProfitableOnly == true)
            print(string.format("|cff00ccff[Profitable]|r Leveling Tab 'Profitable Only': %s", Profitable_DB.settings.levelingProfitableOnly and "ON" or "OFF"))
            PF.SideWindow.RunLevelingSearch()
        elseif cmd == "skillups" then
            Profitable_DB.settings.profitSkillUpsOnly = not (Profitable_DB.settings.profitSkillUpsOnly == true)
            if PF.SideWindow and PF.SideWindow.ApplyFilterChange then PF.SideWindow.ApplyFilterChange() end
            print(string.format("|cff00ff88[Profitable]|r Profit Tab 'Skill-Ups Only': %s", Profitable_DB.settings.profitSkillUpsOnly and "ON" or "OFF"))
        elseif cmd == "rep" or cmd == "reputation" or cmd == "currency" or cmd == "supply" or cmd == "crates" or cmd == "writs" or cmd == "faction" then
            local result = PF.SideWindow.RunReputationSearch()
            local factionName = (result and result.providerName) or "Reputation & Currency"
            print(string.format("|cffffd100[Profitable]|r %s — Best Plays:", factionName))
            local crates = (result and (result.currencyPlays or result.crates)) or {}
            if #crates > 0 then
                print("  |cff00ff88" .. ((result and result.currencySectionTitle) or "Top Currency Plays") .. ":|r")
                for i, p in ipairs(crates) do
                    print("    " .. PF.ReputationEngine.FormatCrateSummary(i, p))
                end
            else
                print("  |cffaaaaaaNo priced currency plays found in AH scan.|r")
            end
            local writs = (result and (result.repPlays or result.writs)) or {}
            if #writs > 0 then
                print("  |cff00ccff" .. ((result and result.repSectionTitle) or "Top Reputation Plays") .. ":|r")
                for i, p in ipairs(writs) do
                    print("    " .. PF.ReputationEngine.FormatWritSummary(i, p))
                end
            else
                print("  |cffaaaaaaNo priced reputation plays found in AH scan.|r")
            end
        elseif cmd == "writdone" then
            if arg and arg ~= "" and PF.MarkWritCompleted then
                local ok, keys = PF.MarkWritCompleted(arg, true)
                if ok then
                    print(string.format("|cff00ff88[Profitable]|r Marked |cffffd100%s|r as completed (one-time turn-in).", (keys and (keys.writName or keys.idKey)) or arg))
                end
            else
                print("|cffffcc00[Profitable]|r Usage: /pf writdone <writ name or item ID>")
            end
        elseif cmd == "writundo" then
            if arg and arg ~= "" and PF.MarkWritCompleted then
                local ok, keys = PF.MarkWritCompleted(arg, false)
                if ok then
                    print(string.format("|cff00ff88[Profitable]|r Cleared completion flag for |cffffd100%s|r.", (keys and (keys.writName or keys.idKey)) or arg))
                end
            else
                print("|cffffcc00[Profitable]|r Usage: /pf writundo <writ name or item ID>")
            end
        elseif cmd == "nonvendor" or cmd == "exportnonvendor" then
            local seedText, count = PF.VendorDatabase.ExportNonVendorableSeed()
            if seedText and count and count > 0 then
                print(string.format("|cff00ff88[Profitable]|r %d newly learned non-vendorable item(s) (paste into NON_VENDORABLE_ITEMS):", count))
                for line in seedText:gmatch("[^\r\n]+") do
                    print(line)
                end
            else
                local builtIn = (PF.VendorDatabase.GetBuiltInNonVendorableCount and PF.VendorDatabase.GetBuiltInNonVendorableCount()) or 0
                print(string.format("|cff00ff88[Profitable]|r %d built-in non-vendorable item(s) blocked; no new items learned locally yet.", builtIn))
            end
        elseif cmd == "debug" then
            if PF.RecipeScanner and PF.RecipeScanner.DebugDump then
                PF.RecipeScanner.DebugDump()
            end
        else
            print("|cff00ff88Profitable Commands:|r")
            print("  /pf                 - Toggle the Profitable 3-tab AH side window")
            print("  /pf profit          - Switch to the Profit Plays tab")
            print("  /pf level [prof]    - Switch to Leveling tab & find cheapest skill-up plays")
            print("  /pf rep             - Switch to Rep / Currency tab (Waylaid Crates & Craftsman's Writs)")
            print("  /pf roadmap [rank]  - Plan a multi-step profession leveling roadmap (e.g. 1->75)")
            print("  /pf target X        - Set leveling goal (+5, +10, milestone, or skill rank)")
            print("  /pf recovery X      - Set leveling recovery strategy (vendor, ah, de, none)")
            print("  /pf profitableonly  - Toggle Leveling tab 'Profitable Only' (earns gold while leveling)")
            print("  /pf skillups        - Toggle Profit tab 'Skill-Ups Only' filter")
            print("  /pf run             - Calculate and verify the Top 5 profitable plays")
            print("  /pf scan            - Start an AH price scan (when at the AH) or calculate plays")
            print("  /pf detail N        - Open the breakdown & shopping tracker for play #1-#5")
            print("  /pf options         - Open Filter, Price Source, Budget & Snoozed Plays options")
            print("  /pf budget X        - Set max spending budget (e.g. '/pf budget 10g' or '/pf budget auto')")
            print("  /pf hidden          - View & restore snoozed/hidden plays (or '/pf unhide all')")
            print("  /pf nonvendor       - Export locally learned non-vendorable items for sharing")
        end
    end

    -- Convenience /ll alias when standalone LevelingLad is not installed
    if not _G.LL_INITIALIZED and not SlashCmdList["LEVELINGLAD"] then
        SLASH_PROFITABLE_LL1 = "/ll"
        SlashCmdList["PROFITABLE_LL"] = function(msg)
            local sub, rest = (msg or ""):lower():match("^%s*(%S*)%s*(.-)%s*$")
            if sub == "supply" or sub == "crates" or sub == "writs" or sub == "rep" then
                SlashCmdList["PROFITABLE"]("rep " .. (rest or ""))
            elseif sub == "roadmap" or sub == "plan" then
                SlashCmdList["PROFITABLE"]("roadmap " .. (rest or ""))
            elseif sub == "target" or sub == "recovery" or sub == "prof" or sub == "profession" or sub == "debug" then
                SlashCmdList["PROFITABLE"](msg)
            elseif sub == "" then
                PF.SideWindow.SetTab("LEVELING")
                if PF.SideWindow.frame and PF.SideWindow.frame.Show then PF.SideWindow.frame:Show() end
            else
                SlashCmdList["PROFITABLE"](msg)
            end
        end
    end
end

local function IsStandalonePCFLoaded()
    if PF._standalonePCFActive == true then
        return true
    end
    local isLoadedFn = (_G.C_AddOns and _G.C_AddOns.IsAddOnLoaded) or _G.IsAddOnLoaded
    if type(isLoadedFn) == "function" then
        local ok, loaded = pcall(isLoadedFn, "PriceCheckerForever")
        if ok and loaded then
            return true
        end
    end
    return false
end

local function ConfigureEmbeddedPCF()
    if PF._embeddedPCFActive and not IsStandalonePCFLoaded() then
        if not _G.PCF_INITIALIZED and _G.PCF and type(_G.PCF.Initialize) == "function" then
            _G.PCF.Initialize()
        end
        Profitable_DB.embeddedPCF = (type(Profitable_DB.embeddedPCF) == "table" and Profitable_DB.embeddedPCF) or {}
        if _G.PCF_API and type(_G.PCF_API.SetSavedVariables) == "function" then
            _G.PCF_API.SetSavedVariables(Profitable_DB.embeddedPCF)
        elseif _G.PCF and type(_G.PCF.LoadConfig) == "function" then
            _G.PCF.LoadConfig(Profitable_DB.embeddedPCF)
        end
    end

    -- Ensure PCF's AH scan button is active out of the box when Profitable is enabled
    -- unless the user chose Auctionator-only mode or explicitly toggled it off via /pcf button.
    local sourceMode = (PF.GetPriceSourceMode and PF.GetPriceSourceMode()) or "AUTO"
    if _G.PCF_DB and type(_G.PCF_DB.settings) == "table" and not _G.PCF_DB.settings.userSetScanButton then
        local desiredShow = (sourceMode ~= "AUCTIONATOR")
        if _G.PCF_DB.settings.showScanButton ~= desiredShow then
            _G.PCF_DB.settings.showScanButton = desiredShow
            if _G.PCF and _G.PCF.Scanner and type(_G.PCF.Scanner.UpdateVisibility) == "function" then
                _G.PCF.Scanner.UpdateVisibility()
            end
        end
    end
end

function PF.Initialize()
    if _G.PF_INITIALIZED then
        return false
    end
    _G.PF_INITIALIZED = true

    PF.LoadConfig()
    ConfigureEmbeddedPCF()
    if PF.VendorDatabase and PF.VendorDatabase.Init then
        PF.VendorDatabase.Init()
    end
    if PF.RecipeScanner and PF.RecipeScanner.Init then
        PF.RecipeScanner.Init()
    end
    if PF.MarketFeed and PF.MarketFeed.OnFeedLoaded then
        PF.MarketFeed.OnFeedLoaded()
    end
    if PF.AuctionatorSource and PF.AuctionatorSource.Init then
        PF.AuctionatorSource.Init()
    end
    if PF.AHVerifier and PF.AHVerifier.Init then
        PF.AHVerifier.Init()
    end
    if PF.Tooltip and PF.Tooltip.Init then
        PF.Tooltip.Init()
    end
    if PF.SideWindow and PF.SideWindow.Init then
        PF.SideWindow.Init()
    end

    RegisterSlashCommands()

    -- Friendly notice if standalone LevelingLad is also enabled
    local isLoadedFn = (_G.C_AddOns and _G.C_AddOns.IsAddOnLoaded) or _G.IsAddOnLoaded
    if type(isLoadedFn) == "function" then
        local okLL, llLoaded = pcall(isLoadedFn, "LevelingLad")
        if okLL and llLoaded then
            print("|cffffcc00[Profitable]|r Note: Standalone 'LevelingLad' is also loaded. Profitable now includes all Leveling & Rep/Currency features — you can disable standalone LevelingLad to avoid duplicate AH windows.")
        end
    end

    local dataStatus, dataInfo = "FRESH", nil
    if PF.GetAHDataStatus then
        dataStatus, dataInfo = PF.GetAHDataStatus()
    end

    if not (Profitable_DB and Profitable_DB.settings and Profitable_DB.settings.onboardingDismissed == true) then
        if PF.SideWindow and PF.SideWindow.ShowOnboardingPopup then
            PF.SideWindow.ShowOnboardingPopup(false)
        end
        print("|cffffcc00[Profitable]|r Welcome! Profitable needs Auction House price data. Open the AH and click 'Scan AH Now' (or run an Auctionator Full Scan).")
    elseif dataStatus == "NO_DATA" then
        print("|cffffcc00[Profitable]|r Loaded (no Auction House scan data found yet — open the AH and click 'Scan AH Now' or run an Auctionator scan before calculating plays).")
    elseif dataStatus == "STALE" then
        print(string.format("|cffff9900[Profitable]|r Loaded (Auction House data is %s old — open the AH and run a fresh scan for accurate plays).", (dataInfo and dataInfo.ageText) or "24h+"))
    else
        print("|cff00ff88Profitable loaded.|r Open the Auction House or type /pf to find the top 5 plays.")
    end
    return true
end

if _G.PF_INITIALIZED then
    return
end

local coreFrame = CreateFrame("Frame")
coreFrame:RegisterEvent("ADDON_LOADED")
if coreFrame.RegisterEvent then
    pcall(coreFrame.RegisterEvent, coreFrame, "PLAYER_LOGIN")
end

coreFrame:SetScript("OnEvent", function(self, event, loadedAddon)
    if event == "ADDON_LOADED" and loadedAddon ~= addonName and loadedAddon ~= "Profitable" then
        return
    end
    if _G.PF_INITIALIZED then
        self:UnregisterEvent("ADDON_LOADED")
        pcall(self.UnregisterEvent, self, "PLAYER_LOGIN")
        return
    end
    PF.Initialize()
    self:UnregisterEvent("ADDON_LOADED")
    pcall(self.UnregisterEvent, self, "PLAYER_LOGIN")
end)

local activeWritQuestTitles = {}

local function ResolveQuestTitle(questId)
    if not questId or (PF.IsSecret and PF.IsSecret(questId)) then return nil end
    if _G.C_QuestLog and _G.C_QuestLog.GetTitleForQuestID then
        local ok, title = pcall(_G.C_QuestLog.GetTitleForQuestID, questId)
        if ok and type(title) == "string" and title ~= "" and not (PF.IsSecret and PF.IsSecret(title)) then
            return title
        end
    end
    return activeWritQuestTitles[questId]
end

function PF.HandleQuestTurnedIn(questId, titleOverride)
    if PF.IsSecret and PF.IsSecret(questId) then return false end
    local title = titleOverride
    if type(title) ~= "string" or title == "" then
        title = ResolveQuestTitle(questId)
    end
    if questId then
        activeWritQuestTitles[questId] = nil
    end
    if type(title) ~= "string" or title == "" or (PF.IsSecret and PF.IsSecret(title)) then
        return false
    end
    if title:find("^Craftsman's Writ:%s*.+") and PF.MarkWritCompleted then
        local ok = PF.MarkWritCompleted(title, true)
        if ok then
            print(string.format("|cff00ff88[Profitable]|r Recorded one-time writ turn-in: |cffffd100%s|r", title))
            return true
        end
    end
    return false
end

local questEventFrame = CreateFrame("Frame")
if questEventFrame.RegisterEvent then
    pcall(questEventFrame.RegisterEvent, questEventFrame, "QUEST_ACCEPTED")
    pcall(questEventFrame.RegisterEvent, questEventFrame, "QUEST_TURNED_IN")
end
questEventFrame:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "QUEST_ACCEPTED" then
        local qId = (type(arg1) == "number" and arg1) or (type(arg2) == "number" and arg2) or nil
        if qId and not (PF.IsSecret and PF.IsSecret(qId)) then
            local title = ResolveQuestTitle(qId)
            if type(title) == "string" and title:find("^Craftsman's Writ:%s*.+") then
                activeWritQuestTitles[qId] = title
            end
        end
    elseif event == "QUEST_TURNED_IN" then
        PF.HandleQuestTurnedIn(arg1)
    end
end)

PF.coreFrame = coreFrame
PF.questEventFrame = questEventFrame
