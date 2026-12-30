local PF = _G.PF or {}
_G.PF = PF
_G.Profitable = PF

PF.Tooltip = PF.Tooltip or {}

local RECIPE_CLASS_ID = (_G.Enum and _G.Enum.ItemClass and _G.Enum.ItemClass.Recipe)
    or _G.LE_ITEM_CLASS_RECIPE
    or 9

-- Store per-tooltip state and original font metadata in addon-local weak tables
-- so we never write custom properties onto Blizzard tooltip frames (avoiding taint).
local hookedTooltips = setmetatable({}, { __mode = "k" })
local tooltipStates = setmetatable({}, { __mode = "k" })
local modifiedFonts = setmetatable({}, { __mode = "k" })

local function IsSecret(val)
    if val == nil then return false end
    if PF and PF.IsSecret then
        return PF.IsSecret(val)
    end
    return false
end

local function IsForbiddenTooltip(tooltip)
    if not tooltip then return true end
    if tooltip.IsForbidden then
        local ok, forbidden = pcall(tooltip.IsForbidden, tooltip)
        if ok and forbidden then
            return true
        end
    end
    return false
end

local function IsSupportedTooltip(tooltip)
    if not tooltip or IsForbiddenTooltip(tooltip) then
        return false
    end
    return tooltip == _G.GameTooltip or tooltip == _G.ItemRefTooltip
end

local function ExtractIdFromLink(link)
    if type(link) ~= "string" or IsSecret(link) then
        return nil
    end
    local ok, matchStr = pcall(string.match, link, "item:(%d+)")
    if ok and matchStr then
        local id = tonumber(matchStr)
        if id and id > 0 and id < math.huge then
            return math.floor(id) + 0
        end
    end
    return nil
end

local function NormalizePositiveId(val)
    if val == nil or IsSecret(val) then return nil end
    local num = tonumber(val)
    if num and num > 0 and num < math.huge then
        return math.floor(num) + 0
    end
    return nil
end

local function ExtractDataItem(data)
    if type(data) ~= "table" or IsSecret(data) then
        return nil, nil
    end
    local link = (type(data.hyperlink) == "string" and not IsSecret(data.hyperlink) and ExtractIdFromLink(data.hyperlink)) and data.hyperlink or nil
    local id = NormalizePositiveId(data.id) or ExtractIdFromLink(link)
    return link, id
end

local function GetLeftFontString(tooltip, lineIndex)
    if not tooltip or not lineIndex or lineIndex < 1 then return nil end
    if tooltip.GetName then
        local ok, tName = pcall(tooltip.GetName, tooltip)
        if ok and type(tName) == "string" and tName ~= "" and not IsSecret(tName) then
            return _G[tName .. "TextLeft" .. lineIndex]
        end
    end
    return nil
end

local function GetTooltipTitleText(tooltip)
    local fs = GetLeftFontString(tooltip, 1)
    if fs and fs.GetText then
        local ok, txt = pcall(fs.GetText, fs)
        if ok and type(txt) == "string" and txt ~= "" and not IsSecret(txt) then
            return txt
        end
    end
    return nil
end

local function ApplySmallFont(tooltip, fs)
    if not tooltip or not fs or not fs.GetFont or not fs.SetFont then return end
    local okGet, fontPath, fontHeight, fontFlags = pcall(fs.GetFont, fs)
    if not okGet or not fontPath or type(fontHeight) ~= "number" or fontHeight <= 0 then
        return
    end
    local savedMap = modifiedFonts[tooltip]
    if not savedMap then
        savedMap = setmetatable({}, { __mode = "k" })
        modifiedFonts[tooltip] = savedMap
    end
    if not savedMap[fs] then
        savedMap[fs] = { fontPath, fontHeight, fontFlags }
    end
    local orig = savedMap[fs]
    local smallHeight = math.max(9, math.floor(orig[2] * 0.82 + 0.5))
    pcall(fs.SetFont, fs, orig[1], smallHeight, orig[3])
end

