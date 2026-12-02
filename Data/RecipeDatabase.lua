local PF = _G.PF or {}
_G.PF = PF
_G.Profitable = PF

PF.RecipeDatabase = {}

-- Curated Classic / WoW: Forever baseline recipe database across professions.
-- Used both to evaluate recipes based on character profession skill rank (even before
-- opening each profession window) and to recommend high-profit trainer/unlearned recipes.
local BASELINE_RECIPES = {
    -- ==========================================
    -- MINING (Smelting)
    -- ==========================================
    {
        name = "Smelt Copper",
        outputName = "Copper Bar",
        profession = "Mining",
        skillReq = 1,
        source = "Trainer",
        outputItemId = 2840,
        avgMade = 1,
        reagents = { { itemId = 2770, name = "Copper Ore", count = 1 } },
    },
    {
        name = "Smelt Tin",
        outputName = "Tin Bar",
        profession = "Mining",
        skillReq = 65,
        source = "Trainer",
        outputItemId = 3576,
        avgMade = 1,
        reagents = { { itemId = 2771, name = "Tin Ore", count = 1 } },
    },
    {
        name = "Smelt Bronze",
        outputName = "Bronze Bar",
        profession = "Mining",
        skillReq = 65,
        source = "Trainer",
        outputItemId = 2841,
        avgMade = 2,
        reagents = {
            { itemId = 2840, name = "Copper Bar", count = 1 },
            { itemId = 3576, name = "Tin Bar", count = 1 },
        },
    },
    {
        name = "Smelt Silver",
        outputName = "Silver Bar",
        profession = "Mining",
        skillReq = 75,
        source = "Trainer",
        outputItemId = 2842,
        avgMade = 1,
        reagents = { { itemId = 2775, name = "Silver Ore", count = 1 } },
    },
    {
        name = "Smelt Iron",
        outputName = "Iron Bar",
        profession = "Mining",
        skillReq = 125,
        source = "Trainer",
        outputItemId = 3575,
        avgMade = 1,
        reagents = { { itemId = 2772, name = "Iron Ore", count = 1 } },
    },
    {
        name = "Smelt Gold",
        outputName = "Gold Bar",
        profession = "Mining",
        skillReq = 155,
        source = "Trainer",
        outputItemId = 3577,
        avgMade = 1,
        reagents = { { itemId = 2776, name = "Gold Ore", count = 1 } },
    },
    {
        name = "Smelt Steel",
        outputName = "Steel Bar",
        profession = "Mining",
        skillReq = 165,
        source = "Trainer",
        outputItemId = 3859,
        avgMade = 1,
        reagents = {
            { itemId = 3575, name = "Iron Bar", count = 1 },
            { itemId = 3857, name = "Coal", count = 1 },
        },
    },
    {
        name = "Smelt Mithril",
        outputName = "Mithril Bar",
        profession = "Mining",
        skillReq = 175,
        source = "Trainer",
        outputItemId = 3860,
        avgMade = 1,
        reagents = { { itemId = 3858, name = "Mithril Ore", count = 1 } },
    },
    {
        name = "Smelt Truesilver",
        outputName = "Truesilver Bar",
        profession = "Mining",
        skillReq = 230,
        source = "Trainer",
        outputItemId = 6037,
        avgMade = 1,
        reagents = { { itemId = 7911, name = "Truesilver Ore", count = 1 } },
    },
    {
        name = "Smelt Thorium",
        outputName = "Thorium Bar",
        profession = "Mining",
        skillReq = 250,
        source = "Trainer",
        outputItemId = 12359,
        avgMade = 1,
        reagents = { { itemId = 10620, name = "Thorium Ore", count = 1 } },
    },

    -- ==========================================
    -- BLACKSMITHING
    -- ==========================================
    {
        name = "Rough Grinding Stone",
        profession = "Blacksmithing",
        skillReq = 25,
        source = "Trainer",
        outputItemId = 3470,
        avgMade = 1,
        reagents = { { itemId = 2835, name = "Rough Stone", count = 2 } },
    },
    {
        name = "Copper Chain Pants",
        profession = "Blacksmithing",
        skillReq = 35,
        source = "Trainer",
        outputItemId = 2852,
        avgMade = 1,
        reagents = { { itemId = 2840, name = "Copper Bar", count = 4 } },
    },
    {
        name = "Coarse Grinding Stone",
        profession = "Blacksmithing",
        skillReq = 75,
        source = "Trainer",
        outputItemId = 3478,
        avgMade = 1,
        reagents = { { itemId = 2836, name = "Coarse Stone", count = 2 } },
    },
    {
        name = "Heavy Grinding Stone",
        profession = "Blacksmithing",
        skillReq = 125,
        source = "Trainer",
        outputItemId = 3486,
        avgMade = 1,
        reagents = { { itemId = 2838, name = "Heavy Stone", count = 3 } },
    },
    {
        name = "Iridescent Hammer",
        profession = "Blacksmithing",
        skillReq = 140,
        source = "Drop Plan",
        outputItemId = 5541,
        avgMade = 1,
        reagents = {
            { itemId = 2841, name = "Bronze Bar", count = 10 },
            { itemId = 3466, name = "Strong Flux", count = 1 },
            { itemId = 5500, name = "Iridescent Pearl", count = 1 },
            { itemId = 3478, name = "Coarse Grinding Stone", count = 2 },
            { itemId = 2319, name = "Medium Leather", count = 2 },
        },
    },
    {
        name = "Solid Grinding Stone",
        profession = "Blacksmithing",
        skillReq = 200,
        source = "Trainer",
        outputItemId = 7966,
        avgMade = 1,
        reagents = { { itemId = 7912, name = "Solid Stone", count = 4 } },
    },
    {
        name = "Heavy Mithril Shoulder",
        profession = "Blacksmithing",
        skillReq = 205,
        source = "Trainer",
        outputItemId = 7918,
        avgMade = 1,
        reagents = {
            { itemId = 3860, name = "Mithril Bar", count = 8 },
            { itemId = 4234, name = "Heavy Leather", count = 6 },
        },
    },
    {
        name = "Heavy Mithril Gauntlet",
        profession = "Blacksmithing",
        skillReq = 205,
        source = "Trainer",
        outputItemId = 7919,
        avgMade = 1,
        reagents = {
            { itemId = 3860, name = "Mithril Bar", count = 6 },
            { itemId = 4338, name = "Mageweave Cloth", count = 4 },
        },
    },
    {
        name = "Heavy Mithril Pants",
        profession = "Blacksmithing",
        skillReq = 210,
        source = "Drop Plan",
        outputItemId = 7921,
        avgMade = 1,
        reagents = {
            { itemId = 3860, name = "Mithril Bar", count = 10 },
            { itemId = 1705, name = "Lesser Moonstone", count = 2 },
        },
    },
    {
        name = "Mithril Shield Spike",
        profession = "Blacksmithing",
        skillReq = 215,
        source = "Drop Plan",
        outputItemId = 7967,
        avgMade = 1,
        reagents = {
            { itemId = 3860, name = "Mithril Bar", count = 4 },
            { itemId = 6037, name = "Truesilver Bar", count = 2 },
            { itemId = 7966, name = "Solid Grinding Stone", count = 4 },
        },
    },
    {
        name = "Big Black Mace",
        profession = "Blacksmithing",
        skillReq = 230,
        source = "Trainer",
        outputItemId = 7945,
        avgMade = 1,
        reagents = {
            { itemId = 3860, name = "Mithril Bar", count = 16 },
            { itemId = 7971, name = "Black Pearl", count = 1 },
            { itemId = 1210, name = "Shadowgem", count = 4 },
            { itemId = 7966, name = "Solid Grinding Stone", count = 1 },
            { itemId = 4304, name = "Thick Leather", count = 2 },
        },
    },
    {
        name = "Dense Grinding Stone",
        profession = "Blacksmithing",
        skillReq = 250,
        source = "Trainer",
        outputItemId = 12644,
        avgMade = 1,
        reagents = { { itemId = 12365, name = "Dense Stone", count = 4 } },
    },

    -- ==========================================
    -- TAILORING
    -- ==========================================
    {
        name = "Bolt of Linen Cloth",
        profession = "Tailoring",
        skillReq = 1,
        source = "Trainer",
        outputItemId = 2996,
        avgMade = 1,
        reagents = { { itemId = 2589, name = "Linen Cloth", count = 2 } },
    },
    {
        name = "Brown Linen Robe",
        profession = "Tailoring",
        skillReq = 30,
        source = "Trainer",
        outputItemId = 6238,
        avgMade = 1,
        reagents = {
            { itemId = 2996, name = "Bolt of Linen Cloth", count = 3 },
            { itemId = 2320, name = "Coarse Thread", count = 1 },
        },
    },
    {
        name = "White Linen Robe",
        profession = "Tailoring",
        skillReq = 30,
        source = "Trainer",
        outputItemId = 6241,
        avgMade = 1,
        reagents = {
            { itemId = 2996, name = "Bolt of Linen Cloth", count = 3 },
            { itemId = 2320, name = "Coarse Thread", count = 1 },
            { itemId = 2324, name = "Bleach", count = 1 },
        },
    },
    {
        name = "Bolt of Woolen Cloth",
        profession = "Tailoring",
        skillReq = 75,
        source = "Trainer",
        outputItemId = 2997,
        avgMade = 1,
        reagents = { { itemId = 2592, name = "Wool Cloth", count = 3 } },
    },
    {
        name = "Soft-soled Linen Boots",
        profession = "Tailoring",
        skillReq = 80,
        source = "Trainer",
        outputItemId = 4312,
        avgMade = 1,
        reagents = {
            { itemId = 2996, name = "Bolt of Linen Cloth", count = 5 },
            { itemId = 2318, name = "Light Leather", count = 2 },
            { itemId = 2321, name = "Fine Thread", count = 1 },
        },
    },
    {
        name = "Bolt of Silk Cloth",
        profession = "Tailoring",
        skillReq = 125,
        source = "Trainer",
        outputItemId = 4305,
        avgMade = 1,
        reagents = { { itemId = 4306, name = "Silk Cloth", count = 4 } },
    },
    {
        name = "Azure Silk Vest",
        profession = "Tailoring",
        skillReq = 150,
        source = "Trainer",
        outputItemId = 4324,
        avgMade = 1,
        reagents = {
            { itemId = 4305, name = "Bolt of Silk Cloth", count = 5 },
            { itemId = 6260, name = "Blue Dye", count = 4 },
        },
    },
    {
        name = "Bolt of Mageweave",
        profession = "Tailoring",
        skillReq = 175,
        source = "Trainer",
        outputItemId = 4339,
        avgMade = 1,
        reagents = { { itemId = 4338, name = "Mageweave Cloth", count = 5 } },
    },
    {
        name = "Crimson Silk Shoulders",
        profession = "Tailoring",
        skillReq = 190,
        source = "Drop Pattern",
        outputItemId = 7059,
        avgMade = 1,
        reagents = {
            { itemId = 4305, name = "Bolt of Silk Cloth", count = 5 },
            { itemId = 6371, name = "Fire Oil", count = 2 },
            { itemId = 2604, name = "Red Dye", count = 2 },
            { itemId = 4291, name = "Silken Thread", count = 2 },
        },
    },
    {
        name = "White Bandit Mask",
        profession = "Tailoring",
        skillReq = 215,
        source = "Drop Pattern",
        outputItemId = 10008,
        avgMade = 1,
        reagents = {
            { itemId = 4339, name = "Bolt of Mageweave", count = 1 },
            { itemId = 2324, name = "Bleach", count = 1 },
            { itemId = 8343, name = "Heavy Silken Thread", count = 1 },
        },
    },
    {
        name = "Bolt of Runecloth",
        profession = "Tailoring",
        skillReq = 250,
        source = "Trainer",
        outputItemId = 14048,
        avgMade = 1,
        reagents = { { itemId = 14047, name = "Runecloth", count = 5 } },
    },
    {
        name = "Runecloth Belt",
        profession = "Tailoring",
        skillReq = 255,
        source = "Trainer",
        outputItemId = 13856,
        avgMade = 1,
        reagents = {
            { itemId = 14048, name = "Bolt of Runecloth", count = 3 },
            { itemId = 14341, name = "Rune Thread", count = 1 },
        },
    },
    {
        name = "Runecloth Boots",
        profession = "Tailoring",
        skillReq = 280,
        source = "Trainer",
        outputItemId = 13864,
        avgMade = 1,
        reagents = {
            { itemId = 14048, name = "Bolt of Runecloth", count = 4 },
            { itemId = 14227, name = "Ironweb Spider Silk", count = 2 },
            { itemId = 8170, name = "Rugged Leather", count = 4 },
            { itemId = 14341, name = "Rune Thread", count = 1 },
        },
    },
    {
        name = "Runecloth Headband",
        profession = "Tailoring",
        skillReq = 295,
        source = "Drop Pattern",
        outputItemId = 13866,
        avgMade = 1,
        reagents = {
            { itemId = 14048, name = "Bolt of Runecloth", count = 4 },
            { itemId = 14227, name = "Ironweb Spider Silk", count = 2 },
            { itemId = 14341, name = "Rune Thread", count = 1 },
        },
    },

    -- ==========================================
    -- LEATHERWORKING
    -- ==========================================
    {
        name = "Dark Leather Shoulders",
        profession = "Leatherworking",
        skillReq = 140,
        source = "Drop Pattern",
        outputItemId = 4252,
        avgMade = 1,
        reagents = {
            { itemId = 2319, name = "Medium Leather", count = 12 },
            { itemId = 3390, name = "Elixir of Lesser Agility", count = 1 },
            { itemId = 4340, name = "Gray Dye", count = 1 },
            { itemId = 2321, name = "Fine Thread", count = 2 },
        },
    },
    {
        name = "Green Leather Armor",
        profession = "Leatherworking",
        skillReq = 155,
        source = "Vendor Pattern",
        outputItemId = 4255,
        avgMade = 1,
        reagents = {
            { itemId = 4234, name = "Heavy Leather", count = 9 },
            { itemId = 2605, name = "Green Dye", count = 2 },
            { itemId = 2321, name = "Fine Thread", count = 4 },
        },
    },
    {
        name = "Dusky Belt",
        profession = "Leatherworking",
        skillReq = 195,
        source = "Trainer",
        outputItemId = 7387,
        avgMade = 1,
        reagents = {
            { itemId = 4234, name = "Heavy Leather", count = 10 },
            { itemId = 4305, name = "Bolt of Silk Cloth", count = 2 },
            { itemId = 2325, name = "Black Dye", count = 2 },
            { itemId = 7071, name = "Iron Buckle", count = 1 },
        },
    },
    {
        name = "Nightscape Tunic",
        profession = "Leatherworking",
        skillReq = 205,
        source = "Trainer",
        outputItemId = 8175,
        avgMade = 1,
        reagents = {
            { itemId = 4304, name = "Thick Leather", count = 7 },
            { itemId = 4291, name = "Silken Thread", count = 2 },
        },
    },
    {
        name = "Nightscape Headband",
        profession = "Leatherworking",
        skillReq = 205,
        source = "Trainer",
        outputItemId = 8176,
        avgMade = 1,
        reagents = {
            { itemId = 4304, name = "Thick Leather", count = 5 },
            { itemId = 4291, name = "Silken Thread", count = 2 },
        },
    },
    {
        name = "Turtle Scale Breastplate",
        profession = "Leatherworking",
        skillReq = 210,
        source = "Trainer",
        outputItemId = 8189,
        avgMade = 1,
        reagents = {
            { itemId = 4304, name = "Thick Leather", count = 6 },
            { itemId = 8167, name = "Turtle Scale", count = 12 },
            { itemId = 8343, name = "Heavy Silken Thread", count = 1 },
        },
    },
    {
        name = "Turtle Scale Helm",
        profession = "Leatherworking",
        skillReq = 230,
        source = "Trainer",
        outputItemId = 8191,
        avgMade = 1,
        reagents = {
            { itemId = 4304, name = "Thick Leather", count = 14 },
            { itemId = 8167, name = "Turtle Scale", count = 24 },
            { itemId = 8343, name = "Heavy Silken Thread", count = 1 },
        },
    },
    {
        name = "Wicked Leather Bracers",
        profession = "Leatherworking",
        skillReq = 265,
        source = "Drop Pattern",
        outputItemId = 15084,
        avgMade = 1,
        reagents = {
            { itemId = 8170, name = "Rugged Leather", count = 8 },
            { itemId = 2325, name = "Black Dye", count = 1 },
            { itemId = 14341, name = "Rune Thread", count = 1 },
        },
    },
    {
        name = "Wicked Leather Headband",
        profession = "Leatherworking",
        skillReq = 280,
        source = "Drop Pattern",
        outputItemId = 15086,
        avgMade = 1,
        reagents = {
            { itemId = 8170, name = "Rugged Leather", count = 12 },
            { itemId = 2325, name = "Black Dye", count = 1 },
            { itemId = 14341, name = "Rune Thread", count = 1 },
        },
    },

    -- ==========================================
    -- ENCHANTING (Wands)
    -- ==========================================
    {
        name = "Lesser Magic Wand",
        profession = "Enchanting",
        skillReq = 10,
        source = "Trainer",
        outputItemId = 11287,
        avgMade = 1,
        reagents = {
            { itemId = 4470, name = "Simple Wood", count = 1 },
            { itemId = 10938, name = "Lesser Magic Essence", count = 1 },
        },
    },
    {
        name = "Greater Magic Wand",
        profession = "Enchanting",
        skillReq = 70,
        source = "Trainer",
        outputItemId = 11288,
        avgMade = 1,
        reagents = {
            { itemId = 4470, name = "Simple Wood", count = 1 },
            { itemId = 10938, name = "Lesser Magic Essence", count = 2 },
        },
    },
    {
        name = "Lesser Mystic Wand",
        profession = "Enchanting",
        skillReq = 155,
        source = "Trainer",
        outputItemId = 11289,
        avgMade = 1,
        reagents = {
            { itemId = 11291, name = "Star Wood", count = 1 },
            { itemId = 11134, name = "Lesser Mystic Essence", count = 1 },
        },
    },
    {
        name = "Greater Mystic Wand",
        profession = "Enchanting",
        skillReq = 175,
        source = "Trainer",
        outputItemId = 217287,
        avgMade = 1,
        reagents = {
            { itemId = 11291, name = "Star Wood", count = 1 },
            { itemId = 11134, name = "Lesser Mystic Essence", count = 1 },
            { itemId = 11137, name = "Vision Dust", count = 1 },
        },
    },
}

