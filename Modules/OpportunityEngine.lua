local PF = _G.PF or {}
_G.PF = PF
_G.Profitable = PF

PF.OpportunityEngine = {}

local ACTION_LABELS = {
    VENDOR       = "Vendor",
    BUY_DE       = "Buy and DE",
    CRAFT_VENDOR = "Craft and Vendor",
    CRAFT_AH     = "Craft and AH",
    CRAFT_DE     = "Craft and DE",
}

PF.OpportunityEngine.ACTION_LABELS = ACTION_LABELS

-- Optional per-pass memoization active during FindTopOpportunities() when customOrderBooks == nil
local activePassMemo = nil

local function GetMemoizedInventoryCounts(itemId, localCache)
    if not itemId or itemId <= 0 then
        return 0, 0
    end
    local cache = localCache or activePassMemo
    if cache and cache.invByItem then
        local hit = cache.invByItem[itemId]
        if hit then
            return hit[1], hit[2]
        end
    end
    local inBags = PF.Formatter.GetInventoryCount(itemId, false)
    local inBank = math.max(0, PF.Formatter.GetInventoryCount(itemId, true) - inBags)
    if cache and cache.invByItem then
        cache.invByItem[itemId] = { inBags, inBank }
    end
    return inBags, inBank
end

-- Resolves pure AH unit price and available count without falling back to Vendor sell price
local function ResolveAHPriceUncached(itemId, itemLink)
    if not itemId or itemId <= 0 then
        return nil, 0, nil
    end

    -- 1. Check live verified orderBookCache if fresh (within 10 minutes)
    if Profitable_DB and Profitable_DB.orderBookCache and Profitable_DB.orderBookCache[itemId] then
        local ob = Profitable_DB.orderBookCache[itemId]
        if (time() - (ob.timestamp or 0)) <= 600 then
            if ob.unavailable then
                return nil, 0, nil
            end
            if type(ob.listings) == "table" and #ob.listings > 0 then
                local totalQty = 0
                local minUnit = nil
                for _, tier in ipairs(ob.listings) do
                    if tier.unitPrice and tier.unitPrice > 0 and tier.quantity and tier.quantity > 0 then
                        totalQty = totalQty + tier.quantity
                        if not minUnit or tier.unitPrice < minUnit then
                            minUnit = tier.unitPrice
                        end
                    end
                end
                if minUnit and totalQty > 0 then
                    return minUnit, totalQty, "Verified AH"
                end
            end
        end
    end

    -- 2. Resolve according to configured Price Source mode ("AUTO" | "PCF" | "AUCTIONATOR")
    local mode = (PF.GetPriceSourceMode and PF.GetPriceSourceMode()) or "AUTO"

    if mode == "AUCTIONATOR" then
        if PF.AuctionatorSource and PF.AuctionatorSource.GetItemData then
            local atr = PF.AuctionatorSource.GetItemData(itemId, itemLink)
            if atr and atr.minBuyout and atr.minBuyout > 0 then
                return atr.minBuyout, math.max(1, atr.count or 1), atr.source or "Auctionator"
            end
        end
        return nil, 0, nil
    end

    local pcfEntry = (_G.PCF_DB and type(_G.PCF_DB.prices) == "table") and _G.PCF_DB.prices[itemId] or nil
    local pcfValid = pcfEntry and pcfEntry.minBuyout and pcfEntry.minBuyout > 0
    local pcfTs = (pcfValid and tonumber(pcfEntry.lastUpdated)) or 0

    local feedData = (PF.MarketFeed and PF.MarketFeed.IsFresh and PF.MarketFeed.IsFresh())
        and PF.MarketFeed.GetItemData(itemId)
        or nil
    local feedTs = (feedData and tonumber(feedData.timestamp)) or 0

    local atrData = nil
    local atrTs = 0
    if mode == "AUTO" and PF.AuctionatorSource and PF.AuctionatorSource.GetItemData then
        atrData = PF.AuctionatorSource.GetItemData(itemId, itemLink)
        atrTs = (atrData and tonumber(atrData.timestamp)) or 0
    end

    if mode == "AUTO" and atrData and atrData.minBuyout and atrData.minBuyout > 0 then
        local atrBeatsPCF = (not pcfValid) or (atrTs > pcfTs)
        local atrBeatsFeed = (not feedData) or (atrTs > feedTs)
        if atrBeatsPCF and atrBeatsFeed then
            return atrData.minBuyout, math.max(1, atrData.count or 1), atrData.source or "Auctionator"
        end
    end

    if feedData and (not pcfValid or feedTs > pcfTs) then
        return feedData.minBuyout, feedData.totalQuantity, "API Feed"
    end

    if pcfValid then
        local count = (pcfEntry.count and pcfEntry.count > 0) and pcfEntry.count or 1
        return pcfEntry.minBuyout, count, pcfEntry.source or "PCF Scan"
    end

    -- 3. Fallback to PCF.ProviderRegistry.ResolveAHPrice (TSM / Auctionator)
    if mode ~= "PCF" and _G.PCF and _G.PCF.ProviderRegistry and _G.PCF.ProviderRegistry.ResolveAHPrice then
        local ok, ahPrice, ahSource = pcall(_G.PCF.ProviderRegistry.ResolveAHPrice, itemLink, itemId)
        if ok and type(ahPrice) == "number" and ahPrice > 0 then
            local count = (_G.PCF_DB and _G.PCF_DB.prices and _G.PCF_DB.prices[itemId] and _G.PCF_DB.prices[itemId].count) or 20
            return math.floor(ahPrice), math.max(1, count), ahSource or "External AH"
        end
    end

    return nil, 0, nil
end

function PF.OpportunityEngine.ResolveAHPrice(itemId, itemLink)
    if not itemId or itemId <= 0 then
        return nil, 0, nil
    end
    if activePassMemo and activePassMemo.ahPrices and itemLink == nil then
        local cached = activePassMemo.ahPrices[itemId]
        if cached ~= nil then
            if cached == false then
                return nil, 0, nil
            end
            return cached[1], cached[2], cached[3]
        end
        local p, c, s = ResolveAHPriceUncached(itemId, nil)
        activePassMemo.ahPrices[itemId] = p and { p, c, s } or false
        return p, c, s
    end
    return ResolveAHPriceUncached(itemId, itemLink)
end

-- Returns an ascending-price array of { unitPrice = number, quantity = number }
function PF.OpportunityEngine.GetOrderBook(itemId, customOrderBooks)
    if not itemId or itemId <= 0 then
        return {}
    end

    local rawListings = nil
    if type(customOrderBooks) == "table" and type(customOrderBooks[itemId]) == "table" then
        rawListings = customOrderBooks[itemId]
    elseif Profitable_DB and Profitable_DB.orderBookCache and Profitable_DB.orderBookCache[itemId] then
        local ob = Profitable_DB.orderBookCache[itemId]
        if (time() - (ob.timestamp or 0)) <= 600 then
            if ob.unavailable then
                return {}
            end
            if type(ob.listings) == "table" and #ob.listings > 0 then
                rawListings = ob.listings
            end
        end
    end

    local mode = (PF.GetPriceSourceMode and PF.GetPriceSourceMode()) or "AUTO"
    if not rawListings and mode ~= "AUCTIONATOR" and PF.MarketFeed and PF.MarketFeed.IsFresh and PF.MarketFeed.IsFresh() then
        local feedListings, feedTs = PF.MarketFeed.GetOrderBook(itemId)
        local pcfEntry = (_G.PCF_DB and type(_G.PCF_DB.prices) == "table") and _G.PCF_DB.prices[itemId] or nil
        local pcfTs = (pcfEntry and pcfEntry.lastUpdated) or 0
        if feedListings and feedTs >= pcfTs then
            rawListings = feedListings
        end
    end

    if type(rawListings) == "table" then
        local byPrice = {}
        local tiers = {}
        for _, row in ipairs(rawListings) do
            local up = row and row.unitPrice and math.floor(row.unitPrice)
            local qty = row and row.quantity and math.floor(row.quantity)
            if up and up > 0 and qty and qty > 0 then
                if not byPrice[up] then
                    byPrice[up] = { unitPrice = up, quantity = qty }
                    table.insert(tiers, byPrice[up])
                else
                    byPrice[up].quantity = byPrice[up].quantity + qty
                end
            end
        end
        table.sort(tiers, function(a, b) return a.unitPrice < b.unitPrice end)
        return tiers
    end

    local unitPrice, count = PF.OpportunityEngine.ResolveAHPrice(itemId)
    if unitPrice and unitPrice > 0 and count and count > 0 then
        return {
            { unitPrice = unitPrice, quantity = count }
        }
    end

    return {}
end

