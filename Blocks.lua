-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Blocks
	------
	Every block type in the world. Ids are saved with the world, so NEVER change
	or reuse an existing Id. To add a block, give it the next free number.

	Fields
	  Id           number 1-255 (saved in world data)
	  Name         internal name, also the item name when the block is placeable
	  DisplayName  shown in the UI
	  Color        Color3
	  Material     Enum.Material
	  Transparency 0-1
	  Solid        players collide with it
	  Cull         hides the faces of blocks behind it (false for see-through blocks)
	  Hardness     seconds-ish to break by hand; -1 = unbreakable
	  Tool         "pickaxe" | "axe" | "shovel" | nil (the tool that mines it faster)
	  Tier         minimum tool tier needed to get drops (0 = anything works)
	  Drops        list of { Item, Min, Max, Chance } (default: drops itself)
	  Size         Vector3 scale for small blocks like crops and torches
	  NeedsSupport breaks when the block below is removed
	  Replaceable  placing a block here replaces it (water)
	  Station      "workbench" | "furnace" opens crafting when clicked
	  Light        { Brightness, Range, Color } adds a PointLight
	  Item         false = no item for this block (can't be held or placed)
]]

local Blocks = {}
Blocks.ById = {}
Blocks.ByName = {}
Blocks.List = {}

local function define(id, name, props)
	props.Id = id
	props.Name = name
	props.DisplayName = props.DisplayName or name
	props.Color = props.Color or Color3.fromRGB(255, 255, 255)
	props.Material = props.Material or Enum.Material.SmoothPlastic
	props.Transparency = props.Transparency or 0
	if props.Solid == nil then props.Solid = true end
	if props.Cull == nil then props.Cull = true end
	props.Hardness = props.Hardness or 1
	props.Tier = props.Tier or 0
	if props.Drops == nil then
		props.Drops = { { Item = name, Min = 1, Max = 1, Chance = 1 } }
	end
	assert(Blocks.ById[id] == nil, "Duplicate block id " .. id)
	Blocks.ById[id] = props
	Blocks.ByName[name] = props
	table.insert(Blocks.List, props)
	return props
end

Blocks.AIR = 0

define(1, "grass_block", {
	DisplayName = "Grass Block",
	Color = Color3.fromRGB(96, 164, 58), Material = Enum.Material.Grass,
	Hardness = 0.6, Tool = "shovel",
	Drops = { { Item = "dirt", Min = 1, Max = 1, Chance = 1 }, { Item = "seeds", Min = 1, Max = 1, Chance = 0.12 } },
})
define(2, "dirt", {
	DisplayName = "Dirt", Color = Color3.fromRGB(128, 90, 62), Material = Enum.Material.Ground,
	Hardness = 0.5, Tool = "shovel",
})
define(3, "stone", {
	DisplayName = "Stone", Color = Color3.fromRGB(122, 122, 126), Material = Enum.Material.Slate,
	Hardness = 1.5, Tool = "pickaxe", Tier = 1,
	Drops = { { Item = "cobblestone", Min = 1, Max = 1, Chance = 1 } },
})
define(4, "cobblestone", {
	DisplayName = "Cobblestone", Color = Color3.fromRGB(104, 104, 108), Material = Enum.Material.Cobblestone,
	Hardness = 2, Tool = "pickaxe", Tier = 1,
})
define(5, "sand", {
	DisplayName = "Sand", Color = Color3.fromRGB(222, 208, 160), Material = Enum.Material.Sand,
	Hardness = 0.5, Tool = "shovel",
})
define(6, "log", {
	DisplayName = "Log", Color = Color3.fromRGB(104, 76, 44), Material = Enum.Material.Wood,
	Hardness = 2, Tool = "axe",
})
define(7, "leaves", {
	DisplayName = "Leaves", Color = Color3.fromRGB(58, 128, 48), Material = Enum.Material.LeafyGrass,
	Hardness = 0.2,
	Drops = { { Item = "sapling", Min = 1, Max = 1, Chance = 0.08 }, { Item = "apple", Min = 1, Max = 1, Chance = 0.04 } },
})
define(8, "planks", {
	DisplayName = "Planks", Color = Color3.fromRGB(176, 138, 84), Material = Enum.Material.WoodPlanks,
	Hardness = 2, Tool = "axe",
})
define(9, "water", {
	DisplayName = "Water", Color = Color3.fromRGB(44, 104, 214), Material = Enum.Material.Glass,
	Transparency = 0.45, Solid = false, Cull = false, Hardness = -1, Replaceable = true,
	Drops = {}, Item = false,
})
define(10, "bedrock", {
	DisplayName = "Bedrock", Color = Color3.fromRGB(46, 46, 50), Material = Enum.Material.Basalt,
	Hardness = -1, Drops = {}, Item = false,
})
define(11, "coal_ore", {
	DisplayName = "Coal Ore", Color = Color3.fromRGB(70, 70, 74), Material = Enum.Material.Granite,
	Hardness = 3, Tool = "pickaxe", Tier = 1,
	Drops = { { Item = "coal", Min = 1, Max = 1, Chance = 1 } },
})
define(12, "iron_ore", {
	DisplayName = "Iron Ore", Color = Color3.fromRGB(190, 150, 118), Material = Enum.Material.Granite,
	Hardness = 3, Tool = "pickaxe", Tier = 2,
})
define(13, "crystal_ore", {
	DisplayName = "Crystal Ore", Color = Color3.fromRGB(96, 214, 220), Material = Enum.Material.Granite,
	Hardness = 3, Tool = "pickaxe", Tier = 3,
	Drops = { { Item = "crystal", Min = 1, Max = 1, Chance = 1 } },
})
define(14, "workbench", {
	DisplayName = "Workbench", Color = Color3.fromRGB(150, 98, 56), Material = Enum.Material.WoodPlanks,
	Hardness = 2.5, Tool = "axe", Station = "workbench",
})
define(15, "furnace", {
	DisplayName = "Furnace", Color = Color3.fromRGB(88, 88, 92), Material = Enum.Material.Cobblestone,
	Hardness = 3.5, Tool = "pickaxe", Tier = 1, Station = "furnace",
	Light = { Brightness = 0.6, Range = 10, Color = Color3.fromRGB(255, 150, 60) },
})
define(16, "glass", {
	DisplayName = "Glass", Color = Color3.fromRGB(200, 232, 255), Material = Enum.Material.Glass,
	Transparency = 0.6, Cull = false, Hardness = 0.3, Drops = {},
})
define(17, "farmland", {
	DisplayName = "Farmland", Color = Color3.fromRGB(96, 64, 40), Material = Enum.Material.Ground,
	Hardness = 0.6, Tool = "shovel",
	Drops = { { Item = "dirt", Min = 1, Max = 1, Chance = 1 } }, Item = false,
})