function PF.RecipeDatabase.GetAllBaselineRecipes()
    return BASELINE_RECIPES
end

local SKILL_LINE_ID_TO_NAME = {
    [129] = "First Aid",
    [164] = "Blacksmithing",
    [165] = "Leatherworking",
    [171] = "Alchemy",
    [182] = "Herbalism",
    [185] = "Cooking",
    [186] = "Mining",
    [197] = "Tailoring",
    [202] = "Engineering",
    [333] = "Enchanting",
    [356] = "Fishing",
    [393] = "Skinning",
    [755] = "Jewelcrafting",
    [773] = "Inscription",
}

function PF.RecipeDatabase.GetCharacterSkillRanks()
    local skills = {}
    local hasSkillData = false

    if _G.GetNumSkillLines and _G.GetSkillLineInfo then
        local okNum, numLines = pcall(_G.GetNumSkillLines)
        if okNum and type(numLines) == "number" and numLines > 0 then
            hasSkillData = true
            for i = 1, numLines do
                local okLine, skillName, isHeader, _, skillRank, _, _, skillMaxRank = pcall(_G.GetSkillLineInfo, i)
                if okLine and not isHeader and type(skillName) == "string" and type(skillRank) == "number" and skillRank > 0 then
                    local canonical = (skillName == "Smelting") and "Mining" or skillName
                    local existing = skills[canonical]
                    if not existing or skillRank > (existing.rank or 0) then
                        skills[canonical] = {
                            rank = skillRank,
                            maxRank = skillMaxRank or 300,
                            displayName = skillName,
                        }
                    end
                end
            end
        end
    end

    if _G.GetProfessions and _G.GetProfessionInfo then
        local okProfs, p1, p2, arch, fish, cook, firstAid = pcall(_G.GetProfessions)
        if okProfs then
            local foundAny = false
            -- Use a fixed numeric loop (1..6) instead of ipairs so nil slots
            -- (e.g. missing Archaeology or a single primary profession) never cut off later slots.
            local slots = { p1, p2, arch, fish, cook, firstAid }
            for slotIdx = 1, 6 do
                local idx = slots[slotIdx]
                if type(idx) == "number" then
                    local okInfo, profName, _, skillRank, skillMaxRank, _, _, skillLine = pcall(_G.GetProfessionInfo, idx)
                    if okInfo and type(skillRank) == "number" and skillRank >= 0 then
                        local canonical = (type(skillLine) == "number" and SKILL_LINE_ID_TO_NAME[skillLine])
                            or (type(profName) == "string" and profName ~= "" and profName)
                            or nil
                        if canonical == "Smelting" then
                            canonical = "Mining"
                        end
                        if canonical and canonical ~= "" then
                            foundAny = true
                            local effectiveRank = math.max(1, skillRank)
                            local existing = skills[canonical]
                            if not existing or effectiveRank > (existing.rank or 0) then
                                skills[canonical] = {
                                    rank = effectiveRank,
                                    maxRank = skillMaxRank or 300,
                                    skillLine = (type(skillLine) == "number" and skillLine > 0) and skillLine or (existing and existing.skillLine),
                                    displayName = (type(profName) == "string" and profName ~= "") and profName or canonical,
                                }
                            elseif type(skillLine) == "number" and skillLine > 0 and not existing.skillLine then
                                existing.skillLine = skillLine
                            end
                        end
                    end
                end
            end
            local loggedIn = (not _G.IsLoggedIn) or (_G.IsLoggedIn() == true)
            if foundAny or loggedIn then
                hasSkillData = true
            end
        end
    end

    return skills, hasSkillData
