local PF = _G.PF or {}
_G.PF = PF
_G.Profitable = PF

PF.DetailWindow = {}

local detailFrame = nil
local currentOpportunity = nil
local shoppingRows = {}
local scrollUpdatePending = false
local MAX_SHOPPING_ROWS = 20
local SCROLL_VIEWPORT_HEIGHT = 360
local SCROLL_STEP = 38
local CHECKMARK_ICON = "|TInterface\\RaidFrame\\ReadyCheck-Ready:14:14:0:0|t "

local function SetRowBackgroundColor(frame, bgR, bgG, bgB, bgA)
    if not frame or not frame._pfBg then return end
    if frame._pfBg.SetColorTexture then
        frame._pfBg:SetColorTexture(bgR, bgG, bgB, bgA)
    elseif frame._pfBg.SetTexture then
        frame._pfBg:SetTexture(bgR, bgG, bgB, bgA)
    end
end

local function SetBackdropSafe(frame, bgR, bgG, bgB, bgA)
    if not frame then return end
    if frame.CreateTexture and not frame._pfBg then
        local bg = frame:CreateTexture(nil, "BACKGROUND")
        if bg.SetAllPoints then bg:SetAllPoints(frame) end
        if bg.SetColorTexture then
            bg:SetColorTexture(bgR or 0.06, bgG or 0.07, bgB or 0.09, bgA or 0.94)
        elseif bg.SetTexture then
            bg:SetTexture(bgR or 0.06, bgG or 0.07, bgB or 0.09, bgA or 0.94)
        end
        frame._pfBg = bg
    end
end

local function HandleItemLinkClick(itemId, itemName, itemLink, desiredQuantity)
    if _G.IsModifiedClick and _G.IsModifiedClick("CHATLINK") then
        if _G.ChatEdit_InsertLink and itemLink then
            local inserted = _G.ChatEdit_InsertLink(itemLink)
            if inserted then return end
        end
        if _G.BrowseName and _G.BrowseName.IsVisible and _G.BrowseName:IsVisible() then
            local cleanName = itemName or (itemLink and itemLink:match("%[(.-)%]")) or ""
            _G.BrowseName:SetText(cleanName)
            return
        end
        if _G.AuctionHouseFrame and _G.AuctionHouseFrame.SearchBar and _G.AuctionHouseFrame.SearchBar.SearchBox then
            local cleanName = itemName or (itemLink and itemLink:match("%[(.-)%]")) or ""
            _G.AuctionHouseFrame.SearchBar.SearchBox:SetText(cleanName)
            return
        end
    end

    if PF.AHVerifier and PF.AHVerifier.IsAuctionHouseOpen and PF.AHVerifier.IsAuctionHouseOpen() then
        PF.AHVerifier.SearchItemOnAH(itemId, itemName, itemLink, desiredQuantity)
    elseif _G.SetItemRef and itemLink then
        pcall(_G.SetItemRef, "item:" .. tostring(itemId), itemLink, "LeftButton")
    end
end

local function ShowItemTooltip(owner, itemId, itemLink)
    if not _G.GameTooltip then return end
    _G.GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    if itemLink and _G.GameTooltip.SetHyperlink then
        pcall(_G.GameTooltip.SetHyperlink, _G.GameTooltip, itemLink)
    elseif itemId and _G.GameTooltip.SetHyperlink then
        pcall(_G.GameTooltip.SetHyperlink, _G.GameTooltip, "item:" .. tostring(itemId))
    end
    _G.GameTooltip:AddLine(" ")
    _G.GameTooltip:AddLine("|cff00ff88Click:|r Open in AH / View Item", 0.8, 0.8, 0.8)
    _G.GameTooltip:AddLine("|cff00ff88Shift-Click:|r Insert into AH Search / Chat", 0.8, 0.8, 0.8)
    _G.GameTooltip:Show()
end

local function ApplyScrollOffset(offset)
    if not detailFrame or not detailFrame.scrollFrame then return end
    local sf = detailFrame.scrollFrame
    local maxScroll = sf._maxScroll or 0
    local clamped = math.max(0, math.min(maxScroll, offset or 0))
    sf._currentScroll = clamped
    if sf.SetVerticalScroll then
        pcall(sf.SetVerticalScroll, sf, clamped)
    end
    if detailFrame.scrollBar and detailFrame.scrollBar.SetValue then
        detailFrame._updatingScrollBar = true
        pcall(detailFrame.scrollBar.SetValue, detailFrame.scrollBar, clamped)
        detailFrame._updatingScrollBar = false
    end
end

local function OnDetailMouseWheel(_, delta)
    if not detailFrame or not detailFrame.scrollFrame then return end
    local sf = detailFrame.scrollFrame
    local cur = sf._currentScroll or (sf.GetVerticalScroll and sf:GetVerticalScroll()) or 0
    local nextOffset = cur - ((delta or 0) * SCROLL_STEP)
    ApplyScrollOffset(nextOffset)
end

local function BindMouseWheelForwarding(frame)
    if not frame then return end
    if frame.EnableMouseWheel then
        pcall(frame.EnableMouseWheel, frame, true)
    end
    if frame.SetScript then
        pcall(frame.SetScript, frame, "OnMouseWheel", OnDetailMouseWheel)
    end
end

local function EstimateWrappedTextHeight(text, charsPerLine, lineHeight)
    if type(text) ~= "string" or text == "" then return 20 end
    charsPerLine = charsPerLine or 68
    lineHeight = lineHeight or 14
    local totalLines = 0
    for paragraph in (text .. "\n"):gmatch("(.-)\n") do
        local stripped = paragraph:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H.-|h", ""):gsub("|h", "")
        local len = math.max(1, #stripped)
        totalLines = totalLines + math.max(1, math.ceil(len / charsPerLine))
    end
    return totalLines * lineHeight
end

local function UpdateScrollRange()
    if not detailFrame or not detailFrame.scrollFrame or not detailFrame.scrollChild then
        return
    end

    local descText = detailFrame.descText
    local rawText = (descText and descText.GetText and descText:GetText()) or ""
    local measuredHeight = (descText and descText.GetStringHeight and descText:GetStringHeight()) or 0
    local estimatedHeight = EstimateWrappedTextHeight(rawText, 66, 14)
    local descHeight = math.max(measuredHeight, estimatedHeight, 24)

    local rowsHeight = 0
    for i = 1, MAX_SHOPPING_ROWS do
        local row = shoppingRows[i]
        if row and (row._itemData or row._stepData) then
            rowsHeight = rowsHeight + (row._rowHeight or 60)
        end
    end

    local totalContentHeight = descHeight + 38 + rowsHeight + 14
    if detailFrame.scrollChild.SetHeight then
        detailFrame.scrollChild:SetHeight(math.max(SCROLL_VIEWPORT_HEIGHT, totalContentHeight))
    end

    local maxScroll = math.max(0, totalContentHeight - SCROLL_VIEWPORT_HEIGHT)
    detailFrame.scrollFrame._maxScroll = maxScroll

    if detailFrame.scrollBar then
        if detailFrame.scrollBar.SetMinMaxValues then
            detailFrame.scrollBar:SetMinMaxValues(0, maxScroll)
        end
        if maxScroll > 0 then
            if detailFrame.scrollBar.Show then detailFrame.scrollBar:Show() end
        else
            if detailFrame.scrollBar.Hide then detailFrame.scrollBar:Hide() end
        end
    end

    ApplyScrollOffset(math.min(detailFrame.scrollFrame._currentScroll or 0, maxScroll))
end

local function CreateShoppingRow(parent, index, anchorBelowFrame)
    local row = CreateFrame("Frame", "PF_DetailShoppingRow" .. index, parent)
    if row.SetSize then row:SetSize(432, 54) end
    if row.SetPoint then
        if index == 1 then
            row:SetPoint("TOPLEFT", anchorBelowFrame, "BOTTOMLEFT", 0, -8)
        else
            row:SetPoint("TOPLEFT", anchorBelowFrame, "BOTTOMLEFT", 0, -6)
        end
    end
    SetBackdropSafe(row, 0.12, 0.13, 0.16, 0.90)
    BindMouseWheelForwarding(row)

    -- Line 1: Clickable Item Link Button
    local itemBtn = CreateFrame("Button", "PF_DetailShoppingItemBtn" .. index, row)
    if itemBtn.SetSize then itemBtn:SetSize(268, 16) end
    if itemBtn.SetPoint then itemBtn:SetPoint("TOPLEFT", row, "TOPLEFT", 8, -5) end
    BindMouseWheelForwarding(itemBtn)

    local itemText = itemBtn.CreateFontString and itemBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if itemText then
        if itemText.SetPoint then itemText:SetPoint("LEFT", itemBtn, "LEFT", 0, 0) end
        if itemText.SetWidth then itemText:SetWidth(268) end
        if itemText.SetJustifyH then itemText:SetJustifyH("LEFT") end
        if itemText.SetWordWrap then pcall(itemText.SetWordWrap, itemText, false) end
    end

    -- Line 2: Live Inventory / Mailbox Status (anchored below itemBtn so it never overlaps Line 1)
    local statusText = row.CreateFontString and row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if statusText then
        if statusText.SetPoint then statusText:SetPoint("TOPLEFT", itemBtn, "BOTTOMLEFT", 0, -3) end
        if statusText.SetWidth then statusText:SetWidth(268) end
        if statusText.SetJustifyH then statusText:SetJustifyH("LEFT") end
        if statusText.SetWordWrap then pcall(statusText.SetWordWrap, statusText, false) end
    end

    -- Line 3: Unit & Total Price Info (anchored below statusText so it never wraps into Line 1 or Line 2)
    local priceText = row.CreateFontString and row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if priceText then
        if priceText.SetPoint then priceText:SetPoint("TOPLEFT", statusText, "BOTTOMLEFT", 0, -2) end
        if priceText.SetWidth then priceText:SetWidth(268) end
        if priceText.SetJustifyH then priceText:SetJustifyH("LEFT") end
        if priceText.SetWordWrap then pcall(priceText.SetWordWrap, priceText, false) end
    end

    local searchBtn = CreateFrame("Button", "PF_DetailShoppingSearchBtn" .. index, row, "UIPanelButtonTemplate")
    if searchBtn.SetSize then searchBtn:SetSize(74, 22) end
    if searchBtn.SetPoint then searchBtn:SetPoint("RIGHT", row, "RIGHT", -80, 0) end
    if searchBtn.SetText then searchBtn:SetText("Open in AH") end
    BindMouseWheelForwarding(searchBtn)

    local buyBtn = CreateFrame("Button", "PF_DetailShoppingBuyBtn" .. index, row, "UIPanelButtonTemplate")
    if buyBtn.SetSize then buyBtn:SetSize(70, 22) end
    if buyBtn.SetPoint then buyBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0) end
    if buyBtn.SetText then buyBtn:SetText("Buy Next") end
    BindMouseWheelForwarding(buyBtn)

    local craftBtn = CreateFrame("Button", "PF_DetailShoppingCraftBtn" .. index, row, "UIPanelButtonTemplate")
    if craftBtn.SetSize then craftBtn:SetSize(144, 22) end
    if craftBtn.SetPoint then craftBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0) end
    if craftBtn.SetText then craftBtn:SetText("Open Crafting") end
    craftBtn:Hide()
    BindMouseWheelForwarding(craftBtn)

    local craftNowBtn = CreateFrame("Button", "PF_DetailShoppingCraftNowBtn" .. index, row, "UIPanelButtonTemplate")
    if craftNowBtn.SetSize then craftNowBtn:SetSize(68, 22) end
    if craftNowBtn.SetPoint then craftNowBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0) end
    if craftNowBtn.SetText then craftNowBtn:SetText("Craft 1x") end
    craftNowBtn:Hide()
    BindMouseWheelForwarding(craftNowBtn)

    itemBtn:SetScript("OnClick", function()
        if row._itemData then
            local rem = math.max(1, row._itemData.remainingToBuy or row._itemData.totalQuantity or 1)
            HandleItemLinkClick(row._itemData.itemId, row._itemData.name, row._itemData.link, rem)
        elseif row._stepData then
            local rem = math.max(1, row._stepData.remainingToCraft or row._stepData.totalQuantity or 1)
            HandleItemLinkClick(row._stepData.outputItemId, row._stepData.outputName, row._stepData.outputLink, rem)
        end
    end)
    itemBtn:SetScript("OnEnter", function(self)
        if row._itemData then
            ShowItemTooltip(self, row._itemData.itemId, row._itemData.link)
        elseif row._stepData then
            ShowItemTooltip(self, row._stepData.outputItemId, row._stepData.outputLink)
        end
    end)
    itemBtn:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)

    searchBtn:SetScript("OnClick", function()
        if row._itemData then
            local rem = math.max(1, (row._itemData.remainingToBuy and row._itemData.remainingToBuy > 0) and row._itemData.remainingToBuy or row._itemData.totalQuantity or 1)
            PF.AHVerifier.SearchItemOnAH(row._itemData.itemId, row._itemData.name, row._itemData.link, rem)
        end
    end)

    buyBtn:SetScript("OnClick", function()
        if row._itemData then
            if row._itemData.remainingToBuy == 0 then
                if (row._itemData.purchasedInMail or 0) > 0 then
                    print(string.format(
                        "|cff00ff88[Profitable]|r You already purchased all required [%s] (%d in mail — check your mailbox!).",
                        row._itemData.name or "Item",
                        row._itemData.purchasedInMail
                    ))
                else
                    print(string.format("|cff00ff88[Profitable]|r You already have all required [%s] (covered by bags / crafted materials).", row._itemData.name or "Item"))
                end
                return
            end
            local rem = math.max(1, row._itemData.remainingToBuy or row._itemData.totalQuantity or 1)
            local effectiveMax = row._itemData.effectiveMaxUnitPrice or row._itemData.maxUnitPrice
            PF.AHVerifier.BuyNextCheapListing(row._itemData.itemId, row._itemData.name, effectiveMax, rem)
        end
    end)

    local function BuildStepRecipe(stepData)
        return stepData.recipe or {
            recipeId = stepData.recipeId,
            name = stepData.recipeName or stepData.outputName,
            profession = stepData.profession,
            professionId = stepData.professionId,
            outputItemId = stepData.outputItemId,
        }
    end

    craftBtn:SetScript("OnClick", function()
        if row._stepData then
            PF.RecipeScanner.OpenRecipe(BuildStepRecipe(row._stepData))
        end
    end)
    craftBtn:SetScript("OnEnter", function(self)
        if not _G.GameTooltip or not row._stepData then return end
        local prof = row._stepData.profession or "Profession"
        _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        _G.GameTooltip:AddLine("Open " .. prof, 0, 1, 0.5)
        _G.GameTooltip:AddLine(string.format(
            "Click to open your %s window directly to [%s].",
            prof,
            row._stepData.recipeName or row._stepData.outputName or "Recipe"
        ), 1, 1, 1, true)
        _G.GameTooltip:Show()
    end)
    craftBtn:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)

    craftNowBtn:SetScript("OnClick", function()
        if row._stepData then
            local batches = math.max(1, row._stepData.craftableBatchesNow or row._stepData.remainingBatches or 1)
            PF.RecipeScanner.CraftRecipe(BuildStepRecipe(row._stepData), batches)
        end
    end)
    craftNowBtn:SetScript("OnEnter", function(self)
        if not _G.GameTooltip or not row._stepData then return end
        local prof = row._stepData.profession or "Profession"
        local batches = math.max(1, row._stepData.craftableBatchesNow or row._stepData.remainingBatches or 1)
        _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        _G.GameTooltip:AddLine(string.format("Craft %dx [%s]", batches, row._stepData.recipeName or row._stepData.outputName or "Recipe"), 0, 1, 0.5)
        _G.GameTooltip:AddLine(string.format(
            "Click to craft %dx directly via %s (zero UI taint). If %s isn't open yet, the first click opens it to this recipe and the second click starts crafting.",
            batches, prof, prof
        ), 1, 1, 1, true)
        _G.GameTooltip:Show()
    end)
    craftNowBtn:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)

    row.itemBtn = itemBtn
    row.itemText = itemText
    row.statusText = statusText
    row.priceText = priceText
    row.searchBtn = searchBtn
    row.buyBtn = buyBtn
    row.craftBtn = craftBtn
    row.craftNowBtn = craftNowBtn
    row._indentX = 0
    row._rowHeight = 60
    return row
