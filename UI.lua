-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	UI
	--
	Every screen is built in code so the template has no UI assets to import.
	  HUD        hotbar, health, hunger, armor, crosshair, mining bar, info panel, toasts
	  Inventory  armor + 36 slots + crafting list (+ creative item list)
	  Players    online list with ranks
	  Menu       pause menu with settings, server info and controls
	  Touch      on-screen buttons for phones and tablets

	Restyle everything from the Theme table below.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Items = require(Shared.Items)
local Blocks = require(Shared.Blocks)
local Recipes = require(Shared.Recipes)
local Voxel = require(Shared.Voxel)
local Net = require(Shared.Net)
local State = require(script.Parent.State)

local UI = {}

local player = Players.LocalPlayer

local Theme = {
	Panel = Color3.fromRGB(20, 19, 30),
	Slot = Color3.fromRGB(36, 34, 52),
	SlotHover = Color3.fromRGB(52, 48, 74),
	Stroke = Color3.fromRGB(255, 255, 255),
	Accent = Color3.fromRGB(168, 85, 247),
	Accent2 = Color3.fromRGB(232, 121, 249),
	Text = Color3.fromRGB(244, 241, 251),
	Muted = Color3.fromRGB(160, 155, 182),
	Good = Color3.fromRGB(74, 222, 128),
	Bad = Color3.fromRGB(248, 113, 113),
	Warn = Color3.fromRGB(251, 191, 36),
	Health = Color3.fromRGB(232, 64, 72),
	Hunger = Color3.fromRGB(236, 150, 60),
	Font = Enum.Font.GothamMedium,
	Bold = Enum.Font.GothamBold,
}
UI.Theme = Theme

local RANK_COLORS = {
	[0] = Theme.Muted, [1] = Color3.fromRGB(96, 165, 250), [2] = Color3.fromRGB(248, 113, 113), [3] = Color3.fromRGB(250, 204, 21),
}
local RANK_NAMES = { [0] = "Player", [1] = "Mod", [2] = "Admin", [3] = "Owner" }

-- Little helpers ------------------------------------------------------------------

local function make(class, props, children)
	local inst = Instance.new(class)
	local parent
	for k, v in pairs(props or {}) do
		if k == "Parent" then parent = v else inst[k] = v end
	end
	for _, child in ipairs(children or {}) do
		child.Parent = inst
	end
	if parent then inst.Parent = parent end
	return inst
end

local function corner(r)
	return make("UICorner", { CornerRadius = UDim.new(0, r or 8) })
end

