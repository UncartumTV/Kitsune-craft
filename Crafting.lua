-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Crafting
	--------
	The client asks "craft recipe X, N times". The server checks the recipe,
	the station (workbench/furnace nearby) and the ingredients.
	Recipes live in ReplicatedStorage.Shared.Recipes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Blocks = require(Shared.Blocks)
local Items = require(Shared.Items)
local Recipes = require(Shared.Recipes)
local Voxel = require(Shared.Voxel)
local Net = require(Shared.Net)

local Services = script.Parent
local Inventory = require(Services.Inventory)
local WorldService = require(Services.WorldService)
local ItemDrops = require(Services.ItemDrops)

local Crafting = {}

local STATION_RANGE = 4

function Crafting.IsNearStation(player, station)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then return false end
	local px, py, pz = Voxel.ToBlock(root.Position)
	for x = px - STATION_RANGE, px + STATION_RANGE do
		for y = py - STATION_RANGE, py + STATION_RANGE do
			for z = pz - STATION_RANGE, pz + STATION_RANGE do
				local id = WorldService.PeekBlock(x, y, z)
				local block = id and Blocks.ById[id]
				if block and block.Station == station then
					return true
				end
			end
		end
	end
	return false
end

function Crafting.Craft(player, recipeId, times)
	local recipe = type(recipeId) == "string" and Recipes.ById[recipeId]
	if not recipe then return end
	if type(times) ~= "number" or times ~= math.floor(times) then times = 1 end
	times = math.clamp(times, 1, 64)

	if recipe.Station and not Crafting.IsNearStation(player, recipe.Station) then
		Net.Fire(player, "Notify", "You need to be near a " .. Blocks.ByName[recipe.Station].DisplayName .. ".", "error")
		return
	end

	local crafted = 0
	for _ = 1, times do
		for input, amount in pairs(recipe.Inputs) do
			if Inventory.Count(player, input) < amount then
				if crafted == 0 then
					Net.Fire(player, "Notify", "Missing " .. Items.Get(input).DisplayName .. ".", "error")
				end
				return crafted
			end
		end
		for input, amount in pairs(recipe.Inputs) do
			Inventory.Remove(player, input, amount)
		end
		local left = Inventory.Add(player, recipe.Output, recipe.Count)
		if left > 0 then
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if root then
				ItemDrops.Spawn(recipe.Output, left, root.Position + Vector3.new(0, 2, 0))
			end
		end
		crafted += 1
	end
	return crafted
end

function Crafting.Start()
	Net.On("Craft", Crafting.Craft, 8)
end

return Crafting
