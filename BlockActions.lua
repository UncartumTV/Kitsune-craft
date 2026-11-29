-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	BlockActions
	------------
	Server side of mining, placing and using items on blocks.
	Every request is checked: reach, mining time, tool tier, spawn protection,
	game rules and whether the player actually has the item.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Blocks = require(Shared.Blocks)
local Items = require(Shared.Items)
local Rules = require(Shared.Rules)
local Voxel = require(Shared.Voxel)
local Net = require(Shared.Net)

local Services = script.Parent
local WorldService = require(Services.WorldService)
local Inventory = require(Services.Inventory)
local ItemDrops = require(Services.ItemDrops)
local Survival = require(Services.Survival)
local Farming = require(Services.Farming)
local Permissions = require(Services.Permissions)

local BlockActions = {}

local G = Config.Gameplay
local B = Voxel.BlockSize
local mining = {}    -- [player] = { x, y, z, started }
local lastBreak = {}

Players.PlayerRemoving:Connect(function(player)
	mining[player] = nil
	lastBreak[player] = nil
end)

local function isInt(...)
	for i = 1, select("#", ...) do
		if not Voxel.IsInt((select(i, ...))) then return false end
	end
	return true
end

local function gamemode(player)
	return player:GetAttribute("Gamemode") or G.DefaultGamemode
end