local function stroke(transparency, color, thickness)
	return make("UIStroke", {
		Color = color or Theme.Stroke, Transparency = transparency or 0.88,
		Thickness = thickness or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

local function padding(n)
	return make("UIPadding", {
		PaddingTop = UDim.new(0, n), PaddingBottom = UDim.new(0, n),
		PaddingLeft = UDim.new(0, n), PaddingRight = UDim.new(0, n),
	})
end

local function text(props)
	local defaults = {
		BackgroundTransparency = 1, Font = Theme.Font, TextColor3 = Theme.Text,
		TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, Text = "",
	}
	for k, v in pairs(props) do defaults[k] = v end
	return make("TextLabel", defaults)
end

local function button(label, props, onClick)
	local defaults = {
		AutoButtonColor = false, BackgroundColor3 = Theme.Slot, Font = Theme.Bold,
		TextColor3 = Theme.Text, TextSize = 14, Text = label, Size = UDim2.fromOffset(120, 36),
	}
	for k, v in pairs(props or {}) do defaults[k] = v end
	defaults.HoverColor = nil
	local outline = stroke(0.88)
	local b = make("TextButton", defaults, { corner(8), outline })
	-- hover brightens the outline (leaves the background alone so toggles keep their colour)
	b.MouseEnter:Connect(function() outline.Transparency = 0.45 end)
	b.MouseLeave:Connect(function() outline.Transparency = 0.88 end)
	if onClick then b.Activated:Connect(onClick) end
	return b
end

local function panel(props, children)
	local defaults = { BackgroundColor3 = Theme.Panel, BackgroundTransparency = 0.08 }
	for k, v in pairs(props) do defaults[k] = v end
	local frame = make("Frame", defaults, { corner(14), stroke(0.86) })
	for _, child in ipairs(children or {}) do child.Parent = frame end
	return frame
end

local function luminance(c)
	return 0.299 * c.R + 0.587 * c.G + 0.114 * c.B
end

local function gamemode()
	return player:GetAttribute("Gamemode") or Config.Gameplay.DefaultGamemode
end

-- Item slots ----------------------------------------------------------------------

local function newSlot(parent, size, order)
	local frame = make("Frame", {
		Size = UDim2.fromOffset(size, size), BackgroundColor3 = Theme.Slot,
		BackgroundTransparency = 0.12, LayoutOrder = order or 0, Parent = parent,
	}, { corner(7), stroke(0.9) })
	local icon = make("Frame", {
		Name = "Icon", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -14, 1, -14), Visible = false, Parent = frame,
	}, {
		make("UICorner", { CornerRadius = UDim.new(0, 4) }),
		make("UIStroke", { Color = Color3.new(0, 0, 0), Transparency = 0.55 }),
		make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(165, 165, 165)) }),
	})
	local short = text({
		Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center,
		Font = Theme.Bold, TextSize = math.floor(size * 0.22), TextStrokeTransparency = 0.6, Parent = icon,
	})
	local count = text({
		Size = UDim2.new(1, -5, 0, 16), Position = UDim2.new(0, 0, 1, -18),
		TextXAlignment = Enum.TextXAlignment.Right, Font = Theme.Bold, TextSize = 14,
		TextStrokeTransparency = 0.3, ZIndex = 3, Parent = frame,
	})
	local durBg = make("Frame", {
		Position = UDim2.new(0, 7, 1, -7), Size = UDim2.new(1, -14, 0, 3),
		BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.3,
		BorderSizePixel = 0, Visible = false, ZIndex = 3, Parent = frame,
	})
	local durFill = make("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, ZIndex = 3, Parent = durBg })
	local hit = make("TextButton", {
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 4, Parent = frame,
	})
	return { Frame = frame, Icon = icon, Short = short, Count = count, Dur = durBg, DurFill = durFill, Button = hit, Size = size }
end

local function setSlot(w, stack)
	if not stack then
		w.Icon.Visible = false
		w.Count.Text = ""
		w.Dur.Visible = false
		w.Stack = nil
		return
	end
	w.Stack = stack
	local item = Items.Get(stack.Id)
	if not item then return end
	w.Icon.Visible = true
	w.Icon.BackgroundColor3 = item.Color
	if item.Kind == "block" and not item.Short then
		w.Icon.Size = UDim2.new(1, -14, 1, -14)
		w.Short.Text = ""
	else
		w.Icon.Size = UDim2.new(1, -12, 1, -12)
		w.Short.Text = item.Short or string.sub(item.DisplayName, 1, 3)
		w.Short.TextColor3 = luminance(item.Color) > 0.6 and Color3.fromRGB(30, 30, 40) or Color3.new(1, 1, 1)
	end
	w.Count.Text = stack.Count > 1 and tostring(stack.Count) or ""
	if item.Durability and stack.Dur and stack.Dur < item.Durability then
		local ratio = math.clamp(stack.Dur / item.Durability, 0, 1)
		w.Dur.Visible = true
		w.DurFill.Size = UDim2.fromScale(ratio, 1)
		w.DurFill.BackgroundColor3 = Theme.Bad:Lerp(Theme.Good, ratio)
	else
		w.Dur.Visible = false
	end
end
UI.NewSlot = newSlot
UI.SetSlot = setSlot

-- Root ----------------------------------------------------------------------------

local gui, scale, tooltip, tooltipLabel
local hotbarSlots, invSlots = {}, {}
local refs = {}

local function updateScale()
	local camera = workspace.CurrentCamera
	if not camera or not scale then return end
	local base = math.clamp(camera.ViewportSize.Y / 900, 0.55, 1.15)
	scale.Scale = base * (State.Settings.UIScale or 1)
end

local function showTooltip(stack)
	if not stack then
		tooltip.Visible = false
		return
	end
	local item = Items.Get(stack.Id)
	tooltipLabel.Text = item and item.DisplayName or stack.Id
	if item and item.Durability and stack.Dur then
		tooltipLabel.Text ..= ("  (%d/%d)"):format(stack.Dur, item.Durability)
	end
	tooltip.Visible = true
end

local function hookTooltip(w)
	w.Button.MouseEnter:Connect(function() showTooltip(w.Stack) end)
	w.Button.MouseLeave:Connect(function() showTooltip(nil) end)
end

-- Toasts --------------------------------------------------------------------------

function UI.Notify(message, kind)
	if not refs.Toasts then return end
	local colors = { error = Theme.Bad, warning = Theme.Warn, announce = Theme.Accent2, info = Theme.Accent }
	local accent = colors[kind or "info"] or Theme.Accent
	local toast = panel({
		Size = UDim2.fromOffset(0, 40), AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 0.05, Parent = refs.Toasts,
	}, {
		padding(10),
		make("Frame", { Size = UDim2.new(0, 4, 1, 0), BackgroundColor3 = accent, BorderSizePixel = 0 }, { corner(2) }),
		text({
			Position = UDim2.fromOffset(14, 0), Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X,
			Text = tostring(message), Font = Theme.Bold, TextSize = 15,
		}),
	})
	toast.Size = UDim2.fromOffset(0, 40)
	task.delay(3.6, function()
		TweenService:Create(toast, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
		for _, d in ipairs(toast:GetDescendants()) do
			if d:IsA("TextLabel") then TweenService:Create(d, TweenInfo.new(0.35), { TextTransparency = 1 }):Play() end
			if d:IsA("Frame") then TweenService:Create(d, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play() end
			if d:IsA("UIStroke") then TweenService:Create(d, TweenInfo.new(0.35), { Transparency = 1 }):Play() end
		end
		task.wait(0.4)
		toast:Destroy()
	end)
end

-- HUD -----------------------------------------------------------------------------

local SLOT = 56

local function buildHud()
	local hud = make("Frame", { Name = "HUD", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = gui })

	-- crosshair + mining bar
	text({
		Name = "Crosshair", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(30, 30), Text = "+", TextSize = 30, Font = Theme.Bold,
		TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.4, Parent = hud,
	})
	local mineBg = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0.5, 22), Size = UDim2.fromOffset(70, 6),
		BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.4, Visible = false, Parent = hud,
	}, { corner(3) })
	refs.MineFill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Theme.Accent2, Parent = mineBg }, { corner(3) })
	refs.MineBar = mineBg

	-- hotbar
	local width = 9 * SLOT + 8 * 4 + 16
	local bottom = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.fromOffset(width, SLOT + 16 + 40), BackgroundTransparency = 1, Parent = hud,
	})
	local bar = panel({
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1),
		Size = UDim2.fromOffset(width, SLOT + 16), Parent = bottom,
	}, {
		padding(8),
		make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	for i = 1, 9 do
		local w = newSlot(bar, SLOT, i)
		text({
			Position = UDim2.fromOffset(5, 2), Size = UDim2.fromOffset(12, 12), Text = tostring(i),
			TextSize = 10, TextColor3 = Theme.Muted, ZIndex = 3, Parent = w.Frame,
		})
		w.Button.Activated:Connect(function()
			if State.Actions.Select then State.Actions.Select(i) end
		end)
		hotbarSlots[i] = w
	end
	refs.Selector = make("Frame", {
		Size = UDim2.new(1, 6, 1, 6), Position = UDim2.fromOffset(-3, -3), BackgroundTransparency = 1, ZIndex = 5,
	}, { corner(9), make("UIStroke", { Color = Theme.Text, Thickness = 2.5 }) })

	-- health / hunger / armor
	local function statBar(name, color, xScale, anchorX)
		local bg = make("Frame", {
			Name = name, AnchorPoint = Vector2.new(anchorX, 1), Position = UDim2.new(xScale, 0, 1, -(SLOT + 24)),
			Size = UDim2.new(0.5, -4, 0, 18), BackgroundColor3 = Color3.fromRGB(12, 12, 18),
			BackgroundTransparency = 0.2, Parent = bottom,
		}, { corner(6), stroke(0.85) })
		local fill = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, Parent = bg }, {
			corner(6), make("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 190)) }),
		})
		local label = text({
			Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center,
			Font = Theme.Bold, TextSize = 12, TextStrokeTransparency = 0.5, ZIndex = 2, Parent = bg,
		})
		return fill, label
	end
	refs.HealthFill, refs.HealthText = statBar("Health", Theme.Health, 0, 0)
	refs.HungerFill, refs.HungerText = statBar("Hunger", Theme.Hunger, 1, 1)
	refs.Armor = text({
		AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 2, 1, -(SLOT + 46)), Size = UDim2.fromOffset(200, 16),
		TextSize = 12, Font = Theme.Bold, TextColor3 = Color3.fromRGB(190, 200, 220), TextStrokeTransparency = 0.5, Parent = bottom,
	})
	refs.ItemName = text({
		AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, -6), Size = UDim2.fromOffset(300, 22),
		TextXAlignment = Enum.TextXAlignment.Center, Font = Theme.Bold, TextSize = 17,
		TextStrokeTransparency = 0.4, TextTransparency = 1, Parent = bottom,
	})

	-- info panel (top left)
	local info = panel({
		Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(210, 0), AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 0.25, Parent = hud,
	}, { padding(10), make("UIListLayout", { Padding = UDim.new(0, 2) }) })
	refs.InfoTitle = text({ Size = UDim2.new(1, 0, 0, 18), Text = Config.ServerName, Font = Theme.Bold, TextSize = 15, TextColor3 = Theme.Accent2, Parent = info })
	refs.InfoCoords = text({ Size = UDim2.new(1, 0, 0, 16), TextSize = 13, Parent = info })
	refs.InfoTime = text({ Size = UDim2.new(1, 0, 0, 16), TextSize = 13, TextColor3 = Theme.Muted, Parent = info })
	refs.InfoMode = text({ Size = UDim2.new(1, 0, 0, 16), TextSize = 13, TextColor3 = Theme.Muted, Parent = info })
	refs.Info = info

	-- toasts
	refs.Toasts = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 16), Size = UDim2.fromOffset(600, 300),
		BackgroundTransparency = 1, Parent = hud,
	}, { make("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center }) })

	-- quick buttons (top right)
	local quick = make("Frame", {
		AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), Size = UDim2.fromOffset(300, 34),
		BackgroundTransparency = 1, Parent = hud,
	}, { make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 6) }) })
	button("Inventory", { Size = UDim2.fromOffset(92, 34), TextSize = 13, BackgroundTransparency = 0.15, Parent = quick }, function() State.SetOpen("inventory") end)
	button("Players", { Size = UDim2.fromOffset(78, 34), TextSize = 13, BackgroundTransparency = 0.15, Parent = quick }, function() State.SetOpen("players") end)
	button("Menu", { Size = UDim2.fromOffset(64, 34), TextSize = 13, BackgroundTransparency = 0.15, Parent = quick }, function() State.SetOpen("pause") end)

	refs.Hud = hud
