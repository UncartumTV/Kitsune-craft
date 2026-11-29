-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Permissions
	-----------
	Levels: 0 Player, 1 Moderator, 2 Admin, 3 Owner.
	Where a rank comes from (highest wins):
	  - the game's creator (or group owner) is Owner
	  - Config.Permissions.Ranks
	  - Config.Permissions.Group mapping
	  - ranks given in-game with /rank (saved)
	  - everyone in Studio is Owner if StudioIsOwner = true

	Bans are saved too (/ban, /unban).
]]

local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)

local Permissions = {}

local P, S = Config.Permissions, Config.Saving
local rankStore, banStore
if S.Enabled then
	pcall(function()
		rankStore = DataStoreService:GetDataStore(S.RankStore)
		banStore = DataStoreService:GetDataStore(S.BanStore)
	end)
end

Permissions.Names = { [0] = "Player", [1] = "Moderator", [2] = "Admin", [3] = "Owner" }

local function safeGet(store, key)
	if not store then return nil end
	local ok, value = pcall(function()
		return store:GetAsync(key)
	end)
	return ok and value or nil
end

local function safeSet(store, key, value)
	if not store then return false end
	local ok, err = pcall(function()
		if value == nil then
			store:RemoveAsync(key)
		else
			store:SetAsync(key, value)
		end
	end)
	if not ok then warn("[Permissions] " .. tostring(err)) end
	return ok
end

function Permissions.Load(player)
	local level = 0
	if game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId then
		level = 3
	end
	if P.Ranks[player.UserId] then
		level = math.max(level, P.Ranks[player.UserId])
	end

	local groupId = P.Group.GroupId
	if game.CreatorType == Enum.CreatorType.Group then
		groupId = groupId ~= 0 and groupId or game.CreatorId
	end
	if groupId and groupId ~= 0 then
		local ok, rank = pcall(function()
			return player:GetRankInGroup(groupId)
		end)
		if ok and rank then
			if rank == 255 and game.CreatorType == Enum.CreatorType.Group and groupId == game.CreatorId then
				level = 3
			end
			for minRank, lvl in pairs(P.Group.Mapping) do
				if rank >= minRank then level = math.max(level, lvl) end
			end
		end
	end

	local saved = tonumber(safeGet(rankStore, "u_" .. player.UserId))
	if saved then level = math.max(level, saved) end

	if P.StudioIsOwner and RunService:IsStudio() then
		level = 3
	end

	player:SetAttribute("Rank", level)
	return level
end

function Permissions.GetLevel(player)
	return player:GetAttribute("Rank") or 0
end

function Permissions.Has(player, command)
	local needed = P.Commands[command]
	if needed == nil then needed = 3 end
	return Permissions.GetLevel(player) >= needed
end

function Permissions.SetSavedLevel(userId, level)
	return safeSet(rankStore, "u_" .. userId, level > 0 and level or nil)
end

-- Bans --------------------------------------------------------------------------

function Permissions.GetBan(userId)
	return safeGet(banStore, "b_" .. userId)
end

function Permissions.Ban(userId, reason, byName)
	return safeSet(banStore, "b_" .. userId, { Reason = reason or "No reason given", By = byName, Time = os.time() })
end

function Permissions.Unban(userId)
	return safeSet(banStore, "b_" .. userId, nil)
end

return Permissions
