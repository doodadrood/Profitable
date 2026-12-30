local PF = _G.PF or {}
_G.PF = PF
_G.Profitable = PF

function PF.IsSecret(val)
    if val == nil then return false end
    if _G.issecretvalue then
        local ok, isSec = pcall(_G.issecretvalue, val)
        if ok and isSec then
            return true
        end
    end
    if _G.canaccessvalue then
        local ok, canAccess = pcall(_G.canaccessvalue, val)
        if ok and not canAccess then
            return true
        end
    end
    return false
end

Profitable_DB = Profitable_DB or {}
_G.Profitable_DB = Profitable_DB

local MILESTONES = { 75, 150, 225, 300 }

local defaultConfig = {
    version = 5,
    settings = {
        enabled = true,
        activeTab = "PROFIT",                    -- "PROFIT" | "LEVELING" | "REPUTATION"
        ahCutRate = 0.05,                        -- Standard 5% faction AH cut (auto-switches to 15% at Neutral AH)
        deductExpectedDeposit = true,            -- Deduct expected AH deposit risk for slow-moving gear on Craft & AH
        maxCalculationSeconds = 90,              -- 1.5 minute calculation/verification cap
        extremeProfitMultiplier = 2.0,           -- Keep finishing verification if candidate is >= 2x current #1 profit
        extremeGraceSeconds = 30,                -- Extra seconds allowed for an extremely profitable play
        topCount = 5,                            -- Number of top plays to display
        verifyCandidateCount = 10,               -- Number of top candidates to double-check on live AH
        minProfitCopper = 100,                   -- Minimum 1 silver total profit to list
        minROIPercent = 5,                       -- Minimum 5% ROI to avoid tying up all gold for pennies
        maxAHCraftUnits = 20,                    -- Cap per-play crafted units for fast-moving AH trade goods/consumables
        maxAHGearUnits = 3,                      -- Cap per-play crafted units for slow-moving AH armor/weapons
        maxDEUnits = 30,                         -- Cap per-play DE units for dust/essence plays
        maxShardDEUnits = 8,                     -- Cap per-play DE units when primary target is a Shard/Crystal
        maxVendorUnits = 200,                    -- Vendor plays have infinite demand, capped only by AH supply & gold
        includeAllCharRecipes = false,           -- false = only current logged-in character's recipes
        includeSkillMatchedBaselineRecipes = true, -- Use built-in recipe DB matching character skill rank
        includeTrainerRecommendations = true,    -- Surface high-profit recipes learnable at trainer/vendor
        trainerSkillLookahead = 25,              -- Look ahead up to +25 skill points for trainer recipe recommendations
        enableVendorArbitrageAlerts = true,      -- Alert when an NPC vendor has limited-stock items profitable on AH
        assumeCanDisenchant = true,              -- Include Disenchant plays (Buy & DE and Craft & DE)
        showDisenchantTooltip = true,            -- Show average DE price & material breakdown on item tooltips
        showWritCrateTooltip = true,             -- Show fill cost, efficiency, and BUY/FILL/SKIP verdict on Waylaid Crates & Writs
        showSupplyMatTooltip = true,             -- Show subtle reverse-lookup line on materials used in Crates/Writs
        showCraftPlays = true,                   -- Include Crafting plays (Craft & AH and Craft & Vendor)
        showVendorPlays = true,                  -- Include direct AH -> NPC Vendor arbitrage plays
        profitSkillUpsOnly = false,              -- Optional Profit-tab filter: only crafting plays that also grant skill-ups
        buyoutOnly = true,                       -- Strictly exclude bid-only AH listings without a buyout price
        useIntermediateCrafting = true,          -- Consider smelting ore->bars / cloth->bolts when cheaper than buying bar/bolt
        useHistoricalSpikeGuard = true,          -- Cap spiked exit prices using SQLite 14-day median when MarketFeed is present
        maxSpikeMultiplier = 2.0,                -- Flag/cap when live exit price exceeds 2.0x 14-day median
        spikeCapMultiplier = 1.25,               -- Cap estimated exit revenue to 1.25x 14-day median
        minHistoricalSamples = 3,                -- Require >= 3 hourly snapshots before enforcing spike cap
        mirrorFeedToPCF = true,                  -- Softly fill missing/older PCF_DB prices from MarketFeed when both are active
        marketFeedVerifySkipSeconds = 0,         -- 0 = always live-verify top plays at AH even when MarketFeed is loaded
        showSideWindow = true,
        priceSource = "AUTO",                    -- "AUTO" (freshest of PCF/Auctionator/Feed), "PCF", or "AUCTIONATOR"
        minimap = { hide = false, minimapPos = 220 }, -- LibDBIcon-1.0 compatible minimap button state
        autoSnoozeOnCraft = true,                -- Auto-snooze a crafting play for 12h after crafting its item
        snoozeDurationSeconds = 86400,           -- Default manual snooze duration (24 hours)
        craftAutoSnoozeSeconds = 43200,          -- Auto-snooze duration after crafting (12 hours)
        onboardingDismissed = false,             -- Show welcome/AH-scan popup on startup until user clicks OK / Got It
        staleDataThresholdSeconds = 86400,       -- Require a fresh AH scan when cached data is older than 24 hours
        customBudgetCopper = 0,                  -- 0 = Auto (use full character gold); >0 = cap spending budget (in copper)

        -- Leveling Tab settings (integrated from Leveling Lad)
        levelingTargetMode = "MILESTONE",        -- "PLUS5" | "PLUS10" | "MILESTONE" | "CUSTOM"
        levelingTargetSkillRank = 0,             -- 0 = auto next milestone (75/150/225/300); >0 = explicit target skill
        levelingCustomTargetSkill = 75,          -- Used when levelingTargetMode == "CUSTOM"
        levelingSelectedProfession = nil,        -- Active skillLine ID or profession name (nil = auto-detect)
        levelingRecoveryMode = "VENDOR",         -- "VENDOR" | "AH" | "DE" | "NONE"
        levelingProfitableOnly = false,          -- Only show leveling plays with netCost <= 0 (profitable or break-even)
        levelingRiskTolerance = "SAFE",          -- "SAFE" | "BALANCED" | "AGGRESSIVE"
        includeTrainerRecipes = true,            -- Look ahead to verified trainer-taught recipes in Leveling tab
        includeVendorArbitrage = true,           -- Price unlimited NPC vendor reagents at vendor rates in Leveling & Rep
        autoScanProfession = true,               -- Auto-sync active TradeSkill window outside AH when recipes need scanning

        -- Reputation & Currency Tab settings (extensible provider registry)
        repSelectedProvider = "SUPPLY_FACTION",  -- "ALL" or specific provider id (e.g. "SUPPLY_FACTION")
        repGoalKind = "REPUTATION",              -- "REPUTATION" | "CURRENCY"
        repReputationGoal = 500,                 -- Default reputation goal amount
        repTargetStanding = "REVERED",           -- Default rep planner goal standing
        repCurrencyGoal = 50,                    -- Default currency planner goal (e.g. +50 Merchant's Favor)
        legacyDiplomatPercent = 0,               -- Legacy Tree Diplomat reputation bonus % (e.g. 0 to 25)
        legacyPerformanceBonusPercent = 0,       -- Legacy Tree Performance Bonus expected extra Merchant's Favor %
    },
    charRecipes = {},     -- [charKey] = { [recipeKey] = recipeTable }
    charMeta = {},        -- [charKey] = { name, realm, faction, lastSeen }
    charSkills = {},      -- [charKey] = { [skillLine] = { name, rank, maxRank, skillLine } }
    charProfScans = {},   -- [charKey] = { [skillLine] = { scannedAt, scannedRank, recipeCount, needsRescan } }
    trainerRecipes = {},  -- [skillLine] = { [nameLower] = { name, minSkill, trainerCost, outputItemId } }
    vendorBuyPrices = {}, -- [itemId] = copperPrice (learned dynamically from vendors + static DB)
    vendorAlerts = {},    -- Recent limited-supply vendor arbitrage opportunities found at NPCs
    nonVendorableItems = {}, -- [itemId] = true (items rejected by NPC vendors despite non-zero GetItemInfo sellPrice)
    itemCache = {},       -- [itemId] = { name, link, quality, itemLevel, classID, subClassID, invType, texture, vendorSell }
    orderBookCache = {},        -- [itemId] = { timestamp = 0, listings = { { unitPrice = 0, quantity = 0 }, ... } }
    lastTopPlays = {},          -- Cached top 5 profitable opportunities from most recent run
    lastHonorableMentions = {}, -- Cached honorable mention plays (Top Craft & Top Vendor)
    lastLevelingPlays = {},     -- Cached top 5 leveling plays
    lastRoadmap = nil,          -- Cached multi-step milestone roadmap
    lastReputationPlays = nil,  -- Cached top Reputation & Currency plays (per provider / active view)
    activePlay = nil,           -- Currently tracked play in DetailWindow (profit, leveling, roadmap, or rep/currency)
    purchasedInMail = {},       -- [charKey] = { [itemId] = { count = 0, updatedAt = 0, lastBagCount = 0 } }
    snoozedPlays = {},          -- [snoozeKey] = { key, tab, itemId, recipeId, itemName, itemLink, actionType, actionLabel, snoozedAt, expiresAt, reason }
    completedWrits = {},        -- [charKey] = { [key] = { writItemId, writName, targetItemName, completedAt } }
}

local function ApplyDefaults(target, defaults)
    for key, value in pairs(defaults) do
        if type(value) == "table" then
            if type(target[key]) ~= "table" then
                target[key] = {}
            end
            ApplyDefaults(target[key], value)
        elseif target[key] == nil then
            target[key] = value
        end
    end
end

function PF.GetCharacterName()
    return (_G.UnitName and _G.UnitName("player")) or "Player"
end

function PF.GetCharacterRealm()
    return (_G.GetRealmName and _G.GetRealmName()) or "Forever"
end

function PF.GetCharacterFaction()
    if not _G.UnitFactionGroup then return nil end
    local ok, faction = pcall(_G.UnitFactionGroup, "player")
    if ok and type(faction) == "string" and faction ~= "" and faction ~= "Neutral" then
        return faction
    end
    return nil
end

function PF.GetCharacterKey()
    return string.format("%s-%s", tostring(PF.GetCharacterName()), tostring(PF.GetCharacterRealm()))
end

function PF.ParseCharacterKey(charKey)
    if type(charKey) ~= "string" or charKey == "" then
        return "Unknown", nil
    end
    local name, realm = charKey:match("^(.+)%-([^%-]+)$")
    if name and realm then
        return name, realm
    end
    return charKey, nil
end

function PF.RecordCurrentCharacterMeta()
    if type(Profitable_DB) ~= "table" then return nil end
    Profitable_DB.charMeta = Profitable_DB.charMeta or {}
    local charKey = PF.GetCharacterKey()
    local existing = type(Profitable_DB.charMeta[charKey]) == "table" and Profitable_DB.charMeta[charKey] or {}
    local faction = PF.GetCharacterFaction() or existing.faction
    local meta = {
        name = PF.GetCharacterName(),
        realm = PF.GetCharacterRealm(),
        faction = faction,
        lastSeen = (_G.time and _G.time()) or 0,
    }
    Profitable_DB.charMeta[charKey] = meta
    return meta
end

function PF.IsCharacterMailable(charKey)
    if type(charKey) ~= "string" or charKey == "" then
        return false
    end
    if charKey == PF.GetCharacterKey() then
        return true
    end
    local meta = Profitable_DB and type(Profitable_DB.charMeta) == "table" and Profitable_DB.charMeta[charKey] or nil
    local _, parsedRealm = PF.ParseCharacterKey(charKey)
    local targetRealm = (type(meta) == "table" and type(meta.realm) == "string" and meta.realm ~= "") and meta.realm or parsedRealm
    local curRealm = PF.GetCharacterRealm()
    if targetRealm and curRealm and targetRealm:lower() ~= curRealm:lower() then
        return false
    end
    local targetFaction = type(meta) == "table" and meta.faction or nil
    local curFaction = PF.GetCharacterFaction()
    if targetFaction and curFaction and targetFaction ~= curFaction then
        return false
    end
    return true
end

-- Parses user budget input into copper.
-- Accepts: "", "0", "auto", "all", "reset", "off" -> 0 (use full player gold)
--          Plain gold numbers like "10" or "10.5" -> 100000 / 105000 copper
--          Currency strings like "10g", "10g 50s", "50s", "2g 5s 25c" -> exact copper
-- Returns copper (number >= 0) or nil if input cannot be parsed.
function PF.ParseGoldToCopper(input)
    if input == nil then return 0 end
    if type(input) == "number" then
        if input ~= input or input < 0 or input >= math.huge then return nil end
        return math.floor(input + 0.5)
    end
    if type(input) ~= "string" then return nil end
    local trimmed = input:lower():match("^%s*(.-)%s*$") or ""
    if trimmed == "" or trimmed == "0" or trimmed == "auto" or trimmed == "all" or trimmed == "reset" or trimmed == "off" or trimmed == "none" then
        return 0
    end

    -- Plain numeric gold value (e.g. "10" -> 10g, "12.5" -> 12g 50s)
    local plainNum = tonumber(trimmed)
    if plainNum then
        if plainNum < 0 or plainNum >= math.huge then return nil end
        return math.floor((plainNum * 10000) + 0.5)
    end

    -- Explicit g / s / c tokens (e.g. "10g 50s", "50s", "1g 25s 50c")
    local remainder = trimmed:gsub("%s+", "")
    local total = 0
    local matchedAny = false
    local g = remainder:match("(%d+%.?%d*)g")
    if g then
        total = total + math.floor((tonumber(g) * 10000) + 0.5)
        remainder = remainder:gsub("%d+%.?%d*g", "", 1)
        matchedAny = true
    end
    local s = remainder:match("(%d+%.?%d*)s")
    if s then
        total = total + math.floor((tonumber(s) * 100) + 0.5)
        remainder = remainder:gsub("%d+%.?%d*s", "", 1)
        matchedAny = true
    end
    local c = remainder:match("(%d+)c")
    if c then
        total = total + math.floor(tonumber(c))
        remainder = remainder:gsub("%d+c", "", 1)
        matchedAny = true
    end

    if matchedAny and remainder == "" then
        return math.max(0, total)
    end
    return nil
end

-- Returns: effectiveBudgetCopper, isCapped, playerGoldCopper, customBudgetCopper
-- Defaults to full current character gold when customBudgetCopper == 0.
-- When a custom budget cap is set, caps to min(playerGold, customBudgetCopper).
function PF.GetEffectiveBudget(budgetOverride)
    local playerGold = (PF.Formatter and PF.Formatter.GetPlayerGold and PF.Formatter.GetPlayerGold()) or 0
    if type(budgetOverride) == "number" then
        local ov = math.max(0, math.floor(budgetOverride))
        if ov > 0 then
            return ov, true, playerGold, ov
        end
        return playerGold, false, playerGold, 0
    end
    local custom = Profitable_DB and Profitable_DB.settings and tonumber(Profitable_DB.settings.customBudgetCopper) or 0
    custom = math.max(0, math.floor(custom))
    if custom > 0 then
        return math.min(playerGold, custom), true, playerGold, custom
    end
    return playerGold, false, playerGold, 0
end

-- Returns the next classic profession bracket milestone (75, 150, 225, 300) strictly above currentSkill.
function PF.GetNextMilestone(currentSkill, maxRank)
    currentSkill = math.max(0, math.floor(tonumber(currentSkill) or 1))
    for _, m in ipairs(MILESTONES) do
        if currentSkill < m then
            return m
        end
    end
    if type(maxRank) == "number" and maxRank > currentSkill then
        return math.floor(maxRank)
    end
    return 300
end

-- Resolves the effective target skill rank from settings or an explicit override.
function PF.GetTargetSkill(currentSkill, maxRank, targetOverride)
    currentSkill = math.max(1, math.floor(tonumber(currentSkill) or 1))
    local ceiling = math.max(300, math.floor(tonumber(maxRank) or 300))

    if type(targetOverride) == "number" and targetOverride > currentSkill then
        return math.min(ceiling, math.floor(targetOverride))
    end

    local settings = (Profitable_DB and Profitable_DB.settings) or {}
    local mode = settings.levelingTargetMode or "MILESTONE"
    local explicit = tonumber(settings.levelingTargetSkillRank) or 0

    if mode == "PLUS5" then
        return math.min(ceiling, currentSkill + 5)
    elseif mode == "PLUS10" then
        return math.min(ceiling, currentSkill + 10)
    elseif mode == "CUSTOM" then
        local custom = tonumber(settings.levelingCustomTargetSkill) or explicit
        if custom and custom > currentSkill then
            return math.min(ceiling, math.floor(custom))
        end
        return math.min(ceiling, currentSkill + 5)
    end

    if explicit > currentSkill then
        return math.min(ceiling, math.floor(explicit))
    end
    return math.min(ceiling, PF.GetNextMilestone(currentSkill, maxRank))
end

-- Clears a stale active leveling play when the user changes their target skill goal.
function PF.SyncActivePlayWithGoal(explicitNewGoal)
    local newGoal = tonumber(explicitNewGoal)
    if type(Profitable_DB) == "table" and type(Profitable_DB.activePlay) == "table" then
        local ap = Profitable_DB.activePlay
        if ap.playKind == "LEVELING" or ap.playKind == "ROADMAP" or ap.isRoadmap or (ap.pointsGained and ap.expectedCrafts) then
            if not newGoal then
                local rank, maxRank = 1, 300
                if PF.RecipeScanner and PF.RecipeScanner.GetProfessionSkill then
                    local r, m = PF.RecipeScanner.GetProfessionSkill(ap.skillLine or ap.profession)
                    rank = r or ap.liveSkill or ap.startSkill or 1
                    maxRank = m or 300
                end
                newGoal = PF.GetTargetSkill(rank, maxRank)
            end
            local detailShown = PF.DetailWindow and PF.DetailWindow.frame
                and (not PF.DetailWindow.frame.IsShown or PF.DetailWindow.frame:IsShown())
            local trackedGoal = ap.goalTargetSkill or ap.requestedTargetSkill or ap.reachedSkill or ap.targetSkill
            if not detailShown or trackedGoal ~= newGoal then
                Profitable_DB.activePlay = nil
            end
        end
    end
    if PF.DetailWindow and PF.DetailWindow.ClearStaleLevelingPlay then
        PF.DetailWindow.ClearStaleLevelingPlay(newGoal)
    end
end

-- Returns 0.15 (15%) if at a Neutral Auction House (Booty Bay / Gadgetzan / Everlook),
-- otherwise returns the configured faction AH cut rate (default 0.05 = 5%).
function PF.GetEffectiveAHCutRate()
    if _G.GetAuctionHouseDepositRate then
        local ok, depRate = pcall(_G.GetAuctionHouseDepositRate)
        if ok and type(depRate) == "number" and depRate > 5 then
            return 0.15
        end
    end
    local configured = Profitable_DB and Profitable_DB.settings and Profitable_DB.settings.ahCutRate
    if type(configured) == "number" and configured >= 0 and configured < 1 then
        return configured
    end
    return 0.05
end

function PF.FormatAgeShort(ageSeconds)
    if type(ageSeconds) ~= "number" or ageSeconds < 0 or ageSeconds >= math.huge then
        return "never"
    end
    local secs = math.floor(ageSeconds)
    if secs >= 86400 then
        local d = math.floor(secs / 86400)
        local h = math.floor((secs % 86400) / 3600)
        return string.format("%dd %dh", d, h)
    elseif secs >= 3600 then
        local h = math.floor(secs / 3600)
        local m = math.floor((secs % 3600) / 60)
        return string.format("%dh %dm", h, m)
    elseif secs >= 60 then
        return string.format("%dm", math.floor(secs / 60))
    end
    return "0m"
end

function PF.GetPriceSourceMode()
    local raw = Profitable_DB and Profitable_DB.settings and Profitable_DB.settings.priceSource
    if type(raw) == "string" then
        local upper = raw:upper()
        if upper == "PCF" or upper == "AUCTIONATOR" or upper == "AUTO" then
            return upper
        end
    end
    return "AUTO"
end

-- Computes a canonical snooze key for a candidate or opportunity.
-- Aggregated BUY_DE plays snooze by target enchanting material ("DE_MAT:<id>");
-- Crafting & Vendor plays snooze by item ("ITEM:<id>"), hiding all strategies for that item.
function PF.GetSnoozeKey(oppOrCandidate)
    if type(oppOrCandidate) == "string" and oppOrCandidate ~= "" then
        return oppOrCandidate
    end
    if type(oppOrCandidate) == "number" and oppOrCandidate > 0 then
        return "ITEM:" .. tostring(math.floor(oppOrCandidate))
    end
    if type(oppOrCandidate) ~= "table" then
        return nil
    end
    if oppOrCandidate.actionType == "BUY_DE" then
        local matId = oppOrCandidate.targetMatId
        if not matId and oppOrCandidate.deBreakdown and oppOrCandidate.deBreakdown.primaryMat then
            local pm = oppOrCandidate.deBreakdown.primaryMat
            matId = pm.sellItemId or pm.itemId
        end
        if matId and matId > 0 then
            return "DE_MAT:" .. tostring(math.floor(matId))
        end
    end
    if type(oppOrCandidate.itemId) == "number" and oppOrCandidate.itemId > 0 then
        return "ITEM:" .. tostring(math.floor(oppOrCandidate.itemId))
    end
    return oppOrCandidate.endResultKey or oppOrCandidate.id
end

function PF.GetLevelingSnoozeKey(playOrRecipe)
    if type(playOrRecipe) == "string" and playOrRecipe ~= "" then
        return playOrRecipe
    end
    if type(playOrRecipe) == "number" and playOrRecipe > 0 then
        return "LEVEL_RECIPE:" .. tostring(math.floor(playOrRecipe))
    end
    if type(playOrRecipe) ~= "table" then
        return nil
    end

    local rId = playOrRecipe.recipeId or (playOrRecipe.recipe and playOrRecipe.recipe.recipeId)
    if type(rId) == "number" and rId > 0 then
        return "LEVEL_RECIPE:" .. tostring(math.floor(rId))
    end

    local outId = playOrRecipe.outputItemId or (playOrRecipe.recipe and playOrRecipe.recipe.outputItemId)
    if type(outId) == "number" and outId > 0 then
        return "LEVEL_ITEM:" .. tostring(math.floor(outId))
    end

    local rName = playOrRecipe.recipeName or playOrRecipe.name or (playOrRecipe.recipe and playOrRecipe.recipe.name)
    local sLine = playOrRecipe.skillLine or (playOrRecipe.recipe and playOrRecipe.recipe.skillLine) or 0
    if type(rName) == "string" and rName ~= "" then
        return string.format("LEVEL_NAME:%s:%s", tostring(sLine), rName:lower())
    end
    return nil
end

function PF.IsLevelingPlaySnoozed(playOrRecipe, nowOverride)
    local snoozed = Profitable_DB and Profitable_DB.snoozedPlays
    if type(snoozed) ~= "table" or next(snoozed) == nil then
        return false, nil
    end
    local key = PF.GetLevelingSnoozeKey(playOrRecipe)
    local entry = key and snoozed[key] or nil
    if not entry and type(playOrRecipe) == "table" then
        local outId = playOrRecipe.outputItemId or (playOrRecipe.recipe and playOrRecipe.recipe.outputItemId)
        if type(outId) == "number" and outId > 0 then
            entry = snoozed["LEVEL_ITEM:" .. tostring(math.floor(outId))]
        end
    end
    if type(entry) ~= "table" then
        return false, nil
    end
    local now = (type(nowOverride) == "number") and nowOverride or ((_G.time and _G.time()) or 0)
    if type(entry.expiresAt) == "number" and entry.expiresAt > 0 and now >= entry.expiresAt then
        snoozed[entry.key or key] = nil
        return false, nil
    end
    return true, entry
end

function PF.SnoozeLevelingPlay(playOrRecipe, durationSeconds, reason)
    local key = PF.GetLevelingSnoozeKey(playOrRecipe)
    if not key then
        return nil
    end
    Profitable_DB = Profitable_DB or {}
    Profitable_DB.snoozedPlays = Profitable_DB.snoozedPlays or {}

    local now = (_G.time and _G.time()) or 0
    local defaultDur = (Profitable_DB.settings and tonumber(Profitable_DB.settings.snoozeDurationSeconds)) or 86400
    local dur = (durationSeconds == nil) and defaultDur or math.max(0, math.floor(tonumber(durationSeconds) or 0))
    local expiresAt = (dur > 0) and (now + dur) or 0

    local rId = (type(playOrRecipe) == "table") and (playOrRecipe.recipeId or (playOrRecipe.recipe and playOrRecipe.recipe.recipeId)) or nil
    local outId = (type(playOrRecipe) == "table") and (playOrRecipe.outputItemId or (playOrRecipe.recipe and playOrRecipe.recipe.outputItemId)) or nil
    local itemName = (type(playOrRecipe) == "table") and (playOrRecipe.recipeName or playOrRecipe.name or (playOrRecipe.recipe and playOrRecipe.recipe.name)) or nil
    local itemLink = (type(playOrRecipe) == "table") and (playOrRecipe.outputLink or playOrRecipe.itemLink) or nil
    local profession = (type(playOrRecipe) == "table") and (playOrRecipe.profession or (playOrRecipe.recipe and playOrRecipe.recipe.profession)) or nil
    local skillLine = (type(playOrRecipe) == "table") and (playOrRecipe.skillLine or (playOrRecipe.recipe and playOrRecipe.recipe.skillLine)) or nil

    if not itemName and outId and PF.VendorDatabase and PF.VendorDatabase.GetItemMetadata then
        local meta = PF.VendorDatabase.GetItemMetadata(outId, itemLink, true)
        itemName = meta and meta.name
    end

    local entry = {
        key = key,
        tab = "LEVELING",
        recipeId = rId,
        outputItemId = outId,
        itemId = outId,
        itemName = itemName or key,
        itemLink = itemLink,
        profession = profession,
        skillLine = skillLine,
        actionType = "LEVELING",
        actionLabel = profession and ("Level " .. profession) or "Leveling",
        snoozedAt = now,
        expiresAt = expiresAt,
        durationSeconds = dur,
        reason = reason or ((dur == 0) and "permanent" or "manual"),
    }
    Profitable_DB.snoozedPlays[key] = entry
    return entry
end

function PF.PruneExpiredSnoozes(nowOverride)
    if not Profitable_DB or type(Profitable_DB.snoozedPlays) ~= "table" then
        return 0
    end
    local now = (type(nowOverride) == "number") and nowOverride or ((_G.time and _G.time()) or 0)
    local pruned = 0
    for key, entry in pairs(Profitable_DB.snoozedPlays) do
        if type(entry) ~= "table" then
            Profitable_DB.snoozedPlays[key] = nil
            pruned = pruned + 1
        elseif type(entry.expiresAt) == "number" and entry.expiresAt > 0 and now >= entry.expiresAt then
            Profitable_DB.snoozedPlays[key] = nil
            pruned = pruned + 1
        end
    end
    return pruned
end

function PF.IsPlaySnoozed(oppOrCandidate, nowOverride)
    local snoozed = Profitable_DB and Profitable_DB.snoozedPlays
    if type(snoozed) ~= "table" or next(snoozed) == nil then
        return false, nil
    end
    local key = PF.GetSnoozeKey(oppOrCandidate)
    if not key then
        return false, nil
    end
    local entry = snoozed[key]
    if type(entry) ~= "table" then
        return false, nil
    end
    local now = (type(nowOverride) == "number") and nowOverride or ((_G.time and _G.time()) or 0)
    if type(entry.expiresAt) == "number" and entry.expiresAt > 0 and now >= entry.expiresAt then
        snoozed[key] = nil
        return false, nil
    end
    return true, entry
end

-- Snoozes a play for durationSeconds (nil -> default 24h; 0 -> permanent).
function PF.SnoozePlay(oppOrCandidate, durationSeconds, reason)
    local key = PF.GetSnoozeKey(oppOrCandidate)
    if not key then
        return nil
    end
    Profitable_DB = Profitable_DB or {}
    Profitable_DB.snoozedPlays = Profitable_DB.snoozedPlays or {}

    local now = (_G.time and _G.time()) or 0
    local defaultDur = (Profitable_DB.settings and tonumber(Profitable_DB.settings.snoozeDurationSeconds)) or 86400
    local dur = (durationSeconds == nil) and defaultDur or math.max(0, math.floor(tonumber(durationSeconds) or 0))
    local expiresAt = (dur > 0) and (now + dur) or 0

    local itemId = (type(oppOrCandidate) == "table") and (oppOrCandidate.targetMatId and oppOrCandidate.actionType == "BUY_DE" and oppOrCandidate.targetMatId or oppOrCandidate.itemId) or nil
    local itemName = (type(oppOrCandidate) == "table") and (
        (oppOrCandidate.actionType == "BUY_DE" and oppOrCandidate.targetMatName)
        or oppOrCandidate.itemName
    ) or nil
    local itemLink = (type(oppOrCandidate) == "table") and (
        (oppOrCandidate.actionType == "BUY_DE" and oppOrCandidate.targetMatLink)
        or oppOrCandidate.itemLink
    ) or nil
    if not itemName and itemId and PF.VendorDatabase and PF.VendorDatabase.GetItemMetadata then
        local meta = PF.VendorDatabase.GetItemMetadata(itemId, itemLink)
        itemName = meta and meta.name
    end

    local entry = {
        key = key,
        itemId = itemId,
        itemName = itemName or key,
        itemLink = itemLink,
        actionType = (type(oppOrCandidate) == "table") and oppOrCandidate.actionType or nil,
        actionLabel = (type(oppOrCandidate) == "table") and oppOrCandidate.actionLabel or nil,
        snoozedAt = now,
        expiresAt = expiresAt,
        durationSeconds = dur,
        reason = reason or ((dur == 0) and "permanent" or "manual"),
    }
    Profitable_DB.snoozedPlays[key] = entry
    return entry
end

function PF.UnsnoozePlay(keyOrQuery)
    if not Profitable_DB or type(Profitable_DB.snoozedPlays) ~= "table" or keyOrQuery == nil then
        return false, nil
    end
    if type(keyOrQuery) == "number" then
        local n = math.floor(keyOrQuery)
        local keys = {
            "ITEM:" .. tostring(n),
            "DE_MAT:" .. tostring(n),
            "LEVEL_RECIPE:" .. tostring(n),
            "LEVEL_ITEM:" .. tostring(n),
        }
        for _, k in ipairs(keys) do
            if Profitable_DB.snoozedPlays[k] then
                local removed = Profitable_DB.snoozedPlays[k]
                Profitable_DB.snoozedPlays[k] = nil
                return true, removed
            end
        end
        for k, entry in pairs(Profitable_DB.snoozedPlays) do
            if type(entry) == "table" and (entry.recipeId == n or entry.outputItemId == n or entry.itemId == n) then
                Profitable_DB.snoozedPlays[k] = nil
                return true, entry
            end
        end
        return false, nil
    end
    if type(keyOrQuery) == "string" then
        if Profitable_DB.snoozedPlays[keyOrQuery] then
            local removed = Profitable_DB.snoozedPlays[keyOrQuery]
            Profitable_DB.snoozedPlays[keyOrQuery] = nil
            return true, removed
        end
        local needle = keyOrQuery:lower():match("^%s*(.-)%s*$") or ""
        if needle ~= "" then
            for k, entry in pairs(Profitable_DB.snoozedPlays) do
                local name = (type(entry) == "table" and type(entry.itemName) == "string" and entry.itemName:lower()) or ""
                if name ~= "" and name:find(needle, 1, true) then
                    Profitable_DB.snoozedPlays[k] = nil
                    return true, entry
                end
            end
        end
    end
    return false, nil
end

function PF.ClearAllSnoozedPlays()
    if not Profitable_DB or type(Profitable_DB.snoozedPlays) ~= "table" then
        return 0
    end
    local count = 0
    for k in pairs(Profitable_DB.snoozedPlays) do
        Profitable_DB.snoozedPlays[k] = nil
        count = count + 1
    end
    return count
end

function PF.GetActiveSnoozedPlays(nowOverride)
    local now = (type(nowOverride) == "number") and nowOverride or ((_G.time and _G.time()) or 0)
    PF.PruneExpiredSnoozes(now)
    local list = {}
    if not Profitable_DB or type(Profitable_DB.snoozedPlays) ~= "table" then
        return list
    end
    for key, entry in pairs(Profitable_DB.snoozedPlays) do
        if type(entry) == "table" then
            local isPerm = (not entry.expiresAt or entry.expiresAt <= 0)
            local remSec = isPerm and nil or math.max(0, entry.expiresAt - now)
            local remText = isPerm and "Permanent" or PF.FormatAgeShort(remSec)
            table.insert(list, {
                key = key,
                itemId = entry.itemId,
                itemName = entry.itemName or key,
                itemLink = entry.itemLink,
                actionType = entry.actionType,
                actionLabel = entry.actionLabel,
                snoozedAt = entry.snoozedAt or 0,
                expiresAt = entry.expiresAt or 0,
                reason = entry.reason or (isPerm and "permanent" or "manual"),
                isPermanent = isPerm,
                remainingSeconds = remSec,
                remainingText = remText,
            })
        end
    end
    table.sort(list, function(a, b)
        if a.snoozedAt ~= b.snoozedAt then
            return a.snoozedAt > b.snoozedAt
        end
        return tostring(a.itemName) < tostring(b.itemName)
    end)
    return list
end

local ahStatusCache = nil

function PF.GetLegacyDiplomatPercent()
    local val = Profitable_DB and Profitable_DB.settings and tonumber(Profitable_DB.settings.legacyDiplomatPercent) or 0
    if val ~= val or val < 0 or val >= math.huge then
        return 0
    end
    return val
end

function PF.GetLegacyPerformanceBonusPercent()
    local val = Profitable_DB and Profitable_DB.settings and tonumber(Profitable_DB.settings.legacyPerformanceBonusPercent) or 0
    if val ~= val or val < 0 or val >= math.huge then
        return 0
    end
    return val
end

function PF.GetLegacyMultipliers(options)
    local diplomatPct
    if type(options) == "table" and options.legacyDiplomatPercent ~= nil then
        diplomatPct = tonumber(options.legacyDiplomatPercent) or 0
    else
        diplomatPct = PF.GetLegacyDiplomatPercent()
    end
    if diplomatPct ~= diplomatPct or diplomatPct < 0 or diplomatPct >= math.huge then
        diplomatPct = 0
    end

    local perfPct
    if type(options) == "table" and options.legacyPerformanceBonusPercent ~= nil then
        perfPct = tonumber(options.legacyPerformanceBonusPercent) or 0
    else
        perfPct = PF.GetLegacyPerformanceBonusPercent()
    end
    if perfPct ~= perfPct or perfPct < 0 or perfPct >= math.huge then
        perfPct = 0
    end

    return (1 + diplomatPct / 100), (1 + perfPct / 100), diplomatPct, perfPct
end

function PF.GetWritCompletionKeys(writOrIdOrName)
    local idKey, nameKey = nil, nil
    local writItemId, writName, targetItemName = nil, nil, nil
    local db = PF.ReputationDatabase

    if type(writOrIdOrName) == "table" then
        writItemId = tonumber(writOrIdOrName.writItemId or writOrIdOrName.itemId)
        writName = writOrIdOrName.writName or writOrIdOrName.name
        targetItemName = writOrIdOrName.targetItemName
    elseif type(writOrIdOrName) == "number" and writOrIdOrName > 0 then
        writItemId = math.floor(writOrIdOrName)
        if db and db.GetCraftsmanWritById then
            local found = db.GetCraftsmanWritById(writItemId)
            if found then
                writName = found.writName
                targetItemName = found.targetItemName
            end
        end
    elseif type(writOrIdOrName) == "string" and writOrIdOrName ~= "" then
        local cleaned = writOrIdOrName:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match("^%s*(.-)%s*$") or ""
        if cleaned ~= "" then
            local asNum = tonumber(cleaned)
            if asNum and asNum > 0 then
                return PF.GetWritCompletionKeys(math.floor(asNum))
            end
            writName = cleaned
            if not writName:lower():find("^craftsman's writ:%s*") and db and db.GetCraftsmanWritByTargetName then
                local foundByTarget = db.GetCraftsmanWritByTargetName(writName)
                if foundByTarget then
                    writItemId = foundByTarget.writItemId
                    writName = foundByTarget.writName
                    targetItemName = foundByTarget.targetItemName
                else
                    writName = "Craftsman's Writ: " .. writName
                end
            elseif db and db.GetCraftsmanWritByWritName then
                local foundByName = db.GetCraftsmanWritByWritName(writName)
                if foundByName then
                    writItemId = foundByName.writItemId
                    targetItemName = foundByName.targetItemName
                end
            end
        end
    end

    if writItemId and writItemId > 0 then
        idKey = "WRIT:" .. tostring(math.floor(writItemId))
    end
    if type(writName) == "string" and writName ~= "" then
        nameKey = "WRIT_NAME:" .. writName:lower()
        if not targetItemName then
            targetItemName = writName:match("^Craftsman's Writ:%s*(.+)$")
        end
    end

    return {
        idKey = idKey,
        nameKey = nameKey,
        writItemId = writItemId,
        writName = writName,
        targetItemName = targetItemName,
    }
end

function PF.IsWritCompleted(writOrIdOrName, charKeyOverride)
    if writOrIdOrName == nil then return false end

    if type(writOrIdOrName) == "table" and writOrIdOrName.questId and _G.C_QuestLog and _G.C_QuestLog.IsQuestFlaggedCompleted then
        local ok, flagged = pcall(_G.C_QuestLog.IsQuestFlaggedCompleted, writOrIdOrName.questId)
        if ok and not (PF.IsSecret and PF.IsSecret(flagged)) and flagged == true then
            return true
        end
    end

    if not Profitable_DB or type(Profitable_DB.completedWrits) ~= "table" then
        return false
    end
    local charKey = charKeyOverride or PF.GetCharacterKey()
    local bucket = charKey and Profitable_DB.completedWrits[charKey]
    if type(bucket) ~= "table" then
        return false
    end

    local keys = PF.GetWritCompletionKeys(writOrIdOrName)
    if keys.idKey and bucket[keys.idKey] then
        return true
    end
    if keys.nameKey and bucket[keys.nameKey] then
        return true
    end
    return false
end

function PF.MarkWritCompleted(writOrIdOrName, completed, charKeyOverride)
    if writOrIdOrName == nil then return false end
    Profitable_DB = Profitable_DB or {}
    Profitable_DB.completedWrits = Profitable_DB.completedWrits or {}
    local charKey = charKeyOverride or PF.GetCharacterKey()
    Profitable_DB.completedWrits[charKey] = Profitable_DB.completedWrits[charKey] or {}
    local bucket = Profitable_DB.completedWrits[charKey]

    local keys = PF.GetWritCompletionKeys(writOrIdOrName)
    if not keys.idKey and not keys.nameKey then
        return false
    end

    if completed == false then
        if keys.idKey then bucket[keys.idKey] = nil end
        if keys.nameKey then bucket[keys.nameKey] = nil end
    else
        local record = {
            writItemId = keys.writItemId,
            writName = keys.writName,
            targetItemName = keys.targetItemName,
            completedAt = (_G.time and _G.time()) or 0,
        }
        if keys.idKey then bucket[keys.idKey] = record end
        if keys.nameKey then bucket[keys.nameKey] = record end
    end

    if PF.ReputationEngine and PF.ReputationEngine.InvalidateTooltipCache then
        PF.ReputationEngine.InvalidateTooltipCache()
    end
    return true, keys
end

function PF.InvalidateAHStatusCache()
    ahStatusCache = nil
    if PF.ReputationEngine and PF.ReputationEngine.InvalidateTooltipCache then
        PF.ReputationEngine.InvalidateTooltipCache()
    end
end

-- Evaluates whether Auction House price data is available and fresh.
-- Respects Profitable_DB.settings.priceSource ("AUTO" | "PCF" | "AUCTIONATOR").
-- Memoizes full-table counts across same-frame/short-window UI refreshes.
-- Returns: status ("NO_DATA" | "STALE" | "FRESH"), detailsTable
function PF.GetAHDataStatus()
    local now = (_G.time and _G.time()) or 0
    local threshold = (Profitable_DB and Profitable_DB.settings and tonumber(Profitable_DB.settings.staleDataThresholdSeconds)) or 86400
    local mode = PF.GetPriceSourceMode()

    local pcfPrices = (mode ~= "AUCTIONATOR" and _G.PCF_DB and type(_G.PCF_DB.prices) == "table") and _G.PCF_DB.prices or nil
    local pcfEmpty = (not pcfPrices) or (next(pcfPrices) == nil)
    local lastScanTs = 0
    if mode ~= "AUCTIONATOR" and _G.PCF_DB then
        local fullTs = tonumber(_G.PCF_DB.lastFullScan) or 0
        local repTs = tonumber(_G.PCF_DB.lastReplicateScan) or 0
        lastScanTs = math.max(fullTs, repTs)
    end

    local feed = (mode ~= "AUCTIONATOR" and PF.MarketFeed and PF.MarketFeed.GetFeedTable and PF.MarketFeed.GetFeedTable()) or nil
    local feedItemsTbl = (feed and type(feed.items) == "table") and feed.items or nil
    local feedEmpty = (not feedItemsTbl) or (next(feedItemsTbl) == nil)
    local feedTs = (feedItemsTbl and tonumber(feed.timestamp)) or 0

    local atrPriceTable = (mode ~= "PCF" and PF.AuctionatorSource and PF.AuctionatorSource.GetRealmPriceTable and PF.AuctionatorSource.GetRealmPriceTable()) or nil
    local atrEmpty = (not atrPriceTable) or (next(atrPriceTable) == nil)
    local atrScanTs = (mode ~= "PCF" and PF.AuctionatorSource and PF.AuctionatorSource.GetLastScanTimestamp and PF.AuctionatorSource.GetLastScanTimestamp()) or 0
    local atrRev = (PF.AuctionatorSource and PF.AuctionatorSource.GetCacheRevision and PF.AuctionatorSource.GetCacheRevision()) or 0

    if ahStatusCache
        and math.abs(now - ahStatusCache.computedAt) < 2
        and ahStatusCache.mode == mode
        and ahStatusCache.threshold == threshold
        and ahStatusCache.pcfPrices == pcfPrices
        and ahStatusCache.pcfEmpty == pcfEmpty
        and ahStatusCache.lastScanTs == lastScanTs
        and ahStatusCache.feedItemsTbl == feedItemsTbl
        and ahStatusCache.feedEmpty == feedEmpty
        and ahStatusCache.feedTs == feedTs
        and ahStatusCache.atrPriceTable == atrPriceTable
        and ahStatusCache.atrEmpty == atrEmpty
        and ahStatusCache.atrScanTs == atrScanTs
        and ahStatusCache.atrRev == atrRev then
        return ahStatusCache.status, ahStatusCache.info
    end

    local function CacheAndReturn(status, info)
        ahStatusCache = {
            status = status,
            info = info,
            computedAt = now,
            mode = mode,
            threshold = threshold,
            pcfPrices = pcfPrices,
            pcfEmpty = pcfEmpty,
            lastScanTs = lastScanTs,
            feedItemsTbl = feedItemsTbl,
            feedEmpty = feedEmpty,
            feedTs = feedTs,
            atrPriceTable = atrPriceTable,
            atrEmpty = atrEmpty,
            atrScanTs = atrScanTs,
            atrRev = atrRev,
        }
        return status, info
    end

    local pcfItems = 0
    local newestEntryTs = 0
    local hasUntimestampedPCF = false

    if pcfPrices and not pcfEmpty then
        for itemId, entry in pairs(pcfPrices) do
            if type(itemId) == "number" and itemId > 0 and type(entry) == "table" and entry.minBuyout and entry.minBuyout > 0 then
                pcfItems = pcfItems + 1
                local ts = tonumber(entry.lastUpdated) or 0
                if ts > newestEntryTs then
                    newestEntryTs = ts
                elseif ts <= 0 then
                    hasUntimestampedPCF = true
                end
            end
        end
    end

    local feedItems = 0
    if feedItemsTbl and not feedEmpty then
        for itemId, row in pairs(feedItemsTbl) do
            if type(itemId) == "number" and itemId > 0 and type(row) == "table" and row.m and row.m > 0 then
                feedItems = feedItems + 1
            end
        end
    end

    local auctionatorItems = 0
    local auctionatorTs = 0
    local hasUntimestampedAtr = false
    if mode ~= "PCF" and PF.AuctionatorSource and PF.AuctionatorSource.GetStatus then
        local atrStatus = PF.AuctionatorSource.GetStatus()
        if atrStatus then
            auctionatorItems = atrStatus.itemCount or 0
            auctionatorTs = atrStatus.lastScanTimestamp or 0
            hasUntimestampedAtr = (atrStatus.hasUntimestamped == true)
        end
    end

    local effectivePCFTs = 0
    if pcfItems > 0 then
        effectivePCFTs = (lastScanTs > 0) and lastScanTs or newestEntryTs
    end
    local effectiveFeedTs = (feedItems > 0) and feedTs or 0
    local effectiveAtrTs = (auctionatorItems > 0) and auctionatorTs or 0

    local totalItems = math.max(pcfItems, feedItems, auctionatorItems)
    local bestTs = math.max(effectivePCFTs, effectiveFeedTs, effectiveAtrTs)
    local hasUntimestampedEntry = hasUntimestampedPCF or hasUntimestampedAtr

    local activeSource = "None"
    if totalItems > 0 then
        if mode == "AUCTIONATOR" then
            activeSource = "Auctionator"
        elseif mode == "PCF" then
            activeSource = (effectiveFeedTs > effectivePCFTs and feedItems > 0) and "MarketFeed" or "PCF"
        else
            if auctionatorItems > 0 and effectiveAtrTs >= effectivePCFTs and effectiveAtrTs >= effectiveFeedTs and (effectiveAtrTs > 0 or (pcfItems == 0 and feedItems == 0)) then
                activeSource = "Auctionator"
            elseif feedItems > 0 and effectiveFeedTs > effectivePCFTs then
                activeSource = "MarketFeed"
            elseif pcfItems > 0 then
                activeSource = "PCF"
            elseif auctionatorItems > 0 then
                activeSource = "Auctionator"
            end
        end
    end

    if totalItems <= 0 then
        return CacheAndReturn("NO_DATA", {
            status = "NO_DATA",
            itemCount = 0,
            pcfItems = 0,
            feedItems = 0,
            auctionatorItems = 0,
            activeSource = "None",
            priceSourceMode = mode,
            lastScanTimestamp = 0,
            ageSeconds = nil,
            ageText = "never",
        })
    end

    if bestTs <= 0 and hasUntimestampedEntry then
        return CacheAndReturn("FRESH", {
            status = "FRESH",
            itemCount = totalItems,
            pcfItems = pcfItems,
            feedItems = feedItems,
            auctionatorItems = auctionatorItems,
            activeSource = activeSource,
            priceSourceMode = mode,
            lastScanTimestamp = now,
            ageSeconds = 0,
            ageText = "0m",
        })
    end

    local ageSeconds = math.max(0, now - bestTs)
    local ageText = PF.FormatAgeShort(ageSeconds)
    local status = (ageSeconds > threshold) and "STALE" or "FRESH"

    return CacheAndReturn(status, {
        status = status,
        itemCount = totalItems,
        pcfItems = pcfItems,
        feedItems = feedItems,
        auctionatorItems = auctionatorItems,
        activeSource = activeSource,
        priceSourceMode = mode,
        lastScanTimestamp = bestTs,
        ageSeconds = ageSeconds,
        ageText = ageText,
    })
end

function PF.LoadConfig(customDB)
    PF.InvalidateAHStatusCache()
    if PF.ReputationEngine and PF.ReputationEngine.InvalidateTooltipCache then
        PF.ReputationEngine.InvalidateTooltipCache()
    end
    if PF.RecipeScanner and PF.RecipeScanner.InvalidateCache then
        PF.RecipeScanner.InvalidateCache()
    end
    if PF.AHVerifier and PF.AHVerifier.InvalidateEvaluatedPool then
        PF.AHVerifier.InvalidateEvaluatedPool()
    end
    if type(customDB) == "table" then
        Profitable_DB = customDB
    else
        Profitable_DB = (type(_G.Profitable_DB) == "table" and _G.Profitable_DB) or {}
    end
    _G.Profitable_DB = Profitable_DB

    local prevVersion = tonumber(Profitable_DB.version) or 0
    ApplyDefaults(Profitable_DB, defaultConfig)

    -- v2 migration: always live-verify top plays at the AH instead of skipping for 2h MarketFeed snapshots
    if prevVersion > 0 and prevVersion < 2 then
        if Profitable_DB.settings and Profitable_DB.settings.marketFeedVerifySkipSeconds == 7200 then
            Profitable_DB.settings.marketFeedVerifySkipSeconds = 0
        end
    end

    -- v3 migration: flush orderBookCache and any sniff/live-verify prices that may have divided
    -- collapsed non-commodity C_AuctionHouse.GetItemSearchResultInfo buyouts by quantity
    if prevVersion > 0 and prevVersion < 3 then
        local function PurgeTaintedSniffPrices(dbTable)
            if type(dbTable) == "table" and type(dbTable.prices) == "table" then
                for itemId, entry in pairs(dbTable.prices) do
                    if type(entry) == "table" and (entry.source == "Profitable Live" or entry.source == "PCF Sniff") then
                        dbTable.prices[itemId] = nil
                    end
                end
            end
        end
        PurgeTaintedSniffPrices(_G.PCF_DB)
        PurgeTaintedSniffPrices(Profitable_DB.embeddedPCF)
        Profitable_DB.orderBookCache = {}
        Profitable_DB.lastTopPlays = {}
        Profitable_DB.lastHonorableMentions = {}
        Profitable_DB.activePlay = nil
        Profitable_DB.version = 3
    end

    -- v4 migration: flush cached plays built from earlier baseline RecipeDatabase entries
    -- that had mismatched item IDs or missing reagents (e.g. Turtle Scale / Nightscape / Leatherworking)
    if prevVersion > 0 and prevVersion < 4 then
        Profitable_DB.lastTopPlays = {}
        Profitable_DB.lastHonorableMentions = {}
        Profitable_DB.activePlay = nil
        Profitable_DB.version = 4
    end

    -- v5 migration: integrated Leveling + Reputation tabs; import trainerRecipes from LevelingLad_DB if present
    if prevVersion > 0 and prevVersion < 5 then
        if type(_G.LevelingLad_DB) == "table" and type(_G.LevelingLad_DB.trainerRecipes) == "table" then
            Profitable_DB.trainerRecipes = Profitable_DB.trainerRecipes or {}
            for skillLine, bucket in pairs(_G.LevelingLad_DB.trainerRecipes) do
                if type(bucket) == "table" then
                    Profitable_DB.trainerRecipes[skillLine] = Profitable_DB.trainerRecipes[skillLine] or {}
                    for k, v in pairs(bucket) do
                        if Profitable_DB.trainerRecipes[skillLine][k] == nil then
                            Profitable_DB.trainerRecipes[skillLine][k] = v
                        end
                    end
                end
            end
        end
        Profitable_DB.version = 5
    end

    PF.RecordCurrentCharacterMeta()
    return Profitable_DB
end