end

local function refreshHotbar()
	for i = 1, 9 do
		setSlot(hotbarSlots[i], State.Slots[i])
	end
	refs.Selector.Parent = hotbarSlots[State.Selected].Frame
end

local nameToken = 0
local function flashItemName()
	local stack = State.Slots[State.Selected]
	local item = stack and Items.Get(stack.Id)
	nameToken += 1
	local token = nameToken
	refs.ItemName.Text = item and item.DisplayName or ""
	refs.ItemName.TextTransparency = 0
	task.delay(1.6, function()
		if token == nameToken then
			TweenService:Create(refs.ItemName, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		end
	end)
end

local function refreshStats()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hp = hum and hum.Health or 0
	local max = hum and hum.MaxHealth or Config.Gameplay.MaxHealth
	refs.HealthFill.Size = UDim2.fromScale(math.clamp(hp / max, 0, 1), 1)
	refs.HealthText.Text = ("Health  %d / %d"):format(math.ceil(hp), max)
	local hunger = player:GetAttribute("Hunger") or Config.Hunger.Max
	refs.HungerFill.Size = UDim2.fromScale(math.clamp(hunger / Config.Hunger.Max, 0, 1), 1)
	refs.HungerText.Text = ("Food  %d / %d"):format(hunger, Config.Hunger.Max)

	local points = 0
	for index = 37, 40 do
		local s = State.Slots[index]
		local item = s and Items.Get(s.Id)
		if item and item.Armor then points += item.Armor end
	end
	refs.Armor.Text = points > 0 and ("Armor %d  (-%d%% damage)"):format(points, math.min(80, points * 4)) or ""

	local creative = gamemode() == "creative"
	refs.HealthFill.Parent.Visible = not creative
	refs.HungerFill.Parent.Visible = not creative
end

-- Inventory window -----------------------------------------------------------------

local picked = nil -- slot index picked up for moving
local selectedRecipe = nil
local craftTab = "craft"

local function updatePickedHighlight()
	for index, w in pairs(invSlots) do
		local s = w.Frame:FindFirstChildOfClass("UIStroke")
		if index == picked then
			s.Color, s.Transparency, s.Thickness = Theme.Accent2, 0, 2
		else
			s.Color, s.Transparency, s.Thickness = Theme.Stroke, 0.9, 1
		end
	end
end

local function firstEmpty(from, to)
	for i = from, to do
		if not State.Slots[i] then return i end
	end
	return nil
end

local function quickMove(index)
	local stack = State.Slots[index]
	if not stack then return end
	local item = Items.Get(stack.Id)
	local target
	if index >= 37 then
		target = firstEmpty(10, 36) or firstEmpty(1, 9)
	elseif item.ArmorSlot then
		local armorIndex = ({ head = 37, chest = 38, legs = 39, feet = 40 })[item.ArmorSlot]
		target = not State.Slots[armorIndex] and armorIndex or nil
	end
	if not target then
		target = index <= 9 and firstEmpty(10, 36) or firstEmpty(1, 9)
	end
	if target then Net.Fire("MoveSlot", index, target) end
end

local function onInvSlotClick(index, right)
	local shift = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
	if shift and not picked then
		quickMove(index)
		return
	end
	if picked then
		if picked == index then
			picked = nil
		elseif right then
			Net.Fire("MoveSlot", picked, index, 1)
			local s = State.Slots[picked]
			if not s or s.Count <= 1 then picked = nil end
		else
			Net.Fire("MoveSlot", picked, index)
			picked = nil
		end
	elseif State.Slots[index] then
		if right then
			-- split half into an empty slot
			local stack = State.Slots[index]
			local empty = firstEmpty(10, 36) or firstEmpty(1, 9)
			if empty and stack.Count > 1 then
				Net.Fire("MoveSlot", index, empty, math.floor(stack.Count / 2))
			end
		else
			picked = index
		end
	end
	updatePickedHighlight()
end

local function countOf(id)
	local total = 0
	for i = 1, 36 do
		local s = State.Slots[i]
		if s and s.Id == id then total += s.Count end
	end
	return total
end

local function canCraft(recipe)
	for input, amount in pairs(recipe.Inputs) do
		if countOf(input) < amount then return false end
	end
	return true
end

local refreshCrafting

local function buildInventory()
	local window = panel({
		Name = "Inventory", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(980, 430), Visible = false, ZIndex = 10, Parent = gui,
	}, { padding(16) })
	refs.InvWindow = window

	refs.InvTitle = text({ Size = UDim2.new(1, -50, 0, 26), Text = "Inventory", Font = Theme.Bold, TextSize = 22, Parent = window })
	button("X", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 0), Size = UDim2.fromOffset(32, 30), Parent = window }, function()
		State.SetOpen(nil)
	end)

	local content = make("Frame", { Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, 0, 1, -40), BackgroundTransparency = 1, Parent = window })

	-- armor column
	local armorCol = make("Frame", { Size = UDim2.new(0, 150, 1, 0), BackgroundTransparency = 1, Parent = content })
	text({ Size = UDim2.new(1, 0, 0, 18), Text = "ARMOR", Font = Theme.Bold, TextSize = 12, TextColor3 = Theme.Muted, Parent = armorCol })
	local armorNames = { "Head", "Chest", "Legs", "Feet" }
	for i = 1, 4 do
		local index = 36 + i
		local w = newSlot(armorCol, 52)
		w.Frame.Position = UDim2.fromOffset(0, 24 + (i - 1) * 58)
		text({ Position = UDim2.fromOffset(62, 24 + (i - 1) * 58), Size = UDim2.fromOffset(80, 52), Text = armorNames[i], TextColor3 = Theme.Muted, TextSize = 13, Parent = armorCol })
		w.Button.MouseButton1Click:Connect(function() onInvSlotClick(index, false) end)
		w.Button.MouseButton2Click:Connect(function() onInvSlotClick(index, true) end)
		hookTooltip(w)
		invSlots[index] = w
	end
	refs.ArmorLabel = text({ Position = UDim2.fromOffset(0, 262), Size = UDim2.new(1, 0, 0, 18), TextSize = 13, TextColor3 = Theme.Muted, Parent = armorCol })

	-- main grid
	local mid = make("Frame", { Position = UDim2.fromOffset(166, 0), Size = UDim2.fromOffset(9 * 52 + 8 * 4, 360), BackgroundTransparency = 1, Parent = content })
	text({ Size = UDim2.new(1, 0, 0, 18), Text = "BACKPACK", Font = Theme.Bold, TextSize = 12, TextColor3 = Theme.Muted, Parent = mid })
	local grid = make("Frame", { Position = UDim2.fromOffset(0, 24), Size = UDim2.fromOffset(9 * 52 + 8 * 4, 3 * 52 + 2 * 4), BackgroundTransparency = 1, Parent = mid }, {
		make("UIGridLayout", { CellSize = UDim2.fromOffset(52, 52), CellPadding = UDim2.fromOffset(4, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	text({ Position = UDim2.fromOffset(0, 200), Size = UDim2.new(1, 0, 0, 18), Text = "HOTBAR", Font = Theme.Bold, TextSize = 12, TextColor3 = Theme.Muted, Parent = mid })
	local hot = make("Frame", { Position = UDim2.fromOffset(0, 224), Size = UDim2.fromOffset(9 * 52 + 8 * 4, 52), BackgroundTransparency = 1, Parent = mid }, {
		make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	for index = 1, 36 do
		local w = newSlot(index <= 9 and hot or grid, 52, index)
		w.Button.MouseButton1Click:Connect(function() onInvSlotClick(index, false) end)
		w.Button.MouseButton2Click:Connect(function() onInvSlotClick(index, true) end)
		hookTooltip(w)
		invSlots[index] = w
	end
	text({
		Position = UDim2.fromOffset(0, 286), Size = UDim2.new(1, 0, 0, 40), TextWrapped = true, TextSize = 12,
		TextColor3 = Theme.Muted, TextYAlignment = Enum.TextYAlignment.Top, Parent = mid,
		Text = "Click to pick up, click again to place. Right-click: place one / split. Shift-click: quick move. Click outside the window to drop.",
	})

	-- crafting column
	local right = make("Frame", { Position = UDim2.fromOffset(166 + 9 * 52 + 8 * 4 + 16, 0), Size = UDim2.new(1, -(166 + 9 * 52 + 8 * 4 + 16), 1, 0), BackgroundTransparency = 1, Parent = content })
	local tabs = make("Frame", { Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1, Parent = right }, {
		make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6) }),
	})
	refs.TabCraft = button("Crafting", { Size = UDim2.fromOffset(100, 30), TextSize = 13, Parent = tabs }, function()
		craftTab = "craft"
		refreshCrafting()
	end)
	refs.TabCreative = button("Creative", { Size = UDim2.fromOffset(100, 30), TextSize = 13, Parent = tabs }, function()
		craftTab = "creative"
		refreshCrafting()
	end)

	refs.RecipeList = make("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 38), Size = UDim2.new(1, 0, 1, -170), BackgroundTransparency = 1,
		ScrollBarThickness = 4, ScrollBarImageColor3 = Theme.Accent, CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, Parent = right,
	}, { make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }) })

	refs.CreativeGrid = make("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 38), Size = UDim2.new(1, 0, 1, -38), BackgroundTransparency = 1,
		ScrollBarThickness = 4, ScrollBarImageColor3 = Theme.Accent, CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y, BorderSizePixel = 0, Visible = false, Parent = right,
	}, { make("UIGridLayout", { CellSize = UDim2.fromOffset(46, 46), CellPadding = UDim2.fromOffset(4, 4), SortOrder = Enum.SortOrder.LayoutOrder }) })
	for order, item in ipairs(Items.List) do
		local w = newSlot(refs.CreativeGrid, 46, order)
		setSlot(w, { Id = item.Id, Count = 1 })
		hookTooltip(w)
		w.Button.Activated:Connect(function() Net.Fire("CreativeGive", item.Id) end)
	end

	local detail = panel({
		Position = UDim2.new(0, 0, 1, -124), Size = UDim2.new(1, 0, 0, 124), BackgroundColor3 = Theme.Slot,
		BackgroundTransparency = 0.3, Parent = right,
	}, { padding(10) })
	refs.Detail = detail
	refs.DetailTitle = text({ Size = UDim2.new(1, 0, 0, 18), Font = Theme.Bold, TextSize = 14, Parent = detail })
	refs.DetailNeeds = text({ Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, 0, 0, 44), TextSize = 12, TextWrapped = true, RichText = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = Theme.Muted, Parent = detail })
	refs.CraftOne = button("Craft", { Position = UDim2.new(0, 0, 1, -34), Size = UDim2.new(0.5, -4, 0, 34), BackgroundColor3 = Theme.Accent, HoverColor = Theme.Accent2, Parent = detail }, function()
		if selectedRecipe then Net.Fire("Craft", selectedRecipe.Id, 1) end
	end)
	refs.CraftMany = button("Craft x8", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 1, -34), Size = UDim2.new(0.5, -4, 0, 34), Parent = detail }, function()
		if selectedRecipe then Net.Fire("Craft", selectedRecipe.Id, 8) end
	end)
