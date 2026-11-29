-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Mobs
	----
	Simple block creatures built from Parts (no external assets).
	  Grazer   - passive, wanders, runs when hit, drops meat + leather
	  Shambler - hostile, comes out at night, chases and hits players, drops bones

	Add a creature: add an entry to Types with a Build function that returns a Model
	containing a HumanoidRootPart, then tune its numbers.
]]

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Voxel = require(Shared.Voxel)
local Blocks = require(Shared.Blocks)

local Services = script.Parent
local WorldService = require(Services.WorldService)
local Combat = require(Services.Combat)
local ItemDrops = require(Services.ItemDrops)
local Environment = require(Services.Environment)

local Mobs = {}

local M = Config.Mobs
local B = Voxel.BlockSize
local mobs = {} -- [model] = state
local rng = Random.new()
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include

-- Model building ----------------------------------------------------------------

local function newRig(name, rootSize)
	local model = Instance.new("Model")
	model.Name = name
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = rootSize
	root.Transparency = 1
	root.CanCollide = true
	root.TopSurface = Enum.SurfaceType.Smooth
	root.BottomSurface = Enum.SurfaceType.Smooth
	root.CFrame = CFrame.new()
	root.Parent = model
	model.PrimaryPart = root
	return model, root
end

local function limb(model, root, name, size, color, material, offset)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = false
	part.CanQuery = true
	part.Massless = true
	part.CFrame = root.CFrame * CFrame.new(offset)
	part.Parent = model
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = part
	return part
end

local function addHumanoid(model, def, hipHeight)
	local hum = Instance.new("Humanoid")
	hum.RigType = Enum.HumanoidRigType.R15 -- R15 mode uses HipHeight, so no leg joints are needed
	hum.HipHeight = hipHeight
	hum.MaxHealth = def.Health
	hum.Health = def.Health
	hum.WalkSpeed = def.Speed
	hum.UseJumpPower = false
	hum.JumpHeight = B * 1.25
	hum.DisplayName = def.Name
	hum.NameDisplayDistance = 0
	hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.DisplayWhenDamaged
	hum.BreakJointsOnDeath = false
	hum.Parent = model
	return hum
end

local function buildGrazer(def)
	local model, root = newRig("Grazer", Vector3.new(2, 2, 3))
	local wool = Color3.fromRGB(236, 232, 222)
	local skin = Color3.fromRGB(214, 186, 160)
	local hoof = Color3.fromRGB(90, 70, 60)
	limb(model, root, "Body", Vector3.new(2.6, 2.2, 3.8), wool, Enum.Material.Fabric, Vector3.new(0, 0.2, 0))
	limb(model, root, "Head", Vector3.new(1.6, 1.6, 1.6), skin, nil, Vector3.new(0, 0.9, -2.4))
	limb(model, root, "EyeL", Vector3.new(0.3, 0.3, 0.1), Color3.new(0, 0, 0), nil, Vector3.new(-0.45, 1.15, -3.22))
	limb(model, root, "EyeR", Vector3.new(0.3, 0.3, 0.1), Color3.new(0, 0, 0), nil, Vector3.new(0.45, 1.15, -3.22))
	for _, o in ipairs({ { -0.8, -1.2 }, { 0.8, -1.2 }, { -0.8, 1.2 }, { 0.8, 1.2 } }) do
		limb(model, root, "Leg", Vector3.new(0.7, 1.8, 0.7), hoof, nil, Vector3.new(o[1], -1.8, o[2]))
	end
	return model, addHumanoid(model, def, 1.7)
end

