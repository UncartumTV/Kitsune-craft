-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	PlayerService
	-------------
	Joining, leaving, spawning, dying, respawning, gamemodes, teleporting,
	autosaving, and the small inventory/settings remotes.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Blocks = require(Shared.Blocks)
local Voxel = require(Shared.Voxel)
local Net = require(Shared.Net)

local Services = script.Parent
local PlayerData = require(Services.PlayerData)
local Inventory = require(Services.Inventory)
local Survival = require(Services.Survival)
local WorldService = require(Services.WorldService)
local Permissions = require(Services.Permissions)

local PlayerService = {}

local G = Config.Gameplay
local B = Voxel.BlockSize
local pendingSpawn = {}

local SETTINGS = {
	ShowCoords = "boolean", Outline = "boolean", FirstPerson = "boolean",
	FOV = { 50, 110 }, UIScale = { 0.6, 1.4 },
}

-- Moves a position up until the player's feet and head are in free space
local function safePosition(pos)
	local x, y, z = Voxel.ToBlock(pos)
	y = math.max(y, 1)
	local function solid(id)
		local b = Blocks.ById[id]
		return b ~= nil and b.Solid
	end
	for _ = 1, Voxel.Height do
		if not solid(WorldService.GetBlock(x, y, z)) and not solid(WorldService.GetBlock(x, y + 1, z)) then
			break
		end
		y += 1
	end
	return Vector3.new((x + 0.5) * B, y * B + 3, (z + 0.5) * B)
end

function PlayerService.Teleport(player, position)
	local char = player.Character
	if not char then return false end
	WorldService.EnsureArea(position, 1)
	char:PivotTo(CFrame.new(safePosition(position)))
	return true
end

function PlayerService.SetGamemode(player, mode)
	if mode ~= "survival" and mode ~= "creative" then return false end
	player:SetAttribute("Gamemode", mode)
	local profile = PlayerData.Get(player)
	if profile then profile.Gamemode = mode end
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum and mode == "creative" then hum.Health = hum.MaxHealth end
	if mode == "creative" then Survival.SetHunger(player, Config.Hunger.Max) end
	Net.Fire(player, "Notify", "Gamemode: " .. mode, "info")
	return true
end

local function spawnPlayer(player, first)
	local profile = PlayerData.Get(player)
	if not profile or not player.Parent then return end
	local pos = WorldService.Spawn
	if first and profile.Position then
		pos = Vector3.new(profile.Position[1], profile.Position[2], profile.Position[3])
	elseif G.RespawnAtHome and profile.Home then
		pos = Vector3.new(profile.Home[1], profile.Home[2], profile.Home[3])
	end
	WorldService.EnsureArea(pos, 1)
	pendingSpawn[player] = { Position = safePosition(pos), First = first }
	player:LoadCharacter()
end

local function onCharacter(player, char)
	local profile = PlayerData.Get(player)
	local spawn = pendingSpawn[player] or { Position = safePosition(WorldService.Spawn), First = false }
	pendingSpawn[player] = nil

	char:WaitForChild("HumanoidRootPart")
	char:PivotTo(CFrame.new(spawn.Position))
	Survival.SetupCharacter(player, char)

	local hum = char:FindFirstChildOfClass("Humanoid")
	if spawn.First and profile and profile.Health and profile.Health > 0 then
		hum.Health = math.min(profile.Health, hum.MaxHealth)
	else
		hum.Health = hum.MaxHealth
	end
	if not spawn.First then
		Survival.SetHunger(player, Config.Hunger.Max)
	end

	hum.Died:Connect(function()
		local root = char:FindFirstChild("HumanoidRootPart")
		if root and G.DropItemsOnDeath and player:GetAttribute("Gamemode") ~= "creative" then
			Inventory.DropAll(player, root.Position)
		end
		if profile then profile.Position = nil end
		task.delay(G.RespawnTime, function()
			if player.Parent and player.Character == char then
				spawnPlayer(player, false)
			end
		end)
	end)
end

local function onPlayerAdded(player)
	local ban = Permissions.GetBan(player.UserId)
	if ban then
		player:Kick("You are banned from this server: " .. tostring(ban.Reason))
		return
	end
	local level = Permissions.Load(player)
	if #Players:GetPlayers() > Config.MaxPlayers and level < 1 then
		player:Kick("This server is full (" .. Config.MaxPlayers .. " players).")
		return
	end

	local profile = PlayerData.Load(player)
	if not profile then return end

	player:SetAttribute("Gamemode", profile.Gamemode or G.DefaultGamemode)
	Survival.SetHunger(player, profile.Hunger or Config.Hunger.Max)

	if profile.New then
		for _, entry in ipairs(G.StarterKit) do
			Inventory.Add(player, entry.Item, entry.Count or 1)
		end
	end
	Inventory.Sync(player)
	Net.Fire(player, "Settings", profile.Settings)

	player.CharacterAdded:Connect(function(char)
		onCharacter(player, char)
	end)
	spawnPlayer(player, true)
end

local function saveAll()
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(PlayerData.Save, player)
	end
end
PlayerService.SaveAll = saveAll

function PlayerService.Start()
	Players.CharacterAutoLoads = false

	Players.PlayerAdded:Connect(onPlayerAdded)
	for _, player in ipairs(Players:GetPlayers()) do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerRemoving:Connect(function(player)
		pendingSpawn[player] = nil
		PlayerData.Release(player)
	end)

	Net.On("SelectSlot", function(player, index)
		Inventory.SetSelected(player, index)
	end, 30)
	Net.On("MoveSlot", function(player, from, to, count)
		Inventory.Move(player, from, to, count)
	end, 20)
	Net.On("DropSlot", function(player, from, count)
		Inventory.Drop(player, from, count)
	end, 8)
	Net.On("CreativeGive", function(player, id)
		if type(id) == "string" then Inventory.CreativeGive(player, id) end
	end, 10)
	Net.On("SaveSettings", function(player, settings)
		local profile = PlayerData.Get(player)
		if not profile or type(settings) ~= "table" then return end
		for key, rule in pairs(SETTINGS) do
			local value = settings[key]
			if rule == "boolean" and type(value) == "boolean" then
				profile.Settings[key] = value
			elseif type(rule) == "table" and type(value) == "number" and value == value then
				profile.Settings[key] = math.clamp(value, rule[1], rule[2])
			end
		end
	end, 2)

	task.spawn(function()
		while true do
			task.wait(Config.Saving.AutosaveInterval)
			saveAll()
		end
	end)
end

return PlayerService