local function RestoreTooltipFonts(tooltip)
    local savedMap = tooltip and modifiedFonts[tooltip]
    if not savedMap then return end
    for fs, orig in pairs(savedMap) do
        if fs and fs.SetFont and orig and orig[1] and orig[2] then
            pcall(fs.SetFont, fs, orig[1], orig[2], orig[3])
        end
    end
    modifiedFonts[tooltip] = nil
end

local function ResetTooltipState(tooltip)
    if not tooltip then return end
    RestoreTooltipFonts(tooltip)
    tooltipStates[tooltip] = nil
end

local function IsRecipeItem(itemLink, itemId)
    local target = itemId or itemLink
    if not target or IsSecret(target) then
        return false
    end

    if _G.C_Item and _G.C_Item.GetItemInfoInstant then
        local ok, _, _, _, _, _, classID = pcall(_G.C_Item.GetItemInfoInstant, target)
        if ok and not IsSecret(classID) and type(classID) == "number" then
            return classID == RECIPE_CLASS_ID
        end
    end

    if _G.GetItemInfoInstant then
        local ok, _, _, _, _, _, classID = pcall(_G.GetItemInfoInstant, target)
        if ok and not IsSecret(classID) and type(classID) == "number" then
            return classID == RECIPE_CLASS_ID
        end
    end

    local meta = PF.VendorDatabase and PF.VendorDatabase.GetItemMetadata and PF.VendorDatabase.GetItemMetadata(itemId, itemLink, true)
    if meta and type(meta.classID) == "number" then
        return meta.classID == RECIPE_CLASS_ID
    end

    return false
end

local function ResolveTooltipItem(tooltip, tooltipData)
    local primaryData = nil
    if tooltip.GetPrimaryTooltipData then
        local okPrimary, pd = pcall(tooltip.GetPrimaryTooltipData, tooltip)
        if okPrimary and type(pd) == "table" and not IsSecret(pd) then
            primaryData = pd
        end
    end

    local primaryLink, primaryId = ExtractDataItem(primaryData)
    local callLink, callId = ExtractDataItem(tooltipData)

    -- Guard against mid-render NestedBlock post-calls (e.g., crafted item inside a recipe tooltip)
    if primaryId and callId and callId ~= primaryId then
        return nil, nil, true
    end

    if primaryId then
        return primaryLink, primaryId, false
    end
    if callId then
        return callLink, callId, false
    end

    if tooltip.GetItem then
        local okGet, _, link = pcall(tooltip.GetItem, tooltip)
        if okGet and type(link) == "string" and not IsSecret(link) then
            local id = ExtractIdFromLink(link)
            if id then
                return link, id, false
            end
        end
    end

    if _G.TooltipUtil and type(_G.TooltipUtil.GetDisplayedItem) == "function" then
        local okDisp, _, link, id = pcall(_G.TooltipUtil.GetDisplayedItem, tooltip)
        if okDisp then
            local cleanLink = (type(link) == "string" and not IsSecret(link) and ExtractIdFromLink(link)) and link or nil
            local cleanId = NormalizePositiveId(id) or ExtractIdFromLink(cleanLink)
            if cleanId then
                return cleanLink, cleanId, false
            end
        end
    end

    return nil, nil, false
end

local function IsTooltipItemBound(tooltip)
    if not tooltip or not tooltip.NumLines then return false end
    local okNum, numLines = pcall(tooltip.NumLines, tooltip)
    if not okNum or type(numLines) ~= "number" or numLines <= 0 then
        return false
    end

    local soulbound = _G.ITEM_SOULBOUND or "Soulbound"
    local bop = _G.ITEM_BIND_ON_PICKUP or "Binds when picked up"
    local acct = _G.ITEM_ACCOUNTBOUND or "Account Bound"
    local bnet = _G.ITEM_BNETACCOUNTBOUND or "Blizzard Account Bound"

    for i = 1, numLines do
        local fs = GetLeftFontString(tooltip, i)
        if fs and fs.GetText then
            local okTxt, text = pcall(fs.GetText, fs)
            if okTxt and type(text) == "string" and not IsSecret(text) then
                if text == soulbound or text == bop or text == acct or text == bnet then
                    return true
                end
            end
        end
    end
    return false
end

