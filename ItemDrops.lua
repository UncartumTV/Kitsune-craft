-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	ItemDrops
	---------
	Items lying on the ground. Walk near one to pick it up.
	Drops merge into the inventory, vanish after Config.Gameplay.ItemDropLifetime.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Items = require(Shared.Items)
local Blocks = require(Shared.Blocks)
local Voxel = require(Shared.Voxel)

local Services = script.Parent

local ItemDrops = {}

local G = Config.Gameplay
local drops = {} -- [part] = { Id, Count, Dur, Born, Thrower }
local folder

local function getFolder()
	if not folder then
		folder = workspace:WaitForChild("World"):WaitForChild("Drops")
	end
	return folder
end

function ItemDrops.Spawn(id, count, position, dur, velocity, thrower)
	local item = Items.Get(id)
	if not item or count <= 0 then return end
	local size = item.Kind == "block" and Voxel.BlockSize * 0.3 or Voxel.BlockSize * 0.25
	local part = Instance.new("Part")
	part.Name = "Drop_" .. id
	part.Size = Vector3.new(size, size, size)
	part.Color = item.Color
	local block = item.Block and Blocks.ByName[item.Block]
	part.Material = block and block.Material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.CFrame = CFrame.new(position) * CFrame.Angles(0, math.random() * 6.28, 0)
	part.Parent = getFolder()
	part.AssemblyLinearVelocity = velocity or Vector3.new(math.random(-4, 4), 10, math.random(-4, 4))
	part:SetNetworkOwner(nil)
	drops[part] = { Id = id, Count = count, Dur = dur, Born = os.clock(), Thrower = thrower }
	return part
end

function ItemDrops.Start()
	local Inventory = require(Services.Inventory)
	task.spawn(function()
		while true do
			task.wait(0.25)
			local now = os.clock()
			local chars = {}
			for _, player in ipairs(Players:GetPlayers()) do
				local char = player.Character
				local root = char and char:FindFirstChild("HumanoidRootPart")
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if root and hum and hum.Health > 0 then
					table.insert(chars, { player, root.Position })
				end
			end
			for part, info in pairs(drops) do
				if not part.Parent or now - info.Born > G.ItemDropLifetime or part.Position.Y < -40 then
					part:Destroy()
					drops[part] = nil
				else
					local age = now - info.Born
					for _, entry in ipairs(chars) do
						local player, pos = entry[1], entry[2]
						-- the thrower has to wait a bit longer so they don't instantly re-grab it
						local delay = player == info.Thrower and G.PickupDelay * 2 or G.PickupDelay
						if age >= delay and (pos - part.Position).Magnitude <= G.PickupRadius then
							local left = Inventory.Add(player, info.Id, info.Count, info.Dur)
							if left <= 0 then
								part:Destroy()
								drops[part] = nil
								break
							else
								info.Count = left
							end
						end
					end
				end
			end
		end
	end)
end

return ItemDrops
