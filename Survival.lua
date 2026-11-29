-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Survival
	--------
	Hunger, natural regeneration, starving, fall damage, sprinting and eating.
	Hunger is stored as the player attribute "Hunger" (the HUD reads it).
	Creative players are skipped.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Voxel = require(Shared.Voxel)
local Blocks = require(Shared.Blocks)
local Net = require(Shared.Net)

local Services = script.Parent
local Inventory = require(Services.Inventory)
local Combat = require(Services.Combat)
local WorldService = require(Services.WorldService)

local Survival = {}

local G, HG = Config.Gameplay, Config.Hunger
local B = Voxel.BlockSize
local WATER = Blocks.IdOf("water")
local state = {}

Players.PlayerRemoving:Connect(function(player)
	state[player] = nil
end)

local function getState(player)
	local s = state[player]
	if not s then
		s = { Hunger = 0, Regen = 0, Starve = 0, Sprinting = false, Falling = false, Peak = 0 }
		state[player] = s
	end
	return s
end

local function isSurvival(player)
	return player:GetAttribute("Gamemode") ~= "creative"
end

function Survival.SetHunger(player, value)
	player:SetAttribute("Hunger", math.clamp(math.floor(value), 0, HG.Max))
end

function Survival.GetHunger(player)
	return player:GetAttribute("Hunger") or HG.Max
end

function Survival.SetupCharacter(player, char)
	local hum = char:WaitForChild("Humanoid")
	hum.MaxHealth = G.MaxHealth
	hum.WalkSpeed = G.WalkSpeed
	hum.UseJumpPower = false
	hum.JumpHeight = B * 1.25
	local s = getState(player)
	s.Sprinting = false
	s.Falling = false
end

function Survival.SetSprinting(player, on)
	local s = getState(player)
	on = on == true and Survival.GetHunger(player) > G.SprintMinHunger
	s.Sprinting = on
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = on and G.SprintSpeed or G.WalkSpeed
	end
end

function Survival.Eat(player, item)
	if not item or not item.Food then return false end
	local hunger = Survival.GetHunger(player)
	if hunger >= HG.Max then
		Net.Fire(player, "Notify", "You're not hungry.", "info")
		return false
	end
	if not Inventory.ConsumeHeld(player, 1) then return false end
	Survival.SetHunger(player, hunger + item.Food)
	return true
end

local function tick(dt)
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 and isSurvival(player) then
			local s = getState(player)
			local hunger = Survival.GetHunger(player)
			local moving = hum.MoveDirection.Magnitude > 0.1

			-- hunger goes down slowly, faster when sprinting
			local interval = (s.Sprinting and moving) and HG.SprintDecayInterval or HG.DecayInterval
			s.Hunger += dt
			if s.Hunger >= interval then
				s.Hunger = 0
				hunger = math.max(0, hunger - 1)
				Survival.SetHunger(player, hunger)
				if s.Sprinting and hunger <= G.SprintMinHunger then
					Survival.SetSprinting(player, false)
				end
			end

			if hunger <= 0 then
				s.Starve += dt
				if s.Starve >= HG.StarveDamageInterval then
					s.Starve = 0
					Combat.Damage(hum, 1, nil, { IgnoreArmor = true })
				end
			elseif hunger >= HG.RegenMinHunger and hum.Health < hum.MaxHealth then
				s.Regen += dt
				if s.Regen >= HG.RegenInterval then
					s.Regen = 0
					hum.Health = math.min(hum.MaxHealth, hum.Health + 1)
				end
			end
		end
	end
end

-- Fall damage: remember where a fall started, hurt on landing
local function trackFalls()
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 then
			local s = getState(player)
			local vy = root.AssemblyLinearVelocity.Y
			local y = root.Position.Y
			if not s.Falling then
				if vy < -3 then
					s.Falling = true
					s.Peak = y
				end
			else
				if y > s.Peak then s.Peak = y end
				if vy > -1 then
					s.Falling = false
					local blocks = (s.Peak - y) / B
					if G.FallDamage and blocks > G.SafeFallBlocks + 0.5 and isSurvival(player) then
						local fx, fy, fz = Voxel.ToBlock(root.Position - Vector3.new(0, hum.HipHeight + root.Size.Y / 2, 0))
						local inWater = WorldService.PeekBlock(fx, fy, fz) == WATER or WorldService.PeekBlock(fx, fy + 1, fz) == WATER
						if not inWater then
							Combat.Damage(hum, math.floor(blocks - G.SafeFallBlocks), nil, { IgnoreArmor = true })
						end
					end
				end
			end
		end
	end
end

function Survival.Start()
	Net.On("Sprint", function(player, on)
		Survival.SetSprinting(player, on == true)
	end, 4)

	task.spawn(function()
		while true do
			local dt = task.wait(0.5)
			tick(dt)
		end
	end)
	RunService.Heartbeat:Connect(trackFalls)
end

return Survival