local function buildShambler(def)
	local model, root = newRig("Shambler", Vector3.new(2, 2, 1))
	local skin = Color3.fromRGB(96, 150, 92)
	local shirt = Color3.fromRGB(70, 110, 140)
	local pants = Color3.fromRGB(60, 56, 90)
	limb(model, root, "Torso", Vector3.new(2, 2.4, 1.1), shirt, Enum.Material.Fabric, Vector3.new(0, 0.2, 0))
	limb(model, root, "Head", Vector3.new(1.6, 1.6, 1.6), skin, nil, Vector3.new(0, 2.2, 0))
	limb(model, root, "EyeL", Vector3.new(0.35, 0.2, 0.1), Color3.fromRGB(20, 20, 20), nil, Vector3.new(-0.4, 2.35, -0.82))
	limb(model, root, "EyeR", Vector3.new(0.35, 0.2, 0.1), Color3.fromRGB(20, 20, 20), nil, Vector3.new(0.4, 2.35, -0.82))
	limb(model, root, "ArmL", Vector3.new(0.8, 0.8, 2.4), skin, nil, Vector3.new(-1.4, 0.9, -0.8))
	limb(model, root, "ArmR", Vector3.new(0.8, 0.8, 2.4), skin, nil, Vector3.new(1.4, 0.9, -0.8))
	limb(model, root, "LegL", Vector3.new(0.9, 2.4, 0.9), pants, Enum.Material.Fabric, Vector3.new(-0.5, -2.2, 0))
	limb(model, root, "LegR", Vector3.new(0.9, 2.4, 0.9), pants, Enum.Material.Fabric, Vector3.new(0.5, -2.2, 0))
	return model, addHumanoid(model, def, 2.4)
end

Mobs.Types = {
	grazer = {
		Name = "Grazer", Hostile = false, Health = 8, Speed = 7, Build = buildGrazer,
		SpawnOn = { grass_block = true },
		Drops = {
			{ Item = "raw_meat", Min = 1, Max = 2, Chance = 1 },
			{ Item = "leather", Min = 0, Max = 2, Chance = 1 },
		},
	},
	shambler = {
		Name = "Shambler", Hostile = true, Health = 20, Speed = 10, Damage = 3, SightRange = 32,
		Build = buildShambler,
		Drops = {
			{ Item = "bone", Min = 0, Max = 2, Chance = 1 },
			{ Item = "raw_meat", Min = 1, Max = 1, Chance = 0.3 },
		},
	},
}

-- Spawning ----------------------------------------------------------------------

local function entitiesFolder()
	return workspace.World.Entities
end

function Mobs.Spawn(typeName, position)
	local def = Mobs.Types[typeName]
	if not def then return nil end
	local model, hum = def.Build(def)
	model:SetAttribute("MobType", typeName)
	model:PivotTo(CFrame.new(position) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0))
	model.Parent = entitiesFolder()
	model.PrimaryPart:SetNetworkOwner(nil)

	local state = { Type = typeName, Def = def, Humanoid = hum, Root = model.PrimaryPart, NextWander = 0, LastHit = 0 }
	mobs[model] = state

	hum.Died:Connect(function()
		local pos = state.Root.Position
		for _, drop in ipairs(def.Drops) do
			if rng:NextNumber() <= drop.Chance then
				local n = rng:NextInteger(drop.Min, drop.Max)
				if n > 0 then ItemDrops.Spawn(drop.Item, n, pos) end
			end
		end
		mobs[model] = nil
		Debris:AddItem(model, 1)
	end)
	return model
end

local function counts()
	local passive, hostile = 0, 0
	for _, s in pairs(mobs) do
		if s.Def.Hostile then hostile += 1 else passive += 1 end
	end
	return passive, hostile
end

local function trySpawnNear(root)
	local night = Environment.IsNight()
	local passive, hostile = counts()
	local typeName
	if (night or not M.HostileOnlyAtNight) and hostile < M.MaxHostile and rng:NextNumber() < 0.65 then
		typeName = "shambler"
	elseif passive < M.MaxPassive then
		typeName = "grazer"
	else
		return
	end
	local def = Mobs.Types[typeName]

	local angle = rng:NextNumber(0, math.pi * 2)
	local dist = rng:NextNumber(M.SpawnMinDistance, M.SpawnMaxDistance)
	local pos = root.Position + Vector3.new(math.cos(angle) * dist, 0, math.sin(angle) * dist)
	local bx, _, bz = Voxel.ToBlock(pos)
	if not WorldService.IsRendered(bx, bz) then return end
	local y, id = WorldService.GetSurfaceY(bx, bz, true)
	if not y then return end
	local ground = Blocks.ById[id]
	if def.SpawnOn and not def.SpawnOn[ground.Name] then return end
	if ground.Name == "leaves" or ground.Name == "water" then return end
	if WorldService.PeekBlock(bx, y + 1, bz) ~= 0 or WorldService.PeekBlock(bx, y + 2, bz) ~= 0 then return end

	Mobs.Spawn(typeName, Voxel.ToWorld(bx, y + 1, bz) + Vector3.new(0, B, 0))