local function FormatTooltipMoney(copper)
    if _G.PCF and _G.PCF.Formatter and _G.PCF.Formatter.FormatTooltipMoney then
        return _G.PCF.Formatter.FormatTooltipMoney(copper)
    end
    return PF.Formatter.FormatTooltipMoney(copper)
end

local function FormatDropPercent(prob)
    local pct = (prob or 0) * 100
    if pct >= 1 and math.abs(pct - math.floor(pct + 0.5)) < 0.05 then
        return string.format("%d%%", math.floor(pct + 0.5))
    end
    return string.format("%.1f%%", pct)
end

function PF.Tooltip.BuildTooltipLines(itemId, itemLink, isBound)
    if not itemId or itemId <= 0 then
        return nil, nil
    end
    if IsRecipeItem(itemLink, itemId) then
        return nil, nil
    end
    if PF.DisenchantDatabase and PF.DisenchantDatabase.IsExplicitlyNonDisenchantable
        and PF.DisenchantDatabase.IsExplicitlyNonDisenchantable(itemId) then
        return "DE  Price: |cff9d9d9dCannot be disenchanted|r", nil
    end

    if not PF.DisenchantDatabase or not PF.DisenchantDatabase.EvaluateDisenchantForTooltip then
        return nil, nil
    end

    local ahCut = (PF.GetEffectiveAHCutRate and PF.GetEffectiveAHCutRate()) or 0.05
    local resolvePrice = PF.OpportunityEngine and PF.OpportunityEngine.ResolveAHPrice
    local eval = PF.DisenchantDatabase.EvaluateDisenchantForTooltip(itemId, itemLink, resolvePrice, ahCut)
    if not eval or not eval.drops or #eval.drops == 0 then
        return nil, nil
    end

    local priceText = (eval.grossValue and eval.grossValue > 0)
        and FormatTooltipMoney(eval.grossValue)
        or "??"

    local tag = ""
    if eval.netValue and eval.netValue > 0 then
        local netDE = eval.netValue
        local ahPrice = (not isBound and resolvePrice) and resolvePrice(itemId, itemLink) or 0
        local netAH = (ahPrice and ahPrice > 0) and math.floor(ahPrice * (1 - ahCut) + 0.5) or 0
        local vendorSell = (PF.VendorDatabase and PF.VendorDatabase.GetVendorSellPrice
            and PF.VendorDatabase.GetVendorSellPrice(itemId, itemLink)) or 0

        if netAH > 0 or vendorSell > 0 or isBound then
            if netDE >= netAH and netDE >= vendorSell then
                tag = " |cff00ff88(DE)|r"
            elseif netAH >= netDE and netAH >= vendorSell then
                tag = " |cff66ccff(AH)|r"
            elseif vendorSell > netDE and vendorSell > netAH then
                tag = " |cffffcc00(Vendor)|r"
            end
        end
    end

    local priceLine = string.format("DE  Price: %s%s", priceText, tag)

    local parts = {}
    for _, drop in ipairs(eval.drops) do
        local pctStr = FormatDropPercent(drop.prob)
        local qtyStr = (drop.minQty == drop.maxQty)
            and string.format("%dx", drop.minQty)
            or string.format("%d-%dx", drop.minQty, drop.maxQty)
        local coloredName = (PF.Formatter and PF.Formatter.ColorByQuality)
            and PF.Formatter.ColorByQuality(drop.name, drop.quality)
            or tostring(drop.name or "")
        table.insert(parts, string.format("%s %s %s", pctStr, qtyStr, coloredName))
    end
    local matsLine = "  " .. table.concat(parts, ", ")

    return priceLine, matsLine
end

local function FormatRewardNumber(val)
    if type(val) ~= "number" or val ~= val then return "0" end
    if math.abs(val - math.floor(val + 0.5)) < 0.05 then
        return string.format("%d", math.floor(val + 0.5))
    end
    return string.format("%.1f", val)
end

local function IsShiftHeld(options)
    if type(options) == "table" and options.isShift ~= nil then
        return options.isShift == true
    end
    if _G.IsShiftKeyDown then
        local ok, down = pcall(_G.IsShiftKeyDown)
        if ok and not IsSecret(down) then
            return down == true
        end
    end
    return false