end

-- ============================================================================
-- Strictly WoW: Forever Leveling Recipe Registry & SkillLine Helpers
-- (Intentionally starts empty for leveling so Classic Era recipes never poison
--  WoW: Forever skillup thresholds; populated live via C_TradeSkillUI / Trainer.)
-- ============================================================================

local LEVELING_SKILL_LINE_TO_PROFESSION = {
    [129] = "First Aid",
    [164] = "Blacksmithing",
    [165] = "Leatherworking",
    [171] = "Alchemy",
    [185] = "Cooking",
    [186] = "Mining",
    [197] = "Tailoring",
    [202] = "Engineering",
    [333] = "Enchanting",
}

local PROFESSION_TO_SKILL_LINE_ID = {
    ["First Aid"]      = 129,
    ["Blacksmithing"]  = 164,
    ["Leatherworking"] = 165,
    ["Alchemy"]        = 171,
    ["Cooking"]        = 185,
    ["Mining"]         = 186,
    ["Smelting"]       = 186,
    ["Tailoring"]      = 197,
    ["Engineering"]    = 202,
    ["Enchanting"]     = 333,
}

PF.RecipeDatabase.SKILL_LINE_ID_TO_PROFESSION = LEVELING_SKILL_LINE_TO_PROFESSION
PF.RecipeDatabase.PROFESSION_TO_SKILL_LINE_ID = PROFESSION_TO_SKILL_LINE_ID