-- Resolves whether a reagent is cheapest from Vendor, direct AH, or Intermediate Crafting
local function ResolveReagentPlan(reagentList, customOrderBooks)
    local expanded = {}
    local intermediateSteps = {}
    local allowIntermediate = not (Profitable_DB and Profitable_DB.settings and Profitable_DB.settings.useIntermediateCrafting == false)

    local function AddExpandedReagent(itemId, count, name, link, isDirect)
        local vendorBuy = PF.VendorDatabase.GetVendorBuyPrice(itemId)
        local ahUnit = PF.OpportunityEngine.ResolveAHPrice(itemId, link)

        local source = "AH"
        if vendorBuy and vendorBuy > 0 then
            if not ahUnit or vendorBuy <= ahUnit then
                source = "Vendor"
            end
        end

        for _, existing in ipairs(expanded) do
            if existing.itemId == itemId and existing.source == source then
                existing.countPerUnit = existing.countPerUnit + count
                if isDirect then
                    existing.directCountPerUnit = (existing.directCountPerUnit or 0) + count
                end
                return
            end
        end

        local meta = PF.VendorDatabase.GetItemMetadata(itemId, link)
        local resolvedName = name or (meta and meta.name) or string.format("Item #%d", itemId)
        table.insert(expanded, {
            itemId = itemId,
            name = resolvedName,
            link = PF.Formatter.BuildItemLink(itemId, resolvedName, meta and meta.quality, link),
            countPerUnit = count,
            directCountPerUnit = isDirect and count or 0,
            source = source,
            vendorUnitPrice = (source == "Vendor") and vendorBuy or nil,
        })
    end

    for _, r in ipairs(reagentList) do
        local itemId = r.itemId
        local countNeeded = r.count or r.countPerUnit or 1
        local vendorBuy = PF.VendorDatabase.GetVendorBuyPrice(itemId)

        if vendorBuy and vendorBuy > 0 then
            AddExpandedReagent(itemId, countNeeded, r.name, r.link, true)
        else
            local directBook = PF.OpportunityEngine.GetOrderBook(itemId, customOrderBooks)
            local directUnitPrice = (#directBook > 0) and directBook[1].unitPrice or nil
            local usedIntermediate = false

            if allowIntermediate and PF.RecipeScanner and PF.RecipeScanner.GetIntermediateRecipeForItem then
                local interRecipe = PF.RecipeScanner.GetIntermediateRecipeForItem(itemId)
                if interRecipe and interRecipe.reagents and #interRecipe.reagents > 0 then
                    if PF.RecipeScanner.NormalizeRecipeProfession then
                        PF.RecipeScanner.NormalizeRecipeProfession(interRecipe)
                    end
                    local avgMade = (interRecipe.avgMade and interRecipe.avgMade > 0) and interRecipe.avgMade or 1
                    local subCost = 0
                    local subAvailable = true
                    for _, subR in ipairs(interRecipe.reagents) do
                        local subVendor = PF.VendorDatabase.GetVendorBuyPrice(subR.itemId)
                        local subBook = PF.OpportunityEngine.GetOrderBook(subR.itemId, customOrderBooks)
                        local subUnit = subVendor or ((#subBook > 0) and subBook[1].unitPrice) or nil
                        if subUnit and subUnit > 0 then
                            subCost = subCost + (subUnit * subR.count)
                        else
                            subAvailable = false
                            break
                        end
                    end
                    local craftUnitCost = subAvailable and math.ceil(subCost / avgMade) or nil
                    if craftUnitCost and (not directUnitPrice or craftUnitCost < directUnitPrice) then
                        usedIntermediate = true
                        local batchesPerCraft = countNeeded / avgMade
                        local interMeta = PF.VendorDatabase.GetItemMetadata(itemId, r.link)
                        local interOutputName = r.name or (interMeta and interMeta.name) or interRecipe.name or string.format("Item #%d", itemId)
                        local interOutputLink = PF.Formatter.BuildItemLink(itemId, interOutputName, interMeta and interMeta.quality, r.link)
                        local stepReagents = {}
                        for _, subR in ipairs(interRecipe.reagents) do
                            local subMeta = PF.VendorDatabase.GetItemMetadata(subR.itemId, subR.link)
                            local subName = subR.name or (subMeta and subMeta.name) or string.format("Item #%d", subR.itemId)
                            local rawCount = math.ceil(subR.count * batchesPerCraft)
                            table.insert(stepReagents, {
                                itemId = subR.itemId,
                                name = subName,
                                countPerBatch = subR.count or 1,
                                countPerFinalUnit = rawCount,
                            })
                            AddExpandedReagent(subR.itemId, rawCount, subR.name, subR.link, false)
                        end
                        table.insert(intermediateSteps, {
                            recipeName = interRecipe.name,
                            profession = interRecipe.profession,
                            professionId = interRecipe.professionId,
                            recipeId = interRecipe.recipeId,
                            recipe = interRecipe,
                            outputItemId = itemId,
                            outputName = interOutputName,
                            outputLink = interOutputLink,
                            countPerUnit = countNeeded,
                            avgMade = avgMade,
                            reagents = stepReagents,
                        })
                    end
                end
            end

            if not usedIntermediate then
                AddExpandedReagent(itemId, countNeeded, r.name, r.link, true)
            end
        end
    end

    return expanded, intermediateSteps
end

-- Computes live inventory counts across BOTH intermediate crafted materials (e.g. Mithril Bar,
-- Solid Grinding Stone) and raw shopping list items (e.g. Mithril Ore, Solid Stone).
-- When the player already owns some or all of an intermediate material, the required quantity
-- of its raw reagents automatically shrinks (or drops to 0 when fully satisfied!).
function PF.OpportunityEngine.ComputeLiveInventoryState(opp)
    if type(opp) ~= "table" then return end

    local localInvMemo = activePassMemo or { invByItem = {} }
    local units = math.max(1, math.floor(tonumber(opp.quantity) or 1))
    local steps = type(opp.intermediateSteps) == "table" and opp.intermediateSteps or {}
    local neededFromStepsByItem = {}
    local fedBySteps = {}
    local satisfyingStepsByItem = {}

    for _, step in ipairs(steps) do
        if type(step) == "table" and step.outputItemId then
            if not step.recipe and PF.RecipeScanner and PF.RecipeScanner.GetIntermediateRecipeForItem then
                step.recipe = PF.RecipeScanner.GetIntermediateRecipeForItem(step.outputItemId)
            end
            if type(step.recipe) == "table" and PF.RecipeScanner and PF.RecipeScanner.NormalizeRecipeProfession then
                PF.RecipeScanner.NormalizeRecipeProfession(step.recipe)
                if step.recipe.profession then
                    step.profession = step.recipe.profession
                    step.professionId = step.recipe.professionId
                end
                step.recipeId = step.recipeId or step.recipe.recipeId
                step.avgMade = step.avgMade or step.recipe.avgMade
            end
            local totalNeeded = math.max(1, math.floor(tonumber(step.totalQuantity) or ((step.countPerUnit or 1) * units)))
            local avgMade = (type(step.avgMade) == "number" and step.avgMade > 0) and step.avgMade or 1
            local inBags, inBank = GetMemoizedInventoryCounts(step.outputItemId, localInvMemo)
            local remToCraft = math.max(0, totalNeeded - inBags)
            local remBatches = (remToCraft > 0) and math.ceil(remToCraft / avgMade) or 0

            step.totalQuantity = totalNeeded
            step.haveInBags = inBags
            step.haveInBank = inBank
            step.remainingToCraft = remToCraft
            step.remainingBatches = remBatches

            if not step.outputName or not step.outputLink then
                local meta = PF.VendorDatabase.GetItemMetadata(step.outputItemId)
                step.outputName = step.outputName or (meta and meta.name) or step.recipeName or string.format("Item #%d", step.outputItemId)
                step.outputLink = step.outputLink or PF.Formatter.BuildItemLink(step.outputItemId, step.outputName, meta and meta.quality)
            end

            local stepReagents = step.reagents
            if (type(stepReagents) ~= "table" or #stepReagents == 0) and type(step.recipe) == "table" and type(step.recipe.reagents) == "table" then
                stepReagents = {}
                for _, sr in ipairs(step.recipe.reagents) do
                    table.insert(stepReagents, {
                        itemId = sr.itemId,
                        name = sr.name,
                        countPerBatch = sr.count or 1,
                    })
                end
                step.reagents = stepReagents
            end

            local maxBatchesFromBags = remBatches
            if type(stepReagents) == "table" and #stepReagents > 0 then
                for _, subR in ipairs(stepReagents) do
                    if subR and subR.itemId then
                        local perBatch = math.max(1, math.floor(tonumber(subR.countPerBatch or subR.count) or 1))
                        fedBySteps[subR.itemId] = true
                        neededFromStepsByItem[subR.itemId] = (neededFromStepsByItem[subR.itemId] or 0) + (remBatches * perBatch)
                        if inBags > 0 then
                            satisfyingStepsByItem[subR.itemId] = satisfyingStepsByItem[subR.itemId] or {}
                            table.insert(satisfyingStepsByItem[subR.itemId], {
                                outputItemId = step.outputItemId,
                                outputName = step.outputName,
                                haveInBags = inBags,
                                totalQuantity = totalNeeded,
                            })
                        end
                        if remBatches > 0 then
                            local rawInBags = GetMemoizedInventoryCounts(subR.itemId, localInvMemo)
                            local canMakeBatches = math.floor(rawInBags / perBatch)
                            if canMakeBatches < maxBatchesFromBags then
                                maxBatchesFromBags = canMakeBatches
                            end
                        end
                    end
                end
            else
                maxBatchesFromBags = 0
            end

            step.matsReadyInBags = (remToCraft > 0 and maxBatchesFromBags >= remBatches)
            step.craftableBatchesNow = (remToCraft > 0) and math.max(0, math.min(remBatches, maxBatchesFromBags)) or 0
            step.craftableNow = (remToCraft > 0) and math.min(remToCraft, math.floor(maxBatchesFromBags * avgMade)) or 0
        end
    end

    local finalCraftableBatches = 0
    if type(opp.recipe) == "table" and type(opp.recipe.reagents) == "table" and #opp.recipe.reagents > 0 then
        local maxFinal = units
        for _, r in ipairs(opp.recipe.reagents) do
            if r and r.itemId then
                local perCast = math.max(1, math.floor(tonumber(r.count or r.countPerUnit) or 1))
                local have = GetMemoizedInventoryCounts(r.itemId, localInvMemo)
                local canMake = math.floor(have / perCast)
                if canMake < maxFinal then
                    maxFinal = canMake
                end
            end
        end
        finalCraftableBatches = math.max(0, maxFinal)
    end
    opp.finalCraftableBatches = finalCraftableBatches

    if type(opp.shoppingList) == "table" then
        for _, item in ipairs(opp.shoppingList) do
            if type(item) == "table" and item.itemId then
                local liveInBags, liveInBank = GetMemoizedInventoryCounts(item.itemId, localInvMemo)
                local inMail = (PF.AHVerifier and PF.AHVerifier.GetPurchasedInMailCount)
                    and (PF.AHVerifier.GetPurchasedInMailCount(item.itemId) or 0)
                    or 0
                local baseTotal = math.max(0, math.floor(tonumber(item.totalQuantity) or 0))
                local effectiveNeeded = baseTotal

                if fedBySteps[item.itemId] then
                    local directQty = math.max(0, math.floor(tonumber(item.directQuantity) or 0))
                    effectiveNeeded = directQty + (neededFromStepsByItem[item.itemId] or 0)
                end

                local remToBuy = math.max(0, effectiveNeeded - liveInBags - inMail)
                item.haveInBags = liveInBags
                item.haveInBank = liveInBank
                item.purchasedInMail = inMail
                item.effectiveQuantity = effectiveNeeded
                item.remainingToBuy = remToBuy
                item.purchasedCovered = (effectiveNeeded > 0 and remToBuy == 0 and inMail > 0 and liveInBags < effectiveNeeded)
                item.satisfiedByIntermediates = (effectiveNeeded < baseTotal)
                item.fullySatisfiedByIntermediates = (effectiveNeeded == 0 and baseTotal > 0)
                item.satisfyingSteps = satisfyingStepsByItem[item.itemId]
            end
        end
    end

    opp._inventoryComputed = true
    PF.OpportunityEngine.UpdateInProgressOpportunityPricing(opp)
end

-- Ultra-fast O(K) pricing & dynamic max-price adjustment for an active play already in progress.
-- Locks opp.quantity (never shrinks 3x -> 2x mid-shopping because earlier reagents spent wallet gold
-- or depleted cheap AH supply), prices already-bought items at their actual spent copper, and
-- dynamically adjusts each remaining unbought item's effectiveMaxUnitPrice from remaining headroom.
function PF.OpportunityEngine.UpdateInProgressOpportunityPricing(opp)
    if type(opp) ~= "table" or type(opp.shoppingList) ~= "table" or #opp.shoppingList == 0 then
        return false
    end

    local hasProgress = (opp._hasActivePurchases == true)
    if not hasProgress then
        for _, item in ipairs(opp.shoppingList) do
            if type(item) == "table" and (item.purchasedInMail or 0) > 0 then
                hasProgress = true
                opp._hasActivePurchases = true
                break
            end
        end
    end

    if not hasProgress then
        for _, item in ipairs(opp.shoppingList) do
            if type(item) == "table" then
                item.effectiveMaxUnitPrice = item.maxUnitPrice
            end
        end
        return false
    end

    local settings = (Profitable_DB and Profitable_DB.settings) or {}
    local minProfit = settings.minProfitCopper or 100
    local totalNetRev = tonumber(opp.totalNetRevenue) or ((tonumber(opp.unitNetRevenue) or 0) * math.max(1, tonumber(opp.quantity) or 1))
    local lockedSpent = type(opp._lockedSpentByItem) == "table" and opp._lockedSpentByItem or {}
    local now = (_G.time and _G.time()) or 0

    local itemCosts = {}
    local acquiredCosts = {}
    local totalProjectedCost = 0
    local anyRemainingUnavailable = false

    for idx, item in ipairs(opp.shoppingList) do
        local effectiveNeeded = math.max(0, math.floor(tonumber(item.effectiveQuantity or item.totalQuantity) or 0))
        local remToBuy = math.max(0, math.floor(tonumber(item.remainingToBuy) or 0))
        local acquiredQty = math.max(0, effectiveNeeded - remToBuy)
        local plannedUnit = tonumber(item.avgUnitPrice or item.maxUnitPrice) or 0

        local acqCost = 0
        if acquiredQty > 0 then
            local rec = lockedSpent[item.itemId]
            local inMailCount, inMailSpent = 0, 0
            if PF.AHVerifier and PF.AHVerifier.GetPurchasedInMailInfo then
                inMailCount, inMailSpent = PF.AHVerifier.GetPurchasedInMailInfo(item.itemId)
            end
            if rec and (rec.qty or 0) > 0 and (rec.spentCopper or 0) > 0 then
                local paidQty = math.min(acquiredQty, rec.qty)
                local paidPortion = math.floor((rec.spentCopper * (paidQty / rec.qty)) + 0.5)
                local extraOwned = math.max(0, acquiredQty - paidQty)
                acqCost = paidPortion + (extraOwned * plannedUnit)
            elseif inMailCount > 0 and inMailSpent > 0 then
                local paidQty = math.min(acquiredQty, inMailCount)
                local paidPortion = math.floor((inMailSpent * (paidQty / inMailCount)) + 0.5)
                local extraOwned = math.max(0, acquiredQty - paidQty)
                acqCost = paidPortion + (extraOwned * plannedUnit)
            else
                acqCost = acquiredQty * plannedUnit
            end
        end
        acquiredCosts[idx] = acqCost

        local remCost = 0
        if remToBuy > 0 then
            if item.source == "Vendor" then
                remCost = remToBuy * plannedUnit
            else
                local ob = Profitable_DB and Profitable_DB.orderBookCache and Profitable_DB.orderBookCache[item.itemId]
                if ob and (now - (ob.timestamp or 0)) <= 600 then
                    if ob.unavailable or type(ob.listings) ~= "table" or #ob.listings == 0 then
                        item._liveUnavailable = true
                        item._liveMinUnitPrice = nil
                        anyRemainingUnavailable = true
                        remCost = remToBuy * plannedUnit
                    else
                        item._liveUnavailable = false
                        item._liveMinUnitPrice = ob.listings[1] and ob.listings[1].unitPrice or nil
                        local left = remToBuy
                        local walked = 0
                        for _, tier in ipairs(ob.listings) do
                            if left <= 0 then break end
                            local up = tier.unitPrice or 0
                            local q = tier.quantity or 0
                            if up > 0 and q > 0 then
                                local take = math.min(left, q)
                                walked = walked + (take * up)
                                left = left - take
                            end
                        end
                        if left > 0 then
                            local fallbackUnit = (ob.listings[#ob.listings] and ob.listings[#ob.listings].unitPrice) or plannedUnit
                            walked = walked + (left * fallbackUnit)
                        end
                        remCost = walked
                    end
                else
                    remCost = remToBuy * plannedUnit
                end
            end
        else
            item._liveUnavailable = false
            item._liveMinUnitPrice = nil
        end

        itemCosts[idx] = acqCost + remCost
        totalProjectedCost = totalProjectedCost + itemCosts[idx]
    end

    local anyRemainingExceedsCap = false
    for idx, item in ipairs(opp.shoppingList) do
        local plannedMax = tonumber(item.maxUnitPrice or item.avgUnitPrice) or 0
        local remToBuy = math.max(0, math.floor(tonumber(item.remainingToBuy) or 0))
        if item.source == "AH" and remToBuy > 0 and totalNetRev > 0 then
            local otherItemsCost = totalProjectedCost - itemCosts[idx]
            local headroom = totalNetRev - minProfit - otherItemsCost - acquiredCosts[idx]
            local breakEvenUnit = (headroom > 0) and math.floor(headroom / remToBuy) or 0
            local volatilityCap = math.max(math.floor(plannedMax * 2.0), plannedMax + 50)
            local dynMax = math.max(0, math.min(breakEvenUnit, volatilityCap))
            item.effectiveMaxUnitPrice = dynMax
            if item._liveMinUnitPrice and dynMax > 0 and item._liveMinUnitPrice > dynMax then
                anyRemainingExceedsCap = true
            elseif dynMax <= 0 then
                anyRemainingExceedsCap = true
            end
        else
            item.effectiveMaxUnitPrice = plannedMax
        end
    end

    if totalNetRev > 0 then
        opp.totalCost = totalProjectedCost
        opp.totalProfit = totalNetRev - totalProjectedCost
        opp.roiPercent = (totalProjectedCost > 0) and math.floor(((opp.totalProfit / totalProjectedCost) * 100) + 0.5) or 0
        opp._liveUnprofitable = anyRemainingUnavailable or anyRemainingExceedsCap or (opp.totalProfit < minProfit)
    end

    return true
end

local function ComputeEndResultKey(candidate)
    if candidate.endResultKey then
        return candidate.endResultKey
    end
    if (candidate.actionType == "BUY_DE" or candidate.actionType == "CRAFT_DE") and candidate.deBreakdown and candidate.deBreakdown.primaryMat then
        local pm = candidate.deBreakdown.primaryMat
        local matId = pm.sellItemId or pm.itemId
        if matId then
            return "DE_MAT:" .. tostring(matId)
        end
    end
    if candidate.actionType == "CRAFT_AH" then
        return "AH_ITEM:" .. tostring(candidate.itemId)
    end
    return "VENDOR:" .. tostring(candidate.itemId)
end

-- Core Stepped Order-Book Calculator for single-item or recipe plays
function PF.OpportunityEngine.CalculateSteppedOpportunity(candidate, budgetCopper, customOrderBooks, deferInventory)
    if not candidate or not candidate.unitNetRevenue or candidate.unitNetRevenue <= 0 then
        return nil
    end

    local settings = (Profitable_DB and Profitable_DB.settings) or {}
    local maxCap = candidate.maxUnits or 50
    local reagents, intermediateSteps = ResolveReagentPlan(candidate.rawReagents or {}, customOrderBooks)
    if #reagents == 0 then
        return nil
    end

    local cursors = {}
    for idx, r in ipairs(reagents) do
        if r.source == "Vendor" then
            cursors[idx] = {
                source = "Vendor",
                vendorPrice = r.vendorUnitPrice,
                tiersUsed = {},
                totalQty = 0,
                totalCost = 0,
                minUnitPrice = r.vendorUnitPrice,
                maxUnitPrice = r.vendorUnitPrice,
            }
        else
            local tiers = PF.OpportunityEngine.GetOrderBook(r.itemId, customOrderBooks)
            if #tiers == 0 then
                return nil
            end
            local copyTiers = {}
            for _, t in ipairs(tiers) do
                table.insert(copyTiers, { unitPrice = t.unitPrice, remaining = t.quantity })
            end
            cursors[idx] = {
                source = "AH",
                tiers = copyTiers,
                tierIdx = 1,
                tiersUsed = {},
                tiersUsedByPrice = {},
                totalQty = 0,
                totalCost = 0,
                minUnitPrice = nil,
                maxUnitPrice = nil,
            }
        end
    end

    local units = 0
    local totalCost = 0
    local totalGrossRevenue = 0
    local totalNetRevenue = 0
    local totalAHCut = 0
    local totalDepositRisk = 0
    local unitNetRev = candidate.unitNetRevenue
    local unitGrossRev = candidate.unitGrossRevenue or unitNetRev
    local unitAHCut = candidate.unitAHCut or math.max(0, unitGrossRev - unitNetRev - (candidate.unitDepositRisk or 0))
    local unitDeposit = candidate.unitDepositRisk or 0
    local stoppedReason = "MAX_CAP"

    while units < maxCap do
        local unitCost = 0
        local pulls = {}
        local supplyExhausted = false

        for idx, r in ipairs(reagents) do
            local needed = r.countPerUnit
            local cur = cursors[idx]

            if cur.source == "Vendor" then
                local cost = needed * cur.vendorPrice
                unitCost = unitCost + cost
                pulls[idx] = { isVendor = true, qty = needed, cost = cost, price = cur.vendorPrice }
            else
                local simTierIdx = cur.tierIdx
                local remNeeded = needed
                local simSlices = {}
                local reagentCost = 0

                while remNeeded > 0 do
                    local tier = cur.tiers[simTierIdx]
                    if not tier then
                        supplyExhausted = true
                        break
                    end
                    if tier.remaining <= 0 then
                        simTierIdx = simTierIdx + 1
                    else
                        local take = math.min(remNeeded, tier.remaining)
                        table.insert(simSlices, { tierIdx = simTierIdx, take = take, unitPrice = tier.unitPrice })
                        reagentCost = reagentCost + (take * tier.unitPrice)
                        remNeeded = remNeeded - take
                        if take == tier.remaining then
                            simTierIdx = simTierIdx + 1
                        end
                    end
                end

                if supplyExhausted then
                    break
                end

                unitCost = unitCost + reagentCost
                pulls[idx] = { isVendor = false, slices = simSlices, qty = needed, cost = reagentCost }
            end
        end

        if supplyExhausted then
            stoppedReason = "AH_SUPPLY"
            break
        end

        if unitCost >= unitNetRev then
            stoppedReason = "PRICE_TIER_UNPROFITABLE"
            break
        end

        if budgetCopper and budgetCopper > 0 and (totalCost + unitCost) > budgetCopper then
            stoppedReason = "BUDGET_LIMIT"
            break
        end

        units = units + 1
        totalCost = totalCost + unitCost
        totalGrossRevenue = totalGrossRevenue + unitGrossRev
        totalNetRevenue = totalNetRevenue + unitNetRev
        totalAHCut = totalAHCut + unitAHCut
        totalDepositRisk = totalDepositRisk + unitDeposit

        for idx, pull in ipairs(pulls) do
            local cur = cursors[idx]
            cur.totalQty = cur.totalQty + pull.qty
            cur.totalCost = cur.totalCost + pull.cost

            if not pull.isVendor then
                for _, slice in ipairs(pull.slices) do
                    local tier = cur.tiers[slice.tierIdx]
                    tier.remaining = tier.remaining - slice.take
                    if tier.remaining <= 0 and cur.tierIdx == slice.tierIdx then
                        cur.tierIdx = slice.tierIdx + 1
                    end

                    if not cur.minUnitPrice or slice.unitPrice < cur.minUnitPrice then
                        cur.minUnitPrice = slice.unitPrice
                    end
                    if not cur.maxUnitPrice or slice.unitPrice > cur.maxUnitPrice then
                        cur.maxUnitPrice = slice.unitPrice
                    end

                    local usedEntry = cur.tiersUsedByPrice[slice.unitPrice]
                    if not usedEntry then
                        usedEntry = { unitPrice = slice.unitPrice, quantity = slice.take }
                        cur.tiersUsedByPrice[slice.unitPrice] = usedEntry
                        table.insert(cur.tiersUsed, usedEntry)
                    else
                        usedEntry.quantity = usedEntry.quantity + slice.take
                    end
                end
            else
                if #cur.tiersUsed == 0 then
                    table.insert(cur.tiersUsed, { unitPrice = pull.price, quantity = pull.qty })
                else
                    cur.tiersUsed[1].quantity = cur.tiersUsed[1].quantity + pull.qty
                end
            end
        end
    end

    if units <= 0 then
        return nil
    end

    local totalProfit = totalNetRevenue - totalCost
    local minProfit = settings.minProfitCopper or 100
    if totalProfit < minProfit then
        return nil
    end

    local roiPercent = (totalCost > 0) and math.floor(((totalProfit / totalCost) * 100) + 0.5) or 0
    local minROI = settings.minROIPercent or 5
    if roiPercent < minROI then
        return nil
    end

    local shoppingList = {}
    for idx, r in ipairs(reagents) do
        local cur = cursors[idx]
        local avgUnit = (cur.totalQty > 0) and math.floor((cur.totalCost / cur.totalQty) + 0.5) or 0

        table.insert(shoppingList, {
            itemId = r.itemId,
            name = r.name,
            link = r.link,
            source = r.source,
            countPerUnit = r.countPerUnit,
            directQuantity = (r.directCountPerUnit or 0) * units,
            totalQuantity = cur.totalQty,
            haveInBags = 0,
            haveInBank = 0,
            remainingToBuy = cur.totalQty,
            totalCost = cur.totalCost,
            minUnitPrice = cur.minUnitPrice or avgUnit,
            maxUnitPrice = cur.maxUnitPrice or avgUnit,
            avgUnitPrice = avgUnit,
            tiersUsed = cur.tiersUsed,
        })
    end

    for _, step in ipairs(intermediateSteps) do
        step.totalQuantity = (step.countPerUnit or 1) * units
    end

    local actionLabel = ACTION_LABELS[candidate.actionType] or candidate.actionType
    local meta = PF.VendorDatabase.GetItemMetadata(candidate.itemId, candidate.itemLink)
    local itemName = candidate.itemName or (meta and meta.name) or string.format("Item #%d", candidate.itemId)
    local itemLink = PF.Formatter.BuildItemLink(candidate.itemId, itemName, meta and meta.quality, candidate.itemLink)
    local pm = candidate.deBreakdown and candidate.deBreakdown.primaryMat

    local opp = {
        id = string.format("%s:%d", tostring(candidate.actionType), candidate.itemId),
        endResultKey = ComputeEndResultKey(candidate),
        actionType = candidate.actionType,
        actionLabel = actionLabel,
        itemId = candidate.itemId,
        itemName = itemName,
        itemLink = itemLink,
        targetMatId = pm and (pm.sellItemId or pm.itemId) or nil,
        targetMatName = pm and pm.name or nil,
        targetMatLink = pm and pm.link or nil,
        distinctItemCount = 1,
        texture = meta and meta.texture,
        recipe = candidate.recipe,
        crafterName = candidate.recipe and candidate.recipe.crafterName or nil,
        crafterCharKey = candidate.recipe and candidate.recipe.crafterCharKey or nil,
        isAltRecipe = (candidate.recipe and candidate.recipe.isAltRecipe == true) or false,
        knownBy = candidate.recipe and candidate.recipe.knownBy or nil,
        deBreakdown = candidate.deBreakdown,
        intermediateSteps = intermediateSteps,
        quantity = units,
        outputQuantity = math.floor(units * (candidate.avgMade or 1)),
        ahCutRate = candidate.ahCutRate or 0,
        unitGrossRevenue = unitGrossRev,
        unitNetRevenue = unitNetRev,
        unitAHCut = unitAHCut,
        unitDepositRisk = unitDeposit,
        totalCost = totalCost,
        totalGrossRevenue = totalGrossRevenue,
        totalNetRevenue = totalNetRevenue,
        totalAHCut = totalAHCut,
        totalDepositRisk = totalDepositRisk,
        totalProfit = totalProfit,
        roiPercent = roiPercent,
        stoppedReason = stoppedReason,
        shoppingList = shoppingList,
        spikeInfo = candidate.spikeInfo,
        verified = (candidate.verified == true),
        _inventoryComputed = false,
    }

    if not deferInventory then
        PF.OpportunityEngine.ComputeLiveInventoryState(opp)
    end
    return opp
end

-- Aggregates all BUY_DE items that disenchant into the same primary enchanting material
-- (e.g., 5 different blue items that all DE into [Large Glimmering Shard]) into a single
-- lane so they don't occupy all 5 slots of the Top 5!
function PF.OpportunityEngine.CalculateAggregatedBuyDEOpportunity(groupCandidates, budgetCopper, customOrderBooks, deferInventory)
    if type(groupCandidates) ~= "table" or #groupCandidates == 0 then
        return nil
    end

    local settings = (Profitable_DB and Profitable_DB.settings) or {}
    local firstCand = groupCandidates[1]
    local pm = firstCand.deBreakdown and firstCand.deBreakdown.primaryMat
    if not pm then
        return PF.OpportunityEngine.CalculateSteppedOpportunity(firstCand, budgetCopper, customOrderBooks, deferInventory)
    end

    local isShard = (firstCand.deBreakdown and firstCand.deBreakdown.isShardOrCrystal) == true
    local maxUnits = isShard and (settings.maxShardDEUnits or 8) or (settings.maxDEUnits or 30)
    local maxDistinctItems = 8

    -- Collect all profitable price slices across every item in this DE material group
    local slices = {}
    for _, cand in ipairs(groupCandidates) do
        local tiers = PF.OpportunityEngine.GetOrderBook(cand.itemId, customOrderBooks)
        for _, t in ipairs(tiers) do
            if t.unitPrice and t.unitPrice > 0 and t.quantity and t.quantity > 0 and t.unitPrice < cand.unitNetRevenue then
                table.insert(slices, {
                    cand = cand,
                    itemId = cand.itemId,
                    itemName = cand.itemName,
                    unitPrice = t.unitPrice,
                    available = t.quantity,
                    unitGrossRev = cand.unitGrossRevenue,
                    unitNetRev = cand.unitNetRevenue,
                    unitAHCut = cand.unitAHCut or math.max(0, cand.unitGrossRevenue - cand.unitNetRevenue),
                    unitProfit = cand.unitNetRevenue - t.unitPrice,
                })
            end
        end
    end

    if #slices == 0 then
        return nil
    end

    -- Sort slices from highest net profit per item to lowest (tie-break by lowest cost)
    table.sort(slices, function(a, b)
        if a.unitProfit ~= b.unitProfit then
            return a.unitProfit > b.unitProfit
        end
        if a.unitPrice ~= b.unitPrice then
            return a.unitPrice < b.unitPrice
        end
        return a.itemId < b.itemId
    end)

    local units = 0
    local totalCost = 0
    local totalGrossRevenue = 0
    local totalNetRevenue = 0
    local totalAHCut = 0
    local byItemId = {}
    local itemOrder = {}
    local stoppedReason = "MAX_CAP"

    for _, slice in ipairs(slices) do
        for _ = 1, slice.available do
            if units >= maxUnits then
                stoppedReason = "MAX_CAP"
                break
            end
            if not byItemId[slice.itemId] and #itemOrder >= maxDistinctItems then
                break
            end
            if budgetCopper and budgetCopper > 0 and (totalCost + slice.unitPrice) > budgetCopper then
                stoppedReason = "BUDGET_LIMIT"
                break
            end

            units = units + 1
            totalCost = totalCost + slice.unitPrice
            totalGrossRevenue = totalGrossRevenue + slice.unitGrossRev
            totalNetRevenue = totalNetRevenue + slice.unitNetRev
            totalAHCut = totalAHCut + slice.unitAHCut

            local acc = byItemId[slice.itemId]
            if not acc then
                local meta = PF.VendorDatabase.GetItemMetadata(slice.itemId)
                local name = slice.itemName or (meta and meta.name) or string.format("Item #%d", slice.itemId)
                acc = {
                    itemId = slice.itemId,
                    name = name,
                    link = PF.Formatter.BuildItemLink(slice.itemId, name, meta and meta.quality),
                    totalQty = 0,
                    totalCost = 0,
                    minUnitPrice = slice.unitPrice,
                    maxUnitPrice = slice.unitPrice,
                    tiersUsed = {},
                    tiersByPrice = {},
                    cand = slice.cand,
                }
                byItemId[slice.itemId] = acc
                table.insert(itemOrder, acc)
            end

            acc.totalQty = acc.totalQty + 1
            acc.totalCost = acc.totalCost + slice.unitPrice
            if slice.unitPrice < acc.minUnitPrice then acc.minUnitPrice = slice.unitPrice end
            if slice.unitPrice > acc.maxUnitPrice then acc.maxUnitPrice = slice.unitPrice end

            local tierEntry = acc.tiersByPrice[slice.unitPrice]
            if not tierEntry then
                tierEntry = { unitPrice = slice.unitPrice, quantity = 1 }
                acc.tiersByPrice[slice.unitPrice] = tierEntry
                table.insert(acc.tiersUsed, tierEntry)
            else
                tierEntry.quantity = tierEntry.quantity + 1
            end
        end
    end

    if units <= 0 or #itemOrder == 0 then
        return nil
    end

    local totalProfit = totalNetRevenue - totalCost
    local minProfit = settings.minProfitCopper or 100
    if totalProfit < minProfit then
        return nil
    end

    local roiPercent = (totalCost > 0) and math.floor(((totalProfit / totalCost) * 100) + 0.5) or 0
    local minROI = settings.minROIPercent or 5
    if roiPercent < minROI then
        return nil
    end

    local shoppingList = {}
    for _, acc in ipairs(itemOrder) do
        local avgUnit = math.floor((acc.totalCost / acc.totalQty) + 0.5)
        local inBags, inBank = 0, 0
        if not deferInventory then
            inBags, inBank = GetMemoizedInventoryCounts(acc.itemId)
        end
        table.insert(shoppingList, {
            itemId = acc.itemId,
            name = acc.name,
            link = acc.link,
            source = "AH",
            countPerUnit = 1,
            totalQuantity = acc.totalQty,
            haveInBags = inBags,
            haveInBank = inBank,
            remainingToBuy = math.max(0, acc.totalQty - inBags),
            totalCost = acc.totalCost,
            minUnitPrice = acc.minUnitPrice,
            maxUnitPrice = acc.maxUnitPrice,
            avgUnitPrice = avgUnit,
            tiersUsed = acc.tiersUsed,
        })
    end

    local leadItem = itemOrder[1]
    local targetMatId = pm.sellItemId or pm.itemId
    local avgGrossRev = math.floor((totalGrossRevenue / units) + 0.5)
    local avgNetRev = math.floor((totalNetRevenue / units) + 0.5)
    local avgAHCut = math.floor((totalAHCut / units) + 0.5)

    return {
        id = string.format("BUY_DE_MAT:%d", targetMatId),
        endResultKey = "DE_MAT:" .. tostring(targetMatId),
        actionType = "BUY_DE",
        actionLabel = ACTION_LABELS.BUY_DE,
        itemId = leadItem.itemId,
        itemName = leadItem.name,
        itemLink = leadItem.link,
        targetMatId = targetMatId,
        targetMatName = pm.name,
        targetMatLink = pm.link,
        distinctItemCount = #itemOrder,
        deBreakdown = leadItem.cand.deBreakdown,
        intermediateSteps = {},
        quantity = units,
        outputQuantity = units,
        ahCutRate = firstCand.ahCutRate or 0.05,
        unitGrossRevenue = avgGrossRev,
        unitNetRevenue = avgNetRev,
        unitAHCut = avgAHCut,
        unitDepositRisk = 0,
        totalCost = totalCost,
        totalGrossRevenue = totalGrossRevenue,
        totalNetRevenue = totalNetRevenue,
        totalAHCut = totalAHCut,
        totalDepositRisk = 0,
        totalProfit = totalProfit,
        roiPercent = roiPercent,
        stoppedReason = stoppedReason,
        shoppingList = shoppingList,
        spikeInfo = firstCand.spikeInfo,
        verified = false,
        _inventoryComputed = not deferInventory,
    }
end

function PF.OpportunityEngine.FormatOpportunityLine(rank, opp, customPrefix)
    if not opp then return "" end
    local costStr = PF.Formatter.FormatMoneyShort(opp.totalCost)
    local profitStr = PF.Formatter.FormatMoneyShort(opp.totalProfit)
    local prefix = customPrefix or ((rank and rank > 0) and string.format("%d.", rank) or nil)

    local targetDisplay = opp.itemLink
    if opp.actionType == "BUY_DE" and opp.targetMatLink then
        if opp.distinctItemCount and opp.distinctItemCount > 1 then
            targetDisplay = string.format("-> %s (%d items)", opp.targetMatLink, opp.distinctItemCount)
        else
            targetDisplay = string.format("%s -> %s", opp.itemLink, opp.targetMatLink)
        end
    end

    if prefix then
        return string.format("%s %s %s (Cost %s, Profit %s)", prefix, opp.actionLabel, targetDisplay, costStr, profitStr)
    end
    return string.format("%s %s (Cost %s, Profit %s)", opp.actionLabel, targetDisplay, costStr, profitStr)
end

function PF.OpportunityEngine.BuildDetailedExplanation(opp)
    if not opp then return "" end
    local lines = {}

    if opp.actionType == "VENDOR" then
        local shop = opp.shoppingList and opp.shoppingList[1]
        local vendorUnit = PF.Formatter.FormatMoney(opp.unitNetRevenue)
        local avgBuy = shop and PF.Formatter.FormatMoney(shop.avgUnitPrice) or "0c"
        table.insert(lines, string.format(
            "Buy %dx %s on the Auction House (avg %s each) and sell directly to any NPC vendor for %s each.",
            opp.quantity, opp.itemLink, avgBuy, vendorUnit
        ))
    elseif opp.actionType == "BUY_DE" then
        local deVal = PF.Formatter.FormatMoney(opp.unitNetRevenue)
        local cutPct = math.floor(((opp.ahCutRate or 0.05) * 100) + 0.5)
        if opp.distinctItemCount and opp.distinctItemCount > 1 and opp.targetMatLink then
            table.insert(lines, string.format(
                "Aggregated %s Disenchant Play: Buy %d total items across %d underpriced gear listings below, disenchant on your enchanter/bank alt, and sell the resulting %s on the AH (~%s net per DE after %d%% AH cut).",
                opp.targetMatLink, opp.quantity, opp.distinctItemCount, opp.targetMatLink, deVal, cutPct
            ))
        else
            local shop = opp.shoppingList and opp.shoppingList[1]
            local avgBuy = shop and PF.Formatter.FormatMoney(shop.avgUnitPrice) or "0c"
            table.insert(lines, string.format(
                "Buy %dx %s on the AH (avg %s each), disenchant on your enchanter/bank alt, and sell the resulting %s on the AH for an expected %s net per item (after %d%% AH cut).",
                opp.quantity, opp.itemLink, avgBuy, opp.targetMatLink or "enchanting materials", deVal, cutPct
            ))
        end
    elseif opp.actionType == "CRAFT_VENDOR" then
        local unitCost = PF.Formatter.FormatMoney(math.floor(opp.totalCost / math.max(1, opp.quantity)))
        local vendorUnit = PF.Formatter.FormatMoney(opp.unitNetRevenue)
        table.insert(lines, string.format(
            "Purchase materials to craft %dx %s (%s) at %s per craft and sell the crafted items directly to any NPC vendor for %s per craft (instant guaranteed gold, no AH cut).",
            opp.quantity, opp.itemLink, (opp.recipe and opp.recipe.profession) or "Crafting", unitCost, vendorUnit
        ))
    elseif opp.actionType == "CRAFT_AH" then
        local unitCost = PF.Formatter.FormatMoney(math.floor(opp.totalCost / math.max(1, opp.quantity)))
        local ahGross = PF.Formatter.FormatMoney(opp.unitGrossRevenue)
        local ahNet = PF.Formatter.FormatMoney(opp.unitNetRevenue)
        local cutPct = math.floor(((opp.ahCutRate or 0.05) * 100) + 0.5)
        local depNote = (opp.unitDepositRisk and opp.unitDepositRisk > 0)
            and string.format(" and %s est. relist deposit", PF.Formatter.FormatMoney(opp.unitDepositRisk))
            or ""
        table.insert(lines, string.format(
            "Purchase materials to craft %dx %s (%s) at %s per craft and list on the Auction House for %s (%s net after %d%% AH cut%s).",
            opp.quantity, opp.itemLink, (opp.recipe and opp.recipe.profession) or "Crafting", unitCost, ahGross, ahNet, cutPct, depNote
        ))
    elseif opp.actionType == "CRAFT_DE" then
        local unitCost = PF.Formatter.FormatMoney(math.floor(opp.totalCost / math.max(1, opp.quantity)))
        local deNet = PF.Formatter.FormatMoney(opp.unitNetRevenue)
        local cutPct = math.floor(((opp.ahCutRate or 0.05) * 100) + 0.5)
        table.insert(lines, string.format(
            "Purchase materials to craft %dx %s (%s) at %s per craft, disenchant them into %s, and sell on the AH for an expected %s net per craft (after %d%% AH cut).",
            opp.quantity, opp.itemLink, (opp.recipe and opp.recipe.profession) or "Crafting", unitCost, opp.targetMatLink or "enchanting materials", deNet, cutPct
        ))
    end

    if opp.recipe and opp.recipe.isTrainerRecommendation then
        table.insert(lines, string.format(
            "Recipe Source: %s — verify or learn this recipe in your %s window before buying materials.",
            opp.recipe.sourceHint or "Trainer", opp.recipe.profession or "Profession"
        ))
    end

    if opp.isAltRecipe and opp.crafterName then
        local otherNames = {}
        if type(opp.knownBy) == "table" then
            for _, row in ipairs(opp.knownBy) do
                if type(row) == "table" and row.charKey ~= opp.crafterCharKey and row.name and row.name ~= "" then
                    table.insert(otherNames, row.name)
                end
            end
        end
        if #otherNames > 0 then
            table.insert(lines, string.format(
                "Crafter (Alt): %s (also known by: %s) — buy materials here and mail them to %s to craft.",
                opp.crafterName, table.concat(otherNames, ", "), opp.crafterName
            ))
        else
            table.insert(lines, string.format(
                "Crafter (Alt): %s — buy materials here and mail them to %s to craft.",
                opp.crafterName, opp.crafterName
            ))
        end
    end

    if opp.shoppingList and (opp.distinctItemCount or 1) == 1 then
        for _, shop in ipairs(opp.shoppingList) do
            if shop.source == "AH" and shop.tiersUsed and #shop.tiersUsed > 1 then
                local tierParts = {}
                for _, t in ipairs(shop.tiersUsed) do
                    table.insert(tierParts, string.format("%dx @ %s", t.quantity, PF.Formatter.FormatMoney(t.unitPrice)))
                end
                table.insert(lines, string.format(
                    "Stepped AH Pricing for %s: %s (stop buying above %s each).",
                    shop.name, table.concat(tierParts, ", "), PF.Formatter.FormatMoney(shop.maxUnitPrice)
                ))
            end
        end
    end

    if opp.intermediateSteps and #opp.intermediateSteps > 0 then
        local stepLines = { "Intermediate Crafting Steps (per unit):" }
        for _, step in ipairs(opp.intermediateSteps) do
            local profLabel = (type(step.profession) == "string" and step.profession ~= "" and step.profession ~= "Profession" and step.profession ~= "TradeSkill")
                and (" (" .. step.profession .. ")")
                or ""
            local targetLabel = step.outputName or step.recipeName or "intermediate material"
            table.insert(stepLines, string.format(
                "  • Craft %dx %s%s from raw materials",
                step.countPerUnit or 1,
                targetLabel,
                profLabel
            ))
        end
        table.insert(lines, table.concat(stepLines, "\n"))
    end

    if opp.deBreakdown and opp.deBreakdown.drops and #opp.deBreakdown.drops > 0 then
        local dropParts = {}
        for _, d in ipairs(opp.deBreakdown.drops) do
            local pct = math.floor(d.prob * 100 + 0.5)
            local extra = d.conversionNote and (" [" .. d.conversionNote .. "]") or ""
            table.insert(dropParts, string.format(
                "%d%% %.1fx %s (%s ea%s)",
                pct, d.avgQty, d.name, PF.Formatter.FormatMoney(d.unitPrice), extra
            ))
        end
        table.insert(lines, "Expected Disenchant Yield: " .. table.concat(dropParts, " + "))
    end

    if opp.spikeInfo then
        table.insert(lines, string.format(
            "Historical Spike Guard: Live AH price (%s) is >2x the 14-day median (%s across %d snapshots); exit value was conservatively capped to %s.",
            PF.Formatter.FormatMoney(opp.spikeInfo.livePrice),
            PF.Formatter.FormatMoney(opp.spikeInfo.medianPrice),
            opp.spikeInfo.observations or 0,
            PF.Formatter.FormatMoney(opp.spikeInfo.cappedPrice)
        ))
    end

    return table.concat(lines, "\n\n")
end

-- Generates all candidate plays from PCF_DB.prices and character's known recipes
function PF.OpportunityEngine.BuildAllCandidates(customOrderBooks)
    local settings = (Profitable_DB and Profitable_DB.settings) or {}
    local ahCut = (PF.GetEffectiveAHCutRate and PF.GetEffectiveAHCutRate()) or settings.ahCutRate or 0.05
    local maxVendorUnits = settings.maxVendorUnits or 200
    local maxDEUnits = settings.maxDEUnits or 30
    local maxShardDEUnits = settings.maxShardDEUnits or 8
    local maxAHCraftUnits = settings.maxAHCraftUnits or 20
    local maxAHGearUnits = settings.maxAHGearUnits or 3
    local deductDeposit = (settings.deductExpectedDeposit ~= false)
    local allowVendorPlays = (settings.showVendorPlays ~= false)
    local allowCraftPlays = (settings.showCraftPlays ~= false)
    local allowDEPlays = (settings.assumeCanDisenchant ~= false)

    local exitPriceCache = {}
    local resolveExitUnit = function(id)
        local cached = exitPriceCache[id]
        if cached ~= nil then
            return cached ~= false and cached or nil
        end
        local rawPrice = PF.OpportunityEngine.ResolveAHPrice(id)
        if not rawPrice then
            exitPriceCache[id] = false
            return nil
        end
        local effective = rawPrice
        if PF.MarketFeed and PF.MarketFeed.GetExitPrice then
            effective = PF.MarketFeed.GetExitPrice(id, rawPrice)
        end
        exitPriceCache[id] = effective or false
        return effective
    end

    local FindDESpikeInfo = function(deEval)
        if not deEval or not deEval.primaryMat or not PF.MarketFeed or not PF.MarketFeed.GetExitPrice then
            return nil
        end
        local matId = deEval.primaryMat.sellItemId or deEval.primaryMat.itemId
        local rawPrice = PF.OpportunityEngine.ResolveAHPrice(matId)
        local _, isSpiked, info = PF.MarketFeed.GetExitPrice(matId, rawPrice)
        return isSpiked and info or nil
    end

    if PF.PruneExpiredSnoozes then
        PF.PruneExpiredSnoozes()
    end
    local mode = (PF.GetPriceSourceMode and PF.GetPriceSourceMode()) or "AUTO"

    local candidates = {}

    -- 1. Scan all known AH items (PCF_DB + optional MarketFeed + Auctionator) for direct VENDOR and BUY_DE plays
    local candidateItemIds = {}
    if mode ~= "AUCTIONATOR" then
        if _G.PCF_DB and type(_G.PCF_DB.prices) == "table" then
            for itemId, entry in pairs(_G.PCF_DB.prices) do
                if type(itemId) == "number" and itemId > 0 and entry and entry.minBuyout and entry.minBuyout > 0 then
                    candidateItemIds[itemId] = true
                end
            end
        end
        if PF.MarketFeed and PF.MarketFeed.IsFresh and PF.MarketFeed.IsFresh() and PF.MarketFeed.CollectAllItemIds then
            PF.MarketFeed.CollectAllItemIds(candidateItemIds)
        end
    end
    if mode ~= "PCF" and PF.AuctionatorSource and PF.AuctionatorSource.CollectAllItemIds then
        PF.AuctionatorSource.CollectAllItemIds(candidateItemIds)
    end

    for itemId in pairs(candidateItemIds) do
        local minBuyout = PF.OpportunityEngine.ResolveAHPrice(itemId)
        if minBuyout and minBuyout > 0 then
            local meta = PF.VendorDatabase.GetItemMetadata(itemId, nil, true)
            local itemName = (meta and meta.name) or string.format("Item #%d", itemId)
            local vendorSell = nil
            if meta then
                if type(meta.vendorSell) == "number" and meta.vendorSell > 0 then
                    vendorSell = meta.vendorSell
                end
            else
                vendorSell = PF.VendorDatabase.GetVendorSellPrice(itemId)
            end

            -- Strategy A: Direct AH Buy -> Vendor
            if allowVendorPlays and vendorSell and vendorSell > minBuyout then
                if PF.VendorDatabase.RefreshLiveVendorSell then
                    vendorSell = PF.VendorDatabase.RefreshLiveVendorSell(itemId)
                end
                if vendorSell and vendorSell > minBuyout then
                    table.insert(candidates, {
                        actionType = "VENDOR",
                        itemId = itemId,
                        itemName = itemName,
                        ahCutRate = 0,
                        unitGrossRevenue = vendorSell,
                        unitNetRevenue = vendorSell,
                        unitAHCut = 0,
                        unitDepositRisk = 0,
                        maxUnits = maxVendorUnits,
                        rawReagents = {
                            { itemId = itemId, name = itemName, count = 1 },
                        },
                    })
                end
            end

            -- Strategy B: Direct AH Buy -> Disenchant (fast pre-check skips ~85% of non-gear items before CanDisenchant)
            if allowDEPlays and meta then
                local q = meta.quality or 0
                local c = meta.classID
                if q >= 2 and q <= 4 and (c == 2 or c == 4) and PF.DisenchantDatabase.CanDisenchant(itemId) then
                    local deEval = PF.DisenchantDatabase.EvaluateDisenchant(itemId, nil, resolveExitUnit, ahCut)
                    if deEval and deEval.netValue > minBuyout then
                        if not vendorSell or deEval.netValue > vendorSell then
                            local isShard = deEval.isShardOrCrystal == true
                            table.insert(candidates, {
                                actionType = "BUY_DE",
                                itemId = itemId,
                                itemName = itemName,
                                ahCutRate = ahCut,
                                unitGrossRevenue = deEval.grossValue,
                                unitNetRevenue = deEval.netValue,
                                unitAHCut = deEval.ahCut or (deEval.grossValue - deEval.netValue),
                                unitDepositRisk = 0,
                                deBreakdown = deEval,
                                spikeInfo = FindDESpikeInfo(deEval),
                                maxUnits = isShard and maxShardDEUnits or maxDEUnits,
                                rawReagents = {
                                    { itemId = itemId, name = itemName, count = 1 },
                                },
                            })
                        end
                    end
                end
            end
        end
    end

    -- 2. Scan all known crafting recipes for CRAFT_VENDOR, CRAFT_AH, and CRAFT_DE plays
    local recipes = (allowCraftPlays or allowDEPlays) and PF.RecipeScanner and PF.RecipeScanner.GetKnownRecipes() or {}
    for _, recipe in ipairs(recipes) do
        local outId = recipe.outputItemId
        if outId and outId > 0 and type(recipe.reagents) == "table" and #recipe.reagents > 0 then
            local avgMade = (recipe.avgMade and recipe.avgMade > 0) and recipe.avgMade or 1
            local meta = PF.VendorDatabase.GetItemMetadata(outId, recipe.outputLink)
            local itemName = recipe.name or (meta and meta.name) or string.format("Item #%d", outId)
            local isEquippableGear = meta and (meta.classID == 2 or meta.classID == 4) and (meta.invType and meta.invType ~= "")

            -- Strategy C: Craft and Vendor
            local vendorSell = PF.VendorDatabase.RefreshLiveVendorSell
                and PF.VendorDatabase.RefreshLiveVendorSell(outId, recipe.outputLink)
                or PF.VendorDatabase.GetVendorSellPrice(outId, recipe.outputLink)
            local craftVendorRev = vendorSell and math.floor(vendorSell * avgMade) or 0

            -- Strategy D: Craft and AH (with historical spike guard when MarketFeed is present)
            local rawAHUnitPrice = PF.OpportunityEngine.ResolveAHPrice(outId, recipe.outputLink)
            local ahUnitPrice, ahSpiked, ahSpikeInfo = rawAHUnitPrice, false, nil
            if rawAHUnitPrice and PF.MarketFeed and PF.MarketFeed.GetExitPrice then
                ahUnitPrice, ahSpiked, ahSpikeInfo = PF.MarketFeed.GetExitPrice(outId, rawAHUnitPrice)
            end
            local craftAHGross = ahUnitPrice and math.floor(ahUnitPrice * avgMade) or 0
            local craftAHCut = ahUnitPrice and math.ceil(craftAHGross * ahCut) or 0
            local craftDepositRisk = (isEquippableGear and deductDeposit and craftVendorRev > 0)
                and math.floor(craftVendorRev * 0.15)
                or 0
            local craftAHNet = math.max(0, craftAHGross - craftAHCut - craftDepositRisk)

            -- Strategy E: Craft and DE
            local deEval = nil
            local craftDEGross = 0
            local craftDENet = 0
            local craftDECut = 0
            if PF.DisenchantDatabase.CanDisenchant(outId, recipe.outputLink) then
                deEval = PF.DisenchantDatabase.EvaluateDisenchant(outId, recipe.outputLink, resolveExitUnit, ahCut)
                if deEval then
                    craftDEGross = math.floor(deEval.grossValue * avgMade)
                    craftDENet = math.floor(deEval.netValue * avgMade)
                    craftDECut = math.max(0, craftDEGross - craftDENet)
                end
            end

            if allowCraftPlays and craftVendorRev > 0 then
                table.insert(candidates, {
                    actionType = "CRAFT_VENDOR",
                    itemId = outId,
                    itemName = itemName,
                    itemLink = recipe.outputLink,
                    recipe = recipe,
                    avgMade = avgMade,
                    ahCutRate = 0,
                    unitGrossRevenue = craftVendorRev,
                    unitNetRevenue = craftVendorRev,
                    unitAHCut = 0,
                    unitDepositRisk = 0,
                    maxUnits = maxVendorUnits,
                    rawReagents = recipe.reagents,
                })
            end

            if allowCraftPlays and craftAHNet > 0 then
                table.insert(candidates, {
                    actionType = "CRAFT_AH",
                    itemId = outId,
                    itemName = itemName,
                    itemLink = recipe.outputLink,
                    recipe = recipe,
                    avgMade = avgMade,
                    ahCutRate = ahCut,
                    unitGrossRevenue = craftAHGross,
                    unitNetRevenue = craftAHNet,
                    unitAHCut = craftAHCut,
                    unitDepositRisk = craftDepositRisk,
                    spikeInfo = ahSpiked and ahSpikeInfo or nil,
                    maxUnits = isEquippableGear and maxAHGearUnits or maxAHCraftUnits,
                    rawReagents = recipe.reagents,
                })
            end

            if allowDEPlays and craftDENet > 0 then
                local isShard = deEval and deEval.isShardOrCrystal == true
                table.insert(candidates, {
                    actionType = "CRAFT_DE",
                    itemId = outId,
                    itemName = itemName,
                    itemLink = recipe.outputLink,
                    recipe = recipe,
                    avgMade = avgMade,
                    deBreakdown = deEval,
                    ahCutRate = ahCut,
                    unitGrossRevenue = craftDEGross,
                    unitNetRevenue = craftDENet,
                    unitAHCut = craftDECut,
                    unitDepositRisk = 0,
                    spikeInfo = FindDESpikeInfo(deEval),
                    maxUnits = isShard and maxShardDEUnits or maxDEUnits,
                    rawReagents = recipe.reagents,
                })
            end
        end
    end

    return candidates
end

-- Selects the unsnoozed Top N plays (1 per end-result market) and Honorable Mentions
-- from an already-sorted allEvaluated list in O(M) time (~0.05ms), lazily populating
-- live inventory counts and detailed explanations only on the selected rows.
function PF.OpportunityEngine.SelectTopAndHonorableMentions(allEvaluated, limitOverride)
    if PF.PruneExpiredSnoozes then
        PF.PruneExpiredSnoozes()
    end
    local topLimit = limitOverride or ((Profitable_DB and Profitable_DB.settings and Profitable_DB.settings.topCount) or 5)
    local isSnoozed = PF.IsPlaySnoozed
    local skillUpsOnly = (Profitable_DB and Profitable_DB.settings and Profitable_DB.settings.profitSkillUpsOnly == true)

    local function AnnotateSkillUp(opp)
        if not opp or opp._skillUpChecked then return opp and opp.skillUpDifficulty end
        opp._skillUpChecked = true
        if opp.isAltRecipe == true then
            opp.skillUpDifficulty = nil
            opp.givesSkillUp = false
            return nil
        end
        local isCraft = (opp.actionType == "CRAFT_AH" or opp.actionType == "CRAFT_VENDOR" or opp.actionType == "CRAFT_DE")
        if isCraft and PF.RecipeScanner and PF.RecipeScanner.GetLiveSkillUpDifficultyForItem then
            local rec = opp.recipe
            local diff = PF.RecipeScanner.GetLiveSkillUpDifficultyForItem(
                opp.itemId,
                opp.profession or (rec and rec.profession),
                rec and rec.recipeId
            )
            opp.skillUpDifficulty = diff
            opp.givesSkillUp = (diff ~= nil)
        else
            opp.skillUpDifficulty = nil
            opp.givesSkillUp = false
        end
        return opp.skillUpDifficulty
    end

    local results = {}
    local usedEndResultKeys = {}
    local usedPlayIds = {}

    for _, opp in ipairs(allEvaluated or {}) do
        local key = opp.endResultKey or opp.id
        local passesSkillFilter = (not skillUpsOnly) or (AnnotateSkillUp(opp) ~= nil)
        if passesSkillFilter and not (isSnoozed and isSnoozed(opp)) and not usedEndResultKeys[key] and #results < topLimit then
            usedEndResultKeys[key] = true
            usedPlayIds[opp.id] = true
            opp.rank = #results + 1
            AnnotateSkillUp(opp)
            if not opp._inventoryComputed then
                PF.OpportunityEngine.ComputeLiveInventoryState(opp)
            end
            opp.summaryLine = PF.OpportunityEngine.FormatOpportunityLine(opp.rank, opp)
            if not opp.explanation then
                opp.explanation = PF.OpportunityEngine.BuildDetailedExplanation(opp)
            end
            table.insert(results, opp)
        end
    end

    -- Build "Honorable Mentions" section:
    -- Slot 1: Top Crafting play (not already in Top 5)
    -- Slot 2: Top Vendor play (VENDOR or CRAFT_VENDOR not already in Top 5)
    local honorableMentions = {}
    local bestCraftHM = nil
    local bestVendorHM = nil

    for _, opp in ipairs(allEvaluated or {}) do
        if not (isSnoozed and isSnoozed(opp)) then
            local isCraft = (opp.actionType == "CRAFT_AH" or opp.actionType == "CRAFT_VENDOR" or opp.actionType == "CRAFT_DE")
            local isVendor = (opp.actionType == "VENDOR" or opp.actionType == "CRAFT_VENDOR")

            if isCraft and not usedPlayIds[opp.id] and not bestCraftHM then
                bestCraftHM = opp
            end
            if isVendor and not usedPlayIds[opp.id] and (not bestCraftHM or opp.id ~= bestCraftHM.id) and not bestVendorHM then
                bestVendorHM = opp
            end
            if bestCraftHM and bestVendorHM then
                break
            end
        end
    end

    if bestCraftHM then
        bestCraftHM.hmCategory = "Top Craft"
        if not bestCraftHM._inventoryComputed then
            PF.OpportunityEngine.ComputeLiveInventoryState(bestCraftHM)
        end
        bestCraftHM.summaryLine = PF.OpportunityEngine.FormatOpportunityLine(nil, bestCraftHM, "|cff00ccff[Craft]|r")
        if not bestCraftHM.explanation then
            bestCraftHM.explanation = PF.OpportunityEngine.BuildDetailedExplanation(bestCraftHM)
        end
        table.insert(honorableMentions, bestCraftHM)
    end
    if bestVendorHM then
        bestVendorHM.hmCategory = "Top Vendor"
        if not bestVendorHM._inventoryComputed then
            PF.OpportunityEngine.ComputeLiveInventoryState(bestVendorHM)
        end
        bestVendorHM.summaryLine = PF.OpportunityEngine.FormatOpportunityLine(nil, bestVendorHM, "|cffffd100[Vendor]|r")
        if not bestVendorHM.explanation then
            bestVendorHM.explanation = PF.OpportunityEngine.BuildDetailedExplanation(bestVendorHM)
        end
        table.insert(honorableMentions, bestVendorHM)
    end

    return results, honorableMentions
end

-- Evaluates, aggregates by end-result market (so multiple items that DE into the same material
-- are rolled into a single play per DE material), and computes Honorable Mentions (Top Craft & Top Vendor).
function PF.OpportunityEngine.FindTopOpportunities(budgetOverride, customOrderBooks, limitOverride)
    local budget = (type(budgetOverride) == "number" and budgetOverride >= 0)
        and budgetOverride
        or ((PF.GetEffectiveBudget and PF.GetEffectiveBudget()) or PF.Formatter.GetPlayerGold())
    local topLimit = limitOverride or ((Profitable_DB and Profitable_DB.settings and Profitable_DB.settings.topCount) or 5)

    local hasRecipeBatch = (PF.RecipeScanner and PF.RecipeScanner.BeginBatchLookup ~= nil)
    if hasRecipeBatch then
        PF.RecipeScanner.BeginBatchLookup()
    end
    local prevPassMemo = activePassMemo
    activePassMemo = {
        ahPrices = (customOrderBooks == nil) and {} or nil,
        invByItem = {},
    }

    local ok, results, allEvaluated, honorableMentions = pcall(function()
        local candidates = PF.OpportunityEngine.BuildAllCandidates(customOrderBooks)

        -- 1. Group BUY_DE candidates by their primary target DE material so items that DE
        -- into the same material (e.g. Large Glimmering Shard) aggregate into a single play!
        local buyDEGroups = {}
        local otherCandidates = {}

        for _, cand in ipairs(candidates) do
            if cand.actionType == "BUY_DE" and cand.deBreakdown and cand.deBreakdown.primaryMat then
                local matKey = ComputeEndResultKey(cand)
                buyDEGroups[matKey] = buyDEGroups[matKey] or {}
                table.insert(buyDEGroups[matKey], cand)
            else
                table.insert(otherCandidates, cand)
            end
        end

        local evaluated = {}

        -- Evaluate each aggregated BUY_DE material group (deferring inventory scan until Top selection)
        for _, group in pairs(buyDEGroups) do
            local aggOpp = PF.OpportunityEngine.CalculateAggregatedBuyDEOpportunity(group, budget, customOrderBooks, true)
            if aggOpp and aggOpp.totalProfit > 0 then
                table.insert(evaluated, aggOpp)
            end
        end

        -- Evaluate all Craft & Vendor plays (keeping best exit strategy per crafted/vendored itemId)
        local bestByCraftOrVendorItem = {}
        for _, cand in ipairs(otherCandidates) do
            local opp = PF.OpportunityEngine.CalculateSteppedOpportunity(cand, budget, customOrderBooks, true)
            if opp and opp.totalProfit > 0 then
                local existing = bestByCraftOrVendorItem[opp.itemId]
                if not existing or opp.totalProfit > existing.totalProfit then
                    bestByCraftOrVendorItem[opp.itemId] = opp
                end
            end
        end
        for _, opp in pairs(bestByCraftOrVendorItem) do
            table.insert(evaluated, opp)
        end

        -- Sort all evaluated plays by Total Net Profit descending
        table.sort(evaluated, function(a, b)
            if a.totalProfit ~= b.totalProfit then
                return a.totalProfit > b.totalProfit
            end
            if a.roiPercent ~= b.roiPercent then
                return a.roiPercent > b.roiPercent
            end
            return a.itemId < b.itemId
        end)

        local selTop, selHM = PF.OpportunityEngine.SelectTopAndHonorableMentions(evaluated, topLimit)
        return selTop, evaluated, selHM
    end)

    activePassMemo = prevPassMemo
    if hasRecipeBatch and PF.RecipeScanner and PF.RecipeScanner.EndBatchLookup then
        PF.RecipeScanner.EndBatchLookup()
    end

    if not ok then
        error(results)
    end
    return results, allEvaluated, honorableMentions
end

-- Fast O(1) single-opportunity re-evaluation used when live AH search results arrive while
-- DetailWindow is open, avoiding a full 7,000+ item FindTopOpportunities() scan on every AH click/buy.
function PF.OpportunityEngine.ReevaluateSingleOpportunity(opp, budgetOverride)
    if type(opp) ~= "table" then return nil end
    local settings = (Profitable_DB and Profitable_DB.settings) or {}
    local ahCut = (PF.GetEffectiveAHCutRate and PF.GetEffectiveAHCutRate()) or settings.ahCutRate or 0.05
    local budget = (type(budgetOverride) == "number" and budgetOverride >= 0)
        and budgetOverride
        or ((PF.GetEffectiveBudget and PF.GetEffectiveBudget()) or PF.Formatter.GetPlayerGold())
    local deductDeposit = (settings.deductExpectedDeposit ~= false)

    local resolveExitUnit = function(id)
        local rawPrice = PF.OpportunityEngine.ResolveAHPrice(id)
        if not rawPrice then return nil end
        if PF.MarketFeed and PF.MarketFeed.GetExitPrice then
            return PF.MarketFeed.GetExitPrice(id, rawPrice)
        end
        return rawPrice
    end

    local actionType = opp.actionType
    if actionType == "BUY_DE" then
        local group = {}
        local list = (type(opp.shoppingList) == "table" and #opp.shoppingList > 0) and opp.shoppingList
            or { { itemId = opp.itemId, name = opp.itemName, link = opp.itemLink } }
        for _, shop in ipairs(list) do
            if shop and shop.itemId and shop.itemId > 0 then
                local minBuyout = PF.OpportunityEngine.ResolveAHPrice(shop.itemId)
                if minBuyout and minBuyout > 0 and PF.DisenchantDatabase.CanDisenchant(shop.itemId, shop.link) then
                    local deEval = PF.DisenchantDatabase.EvaluateDisenchant(shop.itemId, shop.link, resolveExitUnit, ahCut)
                    if deEval and deEval.netValue > minBuyout then
                        local isShard = deEval.isShardOrCrystal == true
                        table.insert(group, {
                            actionType = "BUY_DE",
                            itemId = shop.itemId,
                            itemName = shop.name or ("Item #" .. shop.itemId),
                            ahCutRate = ahCut,
                            unitGrossRevenue = deEval.grossValue,
                            unitNetRevenue = deEval.netValue,
                            unitAHCut = deEval.ahCut or (deEval.grossValue - deEval.netValue),
                            unitDepositRisk = 0,
                            deBreakdown = deEval,
                            maxUnits = isShard and (settings.maxShardDEUnits or 8) or (settings.maxDEUnits or 30),
                            rawReagents = { { itemId = shop.itemId, name = shop.name, count = 1 } },
                        })
                    end
                end
            end
        end
        if #group == 0 then return nil end
        local updated = PF.OpportunityEngine.CalculateAggregatedBuyDEOpportunity(group, budget)
        if updated and updated.totalProfit > 0 then
            updated.rank = opp.rank
            updated.summaryLine = PF.OpportunityEngine.FormatOpportunityLine(updated.rank, updated)
            updated.explanation = PF.OpportunityEngine.BuildDetailedExplanation(updated)
            return updated
        end
        return nil
    end

    local cand = nil
    if actionType == "VENDOR" then
        local vendorSell = PF.VendorDatabase.RefreshLiveVendorSell
            and PF.VendorDatabase.RefreshLiveVendorSell(opp.itemId, opp.itemLink)
            or PF.VendorDatabase.GetVendorSellPrice(opp.itemId, opp.itemLink)
        if not vendorSell or vendorSell <= 0 then return nil end
        cand = {
            actionType = "VENDOR",
            itemId = opp.itemId,
            itemName = opp.itemName,
            itemLink = opp.itemLink,
            ahCutRate = 0,
            unitGrossRevenue = vendorSell,
            unitNetRevenue = vendorSell,
            unitAHCut = 0,
            unitDepositRisk = 0,
            maxUnits = settings.maxVendorUnits or 200,
            rawReagents = { { itemId = opp.itemId, name = opp.itemName, count = 1 } },
        }
    elseif opp.recipe and type(opp.recipe.reagents) == "table" and #opp.recipe.reagents > 0 then
        local recipe = opp.recipe
        local outId = opp.itemId or recipe.outputItemId
        local avgMade = (recipe.avgMade and recipe.avgMade > 0) and recipe.avgMade or 1
        local meta = PF.VendorDatabase.GetItemMetadata(outId, recipe.outputLink or opp.itemLink, true)
        local isEquippableGear = meta and (meta.classID == 2 or meta.classID == 4) and (meta.invType and meta.invType ~= "")

        if actionType == "CRAFT_VENDOR" then
            local vendorSell = PF.VendorDatabase.RefreshLiveVendorSell
                and PF.VendorDatabase.RefreshLiveVendorSell(outId, recipe.outputLink or opp.itemLink)
                or PF.VendorDatabase.GetVendorSellPrice(outId, recipe.outputLink or opp.itemLink)
            local rev = vendorSell and math.floor(vendorSell * avgMade) or 0
            if rev <= 0 then return nil end
            cand = {
                actionType = "CRAFT_VENDOR",
                itemId = outId,
                itemName = opp.itemName,
                itemLink = opp.itemLink or recipe.outputLink,
                recipe = recipe,
                avgMade = avgMade,
                ahCutRate = 0,
                unitGrossRevenue = rev,
                unitNetRevenue = rev,
                unitAHCut = 0,
                unitDepositRisk = 0,
                maxUnits = settings.maxVendorUnits or 200,
                rawReagents = recipe.reagents,
            }
        elseif actionType == "CRAFT_AH" then
            local rawAH = PF.OpportunityEngine.ResolveAHPrice(outId, recipe.outputLink or opp.itemLink)
            if not rawAH or rawAH <= 0 then return nil end
            local ahUnit, ahSpiked, ahSpikeInfo = rawAH, false, nil
            if PF.MarketFeed and PF.MarketFeed.GetExitPrice then
                ahUnit, ahSpiked, ahSpikeInfo = PF.MarketFeed.GetExitPrice(outId, rawAH)
            end
            local gross = math.floor(ahUnit * avgMade)
            local cut = math.ceil(gross * ahCut)
            local vendorSell = PF.VendorDatabase.GetVendorSellPrice(outId, recipe.outputLink or opp.itemLink)
            local craftVendorRev = vendorSell and math.floor(vendorSell * avgMade) or 0
            local depRisk = (isEquippableGear and deductDeposit and craftVendorRev > 0) and math.floor(craftVendorRev * 0.15) or 0
            local net = math.max(0, gross - cut - depRisk)
            if net <= 0 then return nil end
            cand = {
                actionType = "CRAFT_AH",
                itemId = outId,
                itemName = opp.itemName,
                itemLink = opp.itemLink or recipe.outputLink,
                recipe = recipe,
                avgMade = avgMade,
                ahCutRate = ahCut,
                unitGrossRevenue = gross,
                unitNetRevenue = net,
                unitAHCut = cut,
                unitDepositRisk = depRisk,
                spikeInfo = ahSpiked and ahSpikeInfo or nil,
                maxUnits = isEquippableGear and (settings.maxAHGearUnits or 3) or (settings.maxAHCraftUnits or 20),
                rawReagents = recipe.reagents,
            }
        elseif actionType == "CRAFT_DE" then
            if not PF.DisenchantDatabase.CanDisenchant(outId, recipe.outputLink or opp.itemLink) then return nil end
            local deEval = PF.DisenchantDatabase.EvaluateDisenchant(outId, recipe.outputLink or opp.itemLink, resolveExitUnit, ahCut)
            if not deEval or deEval.netValue <= 0 then return nil end
            local gross = math.floor(deEval.grossValue * avgMade)
            local net = math.floor(deEval.netValue * avgMade)
            local isShard = deEval.isShardOrCrystal == true
            cand = {
                actionType = "CRAFT_DE",
                itemId = outId,
                itemName = opp.itemName,
                itemLink = opp.itemLink or recipe.outputLink,
                recipe = recipe,
                avgMade = avgMade,
                deBreakdown = deEval,
                ahCutRate = ahCut,
                unitGrossRevenue = gross,
                unitNetRevenue = net,
                unitAHCut = math.max(0, gross - net),
                unitDepositRisk = 0,
                maxUnits = isShard and (settings.maxShardDEUnits or 8) or (settings.maxDEUnits or 30),
                rawReagents = recipe.reagents,
            }
        end
    end

    if not cand then return nil end
    local updated = PF.OpportunityEngine.CalculateSteppedOpportunity(cand, budget)
    if updated and updated.totalProfit > 0 then
        updated.rank = opp.rank
        updated.summaryLine = PF.OpportunityEngine.FormatOpportunityLine(updated.rank, updated)
        updated.explanation = PF.OpportunityEngine.BuildDetailedExplanation(updated)
        return updated
    end
    return nil
end