end

local function IsHoveringOnAuctionHouse(tooltip, options)
    if type(options) == "table" and options.isOnAH ~= nil then
        return options.isOnAH == true
    end
    local ahFrame = _G.AuctionHouseFrame or _G.AuctionFrame
    if not ahFrame or not ahFrame.IsShown then
        return false
    end
    local okShown, shown = pcall(ahFrame.IsShown, ahFrame)
    if not okShown or not shown then
        return false
    end
    if tooltip and tooltip.GetOwner then
        local okOwner, owner = pcall(tooltip.GetOwner, tooltip)
        if okOwner and owner and not IsSecret(owner) then
            local cur = owner
            for _ = 1, 8 do
                if cur == ahFrame then
                    return true
                end
                if not cur.GetParent then break end
                local okP, p = pcall(cur.GetParent, cur)
                if not okP or not p or IsSecret(p) then break end
                cur = p
            end
        end
    end
    return false
end

local function FormatSourceTag(source, readyInBags)
    if readyInBags then
        return "|cff00ff88(Ready in Bags!)|r"
    end
    if source == "Vendor" then
        return "|cffffcc00(Vendor)|r"
    elseif source == "Craft" then
        return "|cff00ff88(Craft)|r"
    elseif source == "AH" then
        return "|cff66ccff(AH)|r"
    end
    return ""
end

local function PushLine(lines, text, r, g, b, small, wrap)
    table.insert(lines, {
        text = text,
        r = r or 1,
        g = g or 1,
        b = b or 1,
        small = small == true,
        wrap = wrap ~= false,
    })
end