end

refreshCrafting = function()
	if not refs.RecipeList then return end
	local creative = gamemode() == "creative"
	refs.TabCreative.Visible = creative
	if not creative then craftTab = "craft" end
	refs.TabCraft.BackgroundColor3 = craftTab == "craft" and Theme.Accent or Theme.Slot
	refs.TabCreative.BackgroundColor3 = craftTab == "creative" and Theme.Accent or Theme.Slot
	refs.RecipeList.Visible = craftTab == "craft"
	refs.Detail.Visible = craftTab == "craft"
	refs.CreativeGrid.Visible = craftTab == "creative"

	for _, child in ipairs(refs.RecipeList:GetChildren()) do
		if child:IsA("GuiObject") then child:Destroy() end
	end
	local order = 0
	local stillThere = false
	for _, recipe in ipairs(Recipes.List) do
		if Recipes.AvailableAt(recipe, State.Station) then
			order += 1
			local item = Items.Get(recipe.Output)
			local ok = canCraft(recipe)
			local row = button("", {
				Size = UDim2.new(1, -8, 0, 34), LayoutOrder = ok and order or order + 1000,
				BackgroundColor3 = recipe == selectedRecipe and Theme.Accent or Theme.Slot,
				BackgroundTransparency = ok and 0 or 0.4, Parent = refs.RecipeList,
			}, function()
				selectedRecipe = recipe
				refreshCrafting()
			end)
			make("Frame", { Position = UDim2.fromOffset(6, 6), Size = UDim2.fromOffset(22, 22), BackgroundColor3 = item.Color, Parent = row }, { corner(4) })
			text({
				Position = UDim2.fromOffset(36, 0), Size = UDim2.new(1, -44, 1, 0), RichText = true,
				Text = item.DisplayName .. (recipe.Count > 1 and (" <font color='#a29db6'>x" .. recipe.Count .. "</font>") or ""),
				TextColor3 = ok and Theme.Text or Theme.Muted, TextSize = 13, Parent = row,
			})
			if recipe == selectedRecipe then stillThere = true end
		end
	end
	if not State.Station then
		order += 2000
		text({
			Size = UDim2.new(1, -8, 0, 34), LayoutOrder = order, TextWrapped = true, TextSize = 12, TextColor3 = Theme.Muted,
			Text = "Click a Workbench or Furnace for more recipes.", Parent = refs.RecipeList,
		})
	end
	if not stillThere then selectedRecipe = nil end

	if selectedRecipe then
		local item = Items.Get(selectedRecipe.Output)
		refs.DetailTitle.Text = item.DisplayName .. (selectedRecipe.Count > 1 and ("  x" .. selectedRecipe.Count) or "")
		local parts = {}
		for input, amount in pairs(selectedRecipe.Inputs) do
			local have = countOf(input)
			local color = have >= amount and "#4ade80" or "#f87171"
			table.insert(parts, ("<font color='%s'>%s %d/%d</font>"):format(color, Items.Get(input).DisplayName, have, amount))
		end
		refs.DetailNeeds.Text = table.concat(parts, "   ")
		refs.CraftOne.Visible, refs.CraftMany.Visible = true, true
	else
		refs.DetailTitle.Text = "Pick a recipe"
		refs.DetailNeeds.Text = "Green recipes can be crafted with what you have."
		refs.CraftOne.Visible, refs.CraftMany.Visible = false, false
	end
