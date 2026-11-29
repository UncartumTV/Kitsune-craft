-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Items
	-----
	Every item a player can hold. Placeable blocks become items automatically
	(see Blocks.lua). Add your own items with define(...) at the bottom.

	Fields
	  Id, DisplayName, Color, MaxStack
	  Kind       "block" | "tool" | "armor" | "food" | "material"
	  Block      name of the block placed when used on a surface
	  PlaceOn    list of block names the placed block must sit on (optional)
	  ToolType   "pickaxe" | "axe" | "shovel" | "sword" | "hoe"
	  Tier       1 wooden, 2 stone, 3 iron, 4 crystal
	  Speed      mining speed multiplier when used on the right block
	  Durability uses before it breaks
	  Damage     melee damage
	  ArmorSlot  "head" | "chest" | "legs" | "feet"
	  Armor      armor points (each point = 4% less damage)
	  Food       hunger restored
	  Use        "till" (hoe) | "grow" (bone dust)
	  Short      2-4 letter label drawn on the icon
]]

local Blocks = require(script.Parent.Blocks)

local Items = {}
Items.ById = {}
Items.List = {}

local function define(id, props)
	props.Id = id
	props.DisplayName = props.DisplayName or id
	props.Color = props.Color or Color3.fromRGB(200, 200, 200)
	props.MaxStack = props.MaxStack or 64
	assert(Items.ById[id] == nil, "Duplicate item " .. id)
	Items.ById[id] = props
	table.insert(Items.List, props)
	return props
end
Items.Define = define

-- Blocks -> items -------------------------------------------------------------
for _, block in ipairs(Blocks.List) do
	if block.Item ~= false then
		define(block.Name, {
			DisplayName = block.DisplayName,
			Kind = "block",
			Block = block.Name,
			PlaceOn = block.PlaceOn,
			Color = block.Color,
		})
	end
end

-- Materials -------------------------------------------------------------------
define("stick", { DisplayName = "Stick", Kind = "material", Color = Color3.fromRGB(150, 110, 60), Short = "Stk" })
define("coal", { DisplayName = "Coal", Kind = "material", Color = Color3.fromRGB(40, 40, 44), Short = "Coal" })
define("iron_ingot", { DisplayName = "Iron Ingot", Kind = "material", Color = Color3.fromRGB(214, 214, 220), Short = "Fe" })
define("crystal", { DisplayName = "Crystal", Kind = "material", Color = Color3.fromRGB(90, 230, 230), Short = "Cry" })
define("leather", { DisplayName = "Leather", Kind = "material", Color = Color3.fromRGB(150, 92, 52), Short = "Lth" })
define("bone", { DisplayName = "Bone", Kind = "material", Color = Color3.fromRGB(232, 228, 210), Short = "Bone" })
define("bone_dust", { DisplayName = "Bone Dust", Kind = "material", Color = Color3.fromRGB(245, 245, 240), Short = "Dust", Use = "grow" })
define("wheat", { DisplayName = "Wheat", Kind = "material", Color = Color3.fromRGB(220, 186, 80), Short = "Wht" })
define("seeds", {
	DisplayName = "Seeds", Kind = "block", Block = "wheat_0", PlaceOn = { "farmland" },
	Color = Color3.fromRGB(120, 170, 60), Short = "Sd",
})

-- Food ------------------------------------------------------------------------
define("apple", { DisplayName = "Apple", Kind = "food", Food = 4, Color = Color3.fromRGB(210, 40, 40), Short = "Apl" })
define("bread", { DisplayName = "Bread", Kind = "food", Food = 5, Color = Color3.fromRGB(196, 140, 70), Short = "Brd" })
define("raw_meat", { DisplayName = "Raw Meat", Kind = "food", Food = 3, Color = Color3.fromRGB(220, 110, 110), Short = "Raw" })
define("cooked_meat", { DisplayName = "Cooked Meat", Kind = "food", Food = 8, Color = Color3.fromRGB(150, 80, 50), Short = "Ckd" })

