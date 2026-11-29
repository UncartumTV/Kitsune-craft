-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Effects
	-------
	Purely visual, client-side: block-break bits, arm swings, rain, lightning
	flashes, knockback and system chat messages. Nothing here affects gameplay.
]]

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Voxel = require(Shared.Voxel)

local Effects = {}

local player = Players.LocalPlayer
local fxFolder
local rng = Random.new()

local function folder()
	if not fxFolder or not fxFolder.Parent then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "LocalFX"
		fxFolder.Parent = workspace
	end
	return fxFolder
end
Effects.Folder = folder

-- Little cubes that pop out of a broken block
function Effects.BlockBurst(position, color)
	if typeof(position) ~= "Vector3" then return end
	local size = Voxel.BlockSize * 0.14
	for _ = 1, 8 do
		local bit = Instance.new("Part")
		bit.Size = Vector3.new(size, size, size)
		bit.Color = typeof(color) == "Color3" and color or Color3.new(0.6, 0.6, 0.6)
		bit.Material = Enum.Material.SmoothPlastic
		bit.CanCollide = false
		bit.CanQuery = false
		bit.CanTouch = false
		bit.CastShadow = false
		bit.CFrame = CFrame.new(position + Vector3.new(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)))
		bit.Parent = folder()
		bit.AssemblyLinearVelocity = Vector3.new(rng:NextNumber(-10, 10), rng:NextNumber(8, 18), rng:NextNumber(-10, 10))
		Debris:AddItem(bit, 0.6)
	end
end

-- Quick right-arm swing (works on R15 and R6 characters)
function Effects.Swing(character)
	if typeof(character) ~= "Instance" then return end
	local motor, angle
	local arm = character:FindFirstChild("RightUpperArm")
	if arm then
		motor = arm:FindFirstChild("RightShoulder")
		angle = CFrame.Angles(math.rad(75), 0, 0)
	else
		local torso = character:FindFirstChild("Torso")
		motor = torso and torso:FindFirstChild("Right Shoulder")
		angle = CFrame.Angles(0, 0, math.rad(75))
	end
	if not motor or motor:GetAttribute("Swinging") then return end
	motor:SetAttribute("Swinging", true)
	local base = motor.C0
	local out = TweenService:Create(motor, TweenInfo.new(0.07, Enum.EasingStyle.Quad), { C0 = base * angle })
	out:Play()
	out.Completed:Wait()
	local back = TweenService:Create(motor, TweenInfo.new(0.12, Enum.EasingStyle.Quad), { C0 = base })
	back:Play()
	back.Completed:Wait()
	motor:SetAttribute("Swinging", nil)
end

function Effects.Knockback(push)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if root and typeof(push) == "Vector3" then
		root.AssemblyLinearVelocity = push
	end
end

function Effects.SystemMessage(message)
	message = tostring(message)
	if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
		local channels = TextChatService:FindFirstChild("TextChannels")
		local channel = channels and (channels:FindFirstChild("RBXSystem") or channels:FindFirstChild("RBXGeneral"))
		if channel then
			channel:DisplaySystemMessage(message)
		end
	else
		pcall(function()
			StarterGui:SetCore("ChatMakeSystemMessage", { Text = message, Color = Color3.fromRGB(232, 121, 249) })
		end)
	end
end

-- Weather -------------------------------------------------------------------------

local function startWeather()
	local rain = Instance.new("Part")
	rain.Name = "Rain"
	rain.Anchored = true
	rain.CanCollide = false
	rain.CanQuery = false
	rain.CanTouch = false
	rain.Transparency = 1
	rain.Size = Vector3.new(90, 1, 90)
	rain.Parent = folder()

	local emitter = Instance.new("ParticleEmitter")
	emitter.Rate = 0
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Speed = NumberRange.new(80, 100)
	emitter.Lifetime = NumberRange.new(0.5, 0.7)
	emitter.SpreadAngle = Vector2.new(4, 4)
	emitter.Size = NumberSequence.new(0.12)
	emitter.Squash = NumberSequence.new(2.5)
	emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
	emitter.Color = ColorSequence.new(Color3.fromRGB(170, 200, 255))
	emitter.Transparency = NumberSequence.new(0.35)
	emitter.LightEmission = 0.2
	emitter.Parent = rain

	local flash = Instance.new("ColorCorrectionEffect")
	flash.Name = "KitsuneLightning"
	flash.Parent = Lighting

	local function apply()
		local weather = ReplicatedStorage:GetAttribute("Weather") or "clear"
		emitter.Rate = weather == "rain" and 450 or weather == "thunder" and 800 or 0
	end
	ReplicatedStorage:GetAttributeChangedSignal("Weather"):Connect(apply)
	apply()

	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if camera and emitter.Rate > 0 then
			rain.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, 35, 0))
		end
	end)

	task.spawn(function()
		while true do
			task.wait(rng:NextNumber(6, 18))
			if ReplicatedStorage:GetAttribute("Weather") == "thunder" then
				flash.Brightness = 0.6
				TweenService:Create(flash, TweenInfo.new(0.5), { Brightness = 0 }):Play()
				task.wait(0.15)
				flash.Brightness = 0.35
				TweenService:Create(flash, TweenInfo.new(0.7), { Brightness = 0 }):Play()
			end
		end
	end)
end

function Effects.Init()
	startWeather()
end

return Effects
