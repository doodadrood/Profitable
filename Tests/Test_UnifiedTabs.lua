-- Comprehensive test suite for the unified 3-tab Profitable experience:
--   Tab 1: Profit Plays (with [+Skill] badges & Skill-Ups Only filter)
--   Tab 2: Leveling Plays (LevelingEngine, Roadmap, Circuit Breaker, Profitable-Only checkbox, DE Recovery, Snooze, Skill-Up events)
--   Tab 3: Reputation & Currency Plays (30 Waylaid Crates, Craftsman's Writs, Extensible Provider Registry, Goal Planner)

return function(Assert, Mock)
    local PF = _G.PF
    local PF_API = _G.PF_API

    local function AssertNear(actual, expected, eps, name)
        eps = eps or 1e-4
        Assert(type(actual) == "number" and math.abs(actual - expected) <= eps,
            string.format("%s (got %s, expected %s)", name, tostring(actual), tostring(expected)))
    end

    -- Snapshot globals so tests are completely isolated
    local origDB = _G.Profitable_DB
    local origPCF = _G.PCF_DB
    local origMoney = _G.GetMoney
    local origFaction = _G.UnitFactionGroup
    local origBagCounts = Mock.bagCounts

    _G.Profitable_DB = nil
    PF.LoadConfig()
    _G.PCF_DB = {
        prices = {},
        history = {},
        lastFullScan = Mock.currentTime,
    }
    _G.GetMoney = function() return 5000000 end -- 500g
    Mock.bagCounts = {}

    -- =========================================================================
    -- 1. 3-Tab SideWindow Switching & Slash Commands
    -- =========================================================================
    PF.SideWindow.Toggle()
    local sf = PF.SideWindow.frame
    Assert(sf ~= nil, "Unified 3-tab SideWindow frame exists")
    Assert(sf.tabProfitBtn ~= nil and sf.tabLevelingBtn ~= nil and sf.tabRepBtn ~= nil,
        "SideWindow renders all 3 top split tabs (Profit, Leveling, Rep/Currency)")
    Assert(PF.SideWindow.GetTab() == "PROFIT", "Default active tab is PROFIT")
    Assert(sf.profitPanel:IsShown() and not sf.levelingPanel:IsShown() and not sf.reputationPanel:IsShown(),
        "PROFIT tab shows profitPanel and hides levelingPanel & reputationPanel")

    sf.tabLevelingBtn:Click()
    Assert(PF.SideWindow.GetTab() == "LEVELING", "Clicking Leveling tab switches active tab to LEVELING")
    Assert(Profitable_DB.settings.activeTab == "LEVELING", "Active tab persists in Profitable_DB.settings.activeTab")
    Assert(sf.levelingPanel:IsShown() and not sf.profitPanel:IsShown() and not sf.reputationPanel:IsShown(),
        "LEVELING tab shows levelingPanel exclusively")

    sf.tabRepBtn:Click()
    Assert(PF.SideWindow.GetTab() == "REPUTATION", "Clicking Rep / Currency tab switches active tab to REPUTATION")
    Assert(sf.reputationPanel:IsShown() and not sf.profitPanel:IsShown() and not sf.levelingPanel:IsShown(),
        "REPUTATION tab shows reputationPanel exclusively")

    SlashCmdList["PROFITABLE"]("profit")
    Assert(PF.SideWindow.GetTab() == "PROFIT", "/pf profit switches back to PROFIT tab")
    Assert(_G.SlashCmdList["PROFITABLE_LL"] ~= nil, "/ll convenience alias registered when standalone LevelingLad is absent")
    SlashCmdList["PROFITABLE_LL"]("")
    Assert(PF.SideWindow.GetTab() == "LEVELING", "/ll opens Profitable directly to LEVELING tab")

    -- =========================================================================
    -- 2. LevelingEngine Math, Over-Buy Prevention, Trainer Lookahead, Circuit Breaker
    -- =========================================================================
    local testRecipeA = {
        recipeId = 90001,
        name = "Test Copper Bracers",
        profession = "Blacksmithing",
        skillLine = 164,
        outputItemId = 2852, -- Copper Chain Pants (vendorSell = 67c in seed DB)
        outputQty = 1,
        minSkill = 1,
        orange = 1,
        yellow = 50,
        green = 75,
        gray = 100,
        reagents = { { itemId = 2840, name = "Copper Bar", count = 2 } },
    }
    local testRecipeB = {
        recipeId = 90002,
        name = "Test Cheap Trainer Grindstone",
        profession = "Blacksmithing",
        skillLine = 164,
        outputItemId = 3470, -- Rough Grinding Stone
        outputQty = 1,
        minSkill = 50,
        orange = 50,
        yellow = 75,
        green = 90,
        gray = 105,
        needsTrainer = true,
        source = "Trainer (50)",
        reagents = { { itemId = 2835, name = "Rough Stone", count = 1 } },
    }

    Assert(PF.LevelingEngine.GetDifficultyState(testRecipeA, 45) == "ORANGE", "Skill 45 < 50 is ORANGE")
    Assert(PF.LevelingEngine.GetDifficultyState(testRecipeA, 50) == "YELLOW", "Skill 50 is YELLOW")
    Assert(PF.LevelingEngine.GetDifficultyState(testRecipeA, 75) == "GREEN", "Skill 75 is GREEN")
    Assert(PF.LevelingEngine.GetDifficultyState(testRecipeA, 100) == "GRAY", "Skill 100 is GRAY")

    AssertNear(PF.LevelingEngine.GetSkillupProbability(testRecipeA, 45), 1.0, 1e-6, "Orange P == 1.0")
    AssertNear(PF.LevelingEngine.GetSkillupProbability(testRecipeA, 60), 0.80, 1e-6, "Yellow P(60) == 0.80")
    AssertNear(PF.LevelingEngine.GetSkillupProbability(testRecipeA, 95), 0.10, 1e-6, "Green clamps to 0.10 floor")
    AssertNear(PF.LevelingEngine.GetSkillupProbability(testRecipeA, 100), 0.0, 1e-6, "Gray P == 0.0")

    local craftsGray, ptsGray = PF.LevelingEngine.CalculateExpectedCrafts(testRecipeA, 100, 110)
    Assert(craftsGray == 0 and ptsGray == 0, "Hard Gray Cutoff schedules strictly 0 crafts at/above Gray")

    -- Price materials: Copper Bar = 100c (200c/craft), Rough Stone = 20c (20c/craft)
    _G.PCF_DB.prices[2840] = { minBuyout = 100, lastUpdated = Mock.currentTime }
    _G.PCF_DB.prices[2835] = { minBuyout = 20, lastUpdated = Mock.currentTime }
    _G.PCF_DB.prices[2852] = { minBuyout = 500, lastUpdated = Mock.currentTime } -- 5s AH exit!

    -- Trainer lookahead ("Green/Yellow Trap") caps Recipe A at skill 50 when Recipe B unlocks cheaper at 50
    local evalA = PF.LevelingEngine.EvaluateCandidatePlay(testRecipeA, 45, 75, { testRecipeA, testRecipeB }, {
        recoveryMode = "VENDOR",
        includeTrainerRecipes = true,
        ignoreInventory = true,
    })
    Assert(evalA ~= nil and evalA.targetSkill == 50 and evalA.expectedCrafts == 5,
        "Trainer lookahead caps Recipe A at skill 50 (5 crafts) before cheaper unlock")
    Assert(evalA.handoff ~= nil and evalA.handoff.nextRecipeName == "Test Cheap Trainer Grindstone",
        "Surfaces trainer handoff recommendation at skill 50")

    -- =========================================================================
    -- 3. Leveling Tab: "Profitable Only" Checkbox & DE Recovery Mode
    -- =========================================================================
    -- Recipe A: 2x Copper Bar (200c) -> Copper Chain Pants (sells on AH for 500c -> 475c net after 5% cut => -275c netCost = +275c profit/craft!)
    -- Recipe C: Expensive non-profitable recipe (costs 500c, vendor sell 10c => +490c netCost = loss!)
    local testRecipeC = {
        recipeId = 90003,
        name = "Test Loss-Making Mace",
        profession = "Blacksmithing",
        skillLine = 164,
        outputItemId = 3470,
        outputQty = 1,
        minSkill = 1,
        orange = 1,
        yellow = 60,
        green = 80,
        gray = 100,
        reagents = { { itemId = 2840, name = "Copper Bar", count = 5 } }, -- 500c/craft
    }
    _G.PCF_DB.prices[3470] = { minBuyout = 30, lastUpdated = Mock.currentTime }

    local allLvlPlays = PF_API.FindTopLevelingPlays(164, 45, 50, {
        customRecipes = { testRecipeA, testRecipeC },
        recoveryMode = "AH",
        profitableOnly = false,
        ignoreInventory = true,
    })
    Assert(#allLvlPlays == 2, "Without Profitable Only, both profitable and non-profitable leveling plays return")
    Assert(allLvlPlays[1].recipeId == 90001 and allLvlPlays[1].isProfitable == true and allLvlPlays[1].netCost < 0,
        "Profitable leveling play ranks #1 with negative netCost (isProfitable == true)")

    local profOnlyPlays = PF_API.FindTopLevelingPlays(164, 45, 50, {
        customRecipes = { testRecipeA, testRecipeC },
        recoveryMode = "AH",
        profitableOnly = true,
        ignoreInventory = true,
    })
    Assert(#profOnlyPlays == 1 and profOnlyPlays[1].recipeId == 90001,
        "Profitable Only filter strictly excludes loss-making leveling plays and keeps profitable skill-up plays")

    -- Test DE Recovery mode (Iridescent Hammer 5541, ilvl 28 Uncommon Weapon -> Soul Dust / Greater Magic Essence)
    _G.PCF_DB.prices[11083] = { minBuyout = 3000, lastUpdated = Mock.currentTime } -- Soul Dust 30s
    _G.PCF_DB.prices[10939] = { minBuyout = 9000, lastUpdated = Mock.currentTime } -- Greater Magic Essence 90s
    _G.PCF_DB.prices[11084] = { minBuyout = 8000, lastUpdated = Mock.currentTime } -- Large Glimmering Shard 80s
    local deLevelRecipe = {
        recipeId = 90004,
        name = "Iridescent Hammer",
        profession = "Blacksmithing",
        skillLine = 164,
        outputItemId = 5541,
        outputQty = 1,
        minSkill = 1,
        orange = 1,
        yellow = 60,
        green = 80,
        gray = 100,
        reagents = { { itemId = 2840, name = "Copper Bar", count = 2 } },
    }
    local deRecVal, deRecSrc = PF.LevelingEngine.GetCraftRecoveryValue(deLevelRecipe, { recoveryMode = "DE" })
    Assert(deRecSrc == "DE" and deRecVal > 3693, "Leveling DE recovery mode computes expected Disenchant recovery via DisenchantDatabase")

    -- Test Milestone Path Planner (45 -> 60 across Recipe A then Recipe B)
    local roadmap = PF_API.PlanMilestonePath(164, 45, 60, {
        customRecipes = { testRecipeA, testRecipeB },
        recoveryMode = "VENDOR",
        ignoreInventory = true,
    })
    Assert(roadmap ~= nil and roadmap.isRoadmap == true and roadmap.reachedTarget == true and #roadmap.steps == 2,
        "Milestone Roadmap chains 2 steps (Recipe A 45->50, then Recipe B 50->60)")
    Assert(#roadmap.shoppingList == 2, "Milestone Roadmap aggregates shopping list across steps")

    -- Test Circuit Breaker pivot on price spike
    local spikeOB = {
        [2840] = { { unitPrice = 5000, quantity = 10 } }, -- Copper Bar spiked to 50s!
        [2835] = { { unitPrice = 20, quantity = 50 } },   -- Rough Stone stays 20c
    }
    local play1 = PF.LevelingEngine.EvaluateCandidatePlay(testRecipeA, 50, 55, { testRecipeA }, { recoveryMode = "NONE", ignoreInventory = true })
    local play2 = PF.LevelingEngine.EvaluateCandidatePlay(testRecipeB, 50, 55, { testRecipeB }, { recoveryMode = "NONE", ignoreInventory = true })
    local cbPlays, pivoted = PF.AHVerifier.EvaluateCircuitBreakersOnPlays({ play1, play2 }, spikeOB)
    Assert(pivoted == true and cbPlays[1].recipeId == 90002,
        "AHVerifier Circuit Breaker pivots to Candidate #2 when #1 reagent spikes on live AH")

    -- Test Leveling Snooze isolation (does not collide with Profit snoozes)
    PF.SnoozeLevelingPlay(testRecipeA, 3600, "manual")
    Assert(PF.IsLevelingPlaySnoozed(testRecipeA) == true, "SnoozeLevelingPlay marks leveling recipe as snoozed")
    Assert(PF.IsPlaySnoozed({ itemId = 2852, actionType = "CRAFT_AH" }) == false,
        "Leveling snooze uses LEVEL_RECIPE: prefix and does not hide Profit tab plays for the same item")
    local removedLvl = PF.UnsnoozePlay(90001)
    Assert(removedLvl == true and PF.IsLevelingPlaySnoozed(testRecipeA) == false,
        "PF.UnsnoozePlay restores snoozed leveling recipes cleanly")

    -- Test Profitable-Only UI checkbox click
    Assert(sf.lvlProfitCheck ~= nil, "Leveling tab exposes Profitable Only checkbox (PF_LevelingProfitableOnlyCheck)")
    sf.lvlProfitCheck:SetChecked(true)
    sf.lvlProfitCheck:Click()
    Assert(Profitable_DB.settings.levelingProfitableOnly == true,
        "Checking Profitable Only updates Profitable_DB.settings.levelingProfitableOnly")
    sf.lvlProfitCheck:SetChecked(false)
    sf.lvlProfitCheck:Click()
    Assert(Profitable_DB.settings.levelingProfitableOnly == false,
        "Unchecking Profitable Only resets Profitable_DB.settings.levelingProfitableOnly")

    -- =========================================================================
    -- 4. Live CHAT_MSG_SKILL & Cross-Tab [+Skill] Synergy on Profit Tab
    -- =========================================================================
    local origGetNumSkillLines = _G.GetNumSkillLines
    local origGetSkillLineInfo = _G.GetSkillLineInfo
    local origGetProfessions = _G.GetProfessions
    local origGetProfessionInfo = _G.GetProfessionInfo
    local origGetTradeSkillLine = _G.GetTradeSkillLine
    _G.GetNumSkillLines = function() return 1 end
    _G.GetSkillLineInfo = function() return "Blacksmithing", false, nil, 45, 0, 0, 75 end
    _G.GetProfessions = function() return 1, nil, nil, nil, nil, nil end
    _G.GetProfessionInfo = function() return "Blacksmithing", nil, 45, 75, 0, 0, 164 end
    _G.GetTradeSkillLine = function() return "Blacksmithing", 45, 75 end

    local charKey = PF.GetCharacterKey()
    Profitable_DB.charRecipes[charKey] = {
        ["90001:Test Copper Bracers"] = {
            recipeId = 90001,
            name = "Test Copper Bracers",
            profession = "Blacksmithing",
            skillLine = 164,
            learned = true,
            liveDifficulty = "ORANGE",
            scannedAtRank = 45,
            orange = 1, yellow = 50, green = 75, gray = 100,
            outputItemId = 2852,
            minMade = 1, maxMade = 1, avgMade = 1, outputQty = 1,
            reagents = { { itemId = 2840, name = "Copper Bar", count = 2 } },
        },
    }
    Profitable_DB.charSkills[charKey] = {
        [164] = { skillLine = 164, name = "Blacksmithing", rank = 45, maxRank = 75 },
    }

    local liveDiff = PF.RecipeScanner.GetLiveSkillUpDifficultyForItem(2852, "Blacksmithing", 90001)
    Assert(liveDiff == "ORANGE", "GetLiveSkillUpDifficultyForItem detects live ORANGE skill-up for crafted item")

    -- Cross-tab check in OpportunityEngine.SelectTopAndHonorableMentions
    local mockCraftOpp = {
        id = "CRAFT_AH:2852",
        itemId = 2852,
        itemName = "Copper Chain Pants",
        itemLink = "[Copper Chain Pants]",
        actionType = "CRAFT_AH",
        actionLabel = "[Craft and AH]",
        profession = "Blacksmithing",
        quantity = 1,
        totalCost = 200,
        totalNetRevenue = 475,
        totalProfit = 275,
        roiPercent = 137,
        recipe = Profitable_DB.charRecipes[charKey]["90001:Test Copper Bracers"],
        shoppingList = {},
    }
    local mockVendorOpp = {
        id = "VENDOR:2447",
        itemId = 2447,
        itemName = "Peacebloom",
        itemLink = "[Peacebloom]",
        actionType = "VENDOR",
        actionLabel = "[Vendor]",
        quantity = 5,
        totalCost = 100,
        totalNetRevenue = 200,
        totalProfit = 100,
        roiPercent = 100,
        shoppingList = {},
    }
    local selNormal = PF.OpportunityEngine.SelectTopAndHonorableMentions({ mockCraftOpp, mockVendorOpp }, 5)
    Assert(#selNormal == 2 and selNormal[1].givesSkillUp == true and selNormal[1].skillUpDifficulty == "ORANGE",
        "Profit tab annotates profitable crafts that add levels with givesSkillUp & skillUpDifficulty")

    Profitable_DB.settings.profitSkillUpsOnly = true
    local selSkillOnly = PF.OpportunityEngine.SelectTopAndHonorableMentions({ mockCraftOpp, mockVendorOpp }, 5)
    Assert(#selSkillOnly == 1 and selSkillOnly[1].itemId == 2852,
        "Profit tab profitSkillUpsOnly filter keeps only profitable crafts that grant skill-ups")
    Profitable_DB.settings.profitSkillUpsOnly = false

    -- CHAT_MSG_SKILL live skill-up & Goal Reached + combat secret safety
    Profitable_DB.activePlay = {
        playKind = "LEVELING",
        isLevelingPlay = true,
        skillLine = 164,
        profession = "Blacksmithing",
        startSkill = 45,
        targetSkill = 46,
        liveSkill = 45,
    }
    local pName, newSkill, reached = PF.RecipeScanner.HandleSkillMessage("Your skill in Blacksmithing has increased to 46.")
    Assert(pName == "Blacksmithing" and newSkill == 46 and reached == true,
        "CHAT_MSG_SKILL updates skill rank and triggers Goal Reached when target hit")

    local origIsSecret = _G.issecretvalue
    local secMsg = "Your skill in Blacksmithing has increased to 47."
    _G.issecretvalue = function(v) return v == secMsg end
    local okSec = pcall(PF.RecipeScanner.HandleSkillMessage, secMsg)
    Assert(okSec == true, "HandleSkillMessage safely ignores combat secret strings")
    _G.issecretvalue = origIsSecret

    -- =========================================================================
    -- 5. Reputation & Currency Tab: Waylaid Crates, Writs, Extensible Providers, Goal Planner
    -- =========================================================================
    Assert(#PF.ReputationDatabase.GetWaylaidCrates() == 30,
        "ReputationDatabase contains all 30 verified WoW: Forever Waylaid Crates")

    _G.UnitFactionGroup = function() return "Horde" end
    local hordeInfo = PF.ReputationDatabase.GetPlayerFactionInfo()
    Assert(hordeInfo.name == "Durotar Supply & Logistics" and hordeInfo.npc == "Dokimi",
        "Horde supply faction resolves to Durotar Supply & Logistics (Dokimi)")

    _G.UnitFactionGroup = function() return "Alliance" end
    local allyInfo = PF.ReputationDatabase.GetPlayerFactionInfo()
    Assert(allyInfo.name == "Azeroth Commerce Authority" and allyInfo.npc == "Marcy Baker",
        "Alliance supply faction resolves to Azeroth Commerce Authority (Marcy Baker)")

    -- Price Waylaid Crates & Fill items
    _G.PCF_DB.prices[248683] = { minBuyout = 5000,  lastUpdated = Mock.currentTime } -- Apprentice Ore Crate (50s, +5 Favor)
    _G.PCF_DB.prices[2770]   = { minBuyout = 250,   lastUpdated = Mock.currentTime } -- Copper Ore (20x = 50s -> 1g total = 20s/Favor)
    _G.PCF_DB.prices[248706] = { minBuyout = 5000,  lastUpdated = Mock.currentTime } -- Journeyman Ingots Crate (50s, +20 Favor)
    _G.PCF_DB.prices[2842]   = { minBuyout = 1000,  lastUpdated = Mock.currentTime } -- Silver Bar (10x = 1g -> 1g50s total = 7.5s/Favor!)
    _G.PCF_DB.prices[3575]   = { minBuyout = 3000,  lastUpdated = Mock.currentTime } -- Iron Bar (10x = 3g -> more expensive)

    local topCrates = PF_API.FindTopWaylaidCrates({ topCount = 2 })
    Assert(#topCrates == 2, "FindTopWaylaidCrates returns Top 2 priced Waylaid Crates")
    Assert(topCrates[1].itemId == 248706 and topCrates[1].bestFill.itemId == 2842 and topCrates[1].costPerFavorRounded == 750,
        "Journeyman Ingots w/ Silver Bar ranks #1 at 7s 50c/Favor")
    Assert(topCrates[2].itemId == 248683, "Apprentice Ore ranks #2")

    -- Price Craftsman's Writs (including Craft vs Buy + [+Skill] triple-dip!)
    _G.PCF_DB.prices[264068] = { minBuyout = 5000,  lastUpdated = Mock.currentTime } -- Craftsman's Writ: Ornate Spyglass (+125 Rep)
    _G.PCF_DB.prices[5507]   = { minBuyout = 15000, lastUpdated = Mock.currentTime } -- Ornate Spyglass (Buy 1g50s -> Total 2g = 1s60c/Rep)
    _G.PCF_DB.prices[264139] = { minBuyout = 10000, lastUpdated = Mock.currentTime } -- Craftsman's Writ: Field Repair Bot 74A (+200 Rep)
    _G.PCF_DB.prices[18232]  = { minBuyout = 30000, lastUpdated = Mock.currentTime } -- Field Repair Bot 74A (Buy 3g -> Total 4g = 2s/Rep)

    -- Also test triple-dip writ where crafting Copper Chain Pants (200c mats vs 500c AH) is cheaper AND grants a skill-up!
    local craftWrit = {
        writItemId = 264999,
        writName = "Craftsman's Writ: Copper Chain Pants",
        tier = "Journeyman",
        repReward = 75,
        reqLevel = 10,
        targetItemId = 2852,
        targetItemName = "Copper Chain Pants",
        quantity = 1,
        profession = "Blacksmithing",
    }
    _G.PCF_DB.prices[264999] = { minBuyout = 1000, lastUpdated = Mock.currentTime } -- 10s writ + 2s craft mats = 12s total!
    local evalCraftWrit = PF.ReputationEngine.EvaluateCraftsmanWrit(craftWrit)
    Assert(evalCraftWrit ~= nil and evalCraftWrit.acquireMethod == "CRAFT" and evalCraftWrit.totalCost == 1200,
        "Craftsman's Writ chooses CRAFT over BUY when known recipe mats are cheaper")
    Assert(evalCraftWrit.givesSkillUp == true and evalCraftWrit.skillUpDifficulty == "ORANGE",
        "Craftable writ detects triple-dip profession skill-up bonus ([+Skill])")

    -- Verify all 8 corrected Craftsman's Writ targetItemIds in ReputationDatabase
    local expectedWritIds = {
        ["Golden Scale Gauntlets"]    = 9366,
        ["Dark Leather Tunic"]        = 2317,
        ["Big Bronze Knife"]          = 3848,
        ["Elixir of Defense"]         = 8951,
        ["Wicked Mithril Blade"]      = 7943,
        ["Barbaric Gloves"]           = 4254,
        ["Wild Leather Shoulders"]    = 8210,
        ["Enchanted Mageweave Pouch"] = 22246,
    }
    for tName, expectedId in pairs(expectedWritIds) do
        local entry = PF.ReputationDatabase.GetCraftsmanWritByTargetName(tName)
        Assert(entry ~= nil and entry.targetItemId == expectedId,
            "Curated writ '" .. tName .. "' uses verified targetItemId " .. tostring(expectedId))
    end

    -- Runtime targetItemName mismatch guard in EvaluateCraftsmanWrit & CollectCandidateWrits
    local prevCache3842 = _G.Profitable_DB.itemCache[3842]
    local prevCache9366 = _G.Profitable_DB.itemCache[9366]
    local prevCache264901 = _G.Profitable_DB.itemCache[264901]
    local prevPrice3842 = _G.PCF_DB.prices[3842]
    local prevPrice264901 = _G.PCF_DB.prices[264901]

    _G.Profitable_DB.itemCache[3842] = { name = "Green Iron Leggings" }
    _G.Profitable_DB.itemCache[9366] = { name = "Golden Scale Gauntlets" }
    _G.Profitable_DB.itemCache[264901] = { name = "Craftsman's Writ: Golden Scale Gauntlets" }
    _G.PCF_DB.prices[3842] = { minBuyout = 3000, lastUpdated = Mock.currentTime }
    _G.PCF_DB.prices[264901] = { minBuyout = 99, lastUpdated = Mock.currentTime }

    local mismatchedWritEval = PF.ReputationEngine.EvaluateCraftsmanWrit({
        writItemId = 264901,
        writName = "Craftsman's Writ: Golden Scale Gauntlets",
        tier = "Expert",
        repReward = 125,
        reqLevel = 20,
        targetItemId = 3842,
        targetItemName = "Golden Scale Gauntlets",
        quantity = 1,
        profession = "Blacksmithing",
    })
    Assert(mismatchedWritEval == nil,
        "EvaluateCraftsmanWrit rejects writ when cached item name contradicts targetItemName")

    local gsWritEntry = PF.ReputationDatabase.GetCraftsmanWritByTargetName("Golden Scale Gauntlets")
    local origGsTargetId = gsWritEntry.targetItemId
    gsWritEntry.targetItemId = 3842

    local healedCandidates = PF.ReputationEngine.CollectCandidateWrits()
    local healedGs = nil
    for _, c in ipairs(healedCandidates) do
        if c.writName == "Craftsman's Writ: Golden Scale Gauntlets" then
            healedGs = c
            break
        end
    end
    Assert(healedGs ~= nil and healedGs.targetItemId == 9366,
        "CollectCandidateWrits auto-heals contradicted targetItemId via targetItemName lookup")

    _G.Profitable_DB.itemCache[9366] = nil
    local skippedCandidates = PF.ReputationEngine.CollectCandidateWrits()
    local skippedGs = nil
    for _, c in ipairs(skippedCandidates) do
        if c.writName == "Craftsman's Writ: Golden Scale Gauntlets" then
            skippedGs = c
            break
        end
    end
    Assert(skippedGs == nil,
        "CollectCandidateWrits skips contradicted writ when no matching target item is cached")

    gsWritEntry.targetItemId = origGsTargetId
    _G.Profitable_DB.itemCache[3842] = prevCache3842
    _G.Profitable_DB.itemCache[9366] = prevCache9366
    _G.Profitable_DB.itemCache[264901] = prevCache264901
    _G.PCF_DB.prices[3842] = prevPrice3842
    _G.PCF_DB.prices[264901] = prevPrice264901

    -- Extensible Custom Reputation / Currency Provider Registration!
    local registered = PF_API.RegisterReputationProvider({
        id = "THORIUM_BROTHERHOOD",
        name = "Thorium Brotherhood",
        shortName = "Thorium",
        faction = "Neutral",
        npc = "Master Smith Burninate",
        location = "Searing Gorge (38, 28)",
        repSectionTitle = "Best Thorium Rep Turn-Ins",
        turnIns = {
            {
                name = "Dark Iron Residue Turn-In (4x)",
                rewardKind = "REPUTATION",
                repReward = 60,
                items = { { itemId = 18944, name = "Incendosaur Scale", quantity = 2 } },
            },
            {
                name = "Kingsblood Turn-In (4x)",
                rewardKind = "REPUTATION",
                repReward = 25,
                items = { { itemId = 3356, name = "Kingsblood", quantity = 4 } },
            },
        },
    })
    Assert(registered == true, "RegisterReputationProvider registers new custom faction cleanly")
    _G.PCF_DB.prices[18944] = { minBuyout = 3000, lastUpdated = Mock.currentTime } -- 2x30s = 60s / 60 rep = 1s/Rep
    _G.PCF_DB.prices[3356]  = { minBuyout = 1000, lastUpdated = Mock.currentTime } -- 4x10s = 40s / 25 rep = 1s60c/Rep

    local thoriumRes = PF_API.FindTopReputationPlays("THORIUM_BROTHERHOOD")
    Assert(thoriumRes ~= nil and thoriumRes.providerName == "Thorium Brotherhood" and #thoriumRes.repPlays == 2,
        "Generic ReputationEngine evaluates custom registered provider turn-ins")
    Assert(thoriumRes.repPlays[1].playTitle == "Dark Iron Residue Turn-In (4x)" and thoriumRes.repPlays[1].costPerRepRounded == 100,
        "Custom provider ranks cheaper cost/Rep turn-in #1 (1s/Rep vs 1s 60c/Rep)")

    local allRepRes = PF_API.FindTopReputationPlays("ALL")
    Assert(allRepRes ~= nil and #allRepRes.currencyPlays >= 1 and #allRepRes.repPlays >= 2,
        "FindTopReputationPlays('ALL') aggregates plays across Supply Faction + custom registered providers")

    -- Goal Planner test (+50 Merchant's Favor -> 3x Journeyman Ingots crates = 60 Favor, 4g 50s)
    local favorPlan = PF_API.PlanReputationGoal("SUPPLY_FACTION", "CURRENCY", 50)
    Assert(favorPlan ~= nil and favorPlan.isGoalPlan == true and favorPlan.turnInsNeeded == 3 and favorPlan.totalReward == 60,
        "PlanReputationGoal calculates 3x Journeyman Ingots crates for +50 Merchant's Favor goal")
    Assert(favorPlan.totalCost == 45000 and #favorPlan.shoppingList == 2,
        "Goal Plan aggregates total gold (4g 50s) and combined shopping list (3 crates + 30 Silver Bars)")

    -- UI integration: /pf rep populates Reputation tab & clicking row 1 opens DetailWindow
    SlashCmdList["PROFITABLE"]("rep")
    Assert(PF.SideWindow.GetTab() == "REPUTATION", "/pf rep switches SideWindow to REPUTATION tab")
    Assert(sf.repCurrencyButtons[1]:IsShown() and sf.repCurrencyButtons[1]._repPlay ~= nil,
        "Reputation tab displays Top Waylaid Crate #1")
    Assert(sf.repTurnInButtons[1]:IsShown() and sf.repTurnInButtons[1]._repPlay ~= nil,
        "Reputation tab displays Top Craftsman's Writ #1")

    sf.repCurrencyButtons[1]:Click()
    Assert(PF.DetailWindow.frame:IsShown(), "Clicking Rep/Currency play opens unified DetailWindow")
    local dwTitle = PF.DetailWindow.frame.titleText:GetText() or ""
    Assert(dwTitle:find("Journeyman Ingots", 1, true) ~= nil,
        "DetailWindow renders Waylaid Crate title & Favor reward cleanly")

    -- Custom Rep / Currency Goal Bar (input + Currency/Reputation toggle + Plan Goal button)
    Assert(sf.repGoalAmountInput ~= nil and sf.repGoalKindBtn ~= nil and sf.repPlanGoalBtn ~= nil,
        "Reputation tab exposes custom Goal amount input, Currency/Reputation toggle, and Plan Goal button")
    Profitable_DB.settings.repGoalKind = "REPUTATION"
    sf.repGoalKindBtn:Click() -- Toggle to CURRENCY
    Assert(Profitable_DB.settings.repGoalKind == "CURRENCY",
        "Clicking Goal Type toggle switches from REPUTATION to CURRENCY")
    sf.repGoalAmountInput:SetText("80")
    sf.repPlanGoalBtn:Click()
    local currGoalTitle = PF.DetailWindow.frame.titleText:GetText() or ""
    Assert(currGoalTitle:find("+80", 1, true) ~= nil and currGoalTitle:find("4x", 1, true) ~= nil,
        "Typing '80' in Currency mode and clicking Plan Goal builds 4x Journeyman Ingots plan (+80 Favor)")

    sf.repGoalKindBtn:Click() -- Toggle back to REPUTATION
    Assert(Profitable_DB.settings.repGoalKind == "REPUTATION",
        "Clicking Goal Type toggle switches back from CURRENCY to REPUTATION")
    sf.repGoalAmountInput:SetText("600")
    sf.repPlanGoalBtn:Click()
    local repGoalTitle = PF.DetailWindow.frame.titleText:GetText() or ""
    Assert(repGoalTitle:find("+600", 1, true) ~= nil and repGoalTitle:find("1 Writ", 1, true) ~= nil and repGoalTitle:find("5 Crates", 1, true) ~= nil,
        "Typing '600' in Reputation mode builds one-time-aware plan (1x Writ + 5x Crates/Receipts, never repeating a writ)")
    Assert(not PF.DetailWindow.frame.qtyBar:IsShown(),
        "Quantity Adjuster bar is hidden for multi-step Reputation Goal Plans")

    -- =========================================================================
    -- 6. Leveling Progress Bar Visual Indicator
    -- =========================================================================
    Assert(sf.lvlProgressBar ~= nil and sf.lvlProgressText ~= nil,
        "Leveling tab displays visual progress bar (PF_LevelingProgressBar) and status text")
    PF.SideWindow.UpdateLevelingProgress(3, 10, { name = "Copper Bar" })
    Assert(sf.lvlProgressBar.val == 3 and sf.lvlProgressBar.maxVal == 10,
        "UpdateLevelingProgress updates Leveling progress bar min/max/value (3/10)")
    Assert((sf.lvlProgressText:GetText() or ""):find("Verifying AH 3/10: Copper Bar", 1, true) ~= nil,
        "UpdateLevelingProgress displays live item verification text on Leveling tab")
    Assert(sf.lvlFindBtn:GetText() == "Stop / Accept",
        "Leveling Find button switches to 'Stop / Accept' while verifying")

    -- =========================================================================
    -- 7. Interactive Craft / Turn-In Quantity Adjuster in DetailWindow
    -- =========================================================================
    local dw = PF.DetailWindow.frame
    Assert(dw.qtyBar ~= nil and dw.qtyMinusBtn ~= nil and dw.qtyPlusBtn ~= nil and dw.qtyInput ~= nil and dw.qtyResetBtn ~= nil,
        "DetailWindow includes interactive Quantity Adjuster bar (-, input, +, Reset)")

    -- 7A. Leveling Play Quantity Adjustment (5x -> 6x -> 12x -> Reset 5x)
    PF.DetailWindow.ShowPlay(evalA)
    Assert(dw.qtyBar:IsShown(), "Quantity Adjuster bar is shown for Leveling plays")
    Assert(evalA.expectedCrafts == 5 and evalA.shoppingList[1].totalQuantity == 10,
        "Initial Leveling play schedules 5 crafts (10x Copper Bar)")
    dw.qtyPlusBtn:Click()
    Assert(evalA.expectedCrafts == 6 and evalA.shoppingList[1].totalQuantity == 12,
        "Clicking '+' on Leveling play scales crafts to 6 and shopping list to 12x Copper Bar")
    Assert(dw.craftFinalBtn:GetText() == "Craft 6x",
        "Footer Craft button automatically updates to 'Craft 6x' for adjusted leveling quantity")
    PF.DetailWindow.SetCustomQuantity(12)
    Assert(evalA.expectedCrafts == 12 and evalA.shoppingList[1].totalQuantity == 24 and dw.craftFinalBtn:GetText() == "Craft 12x",
        "Setting custom leveling quantity to 12 rescales reagents (24x) and footer Craft button ('Craft 12x')")
    dw.qtyResetBtn:Click()
    Assert(evalA.expectedCrafts == 5 and evalA.shoppingList[1].totalQuantity == 10 and evalA.customCraftsOverride == nil,
        "Clicking 'Reset' restores original recommended craft count (5x) and clears custom override")

    -- 7B. Waylaid Crate Quantity Adjustment (1x -> 4x)
    PF.DetailWindow.ShowPlay(topCrates[1])
    Assert(dw.qtyBar:IsShown(), "Quantity Adjuster bar is shown for Waylaid Crates")
    PF.DetailWindow.SetCustomQuantity(4)
    Assert(topCrates[1].turnInsNeeded == 4 and topCrates[1].favorReward == 80,
        "Adjusting Waylaid Crate quantity to 4 scales reward to +80 Merchant's Favor")
    Assert(topCrates[1].shoppingList[1].totalQuantity == 4 and topCrates[1].shoppingList[2].totalQuantity == 40,
        "Adjusting Waylaid Crate quantity to 4 updates shopping list to 4x Crate + 40x Silver Bar")
    Assert(topCrates[1].totalCost == 60000,
        "Adjusting Waylaid Crate quantity to 4 rescales total cost to 6g")

    -- 7C. One-time Craftsman's Writ hides Quantity Adjuster bar and refuses multi-turn-in scaling
    PF.DetailWindow.ShowPlay(evalCraftWrit)
    Assert(not dw.qtyBar:IsShown(), "Quantity Adjuster bar stays hidden for one-time Craftsman's Writs")
    PF.ReputationEngine.RescalePlayQuantity(evalCraftWrit, 3)
    Assert((evalCraftWrit.turnInsNeeded or 1) == 1 and evalCraftWrit.repReward == 75,
        "RescalePlayQuantity refuses to scale one-time Craftsman's Writ past 1 turn-in")

    -- 7D. Standard Profitable play hides Quantity Adjuster bar cleanly
    PF.DetailWindow.ShowOpportunity(mockVendorOpp)
    Assert(not dw.qtyBar:IsShown(), "Quantity Adjuster bar stays hidden for standard Profitable plays")

    -- Opening Roadmap in DetailWindow renders cleanly
    PF.DetailWindow.ShowRoadmap(roadmap)
    Assert(not dw.qtyBar:IsShown(), "Quantity Adjuster bar stays hidden for multi-step Milestone Roadmaps")
    local rmTitle = PF.DetailWindow.frame.titleText:GetText() or ""
    Assert(rmTitle:find("Roadmap", 1, true) ~= nil,
        "DetailWindow renders Milestone Roadmap cleanly")

    -- =========================================================================
    -- 8. Writ & Waylaid Crate Tooltips, Reverse-Lookup, Legacy Perks & Ready Tracking
    -- =========================================================================
    -- 8A. Sealed Writ, Tier Rep/Gold & Reverse-Lookup Index
    local swJourneyman = PF.ReputationDatabase.GetSealedWritById(262888)
    local swExpert = PF.ReputationDatabase.GetSealedWritById(262889)
    local swArtisan = PF.ReputationDatabase.GetSealedWritById(262890)
    Assert(swJourneyman and swJourneyman.repReward == 175 and swExpert and swExpert.repReward == 225 and swArtisan and swArtisan.repReward == 300,
        "GetSealedWritById returns updated Journeyman (175), Expert (225), and Artisan (300) Sealed Writs")
    Assert(PF.ReputationDatabase.WRIT_TIER_GOLD.Journeyman == 10000
        and PF.ReputationDatabase.WRIT_TIER_GOLD.Expert == 25000
        and PF.ReputationDatabase.WRIT_TIER_GOLD.Artisan == 60000,
        "WRIT_TIER_GOLD stores updated 1g / 2g50s / 6g payouts")
    Assert(PF.ReputationDatabase.WRITS_ARE_ONE_TIME == true,
        "WRITS_ARE_ONE_TIME flag is enabled")

    local copperUses = PF.ReputationDatabase.GetSupplyUsesForItem(2770) -- Copper Ore
    Assert(copperUses and #copperUses.crates >= 1,
        "Reverse-lookup index maps Copper Ore (2770) to Waylaid Crate: Apprentice Ore")
    local shadowGogglesUses = PF.ReputationDatabase.GetSupplyUsesForItem(4373) -- Shadow Goggles
    Assert(shadowGogglesUses and #shadowGogglesUses.writs >= 1,
        "Reverse-lookup index maps Shadow Goggles (4373) to Craftsman's Writ: Shadow Goggles")

    -- 8B. Legacy Tree Perk Modifiers (0% identity, non-zero scaling & Writ-vs-Receipt crossover)
    local savedPrices = _G.PCF_DB.prices
    _G.PCF_DB.prices = {
        -- Apprentice Ore Crate (248683, base 5 Favor, silverPayout 500c):
        [248683] = { minBuyout = 500, lastUpdated = Mock.currentTime },  -- 5s crate
        [2770]   = { minBuyout = 100, lastUpdated = Mock.currentTime },  -- 20x Copper Ore = 20s -> Total 25s (5s/Favor)
        [2771]   = { minBuyout = 400, lastUpdated = Mock.currentTime },  -- 20x Tin Ore = 80s
        -- Shadow Goggles Writ (264034, base 175 Rep):
        [264034] = { minBuyout = 5000, lastUpdated = Mock.currentTime },  -- 50s writ
        [4373]   = { minBuyout = 23000, lastUpdated = Mock.currentTime }, -- 2g30s item -> Total 2g80s (160c/Rep)
    }
    Profitable_DB.settings.legacyDiplomatPercent = 0
    Profitable_DB.settings.legacyPerformanceBonusPercent = 0
    PF.ReputationEngine.InvalidateTooltipCache()

    local crateBase = PF.ReputationEngine.EvaluateWaylaidCrate(PF.ReputationDatabase.GetWaylaidCrateById(248683), { forceRefresh = true })
    Assert(crateBase ~= nil and crateBase.favorReward == 5 and crateBase.baseFavorReward == 5,
        "With 0% Legacy perks, Waylaid Crate base and effective Favor are identical (5)")
    AssertNear(crateBase.costPerFavor, 500, 1e-4, "With 0% perks, Apprentice Ore costPerFavor is 500c/Favor")
    -- Receipt conversion: 500c/Favor * 15 / 50 = 150c/Rep (beats Writ's 160c/Rep!)
    AssertNear(crateBase.receiptCostPerRep, 150, 1e-4, "With 0% perks, Receipt costPerRep is 150c/Rep")

    local writBase = PF.ReputationEngine.EvaluateCraftsmanWrit(PF.ReputationDatabase.GetCraftsmanWritById(264034), { forceRefresh = true })
    Assert(writBase ~= nil and writBase.repReward == 175 and writBase.baseRepReward == 175,
        "With 0% Legacy perks, Craftsman's Writ base and effective Rep are identical (175)")
    AssertNear(writBase.costPerRep, 160, 1e-4, "With 0% perks, Shadow Goggles Writ costPerRep is 160c/Rep")
    Assert(writBase.isOneTime == true and writBase.goldPayout == 10000,
        "Evaluated Journeyman Writ marks isOneTime=true and 1g goldPayout")

    -- Apply Diplomat +20% Rep & Performance Bonus +25% Favor
    Profitable_DB.settings.legacyDiplomatPercent = 20
    Profitable_DB.settings.legacyPerformanceBonusPercent = 25
    PF.ReputationEngine.InvalidateTooltipCache()

    local crateBoost = PF.ReputationEngine.EvaluateWaylaidCrate(PF.ReputationDatabase.GetWaylaidCrateById(248683), { forceRefresh = true })
    AssertNear(crateBoost.effectiveFavor, 6.25, 1e-4, "Performance Bonus +25% scales 5 Favor to 6.25 effective Favor")
    AssertNear(crateBoost.costPerFavor, 400, 1e-4, "Performance Bonus +25% lowers costPerFavor from 500c to 400c")
    -- Receipt: 400 * 15 / (50 * 1.2) = 100c/Rep
    AssertNear(crateBoost.receiptCostPerRep, 100, 1e-4, "Combined Diplomat +20% and Perf Bonus +25% lower Receipt costPerRep to 100c/Rep")

    local writBoost = PF.ReputationEngine.EvaluateCraftsmanWrit(PF.ReputationDatabase.GetCraftsmanWritById(264034), { forceRefresh = true })
    AssertNear(writBoost.effectiveRep, 210, 1e-4, "Diplomat +20% scales 175 Rep to 210 effective Rep")
    AssertNear(writBoost.costPerRep, 28000 / 210, 1e-4, "Diplomat +20% lowers Writ costPerRep from 160c to 133.33c")

    -- Verify Writ-vs-Receipt crossover in GetSupplyBenchmark
    -- Adjust prices so Writ is cheaper at 0% Perf Bonus, then Crate+Receipt wins once Perf Bonus is high!
    _G.PCF_DB.prices[2770] = { minBuyout = 120, lastUpdated = Mock.currentTime } -- 20x = 24s + 5s = 29s => 580c/Favor => Receipt 174c/Rep
    PF.ReputationEngine.InvalidateTooltipCache()
    local bmZero = PF.ReputationEngine.GetSupplyBenchmark({
        legacyDiplomatPercent = 0,
        legacyPerformanceBonusPercent = 0,
        forceRefresh = true,
    })
    Assert(bmZero.bestRepSource == "WRIT",
        "Benchmark prefers WRIT (160c/Rep) over Crate/Receipt (174c/Rep) at 0% Performance Bonus")

    local bmPerf = PF.ReputationEngine.GetSupplyBenchmark({
        legacyDiplomatPercent = 0,
        legacyPerformanceBonusPercent = 25,
        forceRefresh = true,
    })
    Assert(bmPerf.bestRepSource == "RECEIPT",
        "Benchmark flips to RECEIPT (139.2c/Rep) over WRIT (160c/Rep) when Performance Bonus is +25%")

    -- Restore 0% perks for tooltip line assertions
    Profitable_DB.settings.legacyDiplomatPercent = 0
    Profitable_DB.settings.legacyPerformanceBonusPercent = 0
    _G.PCF_DB.prices[2770] = { minBuyout = 100, lastUpdated = Mock.currentTime }
    PF.ReputationEngine.InvalidateTooltipCache()

    -- 8C. Waylaid Crate Tooltip Lines (Normal + Shift-Expanded + Ready in Bags)
    Mock.bagCounts = { [2770] = 20, [2771] = 3 }
    local crateLines = PF.Tooltip.BuildSupplyTooltipLines(248683, nil, "Waylaid Crate: Apprentice Ore", { isShift = false })
    Assert(crateLines and #crateLines == 2, "Waylaid Crate default tooltip is compact (2 lines)")
    Assert(crateLines[1].text:find("Crate Fill: 20x Copper Ore", 1, true) ~= nil and crateLines[1].text:find("Ready in Bags!", 1, true) ~= nil,
        "Waylaid Crate headline shows cheapest fill and (Ready in Bags!) when bags hold >= qty")
    Assert(crateLines[2].text:find("5 Favor", 1, true) ~= nil and crateLines[2].text:find("via Receipt", 1, true) ~= nil,
        "Waylaid Crate line 2 displays Favor, cost/Favor, and Receipt cost/Rep")

    local crateShiftLines = PF.Tooltip.BuildSupplyTooltipLines(248683, nil, "Waylaid Crate: Apprentice Ore", { isShift = true })
    Assert(crateShiftLines and #crateShiftLines == 4, "Waylaid Crate Shift-expanded tooltip lists all fill options")
    Assert(crateShiftLines[3].text:find("Have: 20/20", 1, true) ~= nil and crateShiftLines[4].text:find("Have: 3/20", 1, true) ~= nil,
        "Waylaid Crate Shift-expanded lines include live bag counts (Have: X/Y)")

    -- 8D. Craftsman's Writ Tooltip Lines (FILL, BUY on AH, OK, SKIP, Ready in Bags, Title fallback)
    Mock.bagCounts = {}
    local writLinesFill = PF.Tooltip.BuildSupplyTooltipLines(264034, nil, "Craftsman's Writ: Shadow Goggles", { isShift = false, isOnAH = false })
    Assert(writLinesFill and #writLinesFill == 2 and writLinesFill[2].text:find("FILL", 1, true) ~= nil,
        "Competitive Craftsman's Writ shows FILL verdict off-AH")
    local writLinesBuy = PF.Tooltip.BuildSupplyTooltipLines(264034, nil, "Craftsman's Writ: Shadow Goggles", { isShift = false, isOnAH = true })
    Assert(writLinesBuy and writLinesBuy[2].text:find("BUY", 1, true) ~= nil,
        "Competitive Craftsman's Writ shows BUY verdict on-AH")

    -- Raise Shadow Goggles price to trigger SKIP verdict
    _G.PCF_DB.prices[4373] = { minBuyout = 65000, lastUpdated = Mock.currentTime } -- 6g50s -> 400c/Rep >> 150c*1.5
    local writLinesSkip = PF.Tooltip.BuildSupplyTooltipLines(264034, nil, "Craftsman's Writ: Shadow Goggles", { isShift = false, isOnAH = false })
    Assert(writLinesSkip and writLinesSkip[2].text:find("SKIP", 1, true) ~= nil and writLinesSkip[2].text:find("Cheaper via Crate/Receipt", 1, true) ~= nil,
        "Overpriced Craftsman's Writ shows SKIP verdict with reason")

    -- When target item is in bags, verdict upgrades to FILL with (Ready in Bags!)
    Mock.bagCounts = { [4373] = 1 }
    local writLinesReady = PF.Tooltip.BuildSupplyTooltipLines(264034, nil, "Craftsman's Writ: Shadow Goggles", { isShift = false, isOnAH = false })
    Assert(writLinesReady and writLinesReady[1].text:find("Ready in Bags!", 1, true) ~= nil and writLinesReady[2].text:find("FILL", 1, true) ~= nil,
        "Craftsman's Writ with target item in bags shows (Ready in Bags!) and FILL verdict")

    -- Title-text fallback for unindexed writ ID
    local writFallback = PF.Tooltip.BuildSupplyTooltipLines(999888, nil, "Craftsman's Writ: Shadow Goggles", { isShift = false })
    Assert(writFallback and writFallback[1].text:find("Shadow Goggles", 1, true) ~= nil,
        "Craftsman's Writ resolves via tooltip title fallback when writItemId is unknown")

    -- 8E. OK verdict tier (between 1.15x and 1.50x benchmark)
    Mock.bagCounts = {}
    -- Benchmark = 150c/Rep; 1.30x = 195c/Rep => off-AH fillCost = 175 * 195 = 34125c
    _G.PCF_DB.prices[4373] = { minBuyout = 34125, lastUpdated = Mock.currentTime }
    local writLinesOK = PF.Tooltip.BuildSupplyTooltipLines(264034, nil, "Craftsman's Writ: Shadow Goggles", { isShift = false, isOnAH = false })
    Assert(writLinesOK and writLinesOK[2].text:find("OK", 1, true) ~= nil,
        "Mid-efficiency Craftsman's Writ (1.30x benchmark) shows OK verdict")

    -- 8F. Sealed Writ Tooltip Lines
    Profitable_DB.settings.legacyDiplomatPercent = 20
    local sealedLines = PF.Tooltip.BuildSupplyTooltipLines(262889, nil, "Sealed Expert's Writ", { isShift = false })
    Assert(sealedLines and #sealedLines == 2 and sealedLines[1].text:find("Expert", 1, true) ~= nil and sealedLines[1].text:find("+270 Rep", 1, true) ~= nil,
        "Sealed Expert's Writ tooltip scales 225 base Rep to +270 Rep with Diplomat +20%")
    Profitable_DB.settings.legacyDiplomatPercent = 0

    -- 8F2. One-Time Writ Completion Tracking (QUEST_TURNED_IN, IsQuestFlaggedCompleted, exclusion & COMPLETED tooltip)
    Assert(PF.IsWritCompleted(264034) == false, "Shadow Goggles writ starts uncompleted")
    local recorded = PF.HandleQuestTurnedIn(99901, "Craftsman's Writ: Shadow Goggles")
    Assert(recorded == true and PF.IsWritCompleted(264034) == true and PF.IsWritCompleted("Craftsman's Writ: Shadow Goggles") == true,
        "HandleQuestTurnedIn records one-time Craftsman's Writ completion by ID and name")
    local excludedAfterDone = PF.ReputationEngine.FindTopCraftsmanWrits({ topCount = 10 })
    local foundDone = false
    for _, w in ipairs(excludedAfterDone) do
        if w.writItemId == 264034 then foundDone = true end
    end
    Assert(not foundDone, "Completed writ is excluded from FindTopCraftsmanWrits")
    local completedLines = PF.Tooltip.BuildSupplyTooltipLines(264034, nil, "Craftsman's Writ: Shadow Goggles", { isShift = false })
    Assert(completedLines and completedLines[2].text:find("COMPLETED", 1, true) ~= nil and completedLines[2].text:find("Already turned in", 1, true) ~= nil,
        "Completed writ displays red COMPLETED (Already turned in) badge in tooltip")
    PF.MarkWritCompleted(264034, false)
    Assert(PF.IsWritCompleted(264034) == false, "MarkWritCompleted(id, false) clears completion flag")

    -- C_QuestLog.IsQuestFlaggedCompleted integration
    local origCQuestLog = _G.C_QuestLog
    _G.C_QuestLog = {
        IsQuestFlaggedCompleted = function(qId) return qId == 77777 end,
    }
    Assert(PF.IsWritCompleted({ writItemId = 264048, questId = 77777 }) == true,
        "IsWritCompleted respects C_QuestLog.IsQuestFlaggedCompleted when questId is known")
    _G.C_QuestLog = origCQuestLog

    -- 8G. Material Reverse-Lookup (Cheapest fill default, non-cheapest Shift-only)
    local copperRevLines = PF.Tooltip.BuildSupplyTooltipLines(2770, nil, "Copper Ore", { isShift = false })
    Assert(copperRevLines and #copperRevLines == 1 and copperRevLines[1].text:find("Cheapest fill for Waylaid Crate: Apprentice Ore", 1, true) ~= nil,
        "Cheapest crate fill (Copper Ore) shows 1-line Supply Use hint by default")
    local tinRevNormal = PF.Tooltip.BuildSupplyTooltipLines(2771, nil, "Tin Ore", { isShift = false })
    Assert(tinRevNormal == nil,
        "Non-cheapest crate fill (Tin Ore) stays hidden when Shift is not held")
    local tinRevShift = PF.Tooltip.BuildSupplyTooltipLines(2771, nil, "Tin Ore", { isShift = true })
    Assert(tinRevShift and #tinRevShift == 1 and tinRevShift[1].text:find("Fill option for Waylaid Crate: Apprentice Ore", 1, true) ~= nil,
        "Non-cheapest crate fill (Tin Ore) shows hint when Shift is held")

    -- 8H. Coexistence with DE tooltip on disenchantable green Writ target item (Shadow Goggles 4373)
    local tt = _G.GameTooltip
    tt:ClearLines()
    tt:AddLine("Shadow Goggles")
    tt.itemName = "Shadow Goggles"
    tt.itemLink = "|cff1eff00|Hitem:4373:0:0:0:0:0:0:0|h[Shadow Goggles]|h|r"
    Profitable_DB.settings.showDisenchantTooltip = true
    Profitable_DB.settings.showSupplyMatTooltip = true
    Profitable_DB.settings.showWritCrateTooltip = true
    Profitable_DB.itemCache = Profitable_DB.itemCache or {}
    Profitable_DB.itemCache[4373] = {
        name = "Shadow Goggles", quality = 2, itemLevel = 25, classID = 4, invType = "INVTYPE_HEAD", vendorSell = 500,
    }
    PF.Tooltip.OnTooltipSetItem(tt)
    local sawDE, sawSupply = false, false
    for _, line in ipairs(tt.lines) do
        if line:find("^DE  Price:") then sawDE = true end
        if line:find("Supply Use:", 1, true) then sawSupply = true end
    end
    Assert(sawDE and sawSupply, "Disenchantable green Writ target (Shadow Goggles) renders both DE Price and Supply Use lines cleanly")
    local lineCountBefore = #tt.lines
    PF.Tooltip.OnTooltipSetItem(tt)
    Assert(#tt.lines == lineCountBefore, "Repeated OnTooltipSetItem updates DE + Supply lines in-place without duplication")
    local supplyFS = _G["GameTooltipTextLeft" .. lineCountBefore]
    tt:ClearLines()
    if supplyFS and supplyFS.GetFont then
        local _, restoredH = supplyFS:GetFont()
        Assert(restoredH == 12, "ClearLines restores font size on Supply Use FontString")
    end

    -- Independent toggle: showSupplyMatTooltip = false suppresses material hint without hiding DE
    Profitable_DB.settings.showSupplyMatTooltip = false
    tt:ClearLines()
    tt:AddLine("Shadow Goggles")
    tt.itemName = "Shadow Goggles"
    tt.itemLink = "|cff1eff00|Hitem:4373:0:0:0:0:0:0:0|h[Shadow Goggles]|h|r"
    PF.Tooltip.OnTooltipSetItem(tt)
    local sawDE2, sawSupply2 = false, false
    for _, line in ipairs(tt.lines) do
        if line:find("^DE  Price:") then sawDE2 = true end
        if line:find("Supply Use:", 1, true) then sawSupply2 = true end
    end
    Assert(sawDE2 and not sawSupply2, "Setting showSupplyMatTooltip=false suppresses Supply Use line while keeping DE line")
    Profitable_DB.settings.showSupplyMatTooltip = true
    tt:ClearLines()

    -- 8I. [Ready] tag in SideWindow Reputation tab & DetailWindow + Options UI controls
    Mock.bagCounts = { [2770] = 20 }
    PF.ReputationEngine.FindTopPlaysForProvider("SUPPLY_FACTION", { forceRefresh = true })
    PF.SideWindow.SetTab("REPUTATION")
    PF.SideWindow.Refresh()
    local crateRowText = sf.repCurrencyButtons[1].mainText and sf.repCurrencyButtons[1].mainText:GetText() or ""
    Assert(crateRowText:find("%[Ready%]") ~= nil, "SideWindow Reputation tab displays [Ready] tag when crate fill mats are in bags")
    sf.repCurrencyButtons[1]:Click()
    local dwReadyTitle = PF.DetailWindow.frame.titleText and PF.DetailWindow.frame.titleText:GetText() or ""
    Assert(dwReadyTitle:find("%[Ready%]") ~= nil, "DetailWindow displays [Ready] tag when crate fill mats are in bags")

    PF.SideWindow.ToggleSettingsWindow()
    Assert(_G.PF_SettingRow_WritCrateTooltip ~= nil and _G.PF_SettingRow_SupplyMatTooltip ~= nil,
        "Options window creates Writ/Crate and Supply Material tooltip toggles")
    Assert(_G.PF_SettingsDiplomatInput ~= nil and _G.PF_SettingsPerfBonusInput ~= nil and _G.PF_SettingsLegacyApplyButton ~= nil,
        "Options window creates Legacy Tree perk inputs (Diplomat % and Performance Bonus %)")
    PF.SideWindow.SetLegacyPerks(15, 25, true)
    Assert(Profitable_DB.settings.legacyDiplomatPercent == 15 and Profitable_DB.settings.legacyPerformanceBonusPercent == 25,
        "SetLegacyPerks persists Diplomat % and Performance Bonus % settings")
    if _G.PF_SettingsWindow and _G.PF_SettingsWindow.Hide then
        _G.PF_SettingsWindow:Hide()
    end

    _G.PCF_DB.prices = savedPrices
    Profitable_DB.settings.legacyDiplomatPercent = 0
    Profitable_DB.settings.legacyPerformanceBonusPercent = 0
    PF.ReputationEngine.InvalidateTooltipCache()

    PF.DetailWindow.frame:Hide()
    sf:Hide()

    -- Restore globals cleanly
    _G.GetNumSkillLines = origGetNumSkillLines
    _G.GetSkillLineInfo = origGetSkillLineInfo
    _G.GetProfessions = origGetProfessions
    _G.GetProfessionInfo = origGetProfessionInfo
    _G.GetTradeSkillLine = origGetTradeSkillLine
    Mock.bagCounts = origBagCounts
    _G.UnitFactionGroup = origFaction
    _G.GetMoney = origMoney
    _G.PCF_DB = origPCF
    _G.Profitable_DB = origDB
    PF.LoadConfig(origDB)
end