end

local function refreshInventory()
	for index, w in pairs(invSlots) do
		setSlot(w, State.Slots[index])
	end
	if picked and not State.Slots[picked] then picked = nil end
	updatePickedHighlight()
	local points = 0
	for index = 37, 40 do
		local s = State.Slots[index]
		local item = s and Items.Get(s.Id)
		if item and item.Armor then points += item.Armor end
	end
	refs.ArmorLabel.Text = "Armor points: " .. points
	local titles = { workbench = "Workbench", furnace = "Furnace" }
	refs.InvTitle.Text = titles[State.Station] or "Inventory"
	refreshCrafting()
end

-- Players window -------------------------------------------------------------------

local function buildPlayers()
	local window = panel({
		Name = "Players", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 60),
		Size = UDim2.fromOffset(300, 420), Visible = false, ZIndex = 10, Parent = gui,
	}, { padding(14) })
	refs.PlayersTitle = text({ Size = UDim2.new(1, 0, 0, 22), Font = Theme.Bold, TextSize = 18, Parent = window })
	refs.PlayersList = make("ScrollingFrame", {
		Position = UDim2.fromOffset(0, 32), Size = UDim2.new(1, 0, 1, -32), BackgroundTransparency = 1,
		ScrollBarThickness = 4, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
		BorderSizePixel = 0, Parent = window,
	}, { make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }) })
	refs.PlayersWindow = window