end

local function EnsureDetailFrame()
    if detailFrame then return detailFrame end

    detailFrame = CreateFrame("Frame", "PF_OpportunityDetailWindow", _G.UIParent)
    if detailFrame.SetSize then detailFrame:SetSize(480, 520) end
    if detailFrame.SetPoint then detailFrame:SetPoint("CENTER", _G.UIParent, "CENTER", 220, 0) end
    -- Use MEDIUM strata + SetToplevel(true) matching Blizzard UI panels (ProfessionsFrame,
    -- AuctionHouseFrame, etc.) so clicking any window brings whichever one is in focus to the front.
    if detailFrame.SetFrameStrata then detailFrame:SetFrameStrata("MEDIUM") end
    if detailFrame.SetToplevel then detailFrame:SetToplevel(true) end
    if detailFrame.SetMovable then detailFrame:SetMovable(true) end
    if detailFrame.EnableMouse then detailFrame:EnableMouse(true) end
    if detailFrame.RegisterForDrag then detailFrame:RegisterForDrag("LeftButton") end
    detailFrame:SetScript("OnDragStart", function(self)
        if self.StartMoving then self:StartMoving() end
    end)
    detailFrame:SetScript("OnDragStop", function(self)
        if self.StopMovingOrSizing then self:StopMovingOrSizing() end
    end)
    BindMouseWheelForwarding(detailFrame)

    SetBackdropSafe(detailFrame, 0.05, 0.06, 0.08, 0.96)

    -- Header Bar
    local headerText = detailFrame.CreateFontString and detailFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    if headerText then
        if headerText.SetPoint then headerText:SetPoint("TOPLEFT", detailFrame, "TOPLEFT", 14, -12) end
        if headerText.SetText then headerText:SetText("|cff00ff88Profitable|r — Opportunity Breakdown") end
    end

    local closeBtn = CreateFrame("Button", "PF_DetailCloseButton", detailFrame, "UIPanelCloseButton")
    if closeBtn.SetPoint then closeBtn:SetPoint("TOPRIGHT", detailFrame, "TOPRIGHT", -4, -4) end
    closeBtn:SetScript("OnClick", function()
        detailFrame:Hide()
    end)

    local snoozeBtn = CreateFrame("Button", "PF_DetailSnoozeButton", detailFrame, "UIPanelButtonTemplate")
    if snoozeBtn.SetSize then snoozeBtn:SetSize(84, 20) end
    if snoozeBtn.SetPoint then snoozeBtn:SetPoint("TOPRIGHT", detailFrame, "TOPRIGHT", -32, -8) end
    if snoozeBtn.SetText then snoozeBtn:SetText("Snooze 24h") end
    snoozeBtn:SetScript("OnClick", function()
        if not currentOpportunity then return end
        local opp = currentOpportunity
        local isPerm = (_G.IsShiftKeyDown and _G.IsShiftKeyDown()) == true
        detailFrame:Hide()
        if opp.isLevelingPlay or opp.playKind == "LEVELING" then
            if PF.SideWindow and PF.SideWindow.SnoozeLevelingPlay then
                PF.SideWindow.SnoozeLevelingPlay(opp, isPerm)
            elseif PF.SnoozeLevelingPlay then
                PF.SnoozeLevelingPlay(opp, isPerm and 0 or nil, isPerm and "permanent" or "manual")
            end
        elseif PF.SideWindow and PF.SideWindow.SnoozeOpportunity then
            PF.SideWindow.SnoozeOpportunity(opp, isPerm)
        elseif PF.SnoozePlay then
            PF.SnoozePlay(opp, isPerm and 0 or nil, isPerm and "permanent" or "manual")
        end
    end)
    snoozeBtn:SetScript("OnEnter", function(self)
        if not _G.GameTooltip then return end
        _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        _G.GameTooltip:AddLine("Snooze / Hide This Play", 0, 1, 0.5)
        _G.GameTooltip:AddLine("Click: Hide this play for 24 hours so another opportunity rotates into your Top 5.", 1, 1, 1, true)
        _G.GameTooltip:AddLine("Shift-Click: Hide permanently (restore anytime in Options -> Snoozed Plays).", 0.7, 0.85, 1, true)
        _G.GameTooltip:Show()
    end)
    snoozeBtn:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)

    -- Target Item Clickable Title Button
    local titleBtn = CreateFrame("Button", "PF_DetailTargetItemButton", detailFrame)
    if titleBtn.SetSize then titleBtn:SetSize(446, 24) end
    if titleBtn.SetPoint then titleBtn:SetPoint("TOPLEFT", detailFrame, "TOPLEFT", 14, -36) end

    local titleText = titleBtn.CreateFontString and titleBtn:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    if titleText then
        if titleText.SetPoint then titleText:SetPoint("LEFT", titleBtn, "LEFT", 0, 0) end
        if titleText.SetWidth then titleText:SetWidth(452) end
        if titleText.SetJustifyH then titleText:SetJustifyH("LEFT") end
        if titleText.SetWordWrap then pcall(titleText.SetWordWrap, titleText, false) end
    end
    titleBtn:SetScript("OnClick", function()
        if currentOpportunity then
            local id = currentOpportunity.itemId or currentOpportunity.outputItemId
            local name = currentOpportunity.itemName or currentOpportunity.recipeName or currentOpportunity.playTitle
            local link = currentOpportunity.itemLink or currentOpportunity.outputLink
            HandleItemLinkClick(id, name, link)
        end
    end)
    titleBtn:SetScript("OnEnter", function(self)
        if currentOpportunity then
            local id = currentOpportunity.itemId or currentOpportunity.outputItemId
            local link = currentOpportunity.itemLink or currentOpportunity.outputLink
            ShowItemTooltip(self, id, link)
        end
    end)
    titleBtn:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)

    -- Financial Breakdown Summary Box (Pinned at Top)
    local metricsText = detailFrame.CreateFontString and detailFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if metricsText then
        if metricsText.SetPoint then metricsText:SetPoint("TOPLEFT", detailFrame, "TOPLEFT", 14, -64) end
        if metricsText.SetWidth then metricsText:SetWidth(450) end
        if metricsText.SetJustifyH then metricsText:SetJustifyH("LEFT") end
    end

    -- Quantity Adjuster Bar (shown for Leveling & Rep/Currency plays so users can scale crafts/turn-ins live)
    local qtyBar = CreateFrame("Frame", "PF_DetailQtyBar", detailFrame)
    if qtyBar.SetSize then qtyBar:SetSize(450, 26) end
    if qtyBar.SetPoint then qtyBar:SetPoint("TOPLEFT", detailFrame, "TOPLEFT", 14, -102) end
    SetBackdropSafe(qtyBar, 0.08, 0.13, 0.18, 0.94)

    local qtyLabel = qtyBar.CreateFontString and qtyBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    if qtyLabel then
        if qtyLabel.SetPoint then qtyLabel:SetPoint("LEFT", qtyBar, "LEFT", 8, 0) end
        if qtyLabel.SetText then qtyLabel:SetText("Adjust Qty:") end
    end

    local qtyMinusBtn = CreateFrame("Button", "PF_DetailQtyMinusBtn", qtyBar, "UIPanelButtonTemplate")
    if qtyMinusBtn.SetSize then qtyMinusBtn:SetSize(22, 20) end
    if qtyMinusBtn.SetPoint then qtyMinusBtn:SetPoint("LEFT", qtyLabel, "RIGHT", 8, 0) end
    if qtyMinusBtn.SetText then qtyMinusBtn:SetText("-") end

    local qtyInput = CreateFrame("EditBox", "PF_DetailQtyInput", qtyBar, "InputBoxTemplate")
    if qtyInput.SetSize then qtyInput:SetSize(44, 18) end
    if qtyInput.SetPoint then qtyInput:SetPoint("LEFT", qtyMinusBtn, "RIGHT", 8, 0) end
    if qtyInput.SetAutoFocus then qtyInput:SetAutoFocus(false) end

    local qtyPlusBtn = CreateFrame("Button", "PF_DetailQtyPlusBtn", qtyBar, "UIPanelButtonTemplate")
    if qtyPlusBtn.SetSize then qtyPlusBtn:SetSize(22, 20) end
    if qtyPlusBtn.SetPoint then qtyPlusBtn:SetPoint("LEFT", qtyInput, "RIGHT", 6, 0) end
    if qtyPlusBtn.SetText then qtyPlusBtn:SetText("+") end

    local qtyResetBtn = CreateFrame("Button", "PF_DetailQtyResetBtn", qtyBar, "UIPanelButtonTemplate")
    if qtyResetBtn.SetSize then qtyResetBtn:SetSize(52, 20) end
    if qtyResetBtn.SetPoint then qtyResetBtn:SetPoint("LEFT", qtyPlusBtn, "RIGHT", 6, 0) end
    if qtyResetBtn.SetText then qtyResetBtn:SetText("Reset") end

    local qtyHintText = qtyBar.CreateFontString and qtyBar:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if qtyHintText then
        if qtyHintText.SetPoint then qtyHintText:SetPoint("LEFT", qtyResetBtn, "RIGHT", 8, 0) end
        if qtyHintText.SetPoint then qtyHintText:SetPoint("RIGHT", qtyBar, "RIGHT", -8, 0) end
        if qtyHintText.SetJustifyH then qtyHintText:SetJustifyH("RIGHT") end
    end

    qtyMinusBtn:SetScript("OnClick", function()
        if not currentOpportunity then return end
        local step = (_G.IsShiftKeyDown and _G.IsShiftKeyDown()) and 5 or 1
        local cur = (currentOpportunity.isReputationPlay or currentOpportunity.isSupplyPlay)
            and (currentOpportunity.turnInsNeeded or 1)
            or (currentOpportunity.expectedCrafts or 1)
        PF.DetailWindow.SetCustomQuantity(math.max(1, cur - step))
    end)
    qtyPlusBtn:SetScript("OnClick", function()
        if not currentOpportunity then return end
        local step = (_G.IsShiftKeyDown and _G.IsShiftKeyDown()) and 5 or 1
        local cur = (currentOpportunity.isReputationPlay or currentOpportunity.isSupplyPlay)
            and (currentOpportunity.turnInsNeeded or 1)
            or (currentOpportunity.expectedCrafts or 1)
        PF.DetailWindow.SetCustomQuantity(math.min(999, cur + step))
    end)
    qtyInput:SetScript("OnEnterPressed", function(self)
        local raw = self.GetText and self:GetText() or ""
        local n = tonumber((raw:gsub("[^%d]", "")))
        if n and n >= 1 then
            PF.DetailWindow.SetCustomQuantity(math.min(999, math.floor(n)))
        end
        if self.ClearFocus then pcall(self.ClearFocus, self) end
    end)
    qtyResetBtn:SetScript("OnClick", function()
        if not currentOpportunity then return end
        local defQty = (currentOpportunity.isReputationPlay or currentOpportunity.isSupplyPlay)
            and (currentOpportunity.defaultTurnIns or 1)
            or (currentOpportunity.defaultExpectedCrafts or currentOpportunity.expectedCrafts or 1)
        PF.DetailWindow.SetCustomQuantity(defQty)
    end)

    qtyBar.label = qtyLabel
    qtyBar.minusBtn = qtyMinusBtn
    qtyBar.input = qtyInput
    qtyBar.plusBtn = qtyPlusBtn
    qtyBar.resetBtn = qtyResetBtn
    qtyBar.hintText = qtyHintText
    qtyBar:Hide()

    -- Scrollable Body Viewport (holds explanation text + shopping list header + shopping rows)
    local scrollFrame = CreateFrame("ScrollFrame", "PF_DetailScrollFrame", detailFrame)
    if scrollFrame.SetSize then scrollFrame:SetSize(440, SCROLL_VIEWPORT_HEIGHT) end
    if scrollFrame.SetPoint then scrollFrame:SetPoint("TOPLEFT", detailFrame, "TOPLEFT", 14, -106) end
    if scrollFrame.SetClipsChildren then pcall(scrollFrame.SetClipsChildren, scrollFrame, true) end
    scrollFrame._currentScroll = 0
    scrollFrame._maxScroll = 0
    BindMouseWheelForwarding(scrollFrame)

    local scrollChild = CreateFrame("Frame", "PF_DetailScrollChild", scrollFrame)
    if scrollChild.SetSize then scrollChild:SetSize(436, SCROLL_VIEWPORT_HEIGHT) end
    if scrollFrame.SetScrollChild then
        pcall(scrollFrame.SetScrollChild, scrollFrame, scrollChild)
    end
    BindMouseWheelForwarding(scrollChild)

    -- Thin Vertical Scrollbar Slider on Right Edge
    local scrollBar = CreateFrame("Slider", "PF_DetailScrollBar", detailFrame)
    if scrollBar.SetSize then scrollBar:SetSize(10, SCROLL_VIEWPORT_HEIGHT) end
    if scrollBar.SetPoint then scrollBar:SetPoint("TOPLEFT", scrollFrame, "TOPRIGHT", 6, 0) end
    if scrollBar.SetOrientation then pcall(scrollBar.SetOrientation, scrollBar, "VERTICAL") end
    if scrollBar.SetMinMaxValues then scrollBar:SetMinMaxValues(0, 0) end
    if scrollBar.SetValueStep then pcall(scrollBar.SetValueStep, scrollBar, 10) end
    if scrollBar.SetValue then scrollBar:SetValue(0) end
    SetBackdropSafe(scrollBar, 0.14, 0.16, 0.20, 0.90)
    if scrollBar.CreateTexture and scrollBar.SetThumbTexture then
        local thumb = scrollBar:CreateTexture(nil, "OVERLAY")
        if thumb.SetSize then thumb:SetSize(10, 44) end
        if thumb.SetColorTexture then
            thumb:SetColorTexture(0.20, 0.85, 0.55, 0.90)
        elseif thumb.SetTexture then
            thumb:SetTexture(0.20, 0.85, 0.55, 0.90)
        end
        pcall(scrollBar.SetThumbTexture, scrollBar, thumb)
    end
    scrollBar:SetScript("OnValueChanged", function(_, value)
        if detailFrame._updatingScrollBar then return end
        ApplyScrollOffset(value)
    end)
    BindMouseWheelForwarding(scrollBar)

    -- Explanation / Why It's Valuable Box (Top of ScrollChild)
    local descText = scrollChild.CreateFontString and scrollChild:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if descText then
        if descText.SetPoint then descText:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 2, -4) end
        if descText.SetWidth then descText:SetWidth(430) end
        if descText.SetJustifyH then descText:SetJustifyH("LEFT") end
        if descText.SetJustifyV then descText:SetJustifyV("TOP") end
    end

    -- Shopping List Section Header (Dynamically anchored below descText so it can NEVER overlap!)
    local shopHeader = scrollChild.CreateFontString and scrollChild:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    if shopHeader then
        if shopHeader.SetPoint then
            shopHeader:SetPoint("TOPLEFT", descText, "BOTTOMLEFT", 0, -14)
        end
        if shopHeader.SetText then
            shopHeader:SetText("|cffffd100Shopping List & Live Inventory / Mailbox Tracker:|r")
        end
    end

    for i = 1, MAX_SHOPPING_ROWS do
        local anchorTarget = (i == 1) and shopHeader or shoppingRows[i - 1]
        shoppingRows[i] = CreateShoppingRow(scrollChild, i, anchorTarget)
    end

    -- Footer Action Buttons (Pinned at Bottom of Window)
    local recipeBtn = CreateFrame("Button", "PF_DetailOpenRecipeButton", detailFrame, "UIPanelButtonTemplate")
    if recipeBtn.SetSize then recipeBtn:SetSize(145, 24) end
    if recipeBtn.SetPoint then recipeBtn:SetPoint("BOTTOMLEFT", detailFrame, "BOTTOMLEFT", 14, 14) end
    if recipeBtn.SetText then recipeBtn:SetText("Open Recipe") end
    recipeBtn:SetScript("OnClick", function()
        if not currentOpportunity then return end
        local targetRecipe = currentOpportunity.recipe
            or (currentOpportunity.isRoadmap and currentOpportunity.steps and currentOpportunity.steps[1] and currentOpportunity.steps[1].recipe)
        if targetRecipe then
            PF.RecipeScanner.OpenRecipe(targetRecipe)
        end
    end)
    recipeBtn:SetScript("OnEnter", function(self)
        if not _G.GameTooltip or not currentOpportunity then return end
        local targetRecipe = currentOpportunity.recipe
            or (currentOpportunity.isRoadmap and currentOpportunity.steps and currentOpportunity.steps[1] and currentOpportunity.steps[1].recipe)
        if not targetRecipe then return end
        local prof = targetRecipe.profession or currentOpportunity.profession or "Profession"
        _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        _G.GameTooltip:AddLine("Open " .. prof, 0, 1, 0.5)
        _G.GameTooltip:AddLine(string.format("Click to open your %s crafting window to [%s].", prof, targetRecipe.name or currentOpportunity.itemName or "Recipe"), 1, 1, 1, true)
        _G.GameTooltip:Show()
    end)
    recipeBtn:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)

    local craftFinalBtn = CreateFrame("Button", "PF_DetailCraftFinalButton", detailFrame, "UIPanelButtonTemplate")
    if craftFinalBtn.SetSize then craftFinalBtn:SetSize(82, 24) end
    if craftFinalBtn.SetPoint then craftFinalBtn:SetPoint("LEFT", recipeBtn, "RIGHT", 6, 0) end
    if craftFinalBtn.SetText then craftFinalBtn:SetText("Craft 1x") end
    craftFinalBtn:Hide()
    craftFinalBtn:SetScript("OnClick", function()
        if not currentOpportunity then return end
        local targetPlay = (currentOpportunity.isRoadmap and currentOpportunity.steps and currentOpportunity.steps[1]) or currentOpportunity
        if targetPlay and targetPlay.recipe then
            local batches
            if currentOpportunity.isLevelingPlay or currentOpportunity.isRoadmap then
                if currentOpportunity.customCraftsOverride and currentOpportunity.customCraftsOverride > 0 then
                    batches = currentOpportunity.customCraftsOverride
                else
                    local liveSkill = (PF.RecipeScanner.GetProfessionSkill and PF.RecipeScanner.GetProfessionSkill(targetPlay.skillLine or targetPlay.profession))
                        or targetPlay.liveSkill or targetPlay.startSkill or 1
                    local remCrafts = (PF.LevelingEngine and PF.LevelingEngine.CalculateExpectedCrafts and PF.LevelingEngine.CalculateExpectedCrafts(targetPlay.recipe, liveSkill, targetPlay.targetSkill))
                        or targetPlay.expectedCrafts or 1
                    batches = math.max(1, remCrafts)
                end
            else
                batches = math.max(1, currentOpportunity.finalCraftableBatches or currentOpportunity.quantity or 1)
            end
            PF.RecipeScanner.CraftRecipe(targetPlay.recipe, batches)
        end
    end)
    craftFinalBtn:SetScript("OnEnter", function(self)
        if not _G.GameTooltip or not currentOpportunity or not currentOpportunity.recipe then return end
        local prof = currentOpportunity.recipe.profession or "Profession"
        local batches = math.max(1, currentOpportunity.finalCraftableBatches or 1)
        _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        _G.GameTooltip:AddLine(string.format("Craft %dx [%s]", batches, currentOpportunity.recipe.name or currentOpportunity.itemName or "Recipe"), 0, 1, 0.5)
        _G.GameTooltip:AddLine(string.format(
            "Click to craft %dx directly via %s (zero UI taint). If %s isn't open yet, the first click opens it to this recipe and the second click starts crafting.",
            batches, prof, prof
        ), 1, 1, 1, true)
        _G.GameTooltip:Show()
    end)
    craftFinalBtn:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)

    local mailAltBtn = CreateFrame("Button", "PF_DetailMailAltButton", detailFrame, "UIPanelButtonTemplate")
    if mailAltBtn.SetSize then mailAltBtn:SetSize(160, 24) end
    if mailAltBtn.SetPoint then mailAltBtn:SetPoint("BOTTOMLEFT", detailFrame, "BOTTOMLEFT", 14, 14) end
    if mailAltBtn.SetText then mailAltBtn:SetText("Mail Mats to Alt") end
    mailAltBtn:Hide()
    mailAltBtn:SetScript("OnClick", function()
        if currentOpportunity then
            PF.DetailWindow.MailMatsToAlt(currentOpportunity)
        end
    end)
    mailAltBtn:SetScript("OnEnter", function(self)
        if not _G.GameTooltip or not currentOpportunity then return end
        local crafter = currentOpportunity.crafterName or "Alt"
        _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        _G.GameTooltip:AddLine("Mail Materials to " .. crafter, 0.4, 0.8, 1)
        _G.GameTooltip:AddLine(string.format(
            "Click at a Mailbox to address a mail to %s and attach shopping-list materials from your bags (up to 12 stacks).",
            crafter
        ), 1, 1, 1, true)
        _G.GameTooltip:Show()
    end)
    mailAltBtn:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)

    local searchTargetBtn = CreateFrame("Button", "PF_DetailSearchTargetButton", detailFrame, "UIPanelButtonTemplate")
    if searchTargetBtn.SetSize then searchTargetBtn:SetSize(140, 24) end
    if searchTargetBtn.SetPoint then searchTargetBtn:SetPoint("BOTTOM", detailFrame, "BOTTOM", 10, 14) end
    if searchTargetBtn.SetText then searchTargetBtn:SetText("Search Target AH") end
    searchTargetBtn:SetScript("OnClick", function()
        if currentOpportunity then
            PF.AHVerifier.SearchItemOnAH(currentOpportunity.itemId, currentOpportunity.itemName, currentOpportunity.itemLink)
        end
    end)

    local refreshBtn = CreateFrame("Button", "PF_DetailRefreshButton", detailFrame, "UIPanelButtonTemplate")
    if refreshBtn.SetSize then refreshBtn:SetSize(120, 24) end
    if refreshBtn.SetPoint then refreshBtn:SetPoint("BOTTOMRIGHT", detailFrame, "BOTTOMRIGHT", -14, 14) end
    if refreshBtn.SetText then refreshBtn:SetText("Refresh Bags") end
    refreshBtn:SetScript("OnClick", function()
        if _G.IsShiftKeyDown and _G.IsShiftKeyDown() and PF.AHVerifier and PF.AHVerifier.ClearPurchasedTracker then
            PF.AHVerifier.ClearPurchasedTracker()
            print("|cff00ff88[Profitable]|r Cleared 'Bought (In Mail)' purchase tracker.")
        end
        PF.DetailWindow.RefreshIfShown()
    end)
    refreshBtn:SetScript("OnEnter", function(self)
        if not _G.GameTooltip then return end
        _G.GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        _G.GameTooltip:AddLine("Refresh Inventory & Mail Tracker", 0, 1, 0.5)
        _G.GameTooltip:AddLine("Click: Refresh live bag/bank/mail counts.", 1, 1, 1, true)
        _G.GameTooltip:AddLine("Shift-Click: Reset 'Bought (In Mail)' purchase tracker.", 0.7, 0.85, 1, true)
        _G.GameTooltip:Show()
    end)
    refreshBtn:SetScript("OnLeave", function()
        if _G.GameTooltip then _G.GameTooltip:Hide() end
    end)

    if detailFrame.RegisterEvent then
        pcall(detailFrame.RegisterEvent, detailFrame, "BAG_UPDATE")
        pcall(detailFrame.RegisterEvent, detailFrame, "BAG_UPDATE_DELAYED")
        pcall(detailFrame.RegisterEvent, detailFrame, "MAIL_INBOX_UPDATE")
        pcall(detailFrame.RegisterEvent, detailFrame, "MAIL_SHOW")
        pcall(detailFrame.RegisterEvent, detailFrame, "MAIL_CLOSED")
        pcall(detailFrame.RegisterEvent, detailFrame, "PLAYER_MONEY")
        detailFrame:SetScript("OnEvent", function()
            PF.DetailWindow.RefreshIfShown()
        end)
    end

    detailFrame.titleText = titleText
    detailFrame.metricsText = metricsText
    detailFrame.qtyBar = qtyBar
    detailFrame.qtyMinusBtn = qtyMinusBtn
    detailFrame.qtyInput = qtyInput
    detailFrame.qtyPlusBtn = qtyPlusBtn
    detailFrame.qtyResetBtn = qtyResetBtn
    detailFrame.scrollFrame = scrollFrame
    detailFrame.scrollChild = scrollChild
    detailFrame.scrollBar = scrollBar
    detailFrame.descText = descText
    detailFrame.shopHeader = shopHeader
    detailFrame.recipeBtn = recipeBtn
    detailFrame.craftFinalBtn = craftFinalBtn
    detailFrame.mailAltBtn = mailAltBtn
    detailFrame.searchTargetBtn = searchTargetBtn
    detailFrame.refreshBtn = refreshBtn
    detailFrame.snoozeBtn = snoozeBtn
    detailFrame.shoppingRows = shoppingRows

    detailFrame:Hide()
    PF.DetailWindow.frame = detailFrame
    return detailFrame
