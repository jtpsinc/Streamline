-- Streamline: profession shopping list. With a profession window open, /sl shopping lists the
-- recipes that can still raise your skill (orange, then yellow), the materials each needs, how many
-- you have (bags and bank) and how many your other characters have.
local _, ns = ...

local GetItemCount = (C_Item and C_Item.GetItemCount) or GetItemCount
local MAX_RECIPES = 8
local professionOpen = false

ns.On("TRADE_SKILL_SHOW", function() professionOpen = true end)
ns.On("TRADE_SKILL_CLOSE", function() professionOpen = false end)

-- Each recipe: { name, color = "orange"|"yellow", reagents = { { itemID, name, need } } }
local function RecipesClassic()
    local list = {}
    for i = 1, (GetNumTradeSkills() or 0) do
        local name, kind = GetTradeSkillInfo(i)
        if name and (kind == "optimal" or kind == "medium") then
            local recipe = { name = name, color = kind == "optimal" and "orange" or "yellow", reagents = {} }
            for r = 1, (GetTradeSkillNumReagents(i) or 0) do
                local rName, _, need = GetTradeSkillReagentInfo(i, r)
                local link = GetTradeSkillReagentItemLink and GetTradeSkillReagentItemLink(i, r)
                recipe.reagents[#recipe.reagents + 1] = { itemID = ns.ItemIDFromLink(link), name = rName, need = need or 1 }
            end
            list[#list + 1] = recipe
        end
    end
    return list
end

local function RecipesModern()
    local T = C_TradeSkillUI
    local OPTIMAL = Enum and Enum.TradeskillRelativeDifficulty and Enum.TradeskillRelativeDifficulty.Optimal or 0
    local MEDIUM = Enum and Enum.TradeskillRelativeDifficulty and Enum.TradeskillRelativeDifficulty.Medium or 1
    local BASIC = Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic or 1
    local list = {}
    for _, recipeID in ipairs(T.GetAllRecipeIDs() or {}) do
        local info = T.GetRecipeInfo(recipeID)
        if info and info.learned and (info.relativeDifficulty == OPTIMAL or info.relativeDifficulty == MEDIUM) then
            local recipe = { name = info.name, color = info.relativeDifficulty == OPTIMAL and "orange" or "yellow", reagents = {} }
            local schematic = T.GetRecipeSchematic and T.GetRecipeSchematic(recipeID, false)
            for _, slot in ipairs(schematic and schematic.reagentSlotSchematics or {}) do
                local first = slot.reagents and slot.reagents[1]
                if slot.reagentType == BASIC and first and first.itemID then
                    local name = ns.GetItemInfo(first.itemID)
                    recipe.reagents[#recipe.reagents + 1] = { itemID = first.itemID, name = name, need = slot.quantityRequired or 1 }
                end
            end
            list[#list + 1] = recipe
        end
    end
    return list
end

local function Recipes()
    if GetNumTradeSkills and (GetNumTradeSkills() or 0) > 0 then return RecipesClassic() end
    if C_TradeSkillUI and C_TradeSkillUI.GetAllRecipeIDs then return RecipesModern() end
    return {}
end

function ns.ShoppingCommand()
    if not professionOpen then
        ns.Print("Open a profession window first, then type /sl shopping.", true)
        return
    end
    local ok, recipes = pcall(Recipes)
    if not ok then
        ns.Print("Couldn't read this profession window in this game version.", true)
        return
    end
    if #recipes == 0 then
        ns.Print("No recipes in this profession can raise your skill right now. Visit a trainer for new ones.", true)
        return
    end
    table.sort(recipes, function(a, b)
        if a.color ~= b.color then return a.color == "orange" end
        return a.name < b.name
    end)

    ns.Print("recipes that can raise your skill (orange = always, yellow = usually):", true)
    local totals = {} -- each material once, however many of these recipes use it: { name, need, have }
    for i = 1, math.min(MAX_RECIPES, #recipes) do
        local recipe = recipes[i]
        local parts = {}
        for _, r in ipairs(recipe.reagents) do
            local have = r.itemID and (GetItemCount(r.itemID, true) or 0) or 0
            local alts = r.itemID and ns.AltCount and ns.AltCount(r.itemID) or 0
            local color = have >= r.need and "|cff33ff33" or "|cffff5555"
            parts[#parts + 1] = ("%s%s %d/%d|r%s"):format(color, r.name or "?", have, r.need,
                alts > 0 and (" (alts have " .. alts .. ")") or "")
            local key = r.itemID or r.name or "?"
            totals[key] = totals[key] or { name = r.name or "?", need = 0, have = have }
            totals[key].need = totals[key].need + r.need
        end
        DEFAULT_CHAT_FRAME:AddMessage(("   %s%s|r: %s"):format(
            recipe.color == "orange" and "|cffff8040" or "|cffffff00", recipe.name, table.concat(parts, ", ")))
    end
    if #recipes > MAX_RECIPES then
        DEFAULT_CHAT_FRAME:AddMessage(("   ...and %d more."):format(#recipes - MAX_RECIPES))
    end

    local list = {}
    for _, m in pairs(totals) do
        if m.need > m.have then list[#list + 1] = ("%dx %s"):format(m.need - m.have, m.name) end
    end
    table.sort(list)
    if #list > 0 then
        DEFAULT_CHAT_FRAME:AddMessage("   To craft all of these once, you still need: " .. table.concat(list, ", ") .. ".")
    else
        DEFAULT_CHAT_FRAME:AddMessage("   You have everything to craft all of these once.")
    end
end
