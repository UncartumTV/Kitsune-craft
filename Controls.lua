-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Controls
	--------
	Aiming, mining, placing, attacking, hotbar and keybinds for
	keyboard + mouse, controller and touch.

	The client only *asks* the server to do things; the server re-checks
	everything (reach, mining time, items...). The mining bar here is just
	the same maths (Shared.Rules) shown early so it feels instant.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Blocks = require(Shared.Blocks)
local Items = require(Shared.Items)
local Rules = require(Shared.Rules)
local Voxel = require(Shared.Voxel)
local Net = require(Shared.Net)
local State = require(script.Parent.State)
local Effects = require(script.Parent.Effects)
local UI = require(script.Parent.UI)

local Controls = {}

local player = Players.LocalPlayer
local G = Config.Gameplay
local B = Voxel.BlockSize

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

local selection
local target = nil        -- { Kind = "block", X, Y, Z, NX, NY, NZ, Part } | { Kind = "entity", Model }
local mineHeld, useHeld = false, false
local mineState = nil
local lastBreak, lastAttack, lastSwing, lastUse = 0, 0, 0, 0
local sprinting = false
local lastInput = "mouse" -- "mouse" | "gamepad" | "touch"

local function gamemode()
	return player:GetAttribute("Gamemode") or G.DefaultGamemode
end

local function heldItem()
	local stack = State.HeldStack()
	return stack and Items.Get(stack.Id)
end

local function reach()
	return (gamemode() == "creative" and G.CreativeReach or G.Reach) * B
end

local function swing()
	local now = os.clock()
	if now - lastSwing < 0.22 then return end
	lastSwing = now
	if player.Character then task.spawn(Effects.Swing, player.Character) end
	Net.Fire("Swing")
end

-- Aiming --------------------------------------------------------------------------

local function aimRay()
	local camera = workspace.CurrentCamera
	local useCentre = UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
		or lastInput ~= "mouse" or not UserInputService.MouseEnabled
	local point = useCentre and (camera.ViewportSize / 2) or UserInputService:GetMouseLocation()
	return camera:ViewportPointToRay(point.X, point.Y)
end

local function updateFilter()
	local list = { Effects.Folder() }
	if player.Character then table.insert(list, player.Character) end
	local world = workspace:FindFirstChild("World")
	local drops = world and world:FindFirstChild("Drops")
	if drops then table.insert(list, drops) end
	params.FilterDescendantsInstances = list
end

local function roundNormal(n)
	local ax, ay, az = math.abs(n.X), math.abs(n.Y), math.abs(n.Z)
	if ax >= ay and ax >= az then return n.X > 0 and 1 or -1, 0, 0 end
	if ay >= az then return 0, n.Y > 0 and 1 or -1, 0 end
	return 0, 0, n.Z > 0 and 1 or -1
end

local function updateTarget()
	target = nil
	local char = player.Character
	local head = char and char:FindFirstChild("Head")
	if not head then return end
	local ray = aimRay()
	local camToHead = (head.Position - ray.Origin).Magnitude
	local result = workspace:Raycast(ray.Origin, ray.Direction * (camToHead + reach() + B), params)
	if not result then return end
	if (result.Position - head.Position).Magnitude > reach() + B * 0.5 then return end

	local inst = result.Instance
	local world = workspace:FindFirstChild("World")
	local chunks = world and world:FindFirstChild("Chunks")
	if chunks and inst:IsDescendantOf(chunks) then
		local x, y, z = Voxel.ToBlock(inst.Position)
		local nx, ny, nz = roundNormal(result.Normal)
		target = { Kind = "block", X = x, Y = y, Z = z, NX = nx, NY = ny, NZ = nz, Part = inst }
		return
	end
	local model = inst:FindFirstAncestorOfClass("Model")
	while model and not model:FindFirstChildOfClass("Humanoid") do
		model = model:FindFirstAncestorOfClass("Model")
	end
	if model and model ~= char then
		target = { Kind = "entity", Model = model }
	end
end

-- Actions -------------------------------------------------------------------------

function Controls.Select(index)
	index = ((index - 1) % 9) + 1
	if index == State.Selected then return end
	State.Selected = index
	mineState = nil
	Net.Fire("SelectSlot", index)
	State.Emit("Selected")
end

