local PF = _G.PF or {}
_G.PF = PF
_G.Profitable = PF

PF.ReputationEngine = {}
PF.SupplyEngine = PF.ReputationEngine

local EPSILON = 1e-9

-- ============================================================================
-- 1. Item Pricing & Order-Book Helpers
-- ============================================================================

local function GetOrderBookForItem(itemId, customOrderBooks)
    if type(customOrderBooks) == "table" and customOrderBooks[itemId] ~= nil then
        local custom = customOrderBooks[itemId]
        if type(custom) == "table" and custom.listings then
            return custom.listings, (custom.unavailable == true), true
        elseif type(custom) == "table" then
            return custom, (#custom == 0), true
        end
    end

    local ob = Profitable_DB and Profitable_DB.orderBookCache and Profitable_DB.orderBookCache[itemId]
    if type(ob) == "table" then
        local now = (_G.time and _G.time()) or 0
        if (now - (ob.timestamp or 0)) <= 600 then
            return ob.listings or {}, (ob.unavailable == true), true
        end
    end

    return nil, false, false
end

local function ResolveItemBundleCost(itemId, qty, options)
    if not itemId or itemId <= 0 then return nil end
    qty = math.max(1, math.floor(tonumber(qty) or 1))
    options = options or {}

    local useVendor = options.includeVendorArbitrage
    if useVendor == nil then
        useVendor = (not Profitable_DB or not Profitable_DB.settings or Profitable_DB.settings.includeVendorArbitrage ~= false)
    end

    if useVendor and PF.VendorDatabase and PF.VendorDatabase.GetVendorBuyPrice then
        local vPrice, vMeta = PF.VendorDatabase.GetVendorBuyPrice(itemId)
        if vPrice and vPrice > 0 then
            return {
                totalCost = vPrice * qty,
                avgUnitPrice = vPrice,
                minUnitPrice = vPrice,
                maxUnitPrice = vPrice,
                source = "Vendor",
                vendorHint = (vMeta and vMeta.vendor) or "Trade Vendor",
                verified = true,
            }
        end
    end

    local customOB = options.customOrderBooks
    local listings, unavailable, isOrderBook = GetOrderBookForItem(itemId, customOB)
    if isOrderBook then
        if unavailable or not listings or #listings == 0 then
            return nil
        end
        local walked = PF.LevelingEngine.WalkOrderBook(listings, qty)
        if walked.filledQty < qty or walked.totalCost <= 0 then
            return nil
        end
        return {
            totalCost = walked.totalCost,
            avgUnitPrice = walked.avgUnitPrice,
            minUnitPrice = walked.minUnitPrice,
            maxUnitPrice = walked.maxUnitPrice,
            source = "AH",
            verified = true,
        }
    end

    local unitPrice = PF.LevelingEngine and PF.LevelingEngine.ResolveAHUnitPrice
        and PF.LevelingEngine.ResolveAHUnitPrice(itemId, customOB)
    if not unitPrice or unitPrice <= 0 then
        return nil
    end

    return {
        totalCost = unitPrice * qty,
        avgUnitPrice = unitPrice,
        minUnitPrice = unitPrice,
        maxUnitPrice = unitPrice,
        source = "AH",
        verified = false,
    }
end

local function BuildShoppingRow(itemId, fallbackName, quantity, costInfo, quality)
    local meta = PF.VendorDatabase and PF.VendorDatabase.GetItemMetadata
        and PF.VendorDatabase.GetItemMetadata(itemId, nil, true)
    local name = (meta and meta.name) or fallbackName or ("Item #" .. tostring(itemId))
    local q = quality or (meta and meta.quality) or 1
    local link = (PF.Formatter and PF.Formatter.BuildItemLink and PF.Formatter.BuildItemLink(itemId, name, q, meta and meta.link))
        or ("[" .. name .. "]")
    local icon = (PF.Formatter and PF.Formatter.GetItemIcon and PF.Formatter.GetItemIcon(itemId))
        or (meta and meta.texture)
        or "Interface\\Icons\\INV_Misc_QuestionMark"

    return {
        itemId = itemId,
        name = name,
        link = link,
        icon = icon,
        totalQuantity = quantity,
        totalCost = costInfo.totalCost,
        avgUnitPrice = costInfo.avgUnitPrice,
        minUnitPrice = costInfo.minUnitPrice,
        maxUnitPrice = costInfo.maxUnitPrice,
        source = costInfo.source or "AH",
        vendorHint = costInfo.vendorHint,
        verified = costInfo.verified == true,
    }
end

-- ============================================================================
-- 2. Item Name Index & Known Recipe Lookup (for Dynamic Writ Discovery & Craft Cost)
-- ============================================================================

local function BuildItemNameIndex()
    local byNameLower = {}
    local writItems = {}
    local byIdName = {}

    local function register(itemId, name, itemLevel)
        if type(itemId) ~= "number" or itemId <= 0 or type(name) ~= "string" or name == "" then
            return
        end
        if not byIdName[itemId] then
            byIdName[itemId] = name
        end
        local lower = name:lower()
        if not byNameLower[lower] then
            byNameLower[lower] = { itemId = itemId, name = name, itemLevel = itemLevel }
        end
        local target = name:match("^Craftsman's Writ:%s*(.+)$")
        if target and target ~= "" then
            writItems[itemId] = {
                writItemId = itemId,
                writName = name,
                targetItemName = target,
                itemLevel = itemLevel,
            }
        end
    end

    if Profitable_DB and type(Profitable_DB.itemCache) == "table" then
        for id, info in pairs(Profitable_DB.itemCache) do
            if type(info) == "table" and type(info.name) == "string" then
                register(tonumber(id), info.name, info.itemLevel)
            end
        end
    end

    if _G.PCF_DB and type(_G.PCF_DB.history) == "table" then
        for id, entry in pairs(_G.PCF_DB.history) do
            local numId = tonumber(id)
            if numId and numId > 0 and type(entry) == "table" then
                local name = entry.name
                local ilvl = entry.itemLevel
                if not name and _G.GetItemInfo then
                    local ok, n, _, _, lv = pcall(_G.GetItemInfo, numId)
                    if ok and type(n) == "string" then
                        name = n
                        ilvl = lv
                    end
                end
                if name then
                    register(numId, name, ilvl)
                end
            end
        end
    end

    return byNameLower, writItems, byIdName
end

local function LookupKnownItemName(itemId, byIdName)
    if type(itemId) ~= "number" or itemId <= 0 then
        return nil
    end
    if type(byIdName) == "table" and type(byIdName[itemId]) == "string" and byIdName[itemId] ~= "" then
        return byIdName[itemId]
    end
    local cached = Profitable_DB and Profitable_DB.itemCache and Profitable_DB.itemCache[itemId]
    if type(cached) == "table" and type(cached.name) == "string" and cached.name ~= "" then
        return cached.name
    end
    if _G.GetItemInfo then
        local ok, name = pcall(_G.GetItemInfo, itemId)
        if ok and type(name) == "string" and name ~= "" then
            return name
        end
    end
    return nil
end

local function ResolveVerifiedWritTargetId(targetItemId, targetItemName, byNameLower, byIdName)
    if type(targetItemName) ~= "string" or targetItemName == "" then
        return targetItemId
    end
    local match = byNameLower and byNameLower[targetItemName:lower()]
    if targetItemId and targetItemId > 0 then
        local knownName = LookupKnownItemName(targetItemId, byIdName)
        if knownName and knownName:lower() ~= targetItemName:lower() then
            return match and match.itemId or nil
        end
        return targetItemId
    end
    return match and match.itemId or nil
end

local function FindKnownRecipeForOutput(outputItemId)
    if not outputItemId or outputItemId <= 0 then return nil end
    if not Profitable_DB or type(Profitable_DB.charRecipes) ~= "table" then return nil end
    local charKey = PF.GetCharacterKey and PF.GetCharacterKey()
    local bucket = charKey and Profitable_DB.charRecipes[charKey]
    if type(bucket) ~= "table" then return nil end

    for _, recipe in pairs(bucket) do
        if type(recipe) == "table" and recipe.learned ~= false and recipe.outputItemId == outputItemId then
            local norm = PF.RecipeDatabase.NormalizeReagents(recipe.reagents)
            if #norm > 0 then
                return recipe
            end
        end
    end
    return nil
end

local function EvaluateCraftCostForItem(targetItemId, neededQty, recipeOverride, options)
    local recipe = recipeOverride or FindKnownRecipeForOutput(targetItemId)
    if type(recipe) ~= "table" then
        return nil
    end
    local normReagents = PF.RecipeDatabase.NormalizeReagents(recipe.reagents)
    if #normReagents == 0 then
        return nil
    end

    local perCraftMade = math.max(1, math.floor(tonumber(recipe.minMade or recipe.outputQty or recipe.avgMade) or 1))
    local craftsNeeded = math.ceil(neededQty / perCraftMade)
    local totalCost = 0
    local rows = {}
    local allVerified = true

    for _, r in ipairs(normReagents) do
        local rQty = math.max(1, math.floor(tonumber(r.count) or 1)) * craftsNeeded
        local cInfo = ResolveItemBundleCost(r.itemId, rQty, options)
        if not cInfo then
            return nil
        end
        totalCost = totalCost + cInfo.totalCost
        if not cInfo.verified then
            allVerified = false
        end
        table.insert(rows, BuildShoppingRow(r.itemId, r.name, rQty, cInfo, 1))
    end

    local skillDiff = PF.RecipeScanner and PF.RecipeScanner.GetLiveSkillUpDifficultyForItem
        and PF.RecipeScanner.GetLiveSkillUpDifficultyForItem(targetItemId, recipe.profession, recipe.recipeId) or nil

    return {
        totalCost = totalCost,
        craftsNeeded = craftsNeeded,
        shoppingRows = rows,
        verified = allVerified,
        recipeName = recipe.name,
        recipe = recipe,
        skillUpDifficulty = skillDiff,
    }
end

-- ============================================================================
-- 3. Waylaid Crate Evaluation (Currency: Merchant's Favor per Cost)
-- ============================================================================

function PF.ReputationEngine.EvaluateWaylaidCrate(crate, options)
    if type(crate) ~= "table" or not crate.itemId or not crate.favorReward or crate.favorReward <= 0 then
        return nil
    end
    options = options or {}

    if type(options.maxPlayerLevel) == "number" and (crate.reqLevel or 1) > options.maxPlayerLevel then
        return nil
    end

    local crateCostInfo = ResolveItemBundleCost(crate.itemId, 1, options)
    if not crateCostInfo then
        return nil
    end

    local evaluatedFills = {}
    for _, fill in ipairs(crate.fillOptions or {}) do
        local fillQty = math.max(1, math.floor(tonumber(fill.quantity) or 1))
        local fillCostInfo = ResolveItemBundleCost(fill.itemId, fillQty, options)
        if fillCostInfo then
            table.insert(evaluatedFills, {
                itemId = fill.itemId,
                name = fill.name,
                quantity = fillQty,
                unitPrice = fillCostInfo.avgUnitPrice,
                minUnitPrice = fillCostInfo.minUnitPrice,
                maxUnitPrice = fillCostInfo.maxUnitPrice,
                totalCost = fillCostInfo.totalCost,
                source = fillCostInfo.source,
                vendorHint = fillCostInfo.vendorHint,
                verified = fillCostInfo.verified,
                costInfo = fillCostInfo,
            })
        end
    end

    if #evaluatedFills == 0 then
        return nil
    end

    table.sort(evaluatedFills, function(a, b)
        if a.totalCost ~= b.totalCost then
            return a.totalCost < b.totalCost
        end
        return (a.itemId or 0) < (b.itemId or 0)
    end)

    local bestFill = evaluatedFills[1]
    local totalCost = crateCostInfo.totalCost + bestFill.totalCost
    if totalCost <= 0 then
        return nil
    end

    local budgetCap = tonumber(options.budgetCopper) or 0
    if budgetCap > 0 and totalCost > budgetCap then
        return nil
    end

    local repMult, favorMult, diplomatPct, perfPct = 1, 1, 0, 0
    if PF.GetLegacyMultipliers then
        repMult, favorMult, diplomatPct, perfPct = PF.GetLegacyMultipliers(options)
    end

    local baseFavor = crate.favorReward
    local effectiveFavor = baseFavor * favorMult
    local costPerFavor = totalCost / effectiveFavor
    local costPerFavorRounded = math.floor(costPerFavor + 0.5)
    local favorPerGold = (effectiveFavor * 10000) / totalCost
    local silverPayout = crate.silverPayout or 0
    local netCostAfterSilver = math.max(0, totalCost - silverPayout)

    local receipt = PF.ReputationDatabase and PF.ReputationDatabase.FORGED_RECEIPT
    local receiptFavorCost = (receipt and receipt.favorCost) or 15
    local receiptRepReward = (receipt and receipt.repReward) or 50
    local receiptCostPerRep = (costPerFavor * receiptFavorCost) / (receiptRepReward * repMult)
    local receiptCostPerRepRounded = math.floor(receiptCostPerRep + 0.5)

    local crateRow = BuildShoppingRow(crate.itemId, crate.name, 1, crateCostInfo, crate.quality or 1)
    local fillRow = BuildShoppingRow(bestFill.itemId, bestFill.name, bestFill.quantity, bestFill.costInfo, 1)
    local shoppingList = { crateRow, fillRow }

    local factionInfo = PF.ReputationDatabase.GetPlayerFactionInfo(options.faction)

    local play = {
        playKind = "REPUTATION",
        isReputationPlay = true,
        isSupplyPlay = true,
        providerId = "SUPPLY_FACTION",
        providerName = factionInfo.name,
        rewardKind = "CURRENCY",
        supplyKind = "CRATE",
        currencyName = PF.ReputationDatabase.CURRENCY_NAME,
        faction = factionInfo,
        itemId = crate.itemId,
        crateName = crate.name,
        playTitle = crate.name,
        outputLink = crateRow.link,
        recipeName = crate.name,
        tier = crate.tier,
        category = crate.category,
        quality = crate.quality or 1,
        reqLevel = crate.reqLevel or 10,
        baseFavorReward = baseFavor,
        effectiveFavor = effectiveFavor,
        favorReward = effectiveFavor,
        rewardAmount = effectiveFavor,
        unitRewardAmount = effectiveFavor,
        receiptCostPerRep = receiptCostPerRep,
        receiptCostPerRepRounded = receiptCostPerRepRounded,
        legacyDiplomatPercent = diplomatPct,
        legacyPerformanceBonusPercent = perfPct,
        silverPayout = silverPayout,
        crateCost = crateCostInfo.totalCost,
        fillCost = bestFill.totalCost,
        totalCost = totalCost,
        grossMatCost = totalCost,
        netCost = totalCost,
        netCostAfterSilver = netCostAfterSilver,
        costPerFavor = costPerFavor,
        costPerFavorRounded = costPerFavorRounded,
        costPerUnit = costPerFavor,
        costPerUnitRounded = costPerFavorRounded,
        favorPerGold = favorPerGold,
        rewardPerGold = favorPerGold,
        bestFill = bestFill,
        allFillOptions = evaluatedFills,
        verified = (crateCostInfo.verified == true and bestFill.verified == true),
        shoppingList = shoppingList,
    }
    PF.LevelingEngine.ComputeLiveInventoryState(play)
    return play
end

function PF.ReputationEngine.FindTopWaylaidCrates(options)
    options = options or {}
    local topCount = math.max(1, math.floor(tonumber(options.topCount) or 2))
    local crates = options.crates or (PF.ReputationDatabase and PF.ReputationDatabase.GetWaylaidCrates()) or {}

    local results = {}
    for _, crate in ipairs(crates) do
        local evaluated = PF.ReputationEngine.EvaluateWaylaidCrate(crate, options)
        if evaluated then
            table.insert(results, evaluated)
        end
    end

    table.sort(results, function(a, b)
        if math.abs(a.costPerFavor - b.costPerFavor) > EPSILON then
            return a.costPerFavor < b.costPerFavor
        end
        if a.favorReward ~= b.favorReward then
            return a.favorReward > b.favorReward
        end
        if a.totalCost ~= b.totalCost then
            return a.totalCost < b.totalCost
        end
        return (a.itemId or 0) < (b.itemId or 0)
    end)

    local top = {}
    for i = 1, math.min(topCount, #results) do
        results[i].rank = i
        table.insert(top, results[i])
    end
    return top, #results
end

-- ============================================================================
-- 4. Craftsman's Writ Evaluation (Reputation per Cost)
-- ============================================================================

function PF.ReputationEngine.EvaluateCraftsmanWrit(writ, options)
    if type(writ) ~= "table" or not writ.writItemId or not writ.targetItemId or not writ.repReward or writ.repReward <= 0 then
        return nil
    end
    if type(writ.targetItemName) == "string" and writ.targetItemName ~= "" then
        local knownName = LookupKnownItemName(writ.targetItemId)
        if knownName and knownName:lower() ~= writ.targetItemName:lower() then
            return nil
        end
    end
    options = options or {}

    if type(options.maxPlayerLevel) == "number" and (writ.reqLevel or 1) > options.maxPlayerLevel then
        return nil
    end

    local isOneTime = (writ.oneTime ~= false)
    local isCompleted = (PF.IsWritCompleted and PF.IsWritCompleted(writ)) == true
    if isCompleted and not options.includeCompleted then
        return nil
    end

    local writCostInfo = ResolveItemBundleCost(writ.writItemId, 1, options)
    if not writCostInfo then
        return nil
    end

    local qty = math.max(1, math.floor(tonumber(writ.quantity) or 1))
    local ahItemCostInfo = writ.targetItemId and ResolveItemBundleCost(writ.targetItemId, qty, options) or nil
    local craftCostInfo = nil
    if options.allowCrafting ~= false then
        craftCostInfo = EvaluateCraftCostForItem(writ.targetItemId, qty, writ.recipe, options)
    end

    local acquireMethod = nil
    local itemCost = nil
    local itemShoppingRows = nil
    local itemVerified = false
    local skillUpDiff = nil
    local craftRecipe = nil

    if ahItemCostInfo and craftCostInfo then
        if craftCostInfo.totalCost < ahItemCostInfo.totalCost then
            acquireMethod = "CRAFT"
            itemCost = craftCostInfo.totalCost
            itemShoppingRows = craftCostInfo.shoppingRows
            itemVerified = craftCostInfo.verified
            skillUpDiff = craftCostInfo.skillUpDifficulty
            craftRecipe = craftCostInfo.recipe
        else
            acquireMethod = "BUY"
            itemCost = ahItemCostInfo.totalCost
            itemShoppingRows = { BuildShoppingRow(writ.targetItemId, writ.targetItemName, qty, ahItemCostInfo, 2) }
            itemVerified = ahItemCostInfo.verified
        end
    elseif ahItemCostInfo then
        acquireMethod = "BUY"
        itemCost = ahItemCostInfo.totalCost
        itemShoppingRows = { BuildShoppingRow(writ.targetItemId, writ.targetItemName, qty, ahItemCostInfo, 2) }
        itemVerified = ahItemCostInfo.verified
    elseif craftCostInfo then
        acquireMethod = "CRAFT"
        itemCost = craftCostInfo.totalCost
        itemShoppingRows = craftCostInfo.shoppingRows
        itemVerified = craftCostInfo.verified
        skillUpDiff = craftCostInfo.skillUpDifficulty
        craftRecipe = craftCostInfo.recipe
    else
        return nil
    end

    local totalCost = writCostInfo.totalCost + itemCost
    if totalCost <= 0 then
        return nil
    end

    local budgetCap = tonumber(options.budgetCopper) or 0
    if budgetCap > 0 and totalCost > budgetCap then
        return nil
    end

    local repMult, _, diplomatPct = 1, 1, 0
    if PF.GetLegacyMultipliers then
        repMult, _, diplomatPct = PF.GetLegacyMultipliers(options)
    end

    local baseRep = writ.repReward
    local effectiveRep = baseRep * repMult
    local costPerRep = totalCost / effectiveRep
    local costPerRepRounded = math.floor(costPerRep + 0.5)
    local repPerGold = (effectiveRep * 10000) / totalCost
    local goldPayout = writ.goldPayout
        or (PF.ReputationDatabase and PF.ReputationDatabase.WRIT_TIER_GOLD and PF.ReputationDatabase.WRIT_TIER_GOLD[writ.tier])
        or 0
    local netCostAfterGold = math.max(0, totalCost - goldPayout)

    local writRow = BuildShoppingRow(writ.writItemId, writ.writName, 1, writCostInfo, 3)
    local shoppingList = { writRow }
    for _, row in ipairs(itemShoppingRows) do
        table.insert(shoppingList, row)
    end

    local factionInfo = PF.ReputationDatabase.GetPlayerFactionInfo(options.faction)

    local play = {
        playKind = "REPUTATION",
        isReputationPlay = true,
        isSupplyPlay = true,
        isOneTime = isOneTime,
        isCompleted = isCompleted,
        goldPayout = goldPayout,
        netCostAfterGold = netCostAfterGold,
        providerId = "SUPPLY_FACTION",
        providerName = factionInfo.name,
        rewardKind = "REPUTATION",
        supplyKind = "WRIT",
        faction = factionInfo,
        writItemId = writ.writItemId,
        itemId = writ.writItemId,
        writName = writ.writName,
        playTitle = writ.writName,
        outputLink = writRow.link,
        recipeName = writ.writName,
        recipe = craftRecipe,
        targetItemId = writ.targetItemId,
        targetItemName = writ.targetItemName,
        quantity = qty,
        profession = writ.profession,
        tier = writ.tier,
        reqLevel = writ.reqLevel or 10,
        baseRepReward = baseRep,
        effectiveRep = effectiveRep,
        repReward = effectiveRep,
        rewardAmount = effectiveRep,
        unitRewardAmount = effectiveRep,
        legacyDiplomatPercent = diplomatPct,
        writCost = writCostInfo.totalCost,
        itemCost = itemCost,
        ahItemCost = ahItemCostInfo and ahItemCostInfo.totalCost or nil,
        craftItemCost = craftCostInfo and craftCostInfo.totalCost or nil,
        acquireMethod = acquireMethod,
        givesSkillUp = (skillUpDiff ~= nil),
        skillUpDifficulty = skillUpDiff,
        totalCost = totalCost,
        grossMatCost = totalCost,
        netCost = totalCost,
        costPerRep = costPerRep,
        costPerRepRounded = costPerRepRounded,
        costPerUnit = costPerRep,
        costPerUnitRounded = costPerRepRounded,
        repPerGold = repPerGold,
        rewardPerGold = repPerGold,
        verified = (writCostInfo.verified == true and itemVerified == true),
        shoppingList = shoppingList,
    }
    PF.LevelingEngine.ComputeLiveInventoryState(play)
    return play
end

function PF.ReputationEngine.CollectCandidateWrits(options)
    options = options or {}
    if type(options.writs) == "table" then
        return options.writs
    end

    local byNameLower, scannedWrits, byIdName = BuildItemNameIndex()
    local candidates = {}
    local seenWritId = {}

    local curated = (PF.ReputationDatabase and PF.ReputationDatabase.GetCraftsmanWrits()) or {}
    for _, w in ipairs(curated) do
        local resolvedWritId = w.writItemId
        if not resolvedWritId and type(w.writName) == "string" then
            local match = byNameLower[w.writName:lower()]
            if match then
                resolvedWritId = match.itemId
            end
        end
        if resolvedWritId and not seenWritId[resolvedWritId] then
            local verifiedTargetId = ResolveVerifiedWritTargetId(w.targetItemId, w.targetItemName, byNameLower, byIdName)
            if verifiedTargetId then
                seenWritId[resolvedWritId] = true
                local copy = {}
                for k, v in pairs(w) do copy[k] = v end
                copy.writItemId = resolvedWritId
                copy.targetItemId = verifiedTargetId
                table.insert(candidates, copy)
            end
        end
    end

    for writId, discovered in pairs(scannedWrits) do
        if not seenWritId[writId] then
            local curatedByTarget = PF.ReputationDatabase.GetCraftsmanWritByTargetName(discovered.targetItemName)
            local targetMatch = byNameLower[discovered.targetItemName:lower()]
            local targetItemId = ResolveVerifiedWritTargetId(
                curatedByTarget and curatedByTarget.targetItemId or nil,
                discovered.targetItemName,
                byNameLower,
                byIdName
            ) or (targetMatch and targetMatch.itemId)
            if targetItemId then
                local tier, repReward, reqLevel
                if curatedByTarget then
                    tier = curatedByTarget.tier
                    repReward = curatedByTarget.repReward
                    reqLevel = curatedByTarget.reqLevel
                else
                    local targetIlvl = targetMatch and targetMatch.itemLevel or discovered.itemLevel
                    tier, repReward, reqLevel = PF.ReputationDatabase.InferWritTierAndRep(targetIlvl, writId)
                end
                seenWritId[writId] = true
                table.insert(candidates, {
                    writItemId = writId,
                    writName = discovered.writName,
                    tier = tier,
                    repReward = repReward,
                    reqLevel = reqLevel,
                    targetItemId = targetItemId,
                    targetItemName = discovered.targetItemName,
                    quantity = (curatedByTarget and curatedByTarget.quantity) or 1,
                    profession = curatedByTarget and curatedByTarget.profession or nil,
                    discovered = true,
                })
            end
        end
    end

    return candidates
end

function PF.ReputationEngine.FindTopCraftsmanWrits(options)
    options = options or {}
    local topCount = math.max(1, math.floor(tonumber(options.topCount) or 2))
    local candidates = PF.ReputationEngine.CollectCandidateWrits(options)

    local results = {}
    for _, writ in ipairs(candidates) do
        local evaluated = PF.ReputationEngine.EvaluateCraftsmanWrit(writ, options)
        if evaluated then
            table.insert(results, evaluated)
        end
    end

    table.sort(results, function(a, b)
        if math.abs(a.costPerRep - b.costPerRep) > EPSILON then
            return a.costPerRep < b.costPerRep
        end
        if a.repReward ~= b.repReward then
            return a.repReward > b.repReward
        end
        if a.totalCost ~= b.totalCost then
            return a.totalCost < b.totalCost
        end
        return (a.writItemId or 0) < (b.writItemId or 0)
    end)

    local top = {}
    for i = 1, math.min(topCount, #results) do
        results[i].rank = i
        table.insert(top, results[i])
    end
    return top, #results
end

-- ============================================================================
-- 5. Generic Extensible Provider Turn-In Evaluator
--    Evaluates any custom registered provider with declarative `turnIns` rules.
-- ============================================================================

function PF.ReputationEngine.EvaluateGenericTurnIn(provider, rule, options)
    if type(provider) ~= "table" or type(rule) ~= "table" then return nil end
    options = options or {}

    local rewardAmount = tonumber(rule.rewardAmount or rule.repReward or rule.currencyReward) or 0
    if rewardAmount <= 0 then return nil end
    if type(options.maxPlayerLevel) == "number" and (rule.reqLevel or 1) > options.maxPlayerLevel then
        return nil
    end

    local shoppingList = {}
    local totalCost = 0
    local allVerified = true
    local bestOptionLabel = nil

    if type(rule.items) == "table" and #rule.items > 0 then
        -- FIXED_BUNDLE: requires all listed items
        for _, req in ipairs(rule.items) do
            local qty = math.max(1, math.floor(tonumber(req.quantity or req.count) or 1))
            local ahInfo = ResolveItemBundleCost(req.itemId, qty, options)
            local craftInfo = (options.allowCrafting ~= false and req.allowCraft ~= false)
                and EvaluateCraftCostForItem(req.itemId, qty, req.recipe, options) or nil

            if craftInfo and (not ahInfo or craftInfo.totalCost < ahInfo.totalCost) then
                totalCost = totalCost + craftInfo.totalCost
                if not craftInfo.verified then allVerified = false end
                for _, row in ipairs(craftInfo.shoppingRows) do
                    table.insert(shoppingList, row)
                end
            elseif ahInfo then
                totalCost = totalCost + ahInfo.totalCost
                if not ahInfo.verified then allVerified = false end
                table.insert(shoppingList, BuildShoppingRow(req.itemId, req.name, qty, ahInfo, req.quality or 1))
            else
                return nil
            end
        end
    elseif type(rule.choiceOptions) == "table" and #rule.choiceOptions > 0 then
        -- CHOICE_BUNDLE: pick cheapest option
        local best = nil
        for _, opt in ipairs(rule.choiceOptions) do
            local qty = math.max(1, math.floor(tonumber(opt.quantity or opt.count) or 1))
            local costInfo = ResolveItemBundleCost(opt.itemId, qty, options)
            if costInfo and (not best or costInfo.totalCost < best.costInfo.totalCost) then
                best = { opt = opt, qty = qty, costInfo = costInfo }
            end
        end
        if not best then return nil end
        totalCost = best.costInfo.totalCost
        allVerified = (best.costInfo.verified == true)
        bestOptionLabel = string.format("%dx %s", best.qty, best.opt.name or ("Item #" .. tostring(best.opt.itemId)))
        table.insert(shoppingList, BuildShoppingRow(best.opt.itemId, best.opt.name, best.qty, best.costInfo, best.opt.quality or 1))
    else
        return nil
    end

    if totalCost <= 0 then return nil end
    local budgetCap = tonumber(options.budgetCopper) or 0
    if budgetCap > 0 and totalCost > budgetCap then
        return nil
    end

    local rewardKind = (rule.rewardKind or (rule.currencyReward and "CURRENCY") or "REPUTATION"):upper()
    local costPerUnit = totalCost / rewardAmount
    local costPerUnitRounded = math.floor(costPerUnit + 0.5)
    local rewardPerGold = (rewardAmount * 10000) / totalCost
    local providerName = (type(provider.getName) == "function" and provider.getName(options.faction)) or provider.name or provider.id
    local turnInInfo = (type(provider.getTurnInInfo) == "function" and provider.getTurnInInfo(options.faction)) or {
        name = providerName,
        shortName = provider.shortName or providerName,
        npc = provider.npc or "Quartermaster",
        location = provider.location or "",
    }
    local leadRow = shoppingList[1]

    local play = {
        playKind = "REPUTATION",
        isReputationPlay = true,
        isSupplyPlay = true,
        providerId = provider.id,
        providerName = providerName,
        rewardKind = rewardKind,
        supplyKind = (rewardKind == "CURRENCY") and "CURRENCY" or "REP_TURNIN",
        currencyName = rule.currencyName or provider.currencyName or "Currency",
        faction = turnInInfo,
        itemId = leadRow and leadRow.itemId or rule.itemId,
        playTitle = rule.name or (leadRow and leadRow.name) or providerName,
        crateName = (rewardKind == "CURRENCY") and (rule.name or providerName) or nil,
        writName = (rewardKind == "REPUTATION") and (rule.name or providerName) or nil,
        outputLink = leadRow and leadRow.link or string.format("|cffffd100[%s]|r", rule.name or providerName),
        recipeName = rule.name or providerName,
        subtitle = bestOptionLabel or rule.notes,
        rewardAmount = rewardAmount,
        favorReward = (rewardKind == "CURRENCY") and rewardAmount or nil,
        repReward = (rewardKind == "REPUTATION") and rewardAmount or nil,
        totalCost = totalCost,
        grossMatCost = totalCost,
        netCost = totalCost,
        costPerUnit = costPerUnit,
        costPerUnitRounded = costPerUnitRounded,
        costPerFavor = (rewardKind == "CURRENCY") and costPerUnit or nil,
        costPerFavorRounded = (rewardKind == "CURRENCY") and costPerUnitRounded or nil,
        costPerRep = (rewardKind == "REPUTATION") and costPerUnit or nil,
        costPerRepRounded = (rewardKind == "REPUTATION") and costPerUnitRounded or nil,
        rewardPerGold = rewardPerGold,
        favorPerGold = (rewardKind == "CURRENCY") and rewardPerGold or nil,
        repPerGold = (rewardKind == "REPUTATION") and rewardPerGold or nil,
        verified = allVerified,
        shoppingList = shoppingList,
    }
    PF.LevelingEngine.ComputeLiveInventoryState(play)
    return play
end

-- ============================================================================
-- 6. Live Character Standing & Goal Planner
-- ============================================================================

function PF.ReputationEngine.GetCharacterStanding(factionName)
    if type(factionName) ~= "string" or factionName == "" then return nil end
    local targetLower = factionName:lower()

    if _G.GetNumFactions and _G.GetFactionInfo then
        local okN, num = pcall(_G.GetNumFactions)
        if okN and type(num) == "number" and num > 0 then
            for i = 1, num do
                local okI, name, _, standingId, barMin, barMax, barValue = pcall(_G.GetFactionInfo, i)
                if okI and type(name) == "string" and name:lower() == targetLower then
                    return {
                        name = name,
                        standingId = standingId or 4,
                        barMin = barMin or 0,
                        barMax = barMax or 3000,
                        barValue = barValue or 0,
                        currentInStanding = (barValue or 0) - (barMin or 0),
                        maxInStanding = (barMax or 3000) - (barMin or 0),
                    }
                end
            end
        end
    end
    return nil
end

-- Plans how many turn-ins of the best Reputation or Currency play reach `targetAmount`
-- (e.g. targetAmount = 100 Merchant's Favor, or targetAmount = 1000 Reputation).
function PF.ReputationEngine.PlanGoal(providerId, goalKind, targetAmount, options)
    options = options or {}
    goalKind = (goalKind or "REPUTATION"):upper()
    targetAmount = math.max(1, math.floor(tonumber(targetAmount) or 100))
    local resolvedProvId = (type(providerId) == "string" and providerId ~= "" and providerId:upper()) or "SUPPLY_FACTION"

    -- Multi-step one-time-aware planner for Supply Faction REPUTATION goals:
    -- Each unique uncompleted Craftsman's Writ can only be turned in ONCE;
    -- any remaining rep spills into repeatable Waylaid Crates -> Forged Delivery Receipts.
    if goalKind == "REPUTATION" and resolvedProvId == "SUPPLY_FACTION" then
        local evalOpts = {}
        for k, v in pairs(options) do evalOpts[k] = v end

        local writOpts = {}
        for k, v in pairs(evalOpts) do writOpts[k] = v end
        writOpts.topCount = 999
        local uncompletedWrits = PF.ReputationEngine.FindTopCraftsmanWrits(writOpts) or {}

        local crateOpts = {}
        for k, v in pairs(evalOpts) do crateOpts[k] = v end
        crateOpts.topCount = 1
        local topCrates = PF.ReputationEngine.FindTopWaylaidCrates(crateOpts) or {}
        local bestCrate = topCrates[1]

        local repMult = 1
        if PF.GetLegacyMultipliers then
            repMult = PF.GetLegacyMultipliers(evalOpts)
        end

        local steps = {}
        local mergedByItem = {}
        local shoppingList = {}
        local remainingRep = targetAmount
        local totalReward = 0
        local totalCost = 0
        local writsUsed = 0
        local cratesUsed = 0
        local receiptsUsed = 0

        local function MergeShoppingRow(row, multiplier)
            local qty = (row.totalQuantity or 1) * multiplier
            local cost = (row.totalCost or 0) * multiplier
            local key = row.itemId or row.name
            local existing = key and mergedByItem[key]
            if existing then
                existing.totalQuantity = existing.totalQuantity + qty
                existing.totalCost = existing.totalCost + cost
                existing.verified = existing.verified and (row.verified == true)
            else
                local copy = {
                    itemId = row.itemId,
                    name = row.name,
                    link = row.link,
                    icon = row.icon,
                    source = row.source,
                    vendorHint = row.vendorHint,
                    totalQuantity = qty,
                    totalCost = cost,
                    avgUnitPrice = row.avgUnitPrice,
                    minUnitPrice = row.minUnitPrice,
                    maxUnitPrice = row.maxUnitPrice,
                    verified = row.verified == true,
                }
                if key then mergedByItem[key] = copy end
                table.insert(shoppingList, copy)
            end
        end

        for _, writ in ipairs(uncompletedWrits) do
            if remainingRep <= 0 then break end
            if bestCrate and bestCrate.receiptCostPerRep and writ.costPerRep
                and bestCrate.receiptCostPerRep < writ.costPerRep then
                break
            end
            local repGained = writ.effectiveRep or writ.repReward or 0
            if repGained > 0 then
                table.insert(steps, {
                    kind = "WRIT",
                    play = writ,
                    title = writ.writName or writ.playTitle or "Craftsman's Writ",
                    turnIns = 1,
                    repGained = repGained,
                    cost = writ.totalCost or 0,
                    costPerRep = writ.costPerRep,
                })
                for _, row in ipairs(writ.shoppingList or {}) do
                    MergeShoppingRow(row, 1)
                end
                remainingRep = remainingRep - repGained
                totalReward = totalReward + repGained
                totalCost = totalCost + (writ.totalCost or 0)
                writsUsed = writsUsed + 1
            end
        end

        if remainingRep > 0 and bestCrate and (bestCrate.effectiveFavor or bestCrate.favorReward or 0) > 0 then
            local receipt = PF.ReputationDatabase and PF.ReputationDatabase.FORGED_RECEIPT
            local receiptFavorCost = (receipt and receipt.favorCost) or 15
            local receiptBaseRep = (receipt and receipt.repReward) or 50
            local effectiveReceiptRep = receiptBaseRep * repMult
            local effFavor = bestCrate.effectiveFavor or bestCrate.favorReward

            local numReceipts = math.ceil(remainingRep / effectiveReceiptRep)
            local favorNeeded = numReceipts * receiptFavorCost
            local numCrates = math.ceil(favorNeeded / effFavor)
            local repFromReceipts = numReceipts * effectiveReceiptRep
            local crateTotalCost = numCrates * (bestCrate.totalCost or 0)

            table.insert(steps, {
                kind = "CRATE_RECEIPT",
                play = bestCrate,
                title = bestCrate.crateName or bestCrate.playTitle or "Waylaid Crate",
                turnIns = numCrates,
                receiptsNeeded = numReceipts,
                repGained = repFromReceipts,
                cost = crateTotalCost,
                costPerRep = bestCrate.receiptCostPerRep,
            })
            for _, row in ipairs(bestCrate.shoppingList or {}) do
                MergeShoppingRow(row, numCrates)
            end
            remainingRep = remainingRep - repFromReceipts
            totalReward = totalReward + repFromReceipts
            totalCost = totalCost + crateTotalCost
            cratesUsed = numCrates
            receiptsUsed = numReceipts
        end

        if #steps == 0 then
            return nil
        end

        local mixParts = {}
        if writsUsed > 0 then
            table.insert(mixParts, string.format("%d %s", writsUsed, writsUsed == 1 and "Writ" or "Writs"))
        end
        if cratesUsed > 0 then
            table.insert(mixParts, string.format("%d %s", cratesUsed, cratesUsed == 1 and "Crate" or "Crates"))
        end
        local mixLabel = table.concat(mixParts, " + ")
        local factionInfo = PF.ReputationDatabase.GetPlayerFactionInfo(evalOpts.faction)
        local leadPlay = steps[1].play

        local plan = {
            playKind = "REPUTATION_GOAL",
            isReputationPlay = true,
            isSupplyPlay = true,
            isGoalPlan = true,
            isMultiStepPlan = true,
            providerId = "SUPPLY_FACTION",
            providerName = factionInfo.name,
            rewardKind = "REPUTATION",
            supplyKind = (writsUsed > 0) and "WRIT" or "CRATE",
            faction = factionInfo,
            playTitle = string.format("Goal: +%d Rep (%s)", targetAmount, mixLabel),
            recipeName = leadPlay and leadPlay.recipeName or mixLabel,
            outputLink = leadPlay and leadPlay.outputLink or ("[" .. mixLabel .. "]"),
            basePlay = leadPlay,
            steps = steps,
            oneTimeWritsUsed = writsUsed,
            repeatableCratesUsed = cratesUsed,
            repeatableReceiptsUsed = receiptsUsed,
            shortfallRep = math.max(0, remainingRep),
            turnInsNeeded = writsUsed + cratesUsed,
            defaultTurnIns = writsUsed + cratesUsed,
            targetAmount = targetAmount,
            totalReward = totalReward,
            rewardAmount = totalReward,
            totalCost = totalCost,
            grossMatCost = totalCost,
            netCost = totalCost,
            shoppingList = shoppingList,
        }
        PF.LevelingEngine.ComputeLiveInventoryState(plan)
        return plan
    end

    local result = PF.ReputationEngine.FindTopPlaysForProvider(resolvedProvId, options)
    local list = (goalKind == "CURRENCY") and (result.currencyPlays or result.crates) or (result.repPlays or result.writs)
    local best = list and list[1]
    if not best or not best.rewardAmount or best.rewardAmount <= 0 then
        return nil
    end

    local turnInsNeeded = math.ceil(targetAmount / best.rewardAmount)
    local totalReward = turnInsNeeded * best.rewardAmount
    local totalCost = turnInsNeeded * (best.totalCost or 0)
    local shoppingList = {}
    for _, row in ipairs(best.shoppingList or {}) do
        local qty = (row.totalQuantity or 1) * turnInsNeeded
        table.insert(shoppingList, {
            itemId = row.itemId,
            name = row.name,
            link = row.link,
            icon = row.icon,
            source = row.source,
            vendorHint = row.vendorHint,
            totalQuantity = qty,
            totalCost = (row.totalCost or 0) * turnInsNeeded,
            avgUnitPrice = row.avgUnitPrice,
            minUnitPrice = row.minUnitPrice,
            maxUnitPrice = row.maxUnitPrice,
            verified = row.verified,
        })
    end

    local plan = {
        playKind = "REPUTATION_GOAL",
        isReputationPlay = true,
        isSupplyPlay = true,
        isGoalPlan = true,
        providerId = best.providerId,
        providerName = best.providerName,
        rewardKind = goalKind,
        supplyKind = best.supplyKind,
        currencyName = best.currencyName,
        faction = best.faction,
        playTitle = string.format("Goal: +%d %s (%dx %s)",
            targetAmount,
            (goalKind == "CURRENCY") and (best.currencyName or "Currency") or "Rep",
            turnInsNeeded,
            best.playTitle or best.recipeName or "Turn-In"
        ),
        recipeName = best.recipeName,
        recipe = best.recipe,
        acquireMethod = best.acquireMethod,
        outputLink = best.outputLink,
        basePlay = best,
        unitRewardAmount = best.rewardAmount,
        baseItemQuantity = best.quantity or 1,
        quantity = (best.quantity or 1) * turnInsNeeded,
        turnInsNeeded = turnInsNeeded,
        defaultTurnIns = turnInsNeeded,
        targetAmount = targetAmount,
        totalReward = totalReward,
        rewardAmount = totalReward,
        totalCost = totalCost,
        grossMatCost = totalCost,
        netCost = totalCost,
        shoppingList = shoppingList,
    }
    for idx, row in ipairs(plan.shoppingList) do
        local baseRow = best.shoppingList and best.shoppingList[idx]
        row.baseQuantityPerTurnIn = (baseRow and baseRow.totalQuantity) or math.max(1, math.floor((row.totalQuantity or 1) / math.max(1, turnInsNeeded)))
    end
    PF.LevelingEngine.ComputeLiveInventoryState(plan)
    return plan
end

-- Dynamically rescales any Reputation / Currency play (Waylaid Crate, Craftsman's Writ,
-- generic turn-in, or Goal Plan) to `newTurnIns` (1..999), updating shopping quantities,
-- stepped AH/Vendor costs, total reward, and craft quantities.
function PF.ReputationEngine.RescalePlayQuantity(play, newTurnIns, options)
    if type(play) ~= "table" then
        return play
    end
    if play.isOneTime == true or play.supplyKind == "WRIT" or play.isMultiStepPlan == true then
        play.turnInsNeeded = play.turnInsNeeded or 1
        return play
    end
    options = options or {}

    local currentTurnIns = math.max(1, math.floor(tonumber(play.turnInsNeeded) or 1))
    if not play.defaultTurnIns then
        play.defaultTurnIns = currentTurnIns
    end
    if not play.unitRewardAmount then
        local totalR = tonumber(play.totalReward or play.rewardAmount or play.favorReward or play.repReward) or 0
        play.unitRewardAmount = math.max(1, math.floor((totalR / currentTurnIns) + 0.5))
    end
    if not play.baseItemQuantity then
        play.baseItemQuantity = math.max(1, math.floor((tonumber(play.quantity) or currentTurnIns) / currentTurnIns))
    end

    local qty = math.max(1, math.min(999, math.floor(tonumber(newTurnIns) or play.defaultTurnIns)))
    local totalCost = 0
    local allVerified = true

    for idx, row in ipairs(play.shoppingList or {}) do
        if not row.baseQuantityPerTurnIn then
            row.baseQuantityPerTurnIn = math.max(1, math.floor((tonumber(row.totalQuantity) or currentTurnIns) / currentTurnIns))
        end
        local newRowQty = row.baseQuantityPerTurnIn * qty
        row.totalQuantity = newRowQty

        local cInfo = ResolveItemBundleCost(row.itemId, newRowQty, options)
        if cInfo and cInfo.totalCost and cInfo.totalCost > 0 then
            row.totalCost = cInfo.totalCost
            row.avgUnitPrice = cInfo.avgUnitPrice
            row.minUnitPrice = cInfo.minUnitPrice
            row.maxUnitPrice = cInfo.maxUnitPrice
            row.verified = (cInfo.verified == true)
        else
            local unit = row.avgUnitPrice or row.minUnitPrice or 0
            row.totalCost = unit * newRowQty
            row.verified = false
        end

        if not row.verified then
            allVerified = false
        end
        totalCost = totalCost + (row.totalCost or 0)
    end

    local totalReward = play.unitRewardAmount * qty
    play.turnInsNeeded = qty
    play.customTurnInsOverride = (qty ~= play.defaultTurnIns) and qty or nil
    play.quantity = play.baseItemQuantity * qty
    play.totalReward = totalReward
    play.rewardAmount = totalReward
    if play.rewardKind == "CURRENCY" or play.supplyKind == "CRATE" then
        play.favorReward = totalReward
    else
        play.repReward = totalReward
    end
    play.totalCost = totalCost
    play.grossMatCost = totalCost
    play.netCost = totalCost
    play.verified = allVerified

    if play.supplyKind == "CRATE" and play.shoppingList and #play.shoppingList >= 2 then
        play.crateCost = play.shoppingList[1].totalCost or 0
        play.fillCost = play.shoppingList[2].totalCost or 0
        if play.bestFill then
            play.bestFill.scaledQuantity = play.shoppingList[2].totalQuantity
        end
    elseif play.supplyKind == "WRIT" and play.shoppingList and #play.shoppingList >= 1 then
        play.writCost = play.shoppingList[1].totalCost or 0
        play.itemCost = math.max(0, totalCost - play.writCost)
    end

    if totalReward > 0 and totalCost > 0 then
        local cpu = totalCost / totalReward
        local cpuR = math.floor(cpu + 0.5)
        local rpg = (totalReward * 10000) / totalCost
        play.costPerUnit = cpu
        play.costPerUnitRounded = cpuR
        play.rewardPerGold = rpg
        if play.rewardKind == "CURRENCY" or play.supplyKind == "CRATE" then
            play.costPerFavor = cpu
            play.costPerFavorRounded = cpuR
            play.favorPerGold = rpg
        else
            play.costPerRep = cpu
            play.costPerRepRounded = cpuR
            play.repPerGold = rpg
        end
    end

    if play.isGoalPlan then
        local baseName = (play.basePlay and (play.basePlay.playTitle or play.basePlay.recipeName)) or play.recipeName or "Turn-In"
        play.playTitle = string.format("Goal: +%d %s (%dx %s)",
            totalReward,
            (play.rewardKind == "CURRENCY") and (play.currencyName or "Currency") or "Rep",
            qty,
            baseName
        )
    end

    PF.LevelingEngine.ComputeLiveInventoryState(play)
    return play
end

-- ============================================================================
-- 7. Unified Provider Entry Point
-- ============================================================================

function PF.ReputationEngine.FindTopPlaysForProvider(providerId, options)
    options = options or {}
    local targetId = (type(providerId) == "string" and providerId ~= "" and providerId:upper()) or "SUPPLY_FACTION"

    local evalOpts = {}
    for k, v in pairs(options) do evalOpts[k] = v end
    if options.enforceBudget and (not options.budgetCopper or options.budgetCopper <= 0) and PF.GetEffectiveBudget then
        local eff = PF.GetEffectiveBudget()
        if eff and eff > 0 then
            evalOpts.budgetCopper = eff
        end
    end

    local currencyTopCount = options.crateTopCount or options.currencyTopCount or options.topCount or 2
    local repTopCount = options.writTopCount or options.repTopCount or options.topCount or 2

    local currencyPlays = {}
    local repPlays = {}
    local evaluatedCurrencyCount = 0
    local evaluatedRepCount = 0
    local activeProvider = nil
    local factionInfo = PF.ReputationDatabase.GetPlayerFactionInfo(options.faction)

    local providersToRun = {}
    if targetId == "ALL" then
        providersToRun = PF.ReputationDatabase.GetProviders(options.faction)
    else
        local p = PF.ReputationDatabase.GetProvider(targetId)
        if p then
            providersToRun = { p }
            activeProvider = p
        else
            local fallback = PF.ReputationDatabase.GetProvider("SUPPLY_FACTION")
            if fallback then
                providersToRun = { fallback }
                activeProvider = fallback
            end
        end
    end

    for _, provider in ipairs(providersToRun) do
        if provider.kind == "SUPPLY_FACTION" then
            local cOpts = {}
            local wOpts = {}
            for k, v in pairs(evalOpts) do cOpts[k] = v; wOpts[k] = v end
            cOpts.topCount = (targetId == "ALL") and 10 or currencyTopCount
            wOpts.topCount = (targetId == "ALL") and 10 or repTopCount
            local topCrates, cCount = PF.ReputationEngine.FindTopWaylaidCrates(cOpts)
            local topWrits, wCount = PF.ReputationEngine.FindTopCraftsmanWrits(wOpts)
            evaluatedCurrencyCount = evaluatedCurrencyCount + (cCount or 0)
            evaluatedRepCount = evaluatedRepCount + (wCount or 0)
            for _, p in ipairs(topCrates) do table.insert(currencyPlays, p) end
            for _, p in ipairs(topWrits) do table.insert(repPlays, p) end
        elseif type(provider.turnIns) == "table" then
            for _, rule in ipairs(provider.turnIns) do
                local evaluated = PF.ReputationEngine.EvaluateGenericTurnIn(provider, rule, evalOpts)
                if evaluated then
                    if evaluated.rewardKind == "CURRENCY" then
                        evaluatedCurrencyCount = evaluatedCurrencyCount + 1
                        table.insert(currencyPlays, evaluated)
                    else
                        evaluatedRepCount = evaluatedRepCount + 1
                        table.insert(repPlays, evaluated)
                    end
                end
            end
        end
    end

    table.sort(currencyPlays, function(a, b)
        if math.abs((a.costPerUnit or math.huge) - (b.costPerUnit or math.huge)) > EPSILON then
            return (a.costPerUnit or math.huge) < (b.costPerUnit or math.huge)
        end
        return (a.rewardAmount or 0) > (b.rewardAmount or 0)
    end)
    table.sort(repPlays, function(a, b)
        if math.abs((a.costPerUnit or math.huge) - (b.costPerUnit or math.huge)) > EPSILON then
            return (a.costPerUnit or math.huge) < (b.costPerUnit or math.huge)
        end
        return (a.rewardAmount or 0) > (b.rewardAmount or 0)
    end)

    local topCurrency = {}
    for i = 1, math.min(currencyTopCount, #currencyPlays) do
        currencyPlays[i].rank = i
        table.insert(topCurrency, currencyPlays[i])
    end
    local topRep = {}
    for i = 1, math.min(repTopCount, #repPlays) do
        repPlays[i].rank = i
        table.insert(topRep, repPlays[i])
    end

    local providerDisplayName = (activeProvider and type(activeProvider.getName) == "function" and activeProvider.getName(options.faction))
        or (activeProvider and activeProvider.name)
        or ((targetId == "ALL") and "All Reputations & Currencies" or factionInfo.name)

    local standing = PF.ReputationEngine.GetCharacterStanding(providerDisplayName)

    local result = {
        providerId = targetId,
        provider = activeProvider,
        providerName = providerDisplayName,
        faction = (activeProvider and type(activeProvider.getTurnInInfo) == "function" and activeProvider.getTurnInInfo(options.faction)) or factionInfo,
        standing = standing,
        currencySectionTitle = (activeProvider and activeProvider.currencySectionTitle) or "Best Currency Plays",
        repSectionTitle = (activeProvider and activeProvider.repSectionTitle) or "Best Reputation Plays",
        currencyPlays = topCurrency,
        repPlays = topRep,
        crates = topCurrency,
        writs = topRep,
        evaluatedCrateCount = evaluatedCurrencyCount,
        evaluatedWritCount = evaluatedRepCount,
        timestamp = (_G.time and _G.time()) or 0,
    }

    if Profitable_DB then
        Profitable_DB.lastReputationPlays = result
    end

    return result
end

function PF.ReputationEngine.FindTopSupplyPlays(options)
    return PF.ReputationEngine.FindTopPlaysForProvider("SUPPLY_FACTION", options)
end

function PF.ReputationEngine.FormatCrateSummary(rank, play)
    if type(play) ~= "table" then return "" end
    local fmt = PF.Formatter.FormatMoneyColored
    local fillTxt = play.bestFill
        and string.format("Fill: %dx %s", play.bestFill.quantity or 0, play.bestFill.name or "?")
        or (play.subtitle or "Turn-In")
    return string.format(
        "#%d %s (+%d %s) | %s | %s/ea (%.1f/g) | Total: %s",
        rank or play.rank or 1,
        play.crateName or play.playTitle or "Currency Play",
        play.favorReward or play.rewardAmount or 0,
        play.currencyName or "Favor",
        fillTxt,
        fmt(play.costPerFavorRounded or play.costPerUnitRounded or play.costPerUnit, true),
        play.favorPerGold or play.rewardPerGold or 0,
        fmt(play.totalCost, true)
    )
end

function PF.ReputationEngine.FormatWritSummary(rank, play)
    if type(play) ~= "table" then return "" end
    local fmt = PF.Formatter.FormatMoneyColored
    local methodTag = (play.acquireMethod == "CRAFT") and "Craft" or "Buy"
    local skillTag = play.givesSkillUp and " [+Skill]" or ""
    local targetTxt = play.targetItemName
        and string.format("%s %dx %s%s", methodTag, play.quantity or 1, play.targetItemName, skillTag)
        or (play.subtitle or "Turn-In")
    return string.format(
        "#%d %s (+%d Rep) | %s | %s/Rep (%.1f Rep/g) | Total: %s",
        rank or play.rank or 1,
        play.writName or play.playTitle or "Rep Play",
        play.repReward or play.rewardAmount or 0,
        targetTxt,
        fmt(play.costPerRepRounded or play.costPerUnitRounded or play.costPerUnit, true),
        play.repPerGold or play.rewardPerGold or 0,
        fmt(play.totalCost, true)
    )
end

-- ============================================================================
-- 8. Bag Ready-to-Fill Helper, Cached Benchmarks & Tooltip Evaluators
-- ============================================================================

local TOOLTIP_CACHE_TTL = 20
local benchmarkCache = nil
local cheapestFillCache = nil

local function GetNowSeconds()
    if _G.GetTime then
        local ok, t = pcall(_G.GetTime)
        if ok and type(t) == "number" and t == t and t < math.huge then
            return t
        end
    end
    if _G.time then
        local ok, t = pcall(_G.time)
        if ok and type(t) == "number" and t == t and t < math.huge then
            return t
        end
    end
    return 0
end

local function GetBagCountSafe(itemId)
    if PF.Formatter and PF.Formatter.GetBagCount then
        return PF.Formatter.GetBagCount(itemId)
    end
    if PF.Formatter and PF.Formatter.GetInventoryCount then
        return PF.Formatter.GetInventoryCount(itemId, false)
    end
    return 0
end

local function BuildSupplyCacheSignature(options)
    local _, _, diplomatPct, perfPct = 1, 1, 0, 0
    if PF.GetLegacyMultipliers then
        _, _, diplomatPct, perfPct = PF.GetLegacyMultipliers(options)
    end
    local priceMode = (PF.GetPriceSourceMode and PF.GetPriceSourceMode()) or "AUTO"
    local pcfFull = (_G.PCF_DB and tonumber(_G.PCF_DB.lastFullScan)) or 0
    local pcfRep = (_G.PCF_DB and tonumber(_G.PCF_DB.lastReplicateScan)) or 0
    local atrRev = (PF.AuctionatorSource and PF.AuctionatorSource.GetCacheRevision and PF.AuctionatorSource.GetCacheRevision()) or 0
    local feed = PF.MarketFeed and PF.MarketFeed.GetFeedTable and PF.MarketFeed.GetFeedTable()
    local feedTs = (type(feed) == "table" and tonumber(feed.timestamp)) or 0
    return string.format("%.2f|%.2f|%s|%d|%d|%d|%d", diplomatPct, perfPct, priceMode, pcfFull, pcfRep, atrRev, feedTs)
end

function PF.ReputationEngine.InvalidateTooltipCache()
    benchmarkCache = nil
    cheapestFillCache = nil
end

local function AreRecipeReagentsInBags(recipe, neededQty)
    if type(recipe) ~= "table" then return false end
    local norm = PF.RecipeDatabase and PF.RecipeDatabase.NormalizeReagents and PF.RecipeDatabase.NormalizeReagents(recipe.reagents)
    if not norm or #norm == 0 then return false end
    local perCraftMade = math.max(1, math.floor(tonumber(recipe.minMade or recipe.outputQty or recipe.avgMade) or 1))
    local craftsNeeded = math.ceil(math.max(1, neededQty or 1) / perCraftMade)
    for _, r in ipairs(norm) do
        local rQty = math.max(1, math.floor(tonumber(r.count) or 1)) * craftsNeeded
        if GetBagCountSafe(r.itemId) < rQty then
            return false
        end
    end
    return true
end

function PF.ReputationEngine.IsPlayReadyInBags(play)
    if type(play) ~= "table" then return false end
    if play.supplyKind == "CRATE" then
        local fills = play.allFillOptions
        if (type(fills) ~= "table" or #fills == 0) and PF.ReputationDatabase and PF.ReputationDatabase.GetWaylaidCrateById then
            local crate = PF.ReputationDatabase.GetWaylaidCrateById(play.itemId)
            fills = crate and crate.fillOptions
        end
        if type(fills) == "table" then
            for _, fill in ipairs(fills) do
                local qty = math.max(1, math.floor(tonumber(fill.quantity) or 1))
                if fill.itemId and GetBagCountSafe(fill.itemId) >= qty then
                    return true
                end
            end
        end
        return false
    elseif play.supplyKind == "WRIT" then
        local qty = math.max(1, math.floor(tonumber(play.quantity) or 1))
        if play.targetItemId and GetBagCountSafe(play.targetItemId) >= qty then
            return true
        end
        local recipe = play.recipe or FindKnownRecipeForOutput(play.targetItemId)
        if recipe and AreRecipeReagentsInBags(recipe, qty) then
            return true
        end
        return false
    end
    return false
end

function PF.ReputationEngine.GetSupplyBenchmark(options)
    options = options or {}
    local useCache = (not options.forceRefresh) and (not options.customOrderBooks) and (not options.crates) and (not options.writs)
    local now = GetNowSeconds()
    local sig = BuildSupplyCacheSignature(options)

    if useCache and benchmarkCache and benchmarkCache.sig == sig and (now - benchmarkCache.ts) < TOOLTIP_CACHE_TTL then
        return benchmarkCache.value
    end

    local evalOpts = {}
    for k, v in pairs(options) do evalOpts[k] = v end
    evalOpts.topCount = 1

    local topCrates = PF.ReputationEngine.FindTopWaylaidCrates(evalOpts)
    local topWrits = PF.ReputationEngine.FindTopCraftsmanWrits(evalOpts)
    local bestCrate = topCrates and topCrates[1] or nil
    local bestWrit = topWrits and topWrits[1] or nil

    local bestReceiptCPR = bestCrate and bestCrate.receiptCostPerRep or nil
    local bestWritCPR = bestWrit and bestWrit.costPerRep or nil

    local bestCostPerRep = nil
    local bestRepSource = nil
    if bestReceiptCPR and bestWritCPR then
        if bestReceiptCPR <= bestWritCPR then
            bestCostPerRep = bestReceiptCPR
            bestRepSource = "RECEIPT"
        else
            bestCostPerRep = bestWritCPR
            bestRepSource = "WRIT"
        end
    elseif bestReceiptCPR then
        bestCostPerRep = bestReceiptCPR
        bestRepSource = "RECEIPT"
    elseif bestWritCPR then
        bestCostPerRep = bestWritCPR
        bestRepSource = "WRIT"
    end

    local _, _, diplomatPct, perfPct = 1, 1, 0, 0
    if PF.GetLegacyMultipliers then
        _, _, diplomatPct, perfPct = PF.GetLegacyMultipliers(options)
    end

    local result = {
        bestCostPerRep = bestCostPerRep,
        bestRepSource = bestRepSource,
        bestReceiptCostPerRep = bestReceiptCPR,
        bestWritCostPerRep = bestWritCPR,
        bestCrate = bestCrate,
        bestWrit = bestWrit,
        legacyDiplomatPercent = diplomatPct,
        legacyPerformanceBonusPercent = perfPct,
    }

    if useCache then
        benchmarkCache = { sig = sig, ts = now, value = result }
    end
    return result
end

function PF.ReputationEngine.GetCheapestCrateFillMap(options)
    options = options or {}
    local useCache = (not options.forceRefresh) and (not options.customOrderBooks) and (not options.crates)
    local now = GetNowSeconds()
    local sig = BuildSupplyCacheSignature(options)

    if useCache and cheapestFillCache and cheapestFillCache.sig == sig and (now - cheapestFillCache.ts) < TOOLTIP_CACHE_TTL then
        return cheapestFillCache.value
    end

    local map = {}
    local crates = options.crates or (PF.ReputationDatabase and PF.ReputationDatabase.GetWaylaidCrates and PF.ReputationDatabase.GetWaylaidCrates()) or {}
    for _, crate in ipairs(crates) do
        local best = nil
        for _, fill in ipairs(crate.fillOptions or {}) do
            local qty = math.max(1, math.floor(tonumber(fill.quantity) or 1))
            local cInfo = ResolveItemBundleCost(fill.itemId, qty, options)
            if cInfo and cInfo.totalCost and cInfo.totalCost > 0 then
                if not best or cInfo.totalCost < best.totalCost or (cInfo.totalCost == best.totalCost and (fill.itemId or 0) < (best.itemId or 0)) then
                    best = {
                        itemId = fill.itemId,
                        name = fill.name,
                        quantity = qty,
                        totalCost = cInfo.totalCost,
                        source = cInfo.source,
                    }
                end
            end
        end
        if best and best.itemId then
            map[best.itemId] = map[best.itemId] or {}
            table.insert(map[best.itemId], {
                crate = crate,
                crateItemId = crate.itemId,
                crateName = crate.name,
                quantity = best.quantity,
                totalCost = best.totalCost,
                favorReward = crate.favorReward,
                source = best.source,
            })
        end
    end

    if useCache then
        cheapestFillCache = { sig = sig, ts = now, value = map }
    end
    return map
end

function PF.ReputationEngine.EvaluateCrateForTooltip(itemId, options)
    if not itemId or not PF.ReputationDatabase or not PF.ReputationDatabase.GetWaylaidCrateById then
        return nil
    end
    local crate = PF.ReputationDatabase.GetWaylaidCrateById(itemId)
    if not crate then return nil end
    options = options or {}

    local repMult, favorMult, diplomatPct, perfPct = 1, 1, 0, 0
    if PF.GetLegacyMultipliers then
        repMult, favorMult, diplomatPct, perfPct = PF.GetLegacyMultipliers(options)
    end

    local allOptions = {}
    local hasReadyInBags = false
    for _, fill in ipairs(crate.fillOptions or {}) do
        local qty = math.max(1, math.floor(tonumber(fill.quantity) or 1))
        local bagCount = GetBagCountSafe(fill.itemId)
        local ready = (bagCount >= qty)
        if ready then hasReadyInBags = true end
        local cInfo = ResolveItemBundleCost(fill.itemId, qty, options)
        table.insert(allOptions, {
            itemId = fill.itemId,
            name = fill.name,
            quantity = qty,
            bagCount = bagCount,
            readyInBags = ready,
            totalCost = cInfo and cInfo.totalCost or nil,
            avgUnitPrice = cInfo and cInfo.avgUnitPrice or nil,
            source = cInfo and cInfo.source or nil,
            verified = cInfo and (cInfo.verified == true) or false,
        })
    end

    table.sort(allOptions, function(a, b)
        local aPriced = (a.totalCost ~= nil and a.totalCost > 0)
        local bPriced = (b.totalCost ~= nil and b.totalCost > 0)
        if aPriced ~= bPriced then
            return aPriced
        end
        if aPriced and a.totalCost ~= b.totalCost then
            return a.totalCost < b.totalCost
        end
        if a.readyInBags ~= b.readyInBags then
            return a.readyInBags
        end
        return (a.itemId or 0) < (b.itemId or 0)
    end)

    local bestFill = allOptions[1]
    local fillCost = (bestFill and bestFill.totalCost) or nil
    local silverPayout = crate.silverPayout or 0
    local netCost = fillCost and math.max(0, fillCost - silverPayout) or nil
    local baseFavor = crate.favorReward or 0
    local effectiveFavor = baseFavor * favorMult
    local costPerFavor = (fillCost and effectiveFavor > 0) and (fillCost / effectiveFavor) or nil
    local receipt = PF.ReputationDatabase.FORGED_RECEIPT
    local receiptFavorCost = (receipt and receipt.favorCost) or 15
    local receiptRepReward = (receipt and receipt.repReward) or 50
    local receiptCostPerRep = (costPerFavor) and ((costPerFavor * receiptFavorCost) / (receiptRepReward * repMult)) or nil

    return {
        crate = crate,
        itemId = crate.itemId,
        name = crate.name,
        tier = crate.tier,
        quality = crate.quality or 1,
        baseFavor = baseFavor,
        effectiveFavor = effectiveFavor,
        silverPayout = silverPayout,
        bestFill = bestFill,
        allFillOptions = allOptions,
        hasReadyInBags = hasReadyInBags,
        fillCost = fillCost,
        netCost = netCost,
        costPerFavor = costPerFavor,
        receiptCostPerRep = receiptCostPerRep,
        legacyDiplomatPercent = diplomatPct,
        legacyPerformanceBonusPercent = perfPct,
    }
end

function PF.ReputationEngine.EvaluateWritForTooltip(itemId, titleText, options)
    if not PF.ReputationDatabase then return nil end
    options = options or {}

    local writ = itemId and PF.ReputationDatabase.GetCraftsmanWritById and PF.ReputationDatabase.GetCraftsmanWritById(itemId) or nil
    if not writ and type(titleText) == "string" and titleText ~= "" then
        local cleanTitle = titleText:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match("^%s*(.-)%s*$") or ""
        if cleanTitle ~= "" and PF.ReputationDatabase.GetCraftsmanWritByWritName then
            writ = PF.ReputationDatabase.GetCraftsmanWritByWritName(cleanTitle)
        end
        if not writ then
            local targetName = cleanTitle:match("^Craftsman's Writ:%s*(.+)$")
            if targetName and targetName ~= "" then
                local curated = PF.ReputationDatabase.GetCraftsmanWritByTargetName and PF.ReputationDatabase.GetCraftsmanWritByTargetName(targetName)
                if curated then
                    writ = curated
                else
                    local byNameLower = BuildItemNameIndex()
                    local targetMatch = byNameLower and byNameLower[targetName:lower()]
                    local tier, repReward, reqLevel = PF.ReputationDatabase.InferWritTierAndRep(targetMatch and targetMatch.itemLevel, itemId)
                    writ = {
                        writItemId = itemId,
                        writName = cleanTitle,
                        tier = tier,
                        repReward = repReward,
                        reqLevel = reqLevel,
                        targetItemId = targetMatch and targetMatch.itemId or nil,
                        targetItemName = targetName,
                        quantity = 1,
                    }
                end
            end
        end
    end

    if not writ then return nil end

    local repMult, _, diplomatPct = 1, 1, 0
    if PF.GetLegacyMultipliers then
        repMult, _, diplomatPct = PF.GetLegacyMultipliers(options)
    end

    local qty = math.max(1, math.floor(tonumber(writ.quantity) or 1))
    local targetItemId = writ.targetItemId
    local targetName = writ.targetItemName or (targetItemId and LookupKnownItemName(targetItemId)) or "Unknown Item"
    local bagCount = targetItemId and GetBagCountSafe(targetItemId) or 0
    local readyInBags = (targetItemId ~= nil and bagCount >= qty)

    local ahCostInfo = targetItemId and ResolveItemBundleCost(targetItemId, qty, options) or nil
    local craftCostInfo = (targetItemId and options.allowCrafting ~= false)
        and EvaluateCraftCostForItem(targetItemId, qty, writ.recipe, options) or nil
    local knownRecipe = (craftCostInfo and craftCostInfo.recipe) or (targetItemId and FindKnownRecipeForOutput(targetItemId)) or nil
    local craftMatsReadyInBags = (not readyInBags) and knownRecipe and AreRecipeReagentsInBags(knownRecipe, qty) or false

    local fillCost = nil
    local source = nil
    if ahCostInfo and craftCostInfo then
        if craftCostInfo.totalCost < ahCostInfo.totalCost then
            fillCost = craftCostInfo.totalCost
            source = "Craft"
        else
            fillCost = ahCostInfo.totalCost
            source = (ahCostInfo.source == "Vendor") and "Vendor" or "AH"
        end
    elseif craftCostInfo then
        fillCost = craftCostInfo.totalCost
        source = "Craft"
    elseif ahCostInfo then
        fillCost = ahCostInfo.totalCost
        source = (ahCostInfo.source == "Vendor") and "Vendor" or "AH"
    end

    local writCostInfo = (options.isOnAH and itemId) and ResolveItemBundleCost(itemId, 1, options) or nil
    local writCost = writCostInfo and writCostInfo.totalCost or nil
    local totalEvalCost = fillCost and (fillCost + (writCost or 0)) or nil

    local baseRep = writ.repReward or 0
    local effectiveRep = baseRep * repMult
    local costPerRep = (totalEvalCost and effectiveRep > 0) and (totalEvalCost / effectiveRep) or nil
    local benchmark = PF.ReputationEngine.GetSupplyBenchmark(options)
    local goldPayout = writ.goldPayout
        or (PF.ReputationDatabase and PF.ReputationDatabase.WRIT_TIER_GOLD and PF.ReputationDatabase.WRIT_TIER_GOLD[writ.tier])
        or 0
    local netCostAfterGold = totalEvalCost and math.max(0, totalEvalCost - goldPayout) or nil

    local isCompleted = false
    if PF.IsWritCompleted then
        isCompleted = PF.IsWritCompleted(writ)
            or (itemId ~= nil and PF.IsWritCompleted(itemId))
            or (type(writ.writName) == "string" and PF.IsWritCompleted(writ.writName))
    end

    local verdict = nil
    local verdictColor = nil
    local skipReason = nil
    if isCompleted then
        verdict = "COMPLETED"
        verdictColor = "cffff5555"
        skipReason = "Already turned in"
    elseif readyInBags or craftMatsReadyInBags then
        verdict = "FILL"
        verdictColor = "cff00ff88"
    elseif costPerRep and benchmark and benchmark.bestCostPerRep and benchmark.bestCostPerRep > 0 then
        if costPerRep <= benchmark.bestCostPerRep * 1.15 then
            verdict = options.isOnAH and "BUY" or "FILL"
            verdictColor = "cff00ff88"
        elseif costPerRep <= benchmark.bestCostPerRep * 1.50 then
            verdict = "OK"
            verdictColor = "cffffcc00"
        else
            verdict = "SKIP"
            verdictColor = "cffff5555"
            if benchmark.bestRepSource == "RECEIPT" then
                skipReason = "Cheaper via Crate/Receipt"
            else
                skipReason = "Cheaper Writ available"
            end
        end
    end

    return {
        writ = writ,
        writItemId = itemId or writ.writItemId,
        writName = writ.writName,
        tier = writ.tier,
        isOneTime = (writ.oneTime ~= false),
        isCompleted = isCompleted,
        goldPayout = goldPayout,
        netCostAfterGold = netCostAfterGold,
        targetItemId = targetItemId,
        targetItemName = targetName,
        quantity = qty,
        bagCount = bagCount,
        readyInBags = readyInBags,
        craftMatsReadyInBags = craftMatsReadyInBags,
        ahCost = ahCostInfo and ahCostInfo.totalCost or nil,
        craftCost = craftCostInfo and craftCostInfo.totalCost or nil,
        fillCost = fillCost,
        writCost = writCost,
        totalEvalCost = totalEvalCost,
        source = source,
        baseRep = baseRep,
        effectiveRep = effectiveRep,
        costPerRep = costPerRep,
        benchmark = benchmark,
        verdict = verdict,
        verdictColor = verdictColor,
        skipReason = skipReason,
        legacyDiplomatPercent = diplomatPct,
    }
end

function PF.ReputationEngine.EvaluateSealedWritForTooltip(itemId, options)
    if not itemId or not PF.ReputationDatabase or not PF.ReputationDatabase.GetSealedWritById then
        return nil
    end
    local sw = PF.ReputationDatabase.GetSealedWritById(itemId)
    if not sw then return nil end
    options = options or {}

    local repMult, _, diplomatPct = 1, 1, 0
    if PF.GetLegacyMultipliers then
        repMult, _, diplomatPct = PF.GetLegacyMultipliers(options)
    end

    local baseRep = sw.repReward or 0
    local effectiveRep = baseRep * repMult
    local benchmark = PF.ReputationEngine.GetSupplyBenchmark(options)

    return {
        sealedWrit = sw,
        itemId = sw.itemId,
        name = sw.name,
        tier = sw.tier,
        reqLevel = sw.reqLevel,
        baseRep = baseRep,
        effectiveRep = effectiveRep,
        benchmark = benchmark,
        legacyDiplomatPercent = diplomatPct,
    }
end
