-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Kitsune Craft - server entry point
	----------------------------------
	Starts every service in ServerStorage.Services in the right order.
	Gameplay code lives in those modules; this file only wires them together.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Lighting = game:GetService("Lighting")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
require(Shared.Net) -- creates the RemoteEvents before any client asks for them

local Services = ServerStorage:WaitForChild("Services")
local WorldService = require(Services.WorldService)
local PlayerData = require(Services.PlayerData)
local PlayerService = require(Services.PlayerService)
local Environment = require(Services.Environment)
local ItemDrops = require(Services.ItemDrops)
local Survival = require(Services.Survival)
local Combat = require(Services.Combat)
local Crafting = require(Services.Crafting)
local BlockActions = require(Services.BlockActions)
local Farming = require(Services.Farming)
local Mobs = require(Services.Mobs)
local Admin = require(Services.Admin)

Players.CharacterAutoLoads = false

-- Server info the client UI shows
ReplicatedStorage:SetAttribute("ServerName", Config.ServerName)
ReplicatedStorage:SetAttribute("Version", Config.Version)
ReplicatedStorage:SetAttribute("MaxPlayers", Config.MaxPlayers)
ReplicatedStorage:SetAttribute("StartTime", os.time())
ReplicatedStorage:SetAttribute("PvP", Config.Gameplay.PvP)
ReplicatedStorage:SetAttribute("MobsEnabled", Config.Mobs.Enabled)

-- World first: everything else needs the seed and spawn point
WorldService.Init()
ReplicatedStorage:SetAttribute("Seed", WorldService.Meta.Seed)
WorldService.EnsureArea(WorldService.Spawn, 2)
WorldService.Start()

Environment.Start(WorldService.Meta.ClockTime)
ItemDrops.Start()
Survival.Start()
Combat.Start()
Crafting.Start()
BlockActions.Start()
Farming.Start()
Mobs.Start()
Admin.Start()
PlayerService.Start() -- last, so players only spawn once everything is ready

-- World autosave + backups
task.spawn(function()
	while true do
		task.wait(Config.Saving.AutosaveInterval)
		WorldService.Save()
		WorldService.SaveMeta({ ClockTime = Lighting.ClockTime })
	end
end)

if Config.Saving.BackupInterval > 0 then
	task.spawn(function()
		while true do
			task.wait(Config.Saving.BackupInterval)
			WorldService.Save()
			WorldService.BackupNow()
		end
	end)
end

-- Save everything when the server shuts down
game:BindToClose(function()
	local pending = 0
	for _, player in ipairs(Players:GetPlayers()) do
		pending += 1
		task.spawn(function()
			PlayerData.Save(player)
			pending -= 1
		end)
	end
	pending += 1
	task.spawn(function()
		WorldService.Save()
		WorldService.SaveMeta({ ClockTime = Lighting.ClockTime })
		pending -= 1
	end)
	local started = os.clock()
	while pending > 0 and os.clock() - started < 25 do
		task.wait(0.1)
	end
end)

print(("[Kitsune Craft] %s v%s ready (template code written by AI - Claude, by Anthropic)"):format(Config.ServerName, Config.Version))
