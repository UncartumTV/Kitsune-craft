-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Farming
	-------
	Crops (wheat_0 -> wheat_3) and saplings grow over time while a player is nearby.
	Bone dust makes them grow instantly.
	Hoe + dirt/grass = farmland. Seeds go on farmland.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Blocks = require(Shared.Blocks)
local Voxel = require(Shared.Voxel)

local Services = script.Parent
local WorldService = require(Services.WorldService)
local WorldGen = require(Services.WorldGen)

local Farming = {}

local F = Config.Farming
local SAPLING = Blocks.IdOf("sapling")
local FARMLAND = Blocks.IdOf("farmland")
local growing = {} -- ["x,y,z"] = { x, y, z }

local function isGrower(id)
	local block = Blocks.ById[id]
	return block and ((block.Crop and block.Crop.Next) or id == SAPLING)
end

local function track(x, y, z, id)
	local key = Voxel.BlockKey(x, y, z)
	if isGrower(id) then
		growing[key] = { x, y, z }
	else
		growing[key] = nil
	end
end

function Farming.GrowTree(x, y, z)
	local rng = Random.new()
	local height = rng:NextInteger(4, 6)
	local shape = WorldGen.TreeShape(height, function()
		return rng:NextNumber()
	end)
	WorldService.SetBlock(x, y, z, Blocks.IdOf("log"))
	for _, b in ipairs(shape) do
		local bx, by, bz = x + b[1], y - 1 + b[2], z + b[3]
		local current = WorldService.GetBlock(bx, by, bz)
		if current == 0 or (b[4] == "log" and current == SAPLING) then
			WorldService.SetBlock(bx, by, bz, Blocks.IdOf(b[4]))
		end
	end
end

-- Advance one stage. Returns true if something grew.
function Farming.Grow(x, y, z)
	local id = WorldService.GetBlock(x, y, z)
	local block = Blocks.ById[id]
	if not block then return false end
	if id == SAPLING then
		Farming.GrowTree(x, y, z)
		return true
	end
	if block.Crop and block.Crop.Next then
		WorldService.SetBlock(x, y, z, Blocks.IdOf(block.Crop.Next))
		return true
	end
	return false
end

function Farming.Start()
	WorldService.OnBlockChanged(function(x, y, z, _, newId)
		track(x, y, z, newId)
	end)
	-- crops only exist as player edits, so scanning a chunk's edits finds them all
	WorldService.OnChunkLoaded(function(chunk, edits)
		if not edits then return end
		for index, id in pairs(edits) do
			if isGrower(id) then
				local lx, y, lz = Voxel.FromIndex(index)
				track(chunk.X * Voxel.ChunkSize + lx, y, chunk.Z * Voxel.ChunkSize + lz, id)
			end
		end
	end)

	task.spawn(function()
		local rng = Random.new()
		while true do
			task.wait(F.TickInterval)
			for key, pos in pairs(growing) do
				local x, y, z = pos[1], pos[2], pos[3]
				if WorldService.IsRendered(x, z) then
					local id = WorldService.PeekBlock(x, y, z)
					if not isGrower(id) then
						growing[key] = nil
					else
						local chance = id == SAPLING and F.SaplingGrowChance or F.CropGrowChance
						local soilOk = id == SAPLING or WorldService.PeekBlock(x, y - 1, z) == FARMLAND
						if soilOk and rng:NextNumber() < chance then
							Farming.Grow(x, y, z)
						end
					end
				end
			end
		end
	end)
end

return Farming