end

local function OpportunityReferencesItem(opp, itemId)
    if type(opp) ~= "table" or not itemId or itemId <= 0 then
        return false
    end
    if opp.itemId == itemId or opp.targetMatId == itemId then
        return true
    end
    if type(opp.shoppingList) == "table" then
        for _, shop in ipairs(opp.shoppingList) do
            if shop and shop.itemId == itemId then
                return true
            end
        end
    end
    if opp.deBreakdown and type(opp.deBreakdown.drops) == "table" then
        for _, d in ipairs(opp.deBreakdown.drops) do
            if d and (d.sellItemId == itemId or d.itemId == itemId) then
                return true
            end
        end
    end
    return false
end

function PF.DetailWindow.RevalidateActiveOpportunity(updatedItemId)
    if not detailFrame or (detailFrame.IsShown and not detailFrame:IsShown()) then
        return false
    end
    local opp = currentOpportunity or (Profitable_DB and Profitable_DB.activePlay)
    if not opp or not OpportunityReferencesItem(opp, updatedItemId) then
        return false
    end

    -- If the updated item is a shopping input that the player has ALREADY fully acquired
    -- (in bags or confirmed purchased in mail) and is NOT an AH exit item, do not shrink the
    -- play or falsely flag it [No Longer Profitable] just because the player bought out the cheap listings!
    if PF.OpportunityEngine and PF.OpportunityEngine.ComputeLiveInventoryState then
        PF.OpportunityEngine.ComputeLiveInventoryState(opp)
    end
    local isExitItem = (opp.actionType == "CRAFT_AH" and opp.itemId == updatedItemId)
        or ((opp.actionType == "BUY_DE" or opp.actionType == "CRAFT_DE") and opp.targetMatId == updatedItemId)

    -- Once the player has started purchasing inputs for this play, lock opp.quantity (never shrink
    -- e.g. 3x -> 2x mid-shopping because earlier purchases lowered GetPlayerGold() or depleted AH tiers)
    -- and dynamically adjust remaining unbought items' max unit prices in O(K) time!
    if not isExitItem and opp._hasActivePurchases then
        PF.DetailWindow.RefreshIfShown()
        return true
    end

    if not isExitItem and type(opp.shoppingList) == "table" then
        local matchedInput = false
        local allMatchingCovered = true
        for _, shop in ipairs(opp.shoppingList) do
            if shop and shop.itemId == updatedItemId then
                matchedInput = true
                if (shop.remainingToBuy or 0) > 0 then
                    allMatchingCovered = false
                    break
                end
            end
        end
        if matchedInput and allMatchingCovered then
            PF.DetailWindow.RefreshIfShown()
            return true
        end
    end

    -- Fast O(1) single-opportunity re-evaluation instead of re-scanning all 7,000+ AH items
    -- on every COMMODITY_SEARCH_RESULTS_UPDATED / ITEM_SEARCH_RESULTS_UPDATED click or purchase.
    if PF.OpportunityEngine and PF.OpportunityEngine.ReevaluateSingleOpportunity then
        local matched = PF.OpportunityEngine.ReevaluateSingleOpportunity(opp)
        if matched then
            matched.verified = opp.verified
            matched._liveUnprofitable = false
            currentOpportunity = matched
            if Profitable_DB then
                Profitable_DB.activePlay = matched
            end
        else
            opp._liveUnprofitable = true
            opp.verified = false
            if type(opp.shoppingList) == "table" then
                for _, shop in ipairs(opp.shoppingList) do
                    if shop and shop.source == "AH" then
                        local ob = Profitable_DB and Profitable_DB.orderBookCache and Profitable_DB.orderBookCache[shop.itemId]
                        if ob and (time() - (ob.timestamp or 0)) <= 600 then
                            if ob.unavailable or type(ob.listings) ~= "table" or #ob.listings == 0 then
                                shop._liveUnavailable = true
                                shop._liveMinUnitPrice = nil
                            else
                                shop._liveUnavailable = false
                                shop._liveMinUnitPrice = ob.listings[1] and ob.listings[1].unitPrice or nil
                            end
                        end
                    end
                end
            end
        end
    end

    PF.DetailWindow.RefreshIfShown()
    return true
