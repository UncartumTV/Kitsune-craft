-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Combat
	------
	All damage in the game goes through Combat.Damage so armor, creative mode
	and PvP rules are applied in one place.

	Combat.Damage(humanoid, amount, attackerPlayer?, options?)
	  options.IgnoreArmor   starvation / falling
	  options.Knockback     Vector3 push direction
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Rules = require(Shared.Rules)
local Voxel = require(Shared.Voxel)
local Net = require(Shared.Net)

local Services = script.Parent
local Inventory = require(Services.Inventory)

local Combat = {}

local G = Config.Gameplay
local lastAttack = {}

Players.PlayerRemoving:Connect(function(player)
	lastAttack[player] = nil
end)

function Combat.IsPvPEnabled()
	local value = ReplicatedStorage:GetAttribute("PvP")
	if value == nil then return G.PvP end
	return value
end

function Combat.Damage(humanoid, amount, attacker, options)
	options = options or {}
	if not humanoid or humanoid.Health <= 0 or amount <= 0 then return 0 end
	local model = humanoid.Parent
	local victim = Players:GetPlayerFromCharacter(model)

	if victim then
		if victim:GetAttribute("Gamemode") == "creative" then return 0 end
		if not options.IgnoreArmor then
			local points = Inventory.ArmorPoints(victim)
			amount = amount * (1 - Rules.ArmorReduction(points))
			if points > 0 then Inventory.DamageArmor(victim, 1) end
		end
	end

	humanoid:TakeDamage(amount)
	model:SetAttribute("LastHurt", os.clock())
	if attacker then
		model:SetAttribute("LastAttacker", attacker.UserId)
	end

	if options.Knockback then
		local push = options.Knockback.Unit * 34 + Vector3.new(0, 22, 0)
		if victim then
			-- players own their own physics, so the push is applied on their client
			Net.Fire(victim, "Knockback", push)
		else
			local root = model:FindFirstChild("HumanoidRootPart")
			if root then
				root.AssemblyLinearVelocity = push
			end
		end
	end
	return amount
end

local function attack(player, target)
	if typeof(target) ~= "Instance" or not target:IsA("Model") then return end
	local now = os.clock()
	if now - (lastAttack[player] or 0) < G.AttackCooldown * 0.8 then return end

	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local targetHum = target:FindFirstChildOfClass("Humanoid")
	local targetRoot = target:FindFirstChild("HumanoidRootPart")
	if not (root and hum and hum.Health > 0 and targetHum and targetRoot) or target == char then return end
	if targetHum.Health <= 0 then return end

	local reach = (player:GetAttribute("Gamemode") == "creative" and G.CreativeReach or G.Reach) + 1.5
	if (targetRoot.Position - root.Position).Magnitude > reach * Voxel.BlockSize then return end

	local victim = Players:GetPlayerFromCharacter(target)
	if victim then
		if not Combat.IsPvPEnabled() then
			Net.Fire(player, "Notify", "PvP is turned off on this server.", "info")
			return
		end
	elseif not target:IsDescendantOf(workspace:FindFirstChild("World")) then
		return -- only mobs inside World/Entities can be hit
	end

	lastAttack[player] = now
	local _, item = Inventory.GetHeld(player)
	local damage = (item and item.Damage) or G.FistDamage
	local dir = (targetRoot.Position - root.Position) * Vector3.new(1, 0, 1)
	if dir.Magnitude < 0.01 then dir = root.CFrame.LookVector end
	Combat.Damage(targetHum, damage, player, { Knockback = dir })

	if item and item.Kind == "tool" then
		Inventory.DamageHeld(player, item.ToolType == "sword" and 1 or 2)
	end
	Net.FireAllExcept(player, "SwingFX", char)
end

function Combat.Start()
	Net.On("Attack", attack, 6)
end

return Combat
