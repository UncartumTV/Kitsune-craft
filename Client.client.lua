-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Kitsune Craft - client entry point
	----------------------------------
	Builds the UI, hooks up controls and listens to the server.
]]

local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)

local Modules = script.Parent:WaitForChild("ClientModules")
local State = require(Modules.State)
local UI = require(Modules.UI)
local Effects = require(Modules.Effects)
local Controls = require(Modules.Controls)

-- Hide the Roblox backpack, health bar and player list (we draw our own). Chat stays.
task.spawn(function()
	for _ = 1, 20 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
		end)
		if ok then break end
		task.wait(0.5)
	end
end)

UI.Init()
Effects.Init()
Controls.Init()

Net.Listen("Inventory", function(slots, selected)
	local copy = {}
	for key, stack in pairs(slots) do
		copy[tonumber(key)] = stack
	end
	State.Slots = copy
	if type(selected) == "number" and selected ~= State.Selected then
		State.Selected = selected
		State.Emit("Selected")
	end
	State.Emit("Inventory")
end)

Net.Listen("Settings", function(settings)
	if type(settings) ~= "table" then return end
	for key, value in pairs(settings) do
		if State.Settings[key] ~= nil and type(value) == type(State.Settings[key]) then
			State.Settings[key] = value
		end
	end
	State.Emit("Settings")
end)

Net.Listen("Notify", UI.Notify)
Net.Listen("SystemMessage", Effects.SystemMessage)
Net.Listen("BlockFX", Effects.BlockBurst)
Net.Listen("Knockback", Effects.Knockback)
Net.Listen("SwingFX", function(character)
	Effects.Swing(character)
end)
