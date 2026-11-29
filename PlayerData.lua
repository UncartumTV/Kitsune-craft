-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	PlayerData
	----------
	Loads and saves each player's profile (inventory, health, hunger, gamemode,
	home, last position, settings) with DataStoreService.

	If loading fails the player is kicked instead of getting an empty profile,
	so a DataStore outage can never wipe someone's items.
]]

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Items = require(Shared.Items)

local PlayerData = {}

local S = Config.Saving
local profiles = {}
local store
local enabled = S.Enabled

if enabled then
	local ok, err = pcall(function()
		store = DataStoreService:GetDataStore(S.PlayerStore)
	end)
	if not ok then
		enabled = false
		warn("[PlayerData] DataStores unavailable, progress will NOT be saved: " .. tostring(err))
	end
end

local function defaultProfile()
	return {
		Version = 1,
		Slots = {},          -- [1..40] = { Id, Count, Dur }
		Selected = 1,
		Health = Config.Gameplay.MaxHealth,
		Hunger = Config.Hunger.Max,
		Gamemode = nil,      -- nil = server default
		Home = nil,          -- { x, y, z } studs
		Position = nil,      -- { x, y, z } studs, where they logged off
		Settings = {},
		New = true,
	}
end

local function serialize(profile)
	local slots = {}
	for index, stack in pairs(profile.Slots) do
		table.insert(slots, { s = index, i = stack.Id, c = stack.Count, d = stack.Dur })
	end
	return {
		Version = profile.Version,
		Slots = slots,
		Selected = profile.Selected,
		Health = profile.Health,
		Hunger = profile.Hunger,
		Gamemode = profile.Gamemode,
		Home = profile.Home,
		Position = profile.Position,
		Settings = profile.Settings,
	}
end

local function deserialize(data)
	local profile = defaultProfile()
	profile.New = false
	if type(data) ~= "table" then return profile end
	for _, entry in ipairs(data.Slots or {}) do
		if type(entry) == "table" and Items.Get(entry.i) and type(entry.s) == "number" and type(entry.c) == "number" then
			profile.Slots[entry.s] = { Id = entry.i, Count = entry.c, Dur = entry.d }
		end
	end
	profile.Selected = tonumber(data.Selected) or 1
	profile.Health = tonumber(data.Health) or profile.Health
	profile.Hunger = tonumber(data.Hunger) or profile.Hunger
	profile.Gamemode = data.Gamemode
	profile.Home = data.Home
	profile.Position = data.Position
	profile.Settings = type(data.Settings) == "table" and data.Settings or {}
	return profile
end

local function key(player)
	return "p_" .. player.UserId
end

-- Returns the profile, or nil if loading failed (player gets kicked)
function PlayerData.Load(player)
	if not enabled then
		local profile = defaultProfile()
		profiles[player] = profile
		return profile
	end
	local data, ok, err
	for attempt = 1, 4 do
		ok, err = pcall(function()
			data = store:GetAsync(key(player))
		end)
		if ok then break end
		task.wait(attempt * 1.5)
	end
	if not ok then
		warn("[PlayerData] Load failed for " .. player.Name .. ": " .. tostring(err))
		player:Kick("Your data could not be loaded. Please rejoin in a minute.")
		return nil
	end
	if not player.Parent then return nil end
	local profile = data and deserialize(data) or defaultProfile()
	profiles[player] = profile
	return profile
end

function PlayerData.Get(player)
	return profiles[player]
end

-- Records the live state (position, health) into the profile before saving
local function capture(player, profile)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if root and hum and hum.Health > 0 then
		local p = root.Position
		profile.Position = { math.floor(p.X * 10) / 10, math.floor(p.Y * 10) / 10 + 1, math.floor(p.Z * 10) / 10 }
		profile.Health = hum.Health
	end
	profile.Hunger = player:GetAttribute("Hunger") or profile.Hunger
end

function PlayerData.Save(player)
	local profile = profiles[player]
	if not profile or not enabled then return false end
	capture(player, profile)
	local data = serialize(profile)
	local ok, err
	for attempt = 1, 3 do
		ok, err = pcall(function()
			store:SetAsync(key(player), data, { player.UserId })
		end)
		if ok then break end
		task.wait(attempt)
	end
	if not ok then
		warn("[PlayerData] Save failed for " .. player.Name .. ": " .. tostring(err))
	end
	return ok
end

function PlayerData.Release(player)
	PlayerData.Save(player)
	profiles[player] = nil
end

function PlayerData.All()
	return profiles
end

function PlayerData.IsEnabled()
	return enabled
end

return PlayerData