end

-- Brains ------------------------------------------------------------------------

local function nearestPlayer(position, survivalOnly)
	local best, bestDist, bestHum
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if root and hum and hum.Health > 0 and (not survivalOnly or player:GetAttribute("Gamemode") ~= "creative") then
			local d = (root.Position - position).Magnitude
			if not bestDist or d < bestDist then
				best, bestDist, bestHum = root, d, hum
			end
		end
	end
	return best, bestDist or math.huge, bestHum
end

local function wander(s, now)
	if now < s.NextWander then return end
	s.NextWander = now + rng:NextNumber(3, 8)
	if rng:NextNumber() < 0.6 then
		local offset = Vector3.new(rng:NextNumber(-14, 14), 0, rng:NextNumber(-14, 14))
		s.Humanoid:MoveTo(s.Root.Position + offset)
	end
end

local function jumpIfBlocked(s)
	local hum, root = s.Humanoid, s.Root
	local dir = hum.MoveDirection
	if dir.Magnitude < 0.1 then return end
	local feet = root.Position - Vector3.new(0, root.Size.Y / 2 + hum.HipHeight - 0.6, 0)
	if workspace:Raycast(feet, dir.Unit * 2.6, rayParams) then
		hum.Jump = true
	end
end

local function think()
	local now = os.clock()
	local night = Environment.IsNight()
	for model, s in pairs(mobs) do
		local hum, root = s.Humanoid, s.Root
		if not model.Parent or not root.Parent or root.Position.Y < -30 then
			mobs[model] = nil
			model:Destroy()
		elseif hum.Health > 0 then
			local target, dist, targetHum = nearestPlayer(root.Position, s.Def.Hostile)
			local _, anyDist = nearestPlayer(root.Position, false)
			local bx, _, bz = Voxel.ToBlock(root.Position)
			if anyDist > M.DespawnDistance or not WorldService.IsRendered(bx, bz) then
				mobs[model] = nil
				model:Destroy()
			elseif s.Def.Hostile then
				if not night and M.HostileOnlyAtNight and anyDist > 30 and rng:NextNumber() < 0.05 then
					mobs[model] = nil
					model:Destroy()
				elseif target and dist <= s.Def.SightRange then
					hum:MoveTo(target.Position)
					if dist < 4.5 and now - s.LastHit > 1 then
						s.LastHit = now
						Combat.Damage(targetHum, s.Def.Damage, nil, { Knockback = (target.Position - root.Position) * Vector3.new(1, 0, 1) })
					end
				else
					wander(s, now)
				end
			else
				local hurt = model:GetAttribute("LastHurt")
				if hurt and now - hurt < 4 and target then
					local away = (root.Position - target.Position) * Vector3.new(1, 0, 1)
					if away.Magnitude > 0.1 then
						hum:MoveTo(root.Position + away.Unit * 16)
					end
					hum.WalkSpeed = s.Def.Speed * 1.6
				else
					hum.WalkSpeed = s.Def.Speed
					wander(s, now)
				end
			end
			jumpIfBlocked(s)
		end
	end
end

function Mobs.Clear()
	for model in pairs(mobs) do
		model:Destroy()
	end
	mobs = {}
end

function Mobs.Enabled()
	local value = ReplicatedStorage:GetAttribute("MobsEnabled")
	if value == nil then return M.Enabled end
	return value
end

function Mobs.Start()
	rayParams.FilterDescendantsInstances = { workspace.World.Chunks }

	task.spawn(function()
		while true do
			task.wait(M.SpawnInterval)
			if Mobs.Enabled() then
				for _, player in ipairs(Players:GetPlayers()) do
					local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
					if root then
						pcall(trySpawnNear, root)
					end
				end
			end
		end
	end)

	task.spawn(function()
		while true do
			task.wait(0.4)
			local ok, err = pcall(think)
			if not ok then warn("[Mobs] " .. tostring(err)) end
		end
	end)
end

return Mobs