end

local function refreshPlayers()
	if not refs.PlayersList then return end
	local list = Players:GetPlayers()
	table.sort(list, function(a, b)
		local ra, rb = a:GetAttribute("Rank") or 0, b:GetAttribute("Rank") or 0
		if ra ~= rb then return ra > rb end
		return a.Name < b.Name
	end)
	refs.PlayersTitle.Text = ("Players  %d / %d"):format(#list, ReplicatedStorage:GetAttribute("MaxPlayers") or Config.MaxPlayers)
	for _, child in ipairs(refs.PlayersList:GetChildren()) do
		if child:IsA("GuiObject") then child:Destroy() end
	end
	for order, p in ipairs(list) do
		local rank = p:GetAttribute("Rank") or 0
		local row = make("Frame", {
			Size = UDim2.new(1, -6, 0, 40), BackgroundColor3 = Theme.Slot, BackgroundTransparency = p == player and 0 or 0.3,
			LayoutOrder = order, Parent = refs.PlayersList,
		}, { corner(8) })
		text({ Position = UDim2.fromOffset(10, 3), Size = UDim2.new(1, -90, 0, 18), Text = p.DisplayName, Font = Theme.Bold, TextSize = 14, Parent = row })
		text({ Position = UDim2.fromOffset(10, 20), Size = UDim2.new(1, -90, 0, 16), Text = "@" .. p.Name, TextSize = 11, TextColor3 = Theme.Muted, Parent = row })
		text({
			AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 0), Size = UDim2.fromOffset(80, 40),
			TextXAlignment = Enum.TextXAlignment.Right, Font = Theme.Bold, TextSize = 12, TextColor3 = RANK_COLORS[rank],
			Text = RANK_NAMES[rank] .. (p:GetAttribute("Gamemode") == "creative" and "  ·  C" or ""), Parent = row,
		})
	end
end

-- Pause menu -----------------------------------------------------------------------

local saveToken = 0
local function settingsChanged()
	State.Emit("Settings")
	saveToken += 1
	local token = saveToken
	task.delay(1.5, function()
		if token == saveToken then Net.Fire("SaveSettings", State.Settings) end
	end)
end

