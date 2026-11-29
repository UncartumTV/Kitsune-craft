-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Recipes
	-------
	Station = nil         craft anywhere (from the inventory screen)
	Station = "workbench" stand within 4 blocks of a Workbench
	Station = "furnace"   stand within 4 blocks of a Furnace

	Add a recipe:
	  add({ Output = "glass", Count = 1, Inputs = { sand = 1, coal = 1 }, Station = "furnace" })
]]

local Items = require(script.Parent.Items)

local Recipes = {}
Recipes.List = {}
Recipes.ById = {}

local function add(recipe)
	recipe.Count = recipe.Count or 1
	recipe.Id = recipe.Id or (recipe.Output .. "_" .. (recipe.Station or "hand") .. "_" .. (#Recipes.List + 1))
	assert(Items.Get(recipe.Output), "Recipe output is not an item: " .. recipe.Output)
	for input in pairs(recipe.Inputs) do
		assert(Items.Get(input), "Recipe input is not an item: " .. input)
	end
	table.insert(Recipes.List, recipe)
	Recipes.ById[recipe.Id] = recipe
	return recipe
end
Recipes.Add = add

-- Basics (no station) ---------------------------------------------------------
add({ Output = "planks", Count = 4, Inputs = { log = 1 } })
add({ Output = "stick", Count = 4, Inputs = { planks = 2 } })
add({ Output = "workbench", Count = 1, Inputs = { planks = 4 } })
add({ Output = "torch", Count = 4, Inputs = { stick = 1, coal = 1 } })
add({ Output = "bone_dust", Count = 3, Inputs = { bone = 1 } })
add({ Output = "bread", Count = 1, Inputs = { wheat = 3 } })

-- Workbench -------------------------------------------------------------------
add({ Output = "furnace", Count = 1, Inputs = { cobblestone = 8 }, Station = "workbench" })
add({ Output = "stone_bricks", Count = 4, Inputs = { stone = 4 }, Station = "workbench" })

-- Tools for every tier
local toolCosts = {
	pickaxe = 3, axe = 3, shovel = 1, sword = 2, hoe = 2,
}
local stickCosts = {
	pickaxe = 2, axe = 2, shovel = 2, sword = 1, hoe = 2,
}
for _, tier in ipairs(Items.Tiers) do
	for toolType, cost in pairs(toolCosts) do
		add({
			Output = tier.Key .. "_" .. toolType,
			Inputs = { [tier.Material] = cost, stick = stickCosts[toolType] },
			Station = "workbench",
		})
	end
end

-- Armor for every set
for _, set in ipairs(Items.ArmorSets) do
	for _, piece in ipairs(Items.ArmorPieces) do
		add({
			Output = set.Key .. "_" .. piece.Key,
			Inputs = { [set.Material] = piece.Cost },
			Station = "workbench",
		})
	end
end

-- Furnace (smelting uses coal as fuel) ----------------------------------------
add({ Output = "iron_ingot", Inputs = { iron_ore = 1, coal = 1 }, Station = "furnace" })
add({ Output = "glass", Inputs = { sand = 1, coal = 1 }, Station = "furnace" })
add({ Output = "stone", Inputs = { cobblestone = 1, coal = 1 }, Station = "furnace" })
add({ Output = "cooked_meat", Inputs = { raw_meat = 1, coal = 1 }, Station = "furnace" })
add({ Output = "coal", Inputs = { log = 2 }, Station = "furnace" }) -- charcoal, so coal never runs out

table.sort(Recipes.List, function(a, b)
	local order = { hand = 1, workbench = 2, furnace = 3 }
	local sa, sb = order[a.Station or "hand"], order[b.Station or "hand"]
	if sa ~= sb then return sa < sb end
	return Items.Get(a.Output).DisplayName < Items.Get(b.Output).DisplayName
end)

-- Is this recipe usable at the given station? (nil station = hand)
function Recipes.AvailableAt(recipe, station)
	if recipe.Station == nil then return true end
	return recipe.Station == station
end

return Recipes