local FOREVER_RECIPES = {
    [129] = {}, [164] = {}, [165] = {}, [171] = {}, [185] = {},
    [186] = {}, [197] = {}, [202] = {}, [333] = {},
}
local FOREVER_RECIPE_BY_ID = {}
PF.RecipeDatabase.FOREVER_RECIPES = FOREVER_RECIPES

function PF.RecipeDatabase.ResolveSkillLineId(skillLineOrName)
    if type(skillLineOrName) == "number" and LEVELING_SKILL_LINE_TO_PROFESSION[skillLineOrName] then
        return skillLineOrName
    end
    if type(skillLineOrName) == "string" then
        local trimmed = skillLineOrName:match("^%s*(.-)%s*$") or ""
        if PROFESSION_TO_SKILL_LINE_ID[trimmed] then
            return PROFESSION_TO_SKILL_LINE_ID[trimmed]
        end
        local lower = trimmed:lower()
        for name, id in pairs(PROFESSION_TO_SKILL_LINE_ID) do
            if name:lower() == lower or lower:sub(-(#name + 1)) == (" " .. name:lower()) then
                return id
            end
        end
    end
    return nil
end

function PF.RecipeDatabase.GetProfessionName(skillLineOrName)
    local id = PF.RecipeDatabase.ResolveSkillLineId(skillLineOrName)
    if id then
        return LEVELING_SKILL_LINE_TO_PROFESSION[id]
    end
    if type(skillLineOrName) == "string" and skillLineOrName ~= "" then
        return skillLineOrName
    end
    return nil
end

function PF.RecipeDatabase.GetSupportedProfessions()
    local list = {}
    local order = { 164, 197, 165, 171, 202, 185, 333, 129, 186 }
    for _, id in ipairs(order) do
        table.insert(list, { skillLine = id, name = LEVELING_SKILL_LINE_TO_PROFESSION[id] })
    end
    return list
end

function PF.RecipeDatabase.RegisterForeverRecipe(rec)
    if type(rec) ~= "table" or not rec.recipeId then return false end
    local skillLine = PF.RecipeDatabase.ResolveSkillLineId(rec.skillLine or rec.profession)
    if not skillLine then return false end
    FOREVER_RECIPES[skillLine] = FOREVER_RECIPES[skillLine] or {}
    rec.skillLine = skillLine
    rec.profession = LEVELING_SKILL_LINE_TO_PROFESSION[skillLine] or rec.profession or "Crafting"
    rec.minSkill = rec.minSkill or rec.orange or 1
    rec.outputQty = rec.outputQty or 1
    FOREVER_RECIPES[skillLine][rec.recipeId] = rec
    FOREVER_RECIPE_BY_ID[rec.recipeId] = rec
    return true
end

function PF.RecipeDatabase.NormalizeReagents(reagents)
    local normalized = {}
    if type(reagents) ~= "table" then
        return normalized
    end
    if #reagents > 0 and type(reagents[1]) == "table" and reagents[1].itemId then
        for _, entry in ipairs(reagents) do
            local id = tonumber(entry.itemId)
            local qty = tonumber(entry.count or entry.qty or entry.quantity) or 0
            if id and id > 0 and qty > 0 then
                local meta = PF.VendorDatabase and PF.VendorDatabase.GetItemMetadata and PF.VendorDatabase.GetItemMetadata(id, nil, true)
                table.insert(normalized, {
                    itemId = id,
                    count = qty,
                    name = entry.name or (meta and meta.name) or string.format("Item #%d", id),
                })
            end
        end
    else
        local ids = {}
        for itemId, qty in pairs(reagents) do
            if type(itemId) == "number" and itemId > 0 and type(qty) == "number" and qty > 0 then
                table.insert(ids, itemId)
            end
        end
        table.sort(ids)
        for _, id in ipairs(ids) do
            local meta = PF.VendorDatabase and PF.VendorDatabase.GetItemMetadata and PF.VendorDatabase.GetItemMetadata(id, nil, true)
            table.insert(normalized, {
                itemId = id,
                count = reagents[id],
                name = (meta and meta.name) or string.format("Item #%d", id),
            })
        end
    end
    return normalized
end

function PF.RecipeDatabase.GetRecipesForProfession(skillLineOrName)
    local id = PF.RecipeDatabase.ResolveSkillLineId(skillLineOrName)
    if not id or not FOREVER_RECIPES[id] then
        return {}
    end
    local list = {}
    for _, rec in pairs(FOREVER_RECIPES[id]) do
        table.insert(list, rec)
    end
    table.sort(list, function(a, b)
        if (a.minSkill or 1) ~= (b.minSkill or 1) then
            return (a.minSkill or 1) < (b.minSkill or 1)
        end
        return (a.recipeId or 0) < (b.recipeId or 0)
    end)
    return list
end

function PF.RecipeDatabase.GetRecipeById(recipeId)
    return recipeId and FOREVER_RECIPE_BY_ID[recipeId] or nil
end

function PF.RecipeDatabase.GetRecipeByName(recipeName, skillLineOrName)
    if type(recipeName) ~= "string" or recipeName == "" then return nil end
    local targetLower = recipeName:lower()
    local id = skillLineOrName and PF.RecipeDatabase.ResolveSkillLineId(skillLineOrName) or nil
    if id and FOREVER_RECIPES[id] then
        for _, rec in pairs(FOREVER_RECIPES[id]) do
            if rec.name and rec.name:lower() == targetLower then
                return rec
            end
        end
    else
        for _, profRecipes in pairs(FOREVER_RECIPES) do
            for _, rec in pairs(profRecipes) do
                if rec.name and rec.name:lower() == targetLower then
                    return rec
                end
            end
        end
    end
    return nil
end

function PF.RecipeDatabase.GetRecipeByOutputItem(outputItemId, skillLineOrName)
    if not outputItemId or outputItemId <= 0 then return nil end
    local id = skillLineOrName and PF.RecipeDatabase.ResolveSkillLineId(skillLineOrName) or nil
    if id and FOREVER_RECIPES[id] then
        for _, rec in pairs(FOREVER_RECIPES[id]) do
            if rec.outputItemId == outputItemId then
                return rec
            end
        end
    else
        for _, profRecipes in pairs(FOREVER_RECIPES) do
            for _, rec in pairs(profRecipes) do
                if rec.outputItemId == outputItemId then
                    return rec
                end
            end
        end
    end
    return nil
end

function PF.RecipeDatabase.GetCharacterSkillRanksByLine()
    local skills = {}
    local hasAuthData = false

    local function RecordSkill(skillLine, name, rank, maxRank)
        local resolvedId = PF.RecipeDatabase.ResolveSkillLineId(skillLine or name)
        if not resolvedId then return end
        local canonicalName = LEVELING_SKILL_LINE_TO_PROFESSION[resolvedId]
        if not canonicalName then return end
        local existing = skills[resolvedId]
        local cleanRank = math.max(1, math.floor(tonumber(rank) or 1))
        local cleanMax = math.max(cleanRank, math.floor(tonumber(maxRank) or 75))
        if not existing or cleanRank > existing.rank then
            skills[resolvedId] = {
                skillLine = resolvedId,
                name = canonicalName,
                rank = cleanRank,
                maxRank = cleanMax,
            }
        end
    end

    if _G.GetProfessions and _G.GetProfessionInfo then
        local ok, p1, p2, arch, fish, cook, firstAid = pcall(_G.GetProfessions)
        if ok then
            local slots = { p1, p2, arch, fish, cook, firstAid }
            for i = 1, 6 do
                local idx = slots[i]
                if type(idx) == "number" then
                    local okI, pName, _, rank, maxRank, _, _, skillLine = pcall(_G.GetProfessionInfo, idx)
                    if okI and pName then
                        hasAuthData = true
                        RecordSkill(skillLine, pName, rank, maxRank)
                    end
                end
            end
        end
    end

    if _G.GetNumSkillLines and _G.GetSkillLineInfo then
        local okNum, num = pcall(_G.GetNumSkillLines)
        if okNum and type(num) == "number" and num > 0 then
            for i = 1, num do
                local okInfo, sName, isHeader, _, rank, _, _, maxRank = pcall(_G.GetSkillLineInfo, i)
                if okInfo and not isHeader and type(sName) == "string" then
                    local resolvedId = PF.RecipeDatabase.ResolveSkillLineId(sName)
                    if resolvedId then
                        hasAuthData = true
                        RecordSkill(resolvedId, sName, rank, maxRank)
                    end
                end
            end
        end
    end

    if _G.C_TradeSkillUI then
        local function ReadProfInfo(fn)
            if type(fn) ~= "function" then return end
            local okP, info = pcall(fn)
            if okP and type(info) == "table" and (info.skillLevel or 0) > 0 then
                local pid = (type(info.parentProfessionID) == "number" and info.parentProfessionID > 0) and info.parentProfessionID or info.professionID
                local pname = info.parentProfessionName or info.professionName
                RecordSkill(pid, pname, info.skillLevel, info.maxSkillLevel)
            end
        end
        ReadProfInfo(_G.C_TradeSkillUI.GetBaseProfessionInfo)
        ReadProfInfo(_G.C_TradeSkillUI.GetChildProfessionInfo)
    end
    if _G.GetTradeSkillLine then
        local okL, lineName, rank, maxRank = pcall(_G.GetTradeSkillLine)
        if okL and type(lineName) == "string" and lineName ~= "" and lineName ~= "UNKNOWN" and type(rank) == "number" and rank > 0 then
            RecordSkill(nil, lineName, rank, maxRank)
        end
    end

    local charKey = PF.GetCharacterKey and PF.GetCharacterKey()
    local saved = charKey and Profitable_DB and Profitable_DB.charSkills and Profitable_DB.charSkills[charKey]
    if type(saved) == "table" then
        for skillLine, info in pairs(saved) do
            if type(info) == "table" and not skills[skillLine] then
                RecordSkill(skillLine, info.name, info.rank, info.maxRank)
            end
        end
    end

    return skills, hasAuthData
end
