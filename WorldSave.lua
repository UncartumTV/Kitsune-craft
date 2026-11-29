-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	WorldSave
	---------
	Saves only what players changed. The world is split into regions of 8x8 chunks;
	each region is one DataStore key holding the edits of its chunks.

	Keys (in Config.Saving.WorldStore):
	  <WorldName>/meta          { Seed, ClockTime, Version }
	  <WorldName>/r/<rx>,<rz>   { [chunkKey] = "index:id,index:id,..." }

	Backups (in Config.Saving.BackupStore):
	  <WorldName>/<slot>/manifest  { Time, Regions = { "rx,rz", ... } }
	  <WorldName>/<slot>/<rx>,<rz> copy of the region

	Restore a backup: stop the game, run in the Studio command bar (with API access on):
	  require(game.ServerStorage.Services.WorldSave).RestoreBackup(1)
	then start the server again.
]]

local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("Shared").Config)

local WorldSave = {}

local S = Config.Saving
local REGION = 8
WorldSave.RegionSize = REGION

local store, backupStore
local enabled = S.Enabled

local function init()
	if not enabled then return end
	local ok, err = pcall(function()
		store = DataStoreService:GetDataStore(S.WorldStore)
		backupStore = DataStoreService:GetDataStore(S.BackupStore)
	end)
	if not ok then
		enabled = false
		warn("[WorldSave] DataStores unavailable, the world will NOT be saved: " .. tostring(err))
		if RunService:IsStudio() then
			warn("[WorldSave] Turn on Game Settings > Security > Enable Studio Access to API Services")
		end
	end
end
init()

function WorldSave.IsEnabled()
	return enabled
end

-- Retries a DataStore call a few times with backoff
local function retry(fn)
	local lastErr
	for attempt = 1, 4 do
		local ok, result = pcall(fn)
		if ok then
			return true, result
		end
		lastErr = result
		task.wait(attempt * 1.5)
	end
	return false, lastErr
end

function WorldSave.RegionOf(cx, cz)
	return math.floor(cx / REGION), math.floor(cz / REGION)
end

function WorldSave.RegionKey(rx, rz)
	return rx .. "," .. rz
end

-- edits table { [index] = id } <-> compact string
function WorldSave.Encode(edits)
	local parts = {}
	for index, id in pairs(edits) do
		table.insert(parts, index .. ":" .. id)
	end
	return table.concat(parts, ",")
end

function WorldSave.Decode(str)
	local edits = {}
	if type(str) ~= "string" then return edits end
	for index, id in string.gmatch(str, "(%d+):(%d+)") do
		edits[tonumber(index)] = tonumber(id)
	end
	return edits
end

function WorldSave.LoadMeta()
	if not enabled then return nil end
	local ok, data = retry(function()
		return store:GetAsync(S.WorldName .. "/meta")
	end)
	if not ok then
		warn("[WorldSave] Could not load world meta: " .. tostring(data))
		return nil
	end
	return data
end

function WorldSave.SaveMeta(meta)
	if not enabled then return false end
	local ok, err = retry(function()
		store:SetAsync(S.WorldName .. "/meta", meta)
	end)
	if not ok then warn("[WorldSave] Meta save failed: " .. tostring(err)) end
	return ok
end

-- Returns { [chunkKey] = encodedString } or {} ; second value false if loading failed
function WorldSave.LoadRegion(rx, rz)
	if not enabled then return {}, true end
	local ok, data = retry(function()
		return store:GetAsync(S.WorldName .. "/r/" .. WorldSave.RegionKey(rx, rz))
	end)
	if not ok then
		warn("[WorldSave] Region load failed " .. rx .. "," .. rz .. ": " .. tostring(data))
		return {}, false
	end
	return data or {}, true
end

function WorldSave.SaveRegion(rx, rz, regionData)
	if not enabled then return false end
	local key = S.WorldName .. "/r/" .. WorldSave.RegionKey(rx, rz)
	local ok, err = retry(function()
		store:SetAsync(key, regionData)
	end)
	if not ok then warn("[WorldSave] Region save failed " .. key .. ": " .. tostring(err)) end
	return ok
end

-- regions: { [regionKey] = regionData }
function WorldSave.Backup(regions)
	if not enabled or S.BackupSlots < 1 then return false end
	local okMeta, meta = retry(function()
		return backupStore:GetAsync(S.WorldName .. "/next")
	end)
	local slot = (okMeta and tonumber(meta)) or 1
	local prefix = S.WorldName .. "/" .. slot .. "/"
	local list = {}
	for regionKey, data in pairs(regions) do
		local ok = retry(function()
			backupStore:SetAsync(prefix .. regionKey, data)
		end)
		if ok then table.insert(list, regionKey) end
		task.wait(0.2)
	end
	retry(function()
		backupStore:SetAsync(prefix .. "manifest", { Time = os.time(), Regions = list })
	end)
	retry(function()
		backupStore:SetAsync(S.WorldName .. "/next", slot % S.BackupSlots + 1)
	end)
	print(("[WorldSave] Backup slot %d written (%d regions)"):format(slot, #list))
	return true, slot
end

function WorldSave.RestoreBackup(slot)
	assert(enabled, "Saving is disabled")
	local prefix = S.WorldName .. "/" .. slot .. "/"
	local manifest = backupStore:GetAsync(prefix .. "manifest")
	assert(manifest, "No backup in slot " .. tostring(slot))
	for _, regionKey in ipairs(manifest.Regions) do
		local data = backupStore:GetAsync(prefix .. regionKey)
		store:SetAsync(S.WorldName .. "/r/" .. regionKey, data or {})
		task.wait(0.2)
	end
	print(("[WorldSave] Restored %d regions from slot %d (taken %s)"):format(
		#manifest.Regions, slot, os.date("%Y-%m-%d %H:%M", manifest.Time)))
end

return WorldSave