local function aliveRoot(player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if hum and root and hum.Health > 0 then
		return root, hum
	end
	return nil
end

local function inReach(player, x, y, z)
	local root = aliveRoot(player)
	if not root then return false end
	local reach = (gamemode(player) == "creative" and G.CreativeReach or G.Reach) + 1.5
	local eye = root.Position + Vector3.new(0, 1.5, 0)
	return (Voxel.ToWorld(x, y, z) - eye).Magnitude <= reach * B
end

local function isProtected(player, x, z)
	local r = G.SpawnProtectionRadius
	if r <= 0 or Permissions.GetLevel(player) >= 1 then return false end
	local s = WorldService.SpawnBlock
	return math.abs(x - s[1]) <= r and math.abs(z - s[3]) <= r
end

-- Does a solid block at (x, y, z) overlap any character or mob?
local function blockedByEntity(x, y, z)
	local min = Vector3.new(x, y, z) * B
	local max = min + Vector3.one * B
	local function overlaps(model)
		local root = model:FindFirstChild("HumanoidRootPart")
		local hum = model:FindFirstChildOfClass("Humanoid")
		if not root or not hum or hum.Health <= 0 then return false end
		local p = root.Position
		local feet = p.Y - root.Size.Y / 2 - hum.HipHeight
		local head = p.Y + root.Size.Y / 2 + 1.5
		local r = 1
		return p.X + r > min.X and p.X - r < max.X and p.Z + r > min.Z and p.Z - r < max.Z
			and head > min.Y and feet < max.Y - 0.05
	end
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character and overlaps(player.Character) then return true end
	end
	local entities = workspace.World:FindFirstChild("Entities")
	for _, mob in ipairs(entities and entities:GetChildren() or {}) do
		if overlaps(mob) then return true end
	end
	return false
end

local function giveDrops(player, block, item, x, y, z)
	if not Rules.CanHarvest(block, item) then return end
	local rng = Random.new()
	for _, drop in ipairs(block.Drops) do
		if rng:NextNumber() <= drop.Chance then
			local count = rng:NextInteger(drop.Min, drop.Max)
			if count > 0 then
				if G.DirectPickup then
					local left = Inventory.Add(player, drop.Item, count)
					if left > 0 then ItemDrops.Spawn(drop.Item, left, Voxel.ToWorld(x, y, z)) end
				else
					ItemDrops.Spawn(drop.Item, count, Voxel.ToWorld(x, y, z))
				end
			end
		end
	end
end

-- Remove a block (with drops) and anything resting on top that needs support
local function breakAt(player, x, y, z, withDrops)
	local id = WorldService.GetBlock(x, y, z)
	local block = Blocks.ById[id]
	if not block then return end
	WorldService.SetBlock(x, y, z, 0)
	Net.FireAll("BlockFX", Voxel.ToWorld(x, y, z), block.Color)
	if withDrops then
		local _, item = Inventory.GetHeld(player)
		giveDrops(player, block, item, x, y, z)
	end
	local above = WorldService.GetBlock(x, y + 1, z)
	local aboveBlock = Blocks.ById[above]
	if aboveBlock and aboveBlock.NeedsSupport then
		breakAt(player, x, y + 1, z, withDrops)
	end
end

local function startMining(player, x, y, z)
	if not isInt(x, y, z) then return end
	mining[player] = { x, y, z, os.clock() }
end

local function breakBlock(player, x, y, z)
	if not isInt(x, y, z) then return end
	if not G.AllowBreaking and Permissions.GetLevel(player) < 1 then return end
	if not inReach(player, x, y, z) then return end
	if isProtected(player, x, z) then
		Net.Fire(player, "Notify", "Spawn is protected.", "error")
		return
	end

	local id = WorldService.GetBlock(x, y, z)
	local block = Blocks.ById[id]
	if id == 0 or not block or block.Hardness < 0 then return end

	local mode = gamemode(player)
	local _, item = Inventory.GetHeld(player)
	local now = os.clock()
	if mode == "creative" then
		if now - (lastBreak[player] or 0) < 0.12 then return end
	else
		local needed = Rules.BreakTime(block, item, mode)
		local m = mining[player]
		-- allow for network delay, but no instant-mining
		if not m or m[1] ~= x or m[2] ~= y or m[3] ~= z or now - m[4] < needed * 0.75 - 0.15 then
			return
		end
	end
	lastBreak[player] = now
	mining[player] = nil

	breakAt(player, x, y, z, mode ~= "creative")
	if mode ~= "creative" and item and item.Kind == "tool" and block.Hardness > 0 then
		Inventory.DamageHeld(player, item.ToolType == "sword" and 2 or 1)
	end
end

local function canPlaceOn(itemOrBlock, belowId)
	local list = itemOrBlock.PlaceOn
	if not list then return true end
	local below = Blocks.ById[belowId]
	if not below then return false end
	for _, name in ipairs(list) do
		if below.Name == name then return true end
	end
	return false
end

local function place(player, item, x, y, z, fx, fy, fz)
	local px, py, pz = x + fx, y + fy, z + fz
	if py <= 0 or py >= Voxel.Height then return end
	if not G.AllowPlacing and Permissions.GetLevel(player) < 1 then return end
	if not inReach(player, px, py, pz) then return end
	if isProtected(player, px, pz) then
		Net.Fire(player, "Notify", "Spawn is protected.", "error")
		return
	end

	local current = Blocks.ById[WorldService.GetBlock(px, py, pz)]
	if current and not current.Replaceable then return end

	local block = Blocks.ByName[item.Block]
	if not block then return end
	local belowId = WorldService.GetBlock(px, py - 1, pz)
	if not canPlaceOn(item, belowId) then return end
	if block.NeedsSupport then
		local below = Blocks.ById[belowId]
		if not below or not below.Solid then return end
	end
	if block.Solid and blockedByEntity(px, py, pz) then return end

	if not Inventory.ConsumeHeld(player, 1) then return end
	WorldService.SetBlock(px, py, pz, block.Id)
end

-- Right click: eat, till, grow or place
local function interact(player, x, y, z, fx, fy, fz)
	local stack, item = Inventory.GetHeld(player)
	if not stack or not item then return end
	if not aliveRoot(player) then return end

	if item.Kind == "food" then
		Survival.Eat(player, item)
		return
	end

	if x == nil then return end
	if not isInt(x, y, z, fx, fy, fz) then return end
	if math.abs(fx) + math.abs(fy) + math.abs(fz) ~= 1 then return end
	if not inReach(player, x, y, z) then return end

	local targetId = WorldService.GetBlock(x, y, z)
	local target = Blocks.ById[targetId]
	if targetId == 0 or not target then return end

	if item.Use == "till" then
		if (target.Name == "grass_block" or target.Name == "dirt") and WorldService.GetBlock(x, y + 1, z) == 0 then
			if isProtected(player, x, z) then return end
			WorldService.SetBlock(x, y, z, Blocks.IdOf("farmland"))
			Inventory.DamageHeld(player, 1)
		end
		return
	end

	if item.Use == "grow" then
		if (target.Crop and target.Crop.Next) or target.Name == "sapling" then
			if Inventory.ConsumeHeld(player, 1) then
				Farming.Grow(x, y, z)
				Net.FireAll("BlockFX", Voxel.ToWorld(x, y, z), Color3.fromRGB(140, 255, 140))
			end
		end
		return
	end

	if item.Block then
		place(player, item, x, y, z, fx, fy, fz)
	end
end

function BlockActions.Start()
	Net.On("StartMining", startMining, 20)
	Net.On("BreakBlock", breakBlock, 12)
	Net.On("Interact", interact, 12)
	Net.On("Swing", function(player)
		if player.Character then
			Net.FireAllExcept(player, "SwingFX", player.Character)
		end
	end, 6)
end

return BlockActions