-- Crops: four growth stages. Only the last stage drops wheat.
local cropColors = {
	Color3.fromRGB(90, 190, 70), Color3.fromRGB(120, 190, 60),
	Color3.fromRGB(170, 180, 60), Color3.fromRGB(214, 180, 70),
}
for stage = 0, 3 do
	define(18 + stage, "wheat_" .. stage, {
		DisplayName = "Wheat", Color = cropColors[stage + 1], Material = Enum.Material.Grass,
		Solid = false, Cull = false, Hardness = 0, NeedsSupport = true, Item = false,
		Size = Vector3.new(0.8, 0.25 + stage * 0.22, 0.8),
		Crop = { Stage = stage, Next = stage < 3 and ("wheat_" .. (stage + 1)) or nil },
		Drops = stage == 3
			and { { Item = "wheat", Min = 1, Max = 1, Chance = 1 }, { Item = "seeds", Min = 1, Max = 2, Chance = 1 } }
			or { { Item = "seeds", Min = 1, Max = 1, Chance = 1 } },
	})
end

define(22, "sapling", {
	DisplayName = "Sapling", Color = Color3.fromRGB(70, 150, 50), Material = Enum.Material.LeafyGrass,
	Solid = false, Cull = false, Hardness = 0, NeedsSupport = true,
	Size = Vector3.new(0.5, 0.7, 0.5),
	PlaceOn = { "grass_block", "dirt", "farmland" },
})
define(23, "torch", {
	DisplayName = "Torch", Color = Color3.fromRGB(255, 176, 64), Material = Enum.Material.Neon,
	Solid = false, Cull = false, Hardness = 0, NeedsSupport = true,
	Size = Vector3.new(0.2, 0.6, 0.2),
	Light = { Brightness = 1.4, Range = 18, Color = Color3.fromRGB(255, 190, 110) },
})
define(24, "stone_bricks", {
	DisplayName = "Stone Bricks", Color = Color3.fromRGB(128, 128, 132), Material = Enum.Material.Brick,
	Hardness = 2, Tool = "pickaxe", Tier = 1,
})

function Blocks.Get(idOrName)
	if type(idOrName) == "number" then
		return Blocks.ById[idOrName]
	end
	return Blocks.ByName[idOrName]
end

function Blocks.IdOf(name)
	local b = Blocks.ByName[name]
	return b and b.Id or nil
end

return Blocks
