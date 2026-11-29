-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Net
	---
	One place that defines every RemoteEvent. The server creates them, the client waits for them.

	Server:
	  Net.On(name, handler, ratePerSecond)  -- handler(player, ...) ; extra calls above the rate are dropped
	  Net.Fire(player, name, ...)
	  Net.FireAll(name, ...)
	Client:
	  Net.Fire(name, ...)
	  Net.Listen(name, handler)

	Security rule: the client only ever *asks*. Every handler on the server re-checks everything.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local Net = {}

Net.Events = {
	-- client -> server
	"StartMining", "BreakBlock", "Interact", "Attack", "SelectSlot", "MoveSlot",
	"DropSlot", "Craft", "CreativeGive", "Sprint", "SaveSettings", "Swing",
	-- server -> client
	"Inventory", "Notify", "SystemMessage", "BlockFX", "SwingFX", "Knockback", "Settings",
}

local IS_SERVER = RunService:IsServer()
local folder

if IS_SERVER then
	folder = ReplicatedStorage:FindFirstChild("Remotes")
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Remotes"
		for _, name in ipairs(Net.Events) do
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = folder
		end
		folder.Parent = ReplicatedStorage
	end
else
	folder = ReplicatedStorage:WaitForChild("Remotes")
end

local function remote(name)
	local r = IS_SERVER and folder:FindFirstChild(name) or folder:WaitForChild(name)
	assert(r, "Unknown remote " .. tostring(name))
	return r
end

if IS_SERVER then
	local buckets = {} -- [player][name] = { tokens, last }

	Players.PlayerRemoving:Connect(function(player)
		buckets[player] = nil
	end)

	local function allow(player, name, rate)
		local now = os.clock()
		local pb = buckets[player]
		if not pb then
			pb = {}
			buckets[player] = pb
		end
		local b = pb[name]
		if not b then
			b = { tokens = rate, last = now }
			pb[name] = b
		end
		b.tokens = math.min(rate, b.tokens + (now - b.last) * rate)
		b.last = now
		if b.tokens < 1 then
			return false
		end
		b.tokens -= 1
		return true
	end

	function Net.On(name, handler, ratePerSecond)
		local rate = ratePerSecond or 10
		remote(name).OnServerEvent:Connect(function(player, ...)
			if not allow(player, name, rate) then
				return
			end
			local ok, err = pcall(handler, player, ...)
			if not ok then
				warn(("[Net] %s from %s failed: %s"):format(name, player.Name, tostring(err)))
			end
		end)
	end

	function Net.Fire(player, name, ...)
		remote(name):FireClient(player, ...)
	end

	function Net.FireAll(name, ...)
		remote(name):FireAllClients(...)
	end

	function Net.FireAllExcept(except, name, ...)
		local r = remote(name)
		for _, p in ipairs(Players:GetPlayers()) do
			if p ~= except then
				r:FireClient(p, ...)
			end
		end
	end
else
	function Net.Fire(name, ...)
		remote(name):FireServer(...)
	end

	function Net.Listen(name, handler)
		return remote(name).OnClientEvent:Connect(handler)
	end
end

return Net