end

local function GetBagSlotItem(bag, slot)
    if _G.C_Container and _G.C_Container.GetContainerItemInfo then
        local ok, info = pcall(_G.C_Container.GetContainerItemInfo, bag, slot)
        if ok and type(info) == "table" then
            local itemId = tonumber(info.itemID)
            if not itemId and type(info.hyperlink) == "string" then
                itemId = tonumber(info.hyperlink:match("item:(%d+)"))
            end
            return itemId, tonumber(info.stackCount) or 1, info.isLocked == true
        end
    elseif _G.GetContainerItemInfo then
        local ok, _, itemCount, locked, _, _, _, itemLink, _, _, itemID = pcall(_G.GetContainerItemInfo, bag, slot)
        if ok then
            local id = tonumber(itemID) or (type(itemLink) == "string" and tonumber(itemLink:match("item:(%d+)")))
            return id, tonumber(itemCount) or 1, locked == true
        end
    end
    return nil, 0, false
end

function PF.DetailWindow.MailMatsToAlt(opp)
    if type(opp) ~= "table" or not opp.isAltRecipe or type(opp.crafterName) ~= "string" or opp.crafterName == "" then
        return false, "NOT_ALT_RECIPE"
    end

    local mailShown = _G.MailFrame and _G.MailFrame.IsShown and _G.MailFrame:IsShown()
    local sendShown = _G.SendMailFrame and _G.SendMailFrame.IsShown and _G.SendMailFrame:IsShown()
    if not (mailShown or sendShown) then
        print("|cffffcc00[Profitable]|r Open a Mailbox first to mail materials to " .. opp.crafterName .. ".")
        return false, "NO_MAILBOX"
    end

    if not sendShown then
        print("|cffffcc00[Profitable]|r Switch to the 'Send Mail' tab in your Mailbox, then click 'Mail to " .. opp.crafterName .. "' again.")
        return false, "SWITCH_TO_SEND_MAIL"
    end

    if _G.SendMailNameEditBox and _G.SendMailNameEditBox.SetText then
        pcall(_G.SendMailNameEditBox.SetText, _G.SendMailNameEditBox, opp.crafterName)
    end
    if _G.SendMailSubjectEditBox and _G.SendMailSubjectEditBox.SetText then
        local curSubj = (_G.SendMailSubjectEditBox.GetText and _G.SendMailSubjectEditBox:GetText()) or ""
        if curSubj == "" then
            pcall(_G.SendMailSubjectEditBox.SetText, _G.SendMailSubjectEditBox, "Profitable: " .. (opp.itemName or "Mats"))
        end
    end

    local neededByItemId = {}
    if type(opp.shoppingList) == "table" then
        for _, item in ipairs(opp.shoppingList) do
            if type(item) == "table" and item.itemId then
                local qty = math.max(0, math.floor(tonumber(item.effectiveQuantity or item.totalQuantity) or 0))
                if qty > 0 then
                    neededByItemId[item.itemId] = (neededByItemId[item.itemId] or 0) + qty
                end
            end
        end
    end

    local maxSlots = _G.ATTACHMENTS_MAX_SEND or 12
    local attachedSlots = 0
    if _G.GetSendMailItem then
        for slot = 1, maxSlots do
            local okS, r1, r2, r3, r4 = pcall(_G.GetSendMailItem, slot)
            if okS and r1 ~= nil then
                attachedSlots = attachedSlots + 1
                local attachedItemId = (type(r2) == "number") and r2 or nil
                local attachedCount = (type(r2) == "number") and tonumber(r4) or tonumber(r3) or 1
                if attachedItemId and neededByItemId[attachedItemId] then
                    neededByItemId[attachedItemId] = math.max(0, neededByItemId[attachedItemId] - attachedCount)
                end
            end
        end
    end

    local openSlots = math.max(0, maxSlots - attachedSlots)
    local numSlotsFn = (_G.C_Container and _G.C_Container.GetContainerNumSlots) or _G.GetContainerNumSlots
    local useBagItemFn = (_G.C_Container and _G.C_Container.UseContainerItem) or _G.UseContainerItem
    local attachedCount = 0

    if openSlots > 0 and numSlotsFn and useBagItemFn then
        for bag = 0, 4 do
            if openSlots <= 0 then break end
            local okN, numSlots = pcall(numSlotsFn, bag)
            if okN and type(numSlots) == "number" and numSlots > 0 then
                for slot = 1, numSlots do
                    if openSlots <= 0 then break end
                    local itemId, stackCount, locked = GetBagSlotItem(bag, slot)
                    if itemId and neededByItemId[itemId] and neededByItemId[itemId] > 0 and not locked then
                        local okUse = pcall(useBagItemFn, bag, slot)
                        if okUse then
                            attachedCount = attachedCount + 1
                            openSlots = openSlots - 1
                            neededByItemId[itemId] = math.max(0, neededByItemId[itemId] - stackCount)
                        end
                    end
                end
            end
        end
    end

    if attachedCount > 0 then
        print(string.format(
            "|cff00ff88[Profitable]|r Addressed mail to %s and attached %d stack(s) of materials.",
            opp.crafterName, attachedCount
        ))
    else
        print(string.format(
            "|cffffcc00[Profitable]|r Addressed mail to %s. No matching materials found in your bags yet (loot your AH inbox first if you just bought them).",
            opp.crafterName
        ))
    end
    return true, attachedCount