function Controls.Use()
	if State.Open then return end
	lastUse = os.clock()
	local item = heldItem()
	if target and target.Kind == "block" then
		local block = Blocks.ByName[target.Part.Name]
		local sneaking = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
		if block and block.Station and not (sneaking and item and item.Block) then
			State.SetOpen("inventory", block.Station)
			return
		end
	end
	if item and item.Kind == "food" then
		Net.Fire("Interact")
		swing()
		return
	end
	if target and target.Kind == "block" and item then
		Net.Fire("Interact", target.X, target.Y, target.Z, target.NX, target.NY, target.NZ)
		swing()
	end
end

function Controls.Drop(all)
	if State.Open then return end
	if State.Slots[State.Selected] then
		Net.Fire("DropSlot", State.Selected, (not all) and 1 or nil)
	end
end

local function setSprint(on)
	if sprinting == on then return end
	sprinting = on
	Net.Fire("Sprint", on)
end

function Controls.ToggleSprint()
	setSprint(not sprinting)
	return sprinting
end

local function tryAttack()
	if not target or target.Kind ~= "entity" then return false end
	local now = os.clock()
	if now - lastAttack >= G.AttackCooldown then
		lastAttack = now
		Net.Fire("Attack", target.Model)
		swing()
	end
	return true
end

-- Mining (runs every frame) ------------------------------------------------------

local function stopMining()
	if mineState then
		mineState = nil
		UI.SetMining(nil)
	end
	if selection then selection.SurfaceTransparency = 1 end
end

local function stepMining(dt)
	if not mineHeld or State.Open then
		stopMining()
		return
	end
	if tryAttack() then
		stopMining()
		return
	end
	if not target or target.Kind ~= "block" then
		stopMining()
		return
	end
	local block = Blocks.ByName[target.Part.Name]
	if not block or block.Hardness < 0 then
		stopMining()
		return
	end
	local now = os.clock()
	local cooldown = gamemode() == "creative" and 0.2 or 0.15
	if now - lastBreak < cooldown then return end

	if not mineState or mineState.X ~= target.X or mineState.Y ~= target.Y or mineState.Z ~= target.Z then
		mineState = { X = target.X, Y = target.Y, Z = target.Z, T = 0 }
		Net.Fire("StartMining", target.X, target.Y, target.Z)
	end
	local need = Rules.BreakTime(block, heldItem(), gamemode())
	mineState.T += dt
	swing()

	local progress = need > 0 and mineState.T / need or 1
	if need > 0.15 then
		UI.SetMining(progress)
		if selection then selection.SurfaceTransparency = 1 - math.clamp(progress, 0, 1) * 0.55 end
	end
	if progress >= 1 then
		Net.Fire("BreakBlock", mineState.X, mineState.Y, mineState.Z)
		lastBreak = now
		stopMining()
	end
end

-- Settings ------------------------------------------------------------------------

function Controls.ApplySettings()
	local camera = workspace.CurrentCamera
	camera.FieldOfView = State.Settings.FOV or 70
	if State.Settings.FirstPerson then
		player.CameraMode = Enum.CameraMode.LockFirstPerson
	else
		player.CameraMode = Enum.CameraMode.Classic
		player.CameraMaxZoomDistance = 40
	end
	player.CameraMinZoomDistance = 0.5
	if selection then selection.Visible = State.Settings.Outline end
end

-- Input ---------------------------------------------------------------------------

