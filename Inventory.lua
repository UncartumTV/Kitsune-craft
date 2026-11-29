-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Inventory
	---------
	Slots 1-9 are the hotbar, 10-36 the main inventory, 37-40 armor
	(head, chest, legs, feet). A stack is { Id, Count, Dur }.

	The server is the only one that changes inventories; the client gets a copy
	through the "Inventory" remote after every change.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Items = require(Shared.Items)
local Net = require(Shared.Net)

local Services = script.Parent
local PlayerData = require(Services.PlayerData)

local Inventory = {}

Inventory.HOTBAR = 9
Inventory.MAIN = 36
Inventory.TOTAL = 40
Inventory.ArmorSlots = { [37] = "head", [38] = "chest", [39] = "legs", [40] = "feet" }
Inventory.ArmorSlotIndex = { head = 37, chest = 38, legs = 39, feet = 40 }

local pendingSync = {}

local function slotsOf(player)
	local profile = PlayerData.Get(player)
	return profile and profile.Slots
end
Inventory.Slots = slotsOf

function Inventory.Sync(player)
	if pendingSync[player] then return end
	pendingSync[player] = true
	task.defer(function()
		pendingSync[player] = nil
		local profile = PlayerData.Get(player)
		if not profile or not player.Parent then return end
		local copy = {}
		for index, stack in pairs(profile.Slots) do
			copy[tostring(index)] = { Id = stack.Id, Count = stack.Count, Dur = stack.Dur }
		end
		Net.Fire(player, "Inventory", copy, profile.Selected)
	end)
end

local function newStack(id, count, dur)
	local item = Items.Get(id)
	if item.Durability and dur == nil then
		dur = item.Durability
	end
	return { Id = id, Count = count, Dur = dur }
end

-- Adds items, returns how many did NOT fit
function Inventory.Add(player, id, count, dur)
	local slots = slotsOf(player)
	local item = Items.Get(id)
	if not slots or not item or count <= 0 then return count end
	local stackable = item.MaxStack > 1

	if stackable then
		for index = 1, Inventory.MAIN do
			local s = slots[index]
			if s and s.Id == id and s.Count < item.MaxStack then
				local add = math.min(count, item.MaxStack - s.Count)
				s.Count += add
				count -= add
				if count <= 0 then break end
			end
		end
	end
	while count > 0 do
		local free
		for index = 1, Inventory.MAIN do
			if not slots[index] then
				free = index
				break
			end
		end
		if not free then break end
		local add = math.min(count, item.MaxStack)
		slots[free] = newStack(id, add, dur)
		count -= add
	end
	Inventory.Sync(player)
	return count
end

function Inventory.Count(player, id)
	local slots = slotsOf(player)
	if not slots then return 0 end
	local total = 0
	for index = 1, Inventory.MAIN do
		local s = slots[index]
		if s and s.Id == id then total += s.Count end
	end
	return total
end

-- Removes items if the player has enough; returns true on success
function Inventory.Remove(player, id, count)
	if Inventory.Count(player, id) < count then return false end
	local slots = slotsOf(player)
	for index = Inventory.MAIN, 1, -1 do
		local s = slots[index]
		if s and s.Id == id then
			local take = math.min(count, s.Count)
			s.Count -= take
			count -= take
			if s.Count <= 0 then slots[index] = nil end
			if count <= 0 then break end
		end
	end
	Inventory.Sync(player)
	return true
end

function Inventory.GetSelected(player)
	local profile = PlayerData.Get(player)
	return profile and profile.Selected or 1
end

function Inventory.SetSelected(player, index)
	local profile = PlayerData.Get(player)
	if profile and type(index) == "number" and index >= 1 and index <= 9 and index == math.floor(index) then
		profile.Selected = index
	end
end

-- Returns stack, itemDef, slotIndex of the held item (stack may be nil)
function Inventory.GetHeld(player)
	local slots = slotsOf(player)
	if not slots then return nil, nil, 1 end
	local index = Inventory.GetSelected(player)
	local stack = slots[index]
	return stack, stack and Items.Get(stack.Id), index
end

function Inventory.ConsumeHeld(player, amount)
	if player:GetAttribute("Gamemode") == "creative" then return true end
	local slots = slotsOf(player)
	local index = Inventory.GetSelected(player)
	local stack = slots and slots[index]
	if not stack or stack.Count < amount then return false end
	stack.Count -= amount
	if stack.Count <= 0 then slots[index] = nil end
	Inventory.Sync(player)
	return true
end