end

function PF.DetailWindow.ShowOpportunity(opp)
    if not opp then return end
    if not opp.isLevelingPlay and not opp.isReputationPlay and not opp.isSupplyPlay and not opp.isRoadmap then
        if opp.recipe and PF.RecipeScanner and PF.RecipeScanner.NormalizeRecipeProfession then
            if PF.RecipeScanner.NormalizeRecipeProfession(opp.recipe) and PF.OpportunityEngine and PF.OpportunityEngine.BuildDetailedExplanation then
                opp.explanation = PF.OpportunityEngine.BuildDetailedExplanation(opp)
            end
        end
    end
    currentOpportunity = opp
    if Profitable_DB then
        Profitable_DB.activePlay = opp
    end

    local frame = EnsureDetailFrame()
    frame:Show()
    if frame.Raise then frame:Raise() end
    ApplyScrollOffset(0)

    if not opp.isRoadmap and PF.AHVerifier and PF.AHVerifier.OpenNextNeededItemInDefaultAH then
        PF.AHVerifier.OpenNextNeededItemInDefaultAH(opp)
    end

    PF.DetailWindow.RefreshIfShown()
end

function PF.DetailWindow.ShowPlay(play)
    return PF.DetailWindow.ShowOpportunity(play)
end

function PF.DetailWindow.ShowRoadmap(roadmap)
    return PF.DetailWindow.ShowOpportunity(roadmap)
end

function PF.DetailWindow.SetCustomQuantity(newQty)
    local opp = currentOpportunity or (Profitable_DB and Profitable_DB.activePlay)
    if type(opp) ~= "table" then return nil end
    local qty = math.max(1, math.min(999, math.floor(tonumber(newQty) or 1)))
    if (opp.isReputationPlay or opp.isSupplyPlay) and PF.ReputationEngine and PF.ReputationEngine.RescalePlayQuantity then
        PF.ReputationEngine.RescalePlayQuantity(opp, qty)
    elseif opp.isLevelingPlay and not opp.isRoadmap and PF.LevelingEngine and PF.LevelingEngine.RescalePlayQuantity then
        PF.LevelingEngine.RescalePlayQuantity(opp, qty)
    else
        return opp
    end
    PF.DetailWindow.RefreshIfShown()
    return opp
end

function PF.DetailWindow.ClearStaleLevelingPlay(newGoal)
    if not currentOpportunity then return end
    if not (currentOpportunity.isLevelingPlay or currentOpportunity.isRoadmap or currentOpportunity.playKind == "LEVELING") then
        return
    end
    local trackedGoal = currentOpportunity.goalTargetSkill or currentOpportunity.requestedTargetSkill or currentOpportunity.reachedSkill or currentOpportunity.targetSkill
    if not newGoal or trackedGoal ~= newGoal then
        currentOpportunity = nil
        if detailFrame and detailFrame.Hide then
            detailFrame:Hide()
        end
    end
end

function PF.DetailWindow.OnSkillUp(profName, newSkill, skillLine, goalReached)
    if not currentOpportunity then return end
    if not (currentOpportunity.isLevelingPlay or currentOpportunity.isRoadmap) then return end
    if currentOpportunity.skillLine == skillLine or currentOpportunity.profession == profName then
        currentOpportunity.liveSkill = newSkill
        if goalReached then
            currentOpportunity.goalReached = true
        end
        PF.DetailWindow.RefreshIfShown()
    end
end