local KEY_SLOTS = {
	[Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3,
	[Enum.KeyCode.Four] = 4, [Enum.KeyCode.Five] = 5, [Enum.KeyCode.Six] = 6,
	[Enum.KeyCode.Seven] = 7, [Enum.KeyCode.Eight] = 8, [Enum.KeyCode.Nine] = 9,
}

local function onInputBegan(input, processed)
	local t = input.UserInputType
	if t == Enum.UserInputType.Touch then lastInput = "touch"
	elseif t == Enum.UserInputType.Gamepad1 then lastInput = "gamepad"
	elseif t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Keyboard then lastInput = "mouse" end

	local key = input.KeyCode

	-- window keys work even when a window is open
	if key == Enum.KeyCode.E or key == Enum.KeyCode.ButtonY then
		if processed and key == Enum.KeyCode.E then return end
		State.SetOpen(State.Open == "inventory" and nil or "inventory")
		return
	elseif key == Enum.KeyCode.Tab or key == Enum.KeyCode.ButtonSelect then
		if processed and key == Enum.KeyCode.Tab then return end
		State.SetOpen("players")
		return
	elseif key == Enum.KeyCode.P or key == Enum.KeyCode.DPadUp then
		if processed and key == Enum.KeyCode.P then return end
		State.SetOpen("pause")
		return
	elseif key == Enum.KeyCode.ButtonB and State.Open then
		State.SetOpen(nil)
		return
	end

	if processed or State.Open then return end

	if t == Enum.UserInputType.MouseButton1 or key == Enum.KeyCode.ButtonR2 then
		mineHeld = true
		tryAttack()
	elseif t == Enum.UserInputType.MouseButton2 or key == Enum.KeyCode.ButtonL2 then
		useHeld = true
		Controls.Use()
	elseif KEY_SLOTS[key] then
		Controls.Select(KEY_SLOTS[key])
	elseif key == Enum.KeyCode.ButtonR1 then
		Controls.Select(State.Selected + 1)
	elseif key == Enum.KeyCode.ButtonL1 then
		Controls.Select(State.Selected - 1)
	elseif key == Enum.KeyCode.Q or key == Enum.KeyCode.ButtonX then
		Controls.Drop(UserInputService:IsKeyDown(Enum.KeyCode.LeftControl))
	elseif key == Enum.KeyCode.LeftShift then
		setSprint(true)
	elseif key == Enum.KeyCode.ButtonL3 then
		Controls.ToggleSprint()
	elseif key == Enum.KeyCode.V then
		State.Settings.FirstPerson = not State.Settings.FirstPerson
		State.Emit("Settings")
		Net.Fire("SaveSettings", State.Settings)
	end
end

local function onInputEnded(input)
	local t, key = input.UserInputType, input.KeyCode
	if t == Enum.UserInputType.MouseButton1 or key == Enum.KeyCode.ButtonR2 then
		mineHeld = false
	elseif t == Enum.UserInputType.MouseButton2 or key == Enum.KeyCode.ButtonL2 then
		useHeld = false
	elseif key == Enum.KeyCode.LeftShift then
		setSprint(false)
	end
end

function Controls.Init()
	selection = Instance.new("SelectionBox")
	selection.Color3 = Color3.new(1, 1, 1)
	selection.LineThickness = 0.04
	selection.SurfaceColor3 = Color3.new(0, 0, 0)
	selection.SurfaceTransparency = 1
	selection.Transparency = 0.2
	selection.Parent = workspace.CurrentCamera

	State.Actions.Select = Controls.Select
	State.Actions.Use = Controls.Use
	State.Actions.Drop = Controls.Drop
	State.Actions.ToggleSprint = Controls.ToggleSprint
	State.Actions.MineDown = function() lastInput = "touch"; mineHeld = true end
	State.Actions.MineUp = function() mineHeld = false end

	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputEnded:Connect(onInputEnded)
	UserInputService.InputChanged:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseWheel and not processed and not State.Open then
			Controls.Select(State.Selected + (input.Position.Z > 0 and -1 or 1))
		end
	end)
	UserInputService.LastInputTypeChanged:Connect(function(t)
		if t == Enum.UserInputType.Touch then lastInput = "touch"
		elseif t.Name:sub(1, 7) == "Gamepad" then lastInput = "gamepad"
		elseif t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Keyboard then lastInput = "mouse" end
	end)

	player.CharacterAdded:Connect(function()
		sprinting = false
		task.defer(updateFilter)
	end)
	updateFilter()

	State.On("Settings", Controls.ApplySettings)
	State.On("Open", function(name)
		if name then
			mineHeld, useHeld = false, false
			stopMining()
		end
	end)
	Controls.ApplySettings()

	local filterTimer = 0
	RunService.RenderStepped:Connect(function(dt)
		filterTimer += dt
		if filterTimer > 2 then
			filterTimer = 0
			updateFilter()
		end
		if State.Open then
			selection.Adornee = nil
			return
		end
		updateTarget()
		selection.Adornee = (target and target.Kind == "block") and target.Part or nil
		stepMining(dt)
		-- holding right click keeps placing blocks (not eating / opening things)
		if useHeld and os.clock() - lastUse > 0.25 then
			local item = heldItem()
			if item and item.Block then Controls.Use() end
		end
	end)
end

return Controls