-- Wears down the held tool; breaks it at 0
function Inventory.DamageHeld(player, amount)
	if player:GetAttribute("Gamemode") == "creative" then return end
	local stack, item, index = Inventory.GetHeld(player)
	if not stack or not item or not item.Durability then return end
	stack.Dur = (stack.Dur or item.Durability) - amount
	if stack.Dur <= 0 then
		slotsOf(player)[index] = nil
		Net.Fire(player, "Notify", "Your " .. item.DisplayName .. " broke!", "warning")
	end
	Inventory.Sync(player)
end

function Inventory.DamageArmor(player, amount)
	if player:GetAttribute("Gamemode") == "creative" then return end
	local slots = slotsOf(player)
	if not slots then return end
	local changed = false
	for index in pairs(Inventory.ArmorSlots) do
		local stack = slots[index]
		if stack then
			local item = Items.Get(stack.Id)
			stack.Dur = (stack.Dur or item.Durability) - amount
			if stack.Dur <= 0 then
				slots[index] = nil
				Net.Fire(player, "Notify", "Your " .. item.DisplayName .. " broke!", "warning")
			end
			changed = true
		end
	end
	if changed then Inventory.Sync(player) end
end

function Inventory.ArmorPoints(player)
	local slots = slotsOf(player)
	if not slots then return 0 end
	local points = 0
	for index in pairs(Inventory.ArmorSlots) do
		local stack = slots[index]
		local item = stack and Items.Get(stack.Id)
		if item and item.Armor then points += item.Armor end
	end
	return points
end

local function validIndex(i)
	return type(i) == "number" and i == math.floor(i) and i >= 1 and i <= Inventory.TOTAL
end

local function fits(index, stack)
	local armorSlot = Inventory.ArmorSlots[index]
	if not armorSlot then return true end
	if not stack then return true end
	local item = Items.Get(stack.Id)
	return item.ArmorSlot == armorSlot
end

-- Drag & drop: move `count` (nil = all) from one slot to another, merging or swapping
function Inventory.Move(player, from, to, count)
	local slots = slotsOf(player)
	if not slots or not validIndex(from) or not validIndex(to) or from == to then return end
	local source = slots[from]
	if not source then return end
	if count ~= nil then
		if type(count) ~= "number" or count ~= math.floor(count) then return end
		count = math.clamp(count, 1, source.Count)
	else
		count = source.Count
	end
	local item = Items.Get(source.Id)
	local target = slots[to]

	if not fits(to, source) then return end

	if not target then
		if count == source.Count then
			slots[to] = source
			slots[from] = nil
		else
			slots[to] = { Id = source.Id, Count = count, Dur = source.Dur }
			source.Count -= count
		end
	elseif target.Id == source.Id and item.MaxStack > 1 then
		local add = math.min(count, item.MaxStack - target.Count)
		target.Count += add
		source.Count -= add
		if source.Count <= 0 then slots[from] = nil end
	elseif count == source.Count then
		if not fits(from, target) then return end
		slots[to], slots[from] = source, target
	end
	Inventory.Sync(player)
end

function Inventory.Drop(player, from, count)
	local slots = slotsOf(player)
	if not slots or not validIndex(from) then return end
	local stack = slots[from]
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not stack or not root then return end
	if count == nil then count = stack.Count end
	if type(count) ~= "number" or count ~= math.floor(count) then return end
	count = math.clamp(count, 1, stack.Count)
	stack.Count -= count
	local dur = stack.Dur
	if stack.Count <= 0 then slots[from] = nil end
	Inventory.Sync(player)

	local ItemDrops = require(Services.ItemDrops)
	local look = root.CFrame.LookVector
	ItemDrops.Spawn(stack.Id, count, root.Position + look * 3 + Vector3.new(0, 1, 0), dur, look * 18 + Vector3.new(0, 10, 0), player)
end

-- Throws every item on the ground (death)
function Inventory.DropAll(player, position)
	local slots = slotsOf(player)
	if not slots then return end
	local ItemDrops = require(Services.ItemDrops)
	local rng = Random.new()
	for index, stack in pairs(slots) do
		local push = Vector3.new(rng:NextNumber(-12, 12), rng:NextNumber(8, 16), rng:NextNumber(-12, 12))
		ItemDrops.Spawn(stack.Id, stack.Count, position + Vector3.new(0, 1, 0), stack.Dur, push)
		slots[index] = nil
	end
	Inventory.Sync(player)
end

function Inventory.CreativeGive(player, id)
	if player:GetAttribute("Gamemode") ~= "creative" then return end
	local item = Items.Get(id)
	if not item then return end
	Inventory.Add(player, id, item.MaxStack)
end

return Inventory