-- Tools -----------------------------------------------------------------------
Items.Tiers = {
	{ Key = "wooden", Name = "Wooden", Tier = 1, Speed = 2, Durability = 60, Material = "planks", Color = Color3.fromRGB(176, 138, 84) },
	{ Key = "stone", Name = "Stone", Tier = 2, Speed = 4, Durability = 132, Material = "cobblestone", Color = Color3.fromRGB(130, 130, 134) },
	{ Key = "iron", Name = "Iron", Tier = 3, Speed = 6, Durability = 251, Material = "iron_ingot", Color = Color3.fromRGB(214, 214, 220) },
	{ Key = "crystal", Name = "Crystal", Tier = 4, Speed = 8, Durability = 1562, Material = "crystal", Color = Color3.fromRGB(90, 230, 230) },
}

Items.ToolTypes = {
	pickaxe = { Name = "Pickaxe", Short = "Pick", Damage = function(t) return 1 + t end },
	axe = { Name = "Axe", Short = "Axe", Damage = function(t) return 2 + t end },
	shovel = { Name = "Shovel", Short = "Shvl", Damage = function(t) return 1 + math.floor(t / 2) end },
	sword = { Name = "Sword", Short = "Swrd", Damage = function(t) return 3 + t end },
	hoe = { Name = "Hoe", Short = "Hoe", Damage = function() return 1 end },
}

for _, tier in ipairs(Items.Tiers) do
	for toolType, info in pairs(Items.ToolTypes) do
		define(tier.Key .. "_" .. toolType, {
			DisplayName = tier.Name .. " " .. info.Name,
			Kind = "tool",
			ToolType = toolType,
			Tier = tier.Tier,
			Speed = tier.Speed,
			Durability = tier.Durability,
			Damage = info.Damage(tier.Tier),
			Use = toolType == "hoe" and "till" or nil,
			MaxStack = 1,
			Color = tier.Color,
			Short = info.Short,
		})
	end
end

-- Armor -----------------------------------------------------------------------
Items.ArmorSets = {
	{ Key = "leather", Name = "Leather", Material = "leather", Points = { head = 1, chest = 3, legs = 2, feet = 1 }, Durability = 80, Color = Color3.fromRGB(150, 92, 52) },
	{ Key = "iron", Name = "Iron", Material = "iron_ingot", Points = { head = 2, chest = 6, legs = 5, feet = 2 }, Durability = 240, Color = Color3.fromRGB(214, 214, 220) },
	{ Key = "crystal", Name = "Crystal", Material = "crystal", Points = { head = 3, chest = 8, legs = 6, feet = 3 }, Durability = 520, Color = Color3.fromRGB(90, 230, 230) },
}
Items.ArmorPieces = {
	{ Slot = "head", Key = "helmet", Name = "Helmet", Short = "Helm", Cost = 5 },
	{ Slot = "chest", Key = "chestplate", Name = "Chestplate", Short = "Chst", Cost = 8 },
	{ Slot = "legs", Key = "leggings", Name = "Leggings", Short = "Legs", Cost = 7 },
	{ Slot = "feet", Key = "boots", Name = "Boots", Short = "Boot", Cost = 4 },
}

for _, set in ipairs(Items.ArmorSets) do
	for _, piece in ipairs(Items.ArmorPieces) do
		define(set.Key .. "_" .. piece.Key, {
			DisplayName = set.Name .. " " .. piece.Name,
			Kind = "armor",
			ArmorSlot = piece.Slot,
			Armor = set.Points[piece.Slot],
			Durability = set.Durability,
			MaxStack = 1,
			Color = set.Color,
			Short = piece.Short,
		})
	end
end

-- Your custom items go here ---------------------------------------------------
-- define("magic_feather", { DisplayName = "Magic Feather", Kind = "material", Color = Color3.fromRGB(255, 220, 255), Short = "Fthr" })

function Items.Get(id)
	return Items.ById[id]
end

return Items
