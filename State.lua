-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	State
	-----
	What the client knows: its copy of the inventory, the selected hotbar slot,
	settings and which window is open. Modules talk to each other through
	State.On / State.Emit instead of requiring each other.

	Events:
	  "Inventory"        inventory copy changed
	  "Selected"         hotbar selection changed
	  "Open"   (name)    a window opened/closed (nil = gameplay)
	  "Settings"         settings changed
	  "Mining" (progress 0-1 or nil)
	  "Target" (info or nil)
]]

local State = {
	Slots = {},          -- [index] = { Id, Count, Dur }
	Selected = 1,
	Open = nil,          -- nil | "inventory" | "players" | "pause"
	Station = nil,       -- nil | "workbench" | "furnace" (crafting station the inventory was opened at)
	Settings = {
		ShowCoords = true,
		Outline = true,
		FirstPerson = false,
		FOV = 70,
		UIScale = 1,
	},
	Actions = {},        -- filled in by Controls, called by on-screen buttons
}

local events = {}

function State.On(name, fn)
	local list = events[name]
	if not list then
		list = {}
		events[name] = list
	end
	table.insert(list, fn)
end

function State.Emit(name, ...)
	for _, fn in ipairs(events[name] or {}) do
		task.spawn(fn, ...)
	end
end

function State.SetOpen(name, station)
	if State.Open == name and station == State.Station then
		name = nil
	end
	State.Open = name
	State.Station = name == "inventory" and station or nil
	State.Emit("Open", name)
end

function State.HeldStack()
	return State.Slots[State.Selected]
end

return State