local function RenderLevelingOrRepHeaderAndExplanation(opp)
    local fmtColor = PF.Formatter.FormatMoneyColored or PF.Formatter.FormatMoney
    local fmtNet = PF.Formatter.FormatNetCost or PF.Formatter.FormatMoney

    if opp.isReputationPlay or opp.isSupplyPlay then
        if PF.LevelingEngine and PF.LevelingEngine.ComputeLiveInventoryState then
            PF.LevelingEngine.ComputeLiveInventoryState(opp)
        end
        if detailFrame.snoozeBtn then detailFrame.snoozeBtn:Hide() end

        local factionName = (opp.faction and opp.faction.name) or opp.providerName or "Reputation Faction"
        local npcStr = (opp.faction and opp.faction.npc) and string.format("%s (%s)", opp.faction.npc, opp.faction.location or "") or factionName

        if opp.isGoalPlan then
            if detailFrame.titleText then
                detailFrame.titleText:SetText(string.format("|cff00ccff%s|r", opp.playTitle or "Reputation Goal Plan"))
            end
            if detailFrame.metricsText then
                detailFrame.metricsText:SetText(string.format(
                    "|cffffd100Turn-Ins:|r %dx   |cffffd100Total Reward:|r +%d %s\n|cffffd100Est. Total Cost:|r %s   |cffffd100Turn-In:|r %s",
                    opp.turnInsNeeded or 1,
                    opp.totalReward or 0,
                    (opp.rewardKind == "CURRENCY") and (opp.currencyName or "Currency") or "Rep",
                    fmtColor(opp.totalCost, true),
                    (opp.faction and opp.faction.npc) or factionName
                ))
            end
            if detailFrame.descText then
                if opp.isMultiStepPlan and type(opp.steps) == "table" and #opp.steps > 0 then
                    local lines = {
                        string.format("One-time-aware Goal Plan for |cff00ccff%s|r (turn in to |cffffd100%s|r):", factionName, npcStr),
                    }
                    for idx, step in ipairs(opp.steps) do
                        if step.kind == "CRATE_RECEIPT" then
                            table.insert(lines, string.format(
                                "  %d. %dx %s -> %dx Receipt (+%d Rep, %s)",
                                idx,
                                step.turnIns or 1,
                                step.title or "Waylaid Crate",
                                step.receiptsNeeded or 1,
                                math.floor((step.repGained or 0) + 0.5),
                                fmtColor(step.cost, true)
                            ))
                        else
                            table.insert(lines, string.format(
                                "  %d. 1x %s (+%d Rep, %s) |cffaaaaaa[One-Time]|r",
                                idx,
                                step.title or "Craftsman's Writ",
                                math.floor((step.repGained or 0) + 0.5),
                                fmtColor(step.cost, true)
                            ))
                        end
                    end
                    if (opp.shortfallRep or 0) > 0 then
                        table.insert(lines, string.format("|cffffcc00Shortfall:|r %d Rep remaining (need more uncompleted writs or priced crates).", math.floor(opp.shortfallRep + 0.5)))
                    end
                    detailFrame.descText:SetText(table.concat(lines, "\n"))
                else
                    detailFrame.descText:SetText(string.format(
                        "Goal Plan for |cff00ccff%s|r.\nComplete |cff00ff88%dx|r of %s to earn +%d %s.\nTurn in to: |cffffd100%s|r",
                        factionName,
                        opp.turnInsNeeded or 1,
                        opp.outputLink or opp.recipeName or "Turn-In",
                        opp.totalReward or 0,
                        (opp.rewardKind == "CURRENCY") and (opp.currencyName or "Currency") or "Reputation",
                        npcStr
                    ))
                end
            end
        elseif opp.supplyKind == "CRATE" then
            local turnIns = opp.turnInsNeeded or 1
            local qtyPrefix = (turnIns > 1) and string.format("%dx ", turnIns) or ""
            if detailFrame.titleText then
                local readyTag = (PF.ReputationEngine and PF.ReputationEngine.IsPlayReadyInBags and PF.ReputationEngine.IsPlayReadyInBags(opp))
                    and " |cff00ff00[Ready]|r"
                    or ""
                detailFrame.titleText:SetText(string.format(
                    "%s%s  |cff00ff88+%d %s|r%s  |cffaaaaaa(%s)|r",
                    qtyPrefix,
                    opp.outputLink or opp.crateName or "Waylaid Crate",
                    opp.favorReward or 0,
                    opp.currencyName or "Favor",
                    readyTag,
                    opp.tier or "Crate"
                ))
            end
            if detailFrame.metricsText then
                local fillQty = (opp.bestFill and (opp.bestFill.scaledQuantity or ((opp.bestFill.quantity or 1) * turnIns))) or turnIns
                local fillLabel = opp.bestFill and string.format("%dx %s", fillQty, opp.bestFill.name or "Fill") or "Fill"
                detailFrame.metricsText:SetText(string.format(
                    "|cffffd100Crate:|r %s   |cffffd100%s:|r %s   |cffffd100Total:|r %s\n|cff00ff88Efficiency:|r %s/Favor (%.1f Favor/g)   |cffaaaaaaTurn-in: %s|r",
                    fmtColor(opp.crateCost, true),
                    fillLabel,
                    fmtColor(opp.fillCost, true),
                    fmtColor(opp.totalCost, true),
                    fmtColor(opp.costPerFavorRounded or opp.costPerFavor, true),
                    opp.favorPerGold or 0,
                    (opp.faction and opp.faction.npc) or factionName
                ))
            end
            if detailFrame.descText then
                local lines = {
                    string.format("Turn in to |cffffd100%s|r for |cff00ff88+%d %s|r (plus %s silver payout).", npcStr, opp.favorReward or 0, opp.currencyName or "Merchant's Favor", fmtColor((opp.silverPayout or 0) * turnIns, true)),
                }
                if type(opp.allFillOptions) == "table" and #opp.allFillOptions > 1 then
                    local alts = {}
                    for idx = 2, math.min(4, #opp.allFillOptions) do
                        local alt = opp.allFillOptions[idx]
                        table.insert(alts, string.format("%dx %s (%s)", alt.quantity or 1, alt.name or "?", fmtColor(alt.totalCost, true)))
                    end
                    table.insert(lines, "|cffaaaaaaOther priced fills (per crate):|r " .. table.concat(alts, ", "))
                end
                detailFrame.descText:SetText(table.concat(lines, "\n"))
            end
        elseif opp.supplyKind == "WRIT" then
            local turnIns = opp.turnInsNeeded or 1
            local qtyPrefix = (turnIns > 1) and string.format("%dx ", turnIns) or ""
            local methodLabel = (opp.acquireMethod == "CRAFT") and "Craft" or "Buy"
            local skillNote = opp.givesSkillUp and " |cff00ff00[+Skill]|r" or ""
            if detailFrame.titleText then
                local readyTag = (PF.ReputationEngine and PF.ReputationEngine.IsPlayReadyInBags and PF.ReputationEngine.IsPlayReadyInBags(opp))
                    and " |cff00ff00[Ready]|r"
                    or ""
                detailFrame.titleText:SetText(string.format(
                    "%s%s  |cff00ccff+%d Rep|r%s%s  |cffaaaaaa(%s)|r",
                    qtyPrefix,
                    opp.outputLink or opp.writName or "Craftsman's Writ",
                    opp.repReward or 0,
                    skillNote,
                    readyTag,
                    opp.tier or "Writ"
                ))
            end
            if detailFrame.metricsText then
                detailFrame.metricsText:SetText(string.format(
                    "|cffffd100Writ:|r %s   |cffffd100%s Item:|r %s   |cffffd100Total:|r %s\n|cff00ccffEfficiency:|r %s/Rep (%.1f Rep/g)   |cffaaaaaaTurn-in: %s|r",
                    fmtColor(opp.writCost, true),
                    methodLabel,
                    fmtColor(opp.itemCost, true),
                    fmtColor(opp.totalCost, true),
                    fmtColor(opp.costPerRepRounded or opp.costPerRep, true),
                    opp.repPerGold or 0,
                    (opp.faction and opp.faction.npc) or factionName
                ))
            end
            if detailFrame.descText then
                local goldNote = (opp.goldPayout and opp.goldPayout > 0)
                    and string.format(" (plus %s payout)", fmtColor(opp.goldPayout, true))
                    or ""
                local lines = {
                    string.format("One-time turn-in: Deliver %dx |cffffd100%s|r with this writ to |cffffd100%s|r for |cff00ccff+%d %s Rep|r%s.", opp.quantity or 1, opp.targetItemName or "Item", npcStr, opp.repReward or 0, factionName, goldNote),
                }
                if opp.acquireMethod == "CRAFT" and opp.ahItemCost and opp.craftItemCost then
                    table.insert(lines, string.format("|cff00ff88Craft Savings:|r Crafting costs %s vs %s on AH (saves %s)%s.",
                        fmtColor(opp.craftItemCost, true), fmtColor(opp.ahItemCost, true), fmtColor(opp.ahItemCost - opp.craftItemCost, true),
                        opp.givesSkillUp and " + grants profession skill-up!" or ""
                    ))
                end
                detailFrame.descText:SetText(table.concat(lines, "\n"))
            end
        else
            -- Generic registered provider turn-in
            if detailFrame.titleText then
                detailFrame.titleText:SetText(string.format(
                    "%s  |cff00ccff+%d %s|r",
                    opp.outputLink or opp.playTitle or "Turn-In",
                    opp.rewardAmount or 0,
                    (opp.rewardKind == "CURRENCY") and (opp.currencyName or "Currency") or "Rep"
                ))
            end
            if detailFrame.metricsText then
                detailFrame.metricsText:SetText(string.format(
                    "|cffffd100Total Cost:|r %s   |cffffd100Efficiency:|r %s/unit (%.1f/g)\n|cffffd100Provider:|r %s   |cffaaaaaaTurn-in: %s|r",
                    fmtColor(opp.totalCost, true),
                    fmtColor(opp.costPerUnitRounded or opp.costPerUnit, true),
                    opp.rewardPerGold or 0,
                    factionName,
                    npcStr
                ))
            end
            if detailFrame.descText then
                detailFrame.descText:SetText(string.format("Turn in to |cffffd100%s|r (%s).", npcStr, opp.subtitle or "Standard Turn-In"))
            end
        end
        return true
    end

    if opp.isLevelingPlay or opp.isRoadmap then
        if PF.LevelingEngine and PF.LevelingEngine.ComputeLiveInventoryState then
            PF.LevelingEngine.ComputeLiveInventoryState(opp)
        end
        if detailFrame.snoozeBtn then
            if opp.isRoadmap then detailFrame.snoozeBtn:Hide() else detailFrame.snoozeBtn:Show() end
        end

        local apiSkill = PF.RecipeScanner and PF.RecipeScanner.GetProfessionSkill and PF.RecipeScanner.GetProfessionSkill(opp.skillLine or opp.profession)
        local liveSkill = math.max(tonumber(apiSkill) or 0, tonumber(opp.liveSkill) or tonumber(opp.startSkill) or 1)
        opp.liveSkill = liveSkill

        if opp.isRoadmap then
            if detailFrame.titleText then
                detailFrame.titleText:SetText(string.format(
                    "|cff00ccff%s Roadmap:|r Skill %d -> %d (%d steps)",
                    opp.profession or "Profession",
                    opp.startSkill or 1,
                    opp.reachedSkill or 1,
                    #(opp.steps or {})
                ))
            end
            if detailFrame.metricsText then
                detailFrame.metricsText:SetText(string.format(
                    "|cffffd100Gross Mats:|r %s   |cffffd100Recovery:|r %s\n|cffffd100Net Cost:|r %s   |cffffd100Avg:|r %s/pt   |cffaaaaaaLive Skill: %d/%d|r",
                    fmtColor(opp.totalGrossCost, true),
                    fmtColor(opp.totalRecovery, true),
                    fmtNet(opp.totalNetCost, true),
                    fmtNet(math.floor((opp.avgCPSP or 0) + 0.5), true),
                    liveSkill,
                    opp.reachedSkill or 1
                ))
            end
            if detailFrame.descText then
                local lines = {}
                for _, step in ipairs(opp.steps or {}) do
                    local badge = PF.Formatter.FormatDifficultyBadge(step.startDifficulty, step.endDifficulty)
                    local tr = step.needsTrainer and " |cffffcc00[Trainer]|r" or ""
                    table.insert(lines, string.format(
                        "|cff00ccffStep %d:|r %s%s %s — Craft %dx (%d->%d) | Net: %s",
                        step.stepNumber or 1,
                        step.outputLink or step.recipeName or "Recipe",
                        tr,
                        badge,
                        step.expectedCrafts or 0,
                        step.startSkill or 0,
                        step.targetSkill or 0,
                        fmtNet(step.netCost, true)
                    ))
                end
                if opp.budgetExhausted then
                    table.insert(lines, "|cffffaa00Budget Cap Reached:|r Stopped roadmap early to stay within your gold budget.")
                end
                detailFrame.descText:SetText(table.concat(lines, "\n"))
            end
        else
            local badge = PF.Formatter.FormatDifficultyBadge(opp.startDifficulty, opp.endDifficulty)
            local verTag = opp.verified and "|cff00ff00[Verified]|r" or "|cffffcc00[Cached]|r"
            if detailFrame.titleText then
                detailFrame.titleText:SetText(string.format(
                    "%s  %dx (%d->%d) %s %s",
                    opp.outputLink or opp.recipeName or "Recipe",
                    opp.expectedCrafts or 0,
                    opp.startSkill or 1,
                    opp.targetSkill or 1,
                    badge,
                    verTag
                ))
            end
            if detailFrame.metricsText then
                detailFrame.metricsText:SetText(string.format(
                    "|cffffd100Gross:|r %s   |cffffd100Recovery (%s):|r %s   |cffffd100Net:|r %s\n|cffffd100Cost/Pt:|r %s/pt   |cff00ccffLive Skill:|r %d / %d",
                    fmtColor(opp.grossMatCost, true),
                    opp.recoveryMode or "VENDOR",
                    fmtColor(opp.totalRecovery, true),
                    fmtNet(opp.netCost, true),
                    fmtNet(opp.cpspRounded or opp.cpsp, true),
                    liveSkill,
                    opp.targetSkill or liveSkill
                ))
            end
            if detailFrame.descText then
                local lines = {}
                local targetSkill = opp.targetSkill or liveSkill
                local goalReached = (liveSkill >= targetSkill and targetSkill > (opp.startSkill or 1)) or (opp.goalReached == true)
                if goalReached then
                    table.insert(lines, string.format("|cff00ff88Goal Reached (Skill %d)!|r Stop crafting to save remaining materials.", liveSkill))
                end
                if opp.circuitBreakerNotice then
                    table.insert(lines, "|cffff6644AH Spike Alert:|r " .. opp.circuitBreakerNotice)
                end
                if opp.handoff then
                    table.insert(lines, string.format(
                        "|cffffcc00Stop at Skill %d!|r Visit %s for |cff00ccff[%s]|r (cheaper than continuing).",
                        opp.handoff.atSkill,
                        opp.handoff.source or "Trainer",
                        opp.handoff.nextRecipeName or "Next Recipe"
                    ))
                end
                if opp.budgetCapped then
                    table.insert(lines, "|cffffaa00Budget Cap Active:|r Capped craft count to stay strictly within your gold budget.")
                end
                if #lines == 0 then
                    table.insert(lines, string.format(
                        "Level |cff00ccff%s|r from %d to %d (+%d pts) in ~%d crafts (%s).",
                        opp.profession or "Profession",
                        opp.startSkill or 1,
                        opp.targetSkill or 1,
                        opp.pointsGained or 0,
                        opp.expectedCrafts or 0,
                        (opp.netCost and opp.netCost <= 0) and "|cff00ff00Profitable / Break-Even!|r" or "Lowest net cost per point"
                    ))
                end
                detailFrame.descText:SetText(table.concat(lines, "\n"))
            end
        end
        return true
    end

    return false
end

function PF.DetailWindow.RefreshIfShown()
    if not detailFrame or (detailFrame.IsShown and not detailFrame:IsShown()) then
        return
    end
    local opp = currentOpportunity or (Profitable_DB and Profitable_DB.activePlay)
    if not opp then return end

    -- Show/hide the interactive Craft/Turn-In Quantity Adjuster bar
    -- Hidden for one-time Craftsman's Writs and multi-step Rep Goal Plans (kept for repeatable Crates, Currency Goals & Leveling).
    local isOneTimeOrMultiStep = (opp.isOneTime == true or opp.supplyKind == "WRIT" or opp.isMultiStepPlan == true)
    local showQtyBar = (not isOneTimeOrMultiStep and ((opp.isLevelingPlay and not opp.isRoadmap) or opp.isReputationPlay or opp.isSupplyPlay)) == true
    if detailFrame.qtyBar then
        if showQtyBar then
            detailFrame.qtyBar:Show()
            local isRep = (opp.isReputationPlay or opp.isSupplyPlay) == true
            local curQty = isRep and (opp.turnInsNeeded or 1) or (opp.expectedCrafts or 1)
            local defQty = isRep and (opp.defaultTurnIns or 1) or (opp.defaultExpectedCrafts or opp.expectedCrafts or 1)
            if detailFrame.qtyBar.label then
                detailFrame.qtyBar.label:SetText(isRep and "Turn-Ins:" or "Crafts:")
            end
            if detailFrame.qtyInput and not (detailFrame.qtyInput.HasFocus and detailFrame.qtyInput:HasFocus()) then
                detailFrame.qtyInput:SetText(tostring(curQty))
            end
            if detailFrame.qtyBar.hintText then
                if isRep then
                    local rewardLbl = (opp.rewardKind == "CURRENCY" or opp.supplyKind == "CRATE")
                        and (opp.currencyName or "Favor")
                        or "Rep"
                    local totalR = opp.totalReward or opp.rewardAmount or opp.favorReward or opp.repReward or 0
                    detailFrame.qtyBar.hintText:SetText(string.format("|cff00ff88+%d %s|r |cffaaaaaa(Shift +/-5)|r", totalR, rewardLbl))
                else
                    detailFrame.qtyBar.hintText:SetText(string.format("|cffaaaaaaRec: %dx (Shift +/-5)|r", defQty))
                end
            end
            if detailFrame.scrollFrame and detailFrame.scrollFrame.ClearAllPoints and detailFrame.scrollFrame.SetPoint then
                detailFrame.scrollFrame:ClearAllPoints()
                detailFrame.scrollFrame:SetPoint("TOPLEFT", detailFrame, "TOPLEFT", 14, -134)
                if detailFrame.scrollFrame.SetSize then detailFrame.scrollFrame:SetSize(440, SCROLL_VIEWPORT_HEIGHT - 28) end
            end
            if detailFrame.scrollBar and detailFrame.scrollBar.SetSize then
                detailFrame.scrollBar:SetSize(10, SCROLL_VIEWPORT_HEIGHT - 28)
            end
        else
            detailFrame.qtyBar:Hide()
            if detailFrame.scrollFrame and detailFrame.scrollFrame.ClearAllPoints and detailFrame.scrollFrame.SetPoint then
                detailFrame.scrollFrame:ClearAllPoints()
                detailFrame.scrollFrame:SetPoint("TOPLEFT", detailFrame, "TOPLEFT", 14, -106)
                if detailFrame.scrollFrame.SetSize then detailFrame.scrollFrame:SetSize(440, SCROLL_VIEWPORT_HEIGHT) end
            end
            if detailFrame.scrollBar and detailFrame.scrollBar.SetSize then
                detailFrame.scrollBar:SetSize(10, SCROLL_VIEWPORT_HEIGHT)
            end
        end
    end

    local handledSpecialMode = RenderLevelingOrRepHeaderAndExplanation(opp)
    if not handledSpecialMode then
        if detailFrame.snoozeBtn then detailFrame.snoozeBtn:Show() end
        if opp.recipe and PF.RecipeScanner and PF.RecipeScanner.NormalizeRecipeProfession then
            if PF.RecipeScanner.NormalizeRecipeProfession(opp.recipe) and PF.OpportunityEngine and PF.OpportunityEngine.BuildDetailedExplanation then
                opp.explanation = PF.OpportunityEngine.BuildDetailedExplanation(opp)
            end
        end

        if PF.OpportunityEngine and PF.OpportunityEngine.ComputeLiveInventoryState then
            PF.OpportunityEngine.ComputeLiveInventoryState(opp)
        end

        local verBadge
        if opp._liveUnprofitable then
            verBadge = "|cffff4444[No Longer Profitable]|r"
        elseif opp.verified then
            verBadge = "|cff00ff00[Verified AH]|r"
        else
            verBadge = "|cffffcc00[Cached Scan]|r"
        end
        local skillBadge = ""
        if opp.givesSkillUp and opp.skillUpDifficulty and PF.Formatter and PF.Formatter.GetDifficultyColor then
            skillBadge = string.format(" %s[+Skill]|r", PF.Formatter.GetDifficultyColor(opp.skillUpDifficulty))
        end
        local altBadge = (opp.isAltRecipe and opp.crafterName)
            and string.format(" |cff66ccff[Alt: %s]|r", opp.crafterName)
            or ""
        if detailFrame.titleText then
            detailFrame.titleText:SetText(string.format("%s %s (x%d) %s%s%s", opp.actionLabel, opp.itemLink, opp.quantity, verBadge, skillBadge, altBadge))
        end

        if detailFrame.metricsText then
            local costStr = PF.Formatter.FormatMoney(opp.totalCost)
            local revStr = PF.Formatter.FormatMoney(opp.totalNetRevenue)
            local cutPct = math.floor(((opp.ahCutRate or 0.05) * 100) + 0.5)
            local cutStr = (opp.totalAHCut and opp.totalAHCut > 0)
                and string.format("%s (%d%%)", PF.Formatter.FormatMoney(opp.totalAHCut), cutPct)
                or "0c (Vendor)"
            local depStr = (opp.totalDepositRisk and opp.totalDepositRisk > 0)
                and string.format("   |cffffd100Est. Deposit:|r %s", PF.Formatter.FormatMoney(opp.totalDepositRisk))
                or ""
            local profStr = PF.Formatter.FormatMoney(opp.totalProfit)
            if opp._liveUnprofitable then
                detailFrame.metricsText:SetText(string.format(
                    "|cffffd100Est. Cost:|r %s   |cffffd100Net Rev:|r %s   |cffffd100AH Cut:|r %s%s\n|cffff4444Live AH prices changed — this play is no longer profitable!|r",
                    costStr, revStr, cutStr, depStr
                ))
            else
                detailFrame.metricsText:SetText(string.format(
                    "|cffffd100Cost:|r %s   |cffffd100Net Rev:|r %s   |cffffd100AH Cut:|r %s%s\n|cff00ff00Total Profit:|r |cff00ff00%s|r (%d%% ROI)",
                    costStr, revStr, cutStr, depStr, profStr, opp.roiPercent or 0
                ))
            end
        end

        if detailFrame.descText then
            local explanation = opp.explanation or PF.OpportunityEngine.BuildDetailedExplanation(opp)
            detailFrame.descText:SetText(explanation)
        end
    end

    -- Build interleaved display rows: each raw shopping item followed immediately
    -- by any intermediate craft sub-step (e.g. Mithril Ore -> Mithril Bar) that it feeds.
    local shopList = type(opp.shoppingList) == "table" and opp.shoppingList or {}
    local steps = type(opp.intermediateSteps) == "table" and opp.intermediateSteps or {}
    local lastShopIdxByItemId = {}
    for idx, item in ipairs(shopList) do
        if item and item.itemId then
            lastShopIdxByItemId[item.itemId] = idx
        end
    end
    local stepsAfterShopIdx = {}
    local unattachedSteps = {}
    for _, step in ipairs(steps) do
        if type(step) == "table" and step.outputItemId then
            local attachIdx = 0
            if type(step.reagents) == "table" then
                for _, subR in ipairs(step.reagents) do
                    local sIdx = subR and subR.itemId and lastShopIdxByItemId[subR.itemId]
                    if sIdx and sIdx > attachIdx then
                        attachIdx = sIdx
                    end
                end
            end
            if attachIdx > 0 then
                stepsAfterShopIdx[attachIdx] = stepsAfterShopIdx[attachIdx] or {}
                table.insert(stepsAfterShopIdx[attachIdx], step)
            else
                table.insert(unattachedSteps, step)
            end
        end
    end

    local displayEntries = {}
    for idx, item in ipairs(shopList) do
        table.insert(displayEntries, { kind = "SHOP", item = item })
        if stepsAfterShopIdx[idx] then
            for _, step in ipairs(stepsAfterShopIdx[idx]) do
                table.insert(displayEntries, { kind = "CRAFT", step = step })
            end
        end
    end
    for _, step in ipairs(unattachedSteps) do
        table.insert(displayEntries, { kind = "CRAFT", step = step })
    end

    for i = 1, MAX_SHOPPING_ROWS do
        local row = shoppingRows[i]
        local entry = displayEntries[i]
        if entry and entry.kind == "SHOP" then
            local item = entry.item
            row._itemData = item
            row._stepData = nil
            row._rowKind = "SHOP"
            row:Show()

            local indentX = 0
            if row.SetSize then row:SetSize(432, 54) end
            if row.ClearAllPoints and row.SetPoint then
                row:ClearAllPoints()
                if i == 1 then
                    row:SetPoint("TOPLEFT", detailFrame.shopHeader, "BOTTOMLEFT", indentX, -8)
                else
                    local prevRow = shoppingRows[i - 1]
                    local prevIndent = (prevRow and prevRow._indentX) or 0
                    row:SetPoint("TOPLEFT", prevRow, "BOTTOMLEFT", indentX - prevIndent, -6)
                end
            end
            row._indentX = indentX
            row._rowHeight = 60

            if row.itemBtn and row.itemBtn.SetWidth then row.itemBtn:SetWidth(268) end
            if row.itemText and row.itemText.SetWidth then row.itemText:SetWidth(268) end
            if row.statusText and row.statusText.SetWidth then row.statusText:SetWidth(268) end
            if row.priceText and row.priceText.SetWidth then row.priceText:SetWidth(268) end

            local liveInBags = item.haveInBags or PF.Formatter.GetInventoryCount(item.itemId, false)
            local liveInBank = item.haveInBank or math.max(0, PF.Formatter.GetInventoryCount(item.itemId, true) - liveInBags)
            local inMail = item.purchasedInMail or 0
            local effectiveNeeded = item.effectiveQuantity or item.totalQuantity or 1
            local remToBuy = (item.remainingToBuy ~= nil) and item.remainingToBuy or math.max(0, effectiveNeeded - liveInBags - inMail)
            local isBought = (item.purchasedCovered == true)
            local isReady = (remToBuy <= 0 and not isBought)

            if isBought then
                SetRowBackgroundColor(row, 0.07, 0.22, 0.13, 0.94)
            elseif isReady then
                SetRowBackgroundColor(row, 0.07, 0.20, 0.12, 0.92)
            elseif inMail > 0 then
                SetRowBackgroundColor(row, 0.10, 0.16, 0.21, 0.92)
            else
                SetRowBackgroundColor(row, 0.12, 0.13, 0.16, 0.90)
            end

            local checkPrefix = (isBought or isReady) and CHECKMARK_ICON or ""
            local sourceTag = (item.source == "Vendor") and "|cff00ccff[Vendor]|r" or "|cffffaa00[AH]|r"
            if row.itemText then
                row.itemText:SetText(string.format("%s%s %dx %s", checkPrefix, sourceTag, item.totalQuantity, item.link))
            end

            local satNote = ""
            if type(item.satisfyingSteps) == "table" and #item.satisfyingSteps > 0 then
                local s0 = item.satisfyingSteps[1]
                satNote = string.format("%d / %d %s", s0.haveInBags, s0.totalQuantity, s0.outputName or "crafted")
            end

            local invStatus
            if item.fullySatisfiedByIntermediates then
                if satNote ~= "" then
                    invStatus = string.format("|cff00ff00Ready: Covered by %s|r", satNote)
                else
                    invStatus = "|cff00ff00Ready: Covered by crafted items in bags|r"
                end
            elseif isBought then
                if liveInBags > 0 then
                    invStatus = string.format("|cff00ff00Purchased: %d / %d (%d bags + %d mail)|r", liveInBags + inMail, effectiveNeeded, liveInBags, inMail)
                else
                    invStatus = string.format("|cff00ff00Purchased: %d / %d (Check Mail)|r", inMail, effectiveNeeded)
                end
            elseif remToBuy <= 0 then
                if item.satisfiedByIntermediates and satNote ~= "" then
                    invStatus = string.format("|cff00ff00Ready: %d / %d (%s)|r", liveInBags, effectiveNeeded, satNote)
                else
                    invStatus = string.format("|cff00ff00Ready: %d / %d|r", liveInBags, effectiveNeeded)
                end
            elseif inMail > 0 then
                local bankNote = (liveInBank > 0) and string.format(" (+%d bank)", liveInBank) or ""
                if liveInBags > 0 then
                    invStatus = string.format("|cff00e5ffHave: %d bags + %d mail / %d%s — Buy %d|r", liveInBags, inMail, effectiveNeeded, bankNote, remToBuy)
                else
                    invStatus = string.format("|cff00e5ffBought: %d / %d (in mail)%s — Buy %d|r", inMail, effectiveNeeded, bankNote, remToBuy)
                end
            else
                local bankNote = (liveInBank > 0) and string.format(" (+%d bank)", liveInBank) or ""
                if item.satisfiedByIntermediates and satNote ~= "" then
                    invStatus = string.format("|cffffcc00Have: %d / %d%s — Buy %d (%s)|r", liveInBags, effectiveNeeded, bankNote, remToBuy, satNote)
                else
                    invStatus = string.format("|cffffcc00Have: %d / %d%s — Buy %d|r", liveInBags, effectiveNeeded, bankNote, remToBuy)
                end
            end

            local effectiveMax = item.effectiveMaxUnitPrice or item.maxUnitPrice
            local priceInfo
            if item.source == "Vendor" then
                priceInfo = string.format("|cffccccccVendor: %s ea (Total: %s)|r", PF.Formatter.FormatMoney(item.avgUnitPrice), PF.Formatter.FormatMoney(item.totalCost))
            elseif item._liveUnavailable then
                priceInfo = "|cffff5555Live AH: Sold out / no buyout listings|r"
            elseif item._liveMinUnitPrice and effectiveMax and item._liveMinUnitPrice > effectiveMax then
                priceInfo = string.format("|cffff5555Live AH: %s ea (above max %s — unprofitable!)|r", PF.Formatter.FormatMoney(item._liveMinUnitPrice), PF.Formatter.FormatMoney(effectiveMax))
            elseif item._liveMinUnitPrice and item.maxUnitPrice and item._liveMinUnitPrice > item.maxUnitPrice and effectiveMax and item._liveMinUnitPrice <= effectiveMax then
                priceInfo = string.format("|cff88eeaaLive AH: %s ea (within dyn max %s)|r", PF.Formatter.FormatMoney(item._liveMinUnitPrice), PF.Formatter.FormatMoney(effectiveMax))
            elseif effectiveMax and item.maxUnitPrice and effectiveMax > item.maxUnitPrice and remToBuy > 0 then
                priceInfo = string.format("|cffccccccAH: %s ea (Dyn Max %s) | Total: %s|r", PF.Formatter.FormatMoney(item.avgUnitPrice), PF.Formatter.FormatMoney(effectiveMax), PF.Formatter.FormatMoney(item.totalCost))
            elseif item.minUnitPrice ~= item.maxUnitPrice then
                priceInfo = string.format("|cffccccccAvg %s (Max %s) | Total: %s|r", PF.Formatter.FormatMoney(item.avgUnitPrice), PF.Formatter.FormatMoney(item.maxUnitPrice), PF.Formatter.FormatMoney(item.totalCost))
            else
                priceInfo = string.format("|cffccccccAH: %s ea (Total: %s)|r", PF.Formatter.FormatMoney(item.avgUnitPrice), PF.Formatter.FormatMoney(item.totalCost))
            end

            if row.statusText then row.statusText:SetText(invStatus) end
            if row.priceText then row.priceText:SetText(priceInfo) end

            if row.craftBtn then row.craftBtn:Hide() end
            if row.craftNowBtn then row.craftNowBtn:Hide() end
            if row.searchBtn then
                if item.source == "Vendor" then
                    row.searchBtn:Hide()
                else
                    row.searchBtn:Show()
                    row.searchBtn:SetText("Open in AH")
                end
            end
            if row.buyBtn then
                row.buyBtn:Show()
                local label = (PF.AHVerifier and PF.AHVerifier.GetBuyButtonLabel and PF.AHVerifier.GetBuyButtonLabel(item)) or "Buy Next"
                row.buyBtn:SetText(label)
            end
        elseif entry and entry.kind == "CRAFT" then
            local step = entry.step
            row._itemData = nil
            row._stepData = step
            row._rowKind = "CRAFT"
            row:Show()

            local indentX = 14
            if row.SetSize then row:SetSize(418, 50) end
            if row.ClearAllPoints and row.SetPoint then
                row:ClearAllPoints()
                if i == 1 then
                    row:SetPoint("TOPLEFT", detailFrame.shopHeader, "BOTTOMLEFT", indentX, -8)
                else
                    local prevRow = shoppingRows[i - 1]
                    local prevIndent = (prevRow and prevRow._indentX) or 0
                    row:SetPoint("TOPLEFT", prevRow, "BOTTOMLEFT", indentX - prevIndent, -3)
                end
            end
            row._indentX = indentX
            row._rowHeight = 53

            local stepTotal = step.totalQuantity or ((step.countPerUnit or 1) * (opp.quantity or 1))
            local stepBags = step.haveInBags or 0
            local stepBank = step.haveInBank or 0
            local remCraft = step.remainingToCraft or math.max(0, stepTotal - stepBags)
            local craftBatchesNow = step.craftableBatchesNow or 0
            local showCraftNow = (remCraft > 0 and craftBatchesNow > 0)
            local outputDisplay = step.outputLink or step.outputName or step.recipeName or "Crafted Item"

            if remCraft <= 0 then
                SetRowBackgroundColor(row, 0.07, 0.21, 0.14, 0.92)
            elseif showCraftNow then
                SetRowBackgroundColor(row, 0.09, 0.15, 0.23, 0.94)
            else
                SetRowBackgroundColor(row, 0.09, 0.14, 0.20, 0.92)
            end

            local craftTextWidth = showCraftNow and 234 or 254
            if row.itemBtn and row.itemBtn.SetWidth then row.itemBtn:SetWidth(craftTextWidth) end
            if row.itemText and row.itemText.SetWidth then row.itemText:SetWidth(craftTextWidth) end
            if row.statusText and row.statusText.SetWidth then row.statusText:SetWidth(craftTextWidth) end
            if row.priceText and row.priceText.SetWidth then row.priceText:SetWidth(craftTextWidth) end

            local craftCheckPrefix = (remCraft <= 0) and CHECKMARK_ICON or ""
            if row.itemText then
                row.itemText:SetText(string.format("%s|cff00ccff-> [Craft]|r %dx %s", craftCheckPrefix, stepTotal, outputDisplay))
            end

            local craftStatus
            if remCraft <= 0 then
                craftStatus = string.format("|cff00ff00Ready: %d / %d|r", stepBags, stepTotal)
            elseif step.matsReadyInBags then
                craftStatus = string.format("|cff00e5ffHave: %d / %d — Craft %d (mats ready!)|r", stepBags, stepTotal, remCraft)
            elseif (step.craftableNow or 0) > 0 then
                craftStatus = string.format("|cffffcc00Have: %d / %d — Craft %d (%d ready now)|r", stepBags, stepTotal, remCraft, step.craftableNow)
            else
                local bankNote = (stepBank > 0) and string.format(" (+%d bank)", stepBank) or ""
                craftStatus = string.format("|cffffcc00Have: %d / %d%s — Craft %d|r", stepBags, stepTotal, bankNote, remCraft)
            end

            local reqParts = {}
            if type(step.reagents) == "table" then
                local batchesForInfo = (remCraft > 0) and (step.remainingBatches or 0) or math.ceil(stepTotal / math.max(1, step.avgMade or 1))
                for _, sr in ipairs(step.reagents) do
                    local qty = math.max(1, batchesForInfo * (sr.countPerBatch or sr.count or 1))
                    table.insert(reqParts, string.format("%dx %s", qty, sr.name or ("Item #" .. tostring(sr.itemId))))
                end
            end
            local profLabel = step.profession or "Crafting"
            local subDesc = (#reqParts > 0)
                and string.format("|cffaaaaaaUses: %s (%s)|r", table.concat(reqParts, ", "), profLabel)
                or string.format("|cffaaaaaaStep: %s (%s)|r", step.recipeName or outputDisplay, profLabel)

            if row.statusText then row.statusText:SetText(craftStatus) end
            if row.priceText then row.priceText:SetText(subDesc) end

            if row.searchBtn then row.searchBtn:Hide() end
            if row.buyBtn then row.buyBtn:Hide() end
            if row.craftBtn then
                row.craftBtn:Show()
                row.craftBtn:SetText(string.format("Open %s", profLabel))
                if showCraftNow then
                    if row.craftBtn.SetSize then row.craftBtn:SetSize(92, 22) end
                    if row.craftBtn.ClearAllPoints and row.craftBtn.SetPoint then
                        row.craftBtn:ClearAllPoints()
                        row.craftBtn:SetPoint("RIGHT", row, "RIGHT", -78, 0)
                    end
                else
                    if row.craftBtn.SetSize then row.craftBtn:SetSize(144, 22) end
                    if row.craftBtn.ClearAllPoints and row.craftBtn.SetPoint then
                        row.craftBtn:ClearAllPoints()
                        row.craftBtn:SetPoint("RIGHT", row, "RIGHT", -6, 0)
                    end
                end
            end
            if row.craftNowBtn then
                if showCraftNow then
                    row.craftNowBtn:Show()
                    row.craftNowBtn:SetText(string.format("Craft %dx", craftBatchesNow))
                else
                    row.craftNowBtn:Hide()
                end
            end
        else
            row._itemData = nil
            row._stepData = nil
            row._rowKind = nil
            row:Hide()
        end
    end

    local activeRecipe = opp.recipe or (opp.isRoadmap and opp.steps and opp.steps[1] and opp.steps[1].recipe)
    local finalBatches = opp.finalCraftableBatches or 0
    local showFinalCraft = false
    local craftBtnText = nil
    if activeRecipe and (opp.isLevelingPlay or opp.isRoadmap) then
        local targetPlay = (opp.isRoadmap and opp.steps and opp.steps[1]) or opp
        local liveSkill = opp.liveSkill or targetPlay.startSkill or 1
        local targetSkill = opp.isRoadmap and opp.reachedSkill or opp.targetSkill or liveSkill
        local goalReached = (not opp.customCraftsOverride) and ((liveSkill >= targetSkill and targetSkill > (opp.startSkill or 1)) or (opp.goalReached == true))
        showFinalCraft = true
        if goalReached then
            craftBtnText = "Goal Reached!"
        elseif opp.customCraftsOverride and opp.customCraftsOverride > 0 then
            craftBtnText = string.format("Craft %dx", opp.customCraftsOverride)
        else
            local remCrafts = (PF.LevelingEngine and PF.LevelingEngine.CalculateExpectedCrafts and PF.LevelingEngine.CalculateExpectedCrafts(activeRecipe, liveSkill, targetPlay.targetSkill))
                or targetPlay.expectedCrafts or 1
            craftBtnText = string.format("Craft %dx", math.max(1, remCrafts))
        end
    elseif opp.recipe ~= nil and finalBatches > 0 then
        showFinalCraft = true
        craftBtnText = string.format("Craft %dx", finalBatches)
    elseif opp.isReputationPlay and opp.recipe ~= nil then
        showFinalCraft = true
        craftBtnText = string.format("Craft %dx", math.max(1, opp.quantity or 1))
    end

    local isAltPlay = (opp.isAltRecipe == true and type(opp.crafterName) == "string" and opp.crafterName ~= "" and not opp.isLevelingPlay and not opp.isRoadmap and not opp.isReputationPlay and not opp.isSupplyPlay)

    if isAltPlay then
        if detailFrame.recipeBtn then detailFrame.recipeBtn:Hide() end
        if detailFrame.craftFinalBtn then detailFrame.craftFinalBtn:Hide() end
        if detailFrame.mailAltBtn then
            detailFrame.mailAltBtn:Show()
            local shortName = (#opp.crafterName > 12) and (opp.crafterName:sub(1, 12) .. "...") or opp.crafterName
            detailFrame.mailAltBtn:SetText("Mail to " .. shortName)
        end
    else
        if detailFrame.mailAltBtn then detailFrame.mailAltBtn:Hide() end
        if detailFrame.recipeBtn then
            if activeRecipe then
                detailFrame.recipeBtn:Show()
                detailFrame.recipeBtn:SetText(string.format("Open %s", activeRecipe.profession or opp.profession or "Recipe"))
                if detailFrame.recipeBtn.SetSize then
                    detailFrame.recipeBtn:SetSize(showFinalCraft and 116 or 145, 24)
                end
            else
                detailFrame.recipeBtn:Hide()
            end
        end

        if detailFrame.craftFinalBtn then
            if showFinalCraft then
                detailFrame.craftFinalBtn:Show()
                detailFrame.craftFinalBtn:SetText(craftBtnText or "Craft 1x")
                if detailFrame.craftFinalBtn.ClearAllPoints and detailFrame.craftFinalBtn.SetPoint and detailFrame.recipeBtn then
                    detailFrame.craftFinalBtn:ClearAllPoints()
                    detailFrame.craftFinalBtn:SetPoint("LEFT", detailFrame.recipeBtn, "RIGHT", 6, 0)
                end
            else
                detailFrame.craftFinalBtn:Hide()
            end
        end
    end

    if detailFrame.searchTargetBtn then
        if detailFrame.searchTargetBtn.SetSize then
            detailFrame.searchTargetBtn:SetSize(isAltPlay and 156 or (showFinalCraft and 126 or 140), 24)
        end
        if detailFrame.searchTargetBtn.ClearAllPoints and detailFrame.searchTargetBtn.SetPoint then
            detailFrame.searchTargetBtn:ClearAllPoints()
            if isAltPlay and detailFrame.mailAltBtn then
                detailFrame.searchTargetBtn:SetPoint("LEFT", detailFrame.mailAltBtn, "RIGHT", 6, 0)
            elseif showFinalCraft and detailFrame.craftFinalBtn then
                detailFrame.searchTargetBtn:SetPoint("LEFT", detailFrame.craftFinalBtn, "RIGHT", 6, 0)
            else
                detailFrame.searchTargetBtn:SetPoint("BOTTOM", detailFrame, "BOTTOM", 10, 14)
            end
        end
    end

    if detailFrame.refreshBtn and detailFrame.refreshBtn.SetSize then
        detailFrame.refreshBtn:SetSize((showFinalCraft and not isAltPlay) and 110 or 120, 24)
    end

    UpdateScrollRange()
    if not scrollUpdatePending and _G.C_Timer and _G.C_Timer.After then
        scrollUpdatePending = true
        _G.C_Timer.After(0, function()
            scrollUpdatePending = false
            UpdateScrollRange()
        end)
    end
end