local function buildMenu()
	local window = panel({
		Name = "Menu", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(420, 470), Visible = false, ZIndex = 10, Parent = gui,
	}, { padding(18) })
	refs.MenuWindow = window
	refs.MenuTitle = text({ Size = UDim2.new(1, 0, 0, 28), Text = Config.ServerName, Font = Theme.Bold, TextSize = 24, Parent = window })
	local pages = {}
	local function page(name)
		local f = make("Frame", { Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 1, -44), BackgroundTransparency = 1, Visible = false, Parent = window }, {
			make("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
		})
		pages[name] = f
		return f
	end
	local function show(name)
		for n, f in pairs(pages) do f.Visible = n == name end
		if name == "info" and refs.RefreshServerInfo then refs.RefreshServerInfo() end
	end
	refs.ShowMenuPage = show

	local wide = UDim2.new(1, 0, 0, 44)
	local main = page("main")
	button("Resume", { Size = wide, BackgroundColor3 = Theme.Accent, HoverColor = Theme.Accent2, LayoutOrder = 1, Parent = main }, function() State.SetOpen(nil) end)
	button("Settings", { Size = wide, LayoutOrder = 2, Parent = main }, function() show("settings") end)
	button("Server info", { Size = wide, LayoutOrder = 3, Parent = main }, function() show("info") end)
	button("Controls", { Size = wide, LayoutOrder = 4, Parent = main }, function() show("controls") end)
	button("Players", { Size = wide, LayoutOrder = 5, Parent = main }, function() State.SetOpen("players") end)

	-- settings
	local settings = page("settings")
	local function toggleRow(order, label, key)
		local row = make("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1, LayoutOrder = order, Parent = settings })
		text({ Size = UDim2.new(1, -90, 1, 0), Text = label, Parent = row })
		local b
		b = button("", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(80, 32), Parent = row }, function()
			State.Settings[key] = not State.Settings[key]
			b.Text = State.Settings[key] and "On" or "Off"
			b.BackgroundColor3 = State.Settings[key] and Theme.Accent or Theme.Slot
			settingsChanged()
		end)
		local function sync()
			b.Text = State.Settings[key] and "On" or "Off"
			b.BackgroundColor3 = State.Settings[key] and Theme.Accent or Theme.Slot
		end
		State.On("Settings", sync)
		sync()
	end
	local function stepRow(order, label, key, step, min, max, fmt)
		local row = make("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1, LayoutOrder = order, Parent = settings })
		text({ Size = UDim2.new(1, -150, 1, 0), Text = label, Parent = row })
		local value = text({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -40, 0.5, 0), Size = UDim2.fromOffset(60, 32), TextXAlignment = Enum.TextXAlignment.Center, Font = Theme.Bold, Parent = row })
		local function sync() value.Text = fmt(State.Settings[key]) end
		local function change(delta)
			State.Settings[key] = math.clamp(math.floor((State.Settings[key] + delta) * 100 + 0.5) / 100, min, max)
			sync()
			settingsChanged()
		end
		button("-", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -104, 0.5, 0), Size = UDim2.fromOffset(34, 32), Parent = row }, function() change(-step) end)
		button("+", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = UDim2.fromOffset(34, 32), Parent = row }, function() change(step) end)
		State.On("Settings", sync)
		sync()
	end
	toggleRow(1, "Show coordinates", "ShowCoords")
	toggleRow(2, "Block outline", "Outline")
	toggleRow(3, "First person (V)", "FirstPerson")
	stepRow(4, "Field of view", "FOV", 5, 50, 110, function(v) return tostring(v) end)
	stepRow(5, "UI size", "UIScale", 0.1, 0.6, 1.4, function(v) return math.floor(v * 100 + 0.5) .. "%" end)
	button("Back", { Size = wide, LayoutOrder = 10, Parent = settings }, function() show("main") end)

	-- server info
	local info = page("info")
	local infoText = text({ Size = UDim2.new(1, 0, 0, 300), TextWrapped = true, RichText = true, TextYAlignment = Enum.TextYAlignment.Top, LineHeight = 1.3, LayoutOrder = 1, Parent = info })
	button("Back", { Size = wide, LayoutOrder = 10, Parent = info }, function() show("main") end)
	refs.RefreshServerInfo = function()
		local started = ReplicatedStorage:GetAttribute("StartTime") or os.time()
		local up = os.time() - started
		local function row(k, v) return ("<font color='#a29db6'>%s</font>   %s"):format(k, tostring(v)) end
		infoText.Text = table.concat({
			row("Server", ReplicatedStorage:GetAttribute("ServerName") or Config.ServerName),
			row("Version", ReplicatedStorage:GetAttribute("Version") or Config.Version),
			row("Players", #Players:GetPlayers() .. " / " .. (ReplicatedStorage:GetAttribute("MaxPlayers") or Config.MaxPlayers)),
			row("Uptime", ("%dh %02dm"):format(math.floor(up / 3600), math.floor(up % 3600 / 60))),
			row("Your gamemode", gamemode()),
			row("Your rank", RANK_NAMES[player:GetAttribute("Rank") or 0]),
			row("PvP", ReplicatedStorage:GetAttribute("PvP") and "On" or "Off"),
			row("Weather", ReplicatedStorage:GetAttribute("Weather") or "clear"),
			row("World seed", ReplicatedStorage:GetAttribute("Seed") or "?"),
		}, "\n")
	end

	-- controls
	local controls = page("controls")
	text({
		Size = UDim2.new(1, 0, 0, 320), TextWrapped = true, RichText = true, TextYAlignment = Enum.TextYAlignment.Top,
		TextSize = 13, LineHeight = 1.25, LayoutOrder = 1, Parent = controls,
		Text = table.concat({
			"<b>Keyboard &amp; mouse</b>",
			"Left click: mine / attack     Right click: place / use / eat",
			"1-9 or wheel: hotbar     E: inventory     Q: drop (Ctrl+Q stack)",
			"Shift: sprint     Tab: players     P: menu     V: first person",
			"",
			"<b>Controller</b>",
			"RT: mine     LT: place     LB / RB: hotbar     Y: inventory",
			"X: drop     L3: sprint     Select: players     Start / DPad up: menu",
			"",
			"<b>Touch</b>",
			"Aim with the crosshair, hold MINE, tap USE. Tap hotbar slots to select.",
			"",
			"Type /help in chat for commands.",
		}, "\n"),
	})
	button("Back", { Size = wide, LayoutOrder = 10, Parent = controls }, function() show("main") end)
end

-- Touch buttons --------------------------------------------------------------------

local function buildTouch()
	if not (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled) then return end
	local cluster = make("Frame", {
		AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -24, 1, -220), Size = UDim2.fromOffset(170, 170),
		BackgroundTransparency = 1, Parent = refs.Hud,
	})
	local function round(label, pos, size)
		return make("TextButton", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = pos, Size = UDim2.fromOffset(size, size),
			BackgroundColor3 = Theme.Panel, BackgroundTransparency = 0.3, Text = label, Font = Theme.Bold,
			TextSize = 14, TextColor3 = Theme.Text, AutoButtonColor = true, Parent = cluster,
		}, { make("UICorner", { CornerRadius = UDim.new(1, 0) }), stroke(0.7) })
	end
	local mine = round("MINE", UDim2.fromOffset(110, 110), 78)
	local use = round("USE", UDim2.fromOffset(30, 70), 58)
	local sprint = round("RUN", UDim2.fromOffset(120, 20), 50)
	local drop = round("DROP", UDim2.fromOffset(40, 150), 46)
	mine.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch and State.Actions.MineDown then State.Actions.MineDown() end
	end)
	mine.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch and State.Actions.MineUp then State.Actions.MineUp() end
	end)
	use.Activated:Connect(function() if State.Actions.Use then State.Actions.Use() end end)
	drop.Activated:Connect(function() if State.Actions.Drop then State.Actions.Drop(false) end end)
	sprint.Activated:Connect(function()
		if State.Actions.ToggleSprint then
			local on = State.Actions.ToggleSprint()
			sprint.BackgroundColor3 = on and Theme.Accent or Theme.Panel
		end
	end)