function PF.Tooltip.BuildSupplyTooltipLines(itemId, itemLink, titleText, options)
    if not PF.ReputationDatabase or not PF.ReputationEngine then
        return nil
    end
    options = options or {}
    local settings = (Profitable_DB and Profitable_DB.settings) or {}
    local showWritCrate = (settings.showWritCrateTooltip ~= false)
    local showSupplyMat = (settings.showSupplyMatTooltip ~= false)
    local isShift = IsShiftHeld(options)
    local lines = {}

    -- 1. Waylaid Crate
    if showWritCrate and itemId and PF.ReputationDatabase.GetWaylaidCrateById and PF.ReputationDatabase.GetWaylaidCrateById(itemId) then
        local eval = PF.ReputationEngine.EvaluateCrateForTooltip(itemId, options)
        if not eval then return nil end

        local best = eval.bestFill
        if best then
            local costText = (eval.fillCost and eval.fillCost > 0) and FormatTooltipMoney(eval.fillCost) or "??"
            local netPart = ""
            if eval.netCost ~= nil and eval.fillCost and eval.fillCost > 0 then
                netPart = string.format(" (Net: %s)", FormatTooltipMoney(eval.netCost))
            end
            local tag = FormatSourceTag(best.source, eval.hasReadyInBags)
            if tag ~= "" then tag = " " .. tag end
            PushLine(lines, string.format("Crate Fill: %dx %s — %s%s%s", best.quantity, best.name, costText, netPart, tag), 1, 1, 1, false, false)
        else
            PushLine(lines, "Crate Fill: |cff9d9d9dNo fill options available|r", 1, 1, 1, false, false)
        end

        local effParts = { string.format("%s Favor", FormatRewardNumber(eval.effectiveFavor)) }
        if eval.costPerFavor and eval.costPerFavor > 0 then
            table.insert(effParts, string.format("%s/Favor", FormatTooltipMoney(eval.costPerFavor)))
        end
        local effLine = "  " .. table.concat(effParts, " • ")
        if eval.receiptCostPerRep and eval.receiptCostPerRep > 0 then
            effLine = effLine .. string.format(" (%s/Rep via Receipt)", FormatTooltipMoney(eval.receiptCostPerRep))
        end
        PushLine(lines, effLine, 0.78, 0.78, 0.78, true, true)

        if isShift then
            for _, opt in ipairs(eval.allFillOptions or {}) do
                local oCost = (opt.totalCost and opt.totalCost > 0) and FormatTooltipMoney(opt.totalCost) or "??"
                local haveText = string.format("(Have: %d/%d)", opt.bagCount or 0, opt.quantity or 1)
                if opt.readyInBags then
                    PushLine(lines, string.format("  |cff00ff88%dx %s: %s %s|r", opt.quantity, opt.name, oCost, haveText), 0.78, 0.78, 0.78, true, false)
                else
                    PushLine(lines, string.format("  %dx %s: %s %s", opt.quantity, opt.name, oCost, haveText), 0.78, 0.78, 0.78, true, false)
                end
            end
        end
        return lines
    end

    -- 2. Sealed Writ (IDs 262888-262890)
    if showWritCrate and itemId and PF.ReputationDatabase.GetSealedWritById and PF.ReputationDatabase.GetSealedWritById(itemId) then
        local eval = PF.ReputationEngine.EvaluateSealedWritForTooltip(itemId, options)
        if not eval then return nil end

        local repStr = FormatRewardNumber(eval.effectiveRep)
        local baseNote = ""
        if eval.legacyDiplomatPercent and eval.legacyDiplomatPercent > 0 then
            baseNote = string.format(" |cff9d9d9d(base %d)|r", eval.baseRep)
        end
        PushLine(lines, string.format("Sealed Writ (%s): |cff00ccff+%s Rep|r%s", eval.tier or "?", repStr, baseNote), 1, 1, 1, false, false)

        local bm = eval.benchmark
        local bmParts = {}
        if bm and bm.bestWritCostPerRep and bm.bestWritCostPerRep > 0 then
            table.insert(bmParts, string.format("Best Writ: %s/Rep", FormatTooltipMoney(bm.bestWritCostPerRep)))
        end
        if bm and bm.bestReceiptCostPerRep and bm.bestReceiptCostPerRep > 0 then
            table.insert(bmParts, string.format("Receipt: %s/Rep", FormatTooltipMoney(bm.bestReceiptCostPerRep)))
        end
        if #bmParts > 0 then
            PushLine(lines, "  " .. table.concat(bmParts, " • "), 0.78, 0.78, 0.78, true, true)
        end
        return lines
    end

    -- 3. Craftsman's Writ (ID lookup or title-text fallback)
    local isWritCandidate = false
    if showWritCrate then
        if itemId and PF.ReputationDatabase.GetCraftsmanWritById and PF.ReputationDatabase.GetCraftsmanWritById(itemId) then
            isWritCandidate = true
        elseif type(titleText) == "string" and titleText ~= "" then
            local cleanTitle = titleText:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match("^%s*(.-)%s*$") or ""
            if cleanTitle:find("^Craftsman's Writ:%s*.+") then
                isWritCandidate = true
            end
        end
    end

    if isWritCandidate then
        local eval = PF.ReputationEngine.EvaluateWritForTooltip(itemId, titleText, options)
        if not eval then return nil end

        local costText = (eval.totalEvalCost and eval.totalEvalCost > 0)
            and FormatTooltipMoney(eval.totalEvalCost)
            or ((eval.fillCost and eval.fillCost > 0) and FormatTooltipMoney(eval.fillCost) or "??")
        local tag = eval.isCompleted and "" or FormatSourceTag(eval.source, eval.readyInBags or eval.craftMatsReadyInBags)
        if tag ~= "" then tag = " " .. tag end
        PushLine(lines, string.format("Writ Fill: %dx %s — %s%s", eval.quantity, eval.targetItemName, costText, tag), 1, 1, 1, false, false)

        local effParts = { string.format("%s Rep", FormatRewardNumber(eval.effectiveRep)) }
        if eval.costPerRep and eval.costPerRep > 0 then
            table.insert(effParts, string.format("%s/Rep", FormatTooltipMoney(eval.costPerRep)))
        end
        local effLine = "  " .. table.concat(effParts, " • ")
        if eval.verdict then
            local badge = string.format("|%s%s|r", eval.verdictColor or "cffffffff", eval.verdict)
            if (eval.verdict == "SKIP" or eval.verdict == "COMPLETED") and eval.skipReason then
                badge = badge .. string.format(" |cff9d9d9d(%s)|r", eval.skipReason)
            end
            effLine = effLine .. " — " .. badge
        end
        PushLine(lines, effLine, 0.78, 0.78, 0.78, true, true)

        if isShift then
            local details = { string.format("Have: %d/%d", eval.bagCount or 0, eval.quantity or 1) }
            if eval.craftCost and eval.craftCost > 0 then
                table.insert(details, "Craft: " .. FormatTooltipMoney(eval.craftCost))
            end
            if eval.ahCost and eval.ahCost > 0 then
                table.insert(details, "AH: " .. FormatTooltipMoney(eval.ahCost))
            end
            if eval.benchmark and eval.benchmark.bestCostPerRep and eval.benchmark.bestCostPerRep > 0 then
                table.insert(details, "Best: " .. FormatTooltipMoney(eval.benchmark.bestCostPerRep) .. "/Rep")
            end
            PushLine(lines, "  " .. table.concat(details, " • "), 0.78, 0.78, 0.78, true, true)
        end
        return lines
    end

    -- 4. Material Reverse-Lookup (normal trade goods / crafted items)
    if showSupplyMat and itemId and PF.ReputationDatabase.GetSupplyUsesForItem then
        local uses = PF.ReputationDatabase.GetSupplyUsesForItem(itemId)
        if not uses or ((#uses.crates == 0) and (#uses.writs == 0)) then
            return nil
        end

        local cheapestMap = PF.ReputationEngine.GetCheapestCrateFillMap(options)
        local cheapestCrates = cheapestMap and cheapestMap[itemId] or nil

        if cheapestCrates and #cheapestCrates > 0 then
            local first = cheapestCrates[1]
            PushLine(lines, string.format("|cff00ff88Supply Use:|r Cheapest fill for %s (%dx)", first.crateName, first.quantity), 0.78, 0.78, 0.78, true, true)
            if isShift then
                local seenCrate = { [first.crateItemId] = true }
                for i = 2, #cheapestCrates do
                    local c = cheapestCrates[i]
                    seenCrate[c.crateItemId] = true
                    PushLine(lines, string.format("  Cheapest fill for %s (%dx)", c.crateName, c.quantity), 0.68, 0.68, 0.68, true, true)
                end
                for _, cu in ipairs(uses.crates) do
                    if not seenCrate[cu.crateItemId] then
                        PushLine(lines, string.format("  Fill option for %s (%dx)", cu.crateName, cu.quantity), 0.62, 0.62, 0.62, true, true)
                    end
                end
                for _, wu in ipairs(uses.writs) do
                    PushLine(lines, string.format("  Writ: %s (%dx)", wu.writName, wu.quantity), 0.62, 0.62, 0.62, true, true)
                end
            end
            return lines
        end

        if #uses.writs > 0 then
            local firstW = uses.writs[1]
            PushLine(lines, string.format("|cff9d9d9dSupply Use: %s (%dx)|r", firstW.writName, firstW.quantity), 0.62, 0.62, 0.62, true, true)
            if isShift then
                for i = 2, #uses.writs do
                    local wu = uses.writs[i]
                    PushLine(lines, string.format("  Writ: %s (%dx)", wu.writName, wu.quantity), 0.62, 0.62, 0.62, true, true)
                end
                for _, cu in ipairs(uses.crates) do
                    PushLine(lines, string.format("  Fill option for %s (%dx)", cu.crateName, cu.quantity), 0.62, 0.62, 0.62, true, true)
                end
            end
            return lines
        end

        if isShift and #uses.crates > 0 then
            for _, cu in ipairs(uses.crates) do
                PushLine(lines, string.format("|cff9d9d9dSupply Use: Fill option for %s (%dx)|r", cu.crateName, cu.quantity), 0.62, 0.62, 0.62, true, true)
            end
            return lines
        end
    end

    return nil
end

function PF.Tooltip.OnTooltipSetItem(tooltip, tooltipData, allowShow)
    if not IsSupportedTooltip(tooltip) then return end
    local settings = (Profitable_DB and Profitable_DB.settings) or {}
    local showDE = (settings.showDisenchantTooltip ~= false)
    local showSupply = (settings.showWritCrateTooltip ~= false) or (settings.showSupplyMatTooltip ~= false)
    if not showDE and not showSupply then
        return
    end

    pcall(function()
        local currentTitle = GetTooltipTitleText(tooltip)
        local state = tooltipStates[tooltip]
        if state and currentTitle and state.titleText and currentTitle ~= state.titleText then
            ResetTooltipState(tooltip)
            state = nil
        end

        local itemLink, itemId, skipNested = ResolveTooltipItem(tooltip, tooltipData)
        if skipNested or not itemId then
            return
        end

        local priceLine, matsLine = nil, nil
        if showDE then
            priceLine, matsLine = PF.Tooltip.BuildTooltipLines(itemId, itemLink, IsTooltipItemBound(tooltip))
        end

        local supplyLines = nil
        if showSupply then
            local opts = {
                isShift = IsShiftHeld(),
                isOnAH = IsHoveringOnAuctionHouse(tooltip),
            }
            supplyLines = PF.Tooltip.BuildSupplyTooltipLines(itemId, itemLink, currentTitle, opts)
            if supplyLines and #supplyLines == 0 then
                supplyLines = nil
            end
        end

        if not priceLine and not supplyLines then
            return
        end

        if not state then
            state = {}
            tooltipStates[tooltip] = state
        end

        local sameItem = (state.itemId == itemId)

        -- Render or update DE lines independently
        if priceLine then
            if state.dePriceFS and sameItem then
                if state.dePriceFS.SetText then
                    pcall(state.dePriceFS.SetText, state.dePriceFS, priceLine)
                end
                if matsLine then
                    if state.deMatsFS and state.deMatsFS.SetText then
                        pcall(state.deMatsFS.SetText, state.deMatsFS, matsLine)
                        ApplySmallFont(tooltip, state.deMatsFS)
                    elseif tooltip.AddLine then
                        pcall(tooltip.AddLine, tooltip, matsLine, 0.78, 0.78, 0.78, true)
                        local numLines = tooltip.NumLines and tooltip:NumLines() or 0
                        state.deMatsFS = GetLeftFontString(tooltip, numLines)
                        ApplySmallFont(tooltip, state.deMatsFS)
                    end
                elseif state.deMatsFS and state.deMatsFS.SetText then
                    pcall(state.deMatsFS.SetText, state.deMatsFS, "")
                end
            elseif tooltip.AddLine then
                pcall(tooltip.AddLine, tooltip, priceLine, 1, 1, 1)
                local priceIdx = tooltip.NumLines and tooltip:NumLines() or 0
                state.dePriceFS = GetLeftFontString(tooltip, priceIdx)

                if matsLine then
                    pcall(tooltip.AddLine, tooltip, matsLine, 0.78, 0.78, 0.78, true)
                    local matsIdx = tooltip.NumLines and tooltip:NumLines() or 0
                    state.deMatsFS = GetLeftFontString(tooltip, matsIdx)
                    ApplySmallFont(tooltip, state.deMatsFS)
                else
                    state.deMatsFS = nil
                end
            end
        end

        -- Render or update Supply (Writ / Crate / Sealed Writ / Reverse-Lookup) lines independently
        if supplyLines then
            state.supplyFS = state.supplyFS or {}
            if sameItem and #state.supplyFS > 0 then
                for i, line in ipairs(supplyLines) do
                    local fs = state.supplyFS[i]
                    if fs and fs.SetText then
                        pcall(fs.SetText, fs, line.text)
                        if line.small then
                            ApplySmallFont(tooltip, fs)
                        end
                    elseif tooltip.AddLine then
                        pcall(tooltip.AddLine, tooltip, line.text, line.r, line.g, line.b, line.wrap)
                        local idx = tooltip.NumLines and tooltip:NumLines() or 0
                        local newFS = GetLeftFontString(tooltip, idx)
                        state.supplyFS[i] = newFS
                        if line.small then
                            ApplySmallFont(tooltip, newFS)
                        end
                    end
                end
                for i = #supplyLines + 1, #state.supplyFS do
                    local fs = state.supplyFS[i]
                    if fs and fs.SetText then
                        pcall(fs.SetText, fs, "")
                    end
                end
            elseif tooltip.AddLine then
                state.supplyFS = {}
                for i, line in ipairs(supplyLines) do
                    pcall(tooltip.AddLine, tooltip, line.text, line.r, line.g, line.b, line.wrap)
                    local idx = tooltip.NumLines and tooltip:NumLines() or 0
                    local fs = GetLeftFontString(tooltip, idx)
                    state.supplyFS[i] = fs
                    if line.small then
                        ApplySmallFont(tooltip, fs)
                    end
                end
            end
        elseif sameItem and state.supplyFS then
            for _, fs in ipairs(state.supplyFS) do
                if fs and fs.SetText then
                    pcall(fs.SetText, fs, "")
                end
            end
        end

        state.itemId = itemId
        if currentTitle then
            state.titleText = currentTitle
        end

        local hasTooltipDataProcessor = (_G.TooltipDataProcessor
            and _G.TooltipDataProcessor.AddTooltipPostCall
            and _G.Enum
            and _G.Enum.TooltipDataType
            and _G.Enum.TooltipDataType.Item) ~= nil
        if not hasTooltipDataProcessor and allowShow ~= false and tooltip.Show then
            pcall(tooltip.Show, tooltip)
        end
    end)
end

local function HookTooltipLifecycle(tooltip, skipScriptSetItem)
    if not tooltip or IsForbiddenTooltip(tooltip) or hookedTooltips[tooltip] then return end
    hookedTooltips[tooltip] = true

    if tooltip.HookScript then
        if not skipScriptSetItem then
            pcall(function()
                tooltip:HookScript("OnTooltipSetItem", function(self)
                    PF.Tooltip.OnTooltipSetItem(self)
                end)
            end)
        end
        pcall(function()
            tooltip:HookScript("OnTooltipCleared", function(self)
                ResetTooltipState(self)
            end)
        end)
        pcall(function()
            tooltip:HookScript("OnHide", function(self)
                ResetTooltipState(self)
            end)
        end)
    end

    if _G.hooksecurefunc and type(tooltip.ClearLines) == "function" then
        pcall(_G.hooksecurefunc, tooltip, "ClearLines", function(self)
            ResetTooltipState(self)
        end)
    end
end

function PF.Tooltip.Init()
    local hasPCF = (_G.PCF and type(_G.PCF.Tooltip) == "table" and type(_G.PCF.Tooltip.OnTooltipSetItem) == "function")
    local hasTooltipDataProcessor = (_G.TooltipDataProcessor
        and _G.TooltipDataProcessor.AddTooltipPostCall
        and _G.Enum
        and _G.Enum.TooltipDataType
        and _G.Enum.TooltipDataType.Item) ~= nil

    local skipScript = hasPCF or hasTooltipDataProcessor
    HookTooltipLifecycle(_G.GameTooltip, skipScript)
    HookTooltipLifecycle(_G.ItemRefTooltip, skipScript)

    if hasPCF then
        if not PF.Tooltip._pcfHooked then
            local prevOnTooltipSetItem = _G.PCF.Tooltip.OnTooltipSetItem
            _G.PCF.Tooltip.OnTooltipSetItem = function(tooltip, tooltipData, allowShow)
                prevOnTooltipSetItem(tooltip, tooltipData, allowShow)
                PF.Tooltip.OnTooltipSetItem(tooltip, tooltipData, allowShow)
            end
            PF.Tooltip._pcfHooked = true
        end
    elseif hasTooltipDataProcessor then
        if not PF.Tooltip._processorHooked then
            _G.TooltipDataProcessor.AddTooltipPostCall(_G.Enum.TooltipDataType.Item, function(tooltip, data)
                if IsSupportedTooltip(tooltip) then
                    HookTooltipLifecycle(tooltip, true)
                    PF.Tooltip.OnTooltipSetItem(tooltip, data, false)
                end
            end)
            PF.Tooltip._processorHooked = true
        end
    end
end