end

-- Windows --------------------------------------------------------------------------

local function applyOpen(name)
	refs.Backdrop.Visible = name ~= nil
	refs.Backdrop.Modal = name ~= nil
	refs.InvWindow.Visible = name == "inventory"
	refs.PlayersWindow.Visible = name == "players"
	refs.MenuWindow.Visible = name == "pause"
	tooltip.Visible = false
	if name ~= "inventory" then picked = nil end
	if name == "inventory" then refreshInventory() end
	if name == "players" then refreshPlayers() end
	if name == "pause" then refs.ShowMenuPage("main") end
end

-- Public ---------------------------------------------------------------------------

function UI.SetMining(progress)
	if not refs.MineBar then return end
	refs.MineBar.Visible = progress ~= nil
	if progress then refs.MineFill.Size = UDim2.fromScale(math.clamp(progress, 0, 1), 1) end
end

function UI.Init()
	gui = make("ScreenGui", {
		Name = "KitsuneUI", ResetOnSpawn = false, IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = player:WaitForChild("PlayerGui"),
	})
	scale = make("UIScale", { Parent = gui })

	refs.Backdrop = make("TextButton", {
		Name = "Backdrop", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.55, Text = "", AutoButtonColor = false, Visible = false, ZIndex = 5, Parent = gui,
	})
	refs.Backdrop.Activated:Connect(function()
		if State.Open == "inventory" and picked then
			Net.Fire("DropSlot", picked)
			picked = nil
			updatePickedHighlight()
		elseif State.Open ~= "inventory" then
			State.SetOpen(nil)
		end
	end)

	buildHud()
	buildInventory()
	buildPlayers()
	buildMenu()
	buildTouch()

	tooltip = panel({ Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, Visible = false, ZIndex = 50, Parent = gui }, {
		make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }),
	})
	tooltipLabel = text({ Size = UDim2.new(0, 0, 1, 0), AutomaticSize = Enum.AutomaticSize.X, Font = Theme.Bold, TextSize = 13, ZIndex = 51, Parent = tooltip })

	-- state wiring
	State.On("Inventory", function()
		refreshHotbar()
		refreshStats()
		if State.Open == "inventory" then refreshInventory() end
	end)
	State.On("Selected", function()
		refreshHotbar()
		flashItemName()
	end)
	State.On("Open", applyOpen)
	State.On("Settings", function()
		updateScale()
		refs.Info.Visible = State.Settings.ShowCoords
	end)

	local camera = workspace.CurrentCamera
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	updateScale()

	player:GetAttributeChangedSignal("Hunger"):Connect(refreshStats)
	player:GetAttributeChangedSignal("Gamemode"):Connect(function()
		refreshStats()
		if State.Open == "inventory" then refreshCrafting() end
	end)
	local function onChar(char)
		local hum = char:WaitForChild("Humanoid")
		hum.HealthChanged:Connect(refreshStats)
		hum:GetPropertyChangedSignal("MaxHealth"):Connect(refreshStats)
		refreshStats()
	end
	if player.Character then task.spawn(onChar, player.Character) end
	player.CharacterAdded:Connect(onChar)
	Players.PlayerAdded:Connect(function() if State.Open == "players" then refreshPlayers() end end)
	Players.PlayerRemoving:Connect(function() task.defer(function() if State.Open == "players" then refreshPlayers() end end) end)

	-- per-frame bits: tooltip follows the mouse, info panel text
	local acc = 0
	RunService.RenderStepped:Connect(function(dt)
		if tooltip.Visible then
			local m = UserInputService:GetMouseLocation()
			tooltip.Position = UDim2.fromOffset(m.X / scale.Scale + 14, m.Y / scale.Scale + 10)
		end
		acc += dt
		if acc < 0.2 then return end
		acc = 0
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root then
			local x, y, z = Voxel.ToBlock(root.Position)
			refs.InfoCoords.Text = ("XYZ  %d  %d  %d"):format(x, y, z)
		end
		local t = Lighting.ClockTime
		local weather = ReplicatedStorage:GetAttribute("Weather") or "clear"
		local night = t < 6.3 or t > 17.8
		refs.InfoTime.Text = ("%s %02d:%02d  ·  %s"):format(night and "Night" or "Day", math.floor(t), math.floor((t % 1) * 60), weather)
		refs.InfoMode.Text = ("%s  ·  %d online"):format(gamemode() == "creative" and "Creative" or "Survival", #Players:GetPlayers())
	end)

	refreshHotbar()
	refreshStats()
	refs.Info.Visible = State.Settings.ShowCoords
end

return UI
