-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	WorldService
	------------
	Owns the block data and turns it into Parts around players.

	Data:   every loaded chunk keeps a 16x64x16 buffer of block ids.
	Edits:  player changes are recorded separately and saved by WorldSave.
	Render: only blocks touching air (or a see-through block) get a Part, so
	        a chunk is a few hundred Parts instead of 16,384. The 3x3 chunks around
	        each player are built in full (caves included); chunks further out
	        only show the outside surface. Chunks are built a few per frame and
	        removed when no player is near.

	API
	  GetBlock(x, y, z) -> id              (generates the chunk if needed, may yield on first load)
	  PeekBlock(x, y, z) -> id | nil       (never yields; nil if the chunk isn't loaded)
	  SetBlock(x, y, z, id) -> changed
	  GetSurfaceY(x, z) -> y               (top solid block)
	  IsRendered(x, z) -> bool
	  EnsureArea(position, radiusChunks)   (builds chunks immediately, used for spawning)
	  OnBlockChanged(fn(x, y, z, oldId, newId))
	  OnChunkLoaded(fn(chunk, edits))
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Blocks = require(Shared.Blocks)
local Voxel = require(Shared.Voxel)

local Services = script.Parent
local WorldGen = require(Services.WorldGen)
local WorldSave = require(Services.WorldSave)

local WorldService = {}

local B, CS, H = Voxel.BlockSize, Voxel.ChunkSize, Voxel.Height
local LAYER = CS * CS
local W = Config.World
local BEDROCK = Blocks.IdOf("bedrock")

local chunks = {}         -- [chunkKey] = chunk
local chunkLoading = {}   -- [chunkKey] = true while generating
local edits = {}          -- [chunkKey] = { [index] = id }
local regionChunks = {}   -- [regionKey] = { [chunkKey] = true }
local regionState = {}    -- [regionKey] = "loading" | "loaded"
local regionFailed = {}   -- [regionKey] = true if it could not be loaded (never overwrite it)
local dirtyRegions = {}   -- [regionKey] = version number

local blockChangedListeners = {}
local chunkLoadedListeners = {}

local templates = {}
local cull = {}
local chunkFolder
local renderQueue = {}

WorldService.Meta = nil
WorldService.Spawn = Vector3.new(0, 100, 0)

-- Setup -------------------------------------------------------------------------

local function buildTemplates()
	for _, block in ipairs(Blocks.List) do
		cull[block.Id] = block.Cull
		local part = Instance.new("Part")
		part.Name = block.Name
		part.Anchored = true
		part.CanTouch = false
		part.CanCollide = block.Solid
		part.CanQuery = block.Name ~= "water"
		part.CastShadow = W.CastShadows and block.Transparency == 0
		part.Color = block.Color
		part.Material = block.Material
		part.Transparency = block.Transparency
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Size = (block.Size or Vector3.one) * B
		if block.Light then
			local light = Instance.new("PointLight")
			light.Brightness = block.Light.Brightness
			light.Range = block.Light.Range
			light.Color = block.Light.Color
			light.Shadows = false
			light.Parent = part
		end
		templates[block.Id] = part
	end
	cull[0] = false
end

function WorldService.Init()
	local folder = Instance.new("Folder")
	folder.Name = "World"
	folder.Parent = workspace
	chunkFolder = Instance.new("Folder")
	chunkFolder.Name = "Chunks"
	chunkFolder.Parent = folder
	local entities = Instance.new("Folder")
	entities.Name = "Entities"
	entities.Parent = folder
	local drops = Instance.new("Folder")
	drops.Name = "Drops"
	drops.Parent = folder

	buildTemplates()

	local meta = WorldSave.LoadMeta() or {}
	if not meta.Seed then
		meta.Seed = W.Seed ~= 0 and W.Seed or Random.new():NextInteger(1, 999999)
		meta.Created = os.time()
		WorldSave.SaveMeta(meta)
	end
	WorldService.Meta = meta
	WorldGen.SetSeed(meta.Seed)
	print(("[World] Seed %d"):format(meta.Seed))

	local sx, sy, sz = WorldGen.FindSpawn()
	WorldService.SpawnBlock = { sx, sy, sz }
	WorldService.Spawn = Voxel.ToWorld(sx, sy, sz) + Vector3.new(0, B, 0)
end

-- Events ------------------------------------------------------------------------

function WorldService.OnBlockChanged(fn)
	table.insert(blockChangedListeners, fn)
end

function WorldService.OnChunkLoaded(fn)
	table.insert(chunkLoadedListeners, fn)
end

-- Regions (saving) --------------------------------------------------------------

local function regionKeyOf(cx, cz)
	local rx, rz = WorldSave.RegionOf(cx, cz)
	return WorldSave.RegionKey(rx, rz), rx, rz
end

local function ensureRegion(cx, cz)
	local rk, rx, rz = regionKeyOf(cx, cz)
	local state = regionState[rk]
	if state == "loaded" then return end
	if state == "loading" then
		while regionState[rk] ~= "loaded" do task.wait() end
		return
	end
	regionState[rk] = "loading"
	local data, ok = WorldSave.LoadRegion(rx, rz)
	if not ok then
		regionFailed[rk] = true
	end
	regionChunks[rk] = regionChunks[rk] or {}
	for chunkKey, str in pairs(data) do
		edits[chunkKey] = WorldSave.Decode(str)
		regionChunks[rk][chunkKey] = true
	end
	regionState[rk] = "loaded"
end

-- Chunks ------------------------------------------------------------------------

local function getChunk(cx, cz)
	local key = Voxel.Key(cx, cz)
	local c = chunks[key]
	if c then return c end

	if chunkLoading[key] then
		while not chunks[key] do task.wait() end
		return chunks[key]
	end
	chunkLoading[key] = true

	ensureRegion(cx, cz)
	local data = WorldGen.Generate(cx, cz)
	local chunkEdits = edits[key]
	if chunkEdits then
		for index, id in pairs(chunkEdits) do
			buffer.writeu8(data, index, id)
		end
	end

	c = { Key = key, X = cx, Z = cz, Data = data, Rendered = false, Folder = nil, Parts = {} }
	chunks[key] = c
	chunkLoading[key] = nil

	for _, fn in ipairs(chunkLoadedListeners) do
		task.spawn(fn, c, chunkEdits)
	end
	return c
end
WorldService.GetChunk = getChunk

function WorldService.GetBlock(x, y, z)
	if y < 0 then return BEDROCK end
	if y >= H then return 0 end
	local cx, cz = math.floor(x / CS), math.floor(z / CS)
	local c = chunks[cx .. "," .. cz] or getChunk(cx, cz)
	return buffer.readu8(c.Data, (x - cx * CS) + (z - cz * CS) * CS + y * LAYER)
end
local getBlock = WorldService.GetBlock

function WorldService.PeekBlock(x, y, z)
	if y < 0 then return BEDROCK end
	if y >= H then return 0 end
	local cx, cz = math.floor(x / CS), math.floor(z / CS)
	local c = chunks[cx .. "," .. cz]
	if not c then return nil end
	return buffer.readu8(c.Data, (x - cx * CS) + (z - cz * CS) * CS + y * LAYER)
end

function WorldService.IsRendered(x, z)
	local cx, cz = math.floor(x / CS), math.floor(z / CS)
	local c = chunks[cx .. "," .. cz]
	return c ~= nil and c.Rendered
end

-- Rendering ---------------------------------------------------------------------

local function neighborVisible(id, n)
	return n == 0 or (not cull[n] and n ~= id)
end

-- Is block (lx, y, lz) of chunk c visible from at least one side?
local function shouldRender(c, lx, y, lz, id)
	-- far chunks skip anything buried below the surrounding ground (cave walls etc.)
	local minY = c.MinY
	if minY and y < minY[lx + lz * CS] then return false end
	local data = c.Data
	local base = c.X * CS
	local baseZ = c.Z * CS
	-- up / down
	if y + 1 >= H or neighborVisible(id, buffer.readu8(data, lx + lz * CS + (y + 1) * LAYER)) then return true end
	if y > 0 and neighborVisible(id, buffer.readu8(data, lx + lz * CS + (y - 1) * LAYER)) then return true end
	-- sides (may cross into the next chunk)
	local n
	if lx + 1 < CS then n = buffer.readu8(data, (lx + 1) + lz * CS + y * LAYER) else n = getBlock(base + lx + 1, y, baseZ + lz) end
	if neighborVisible(id, n) then return true end
	if lx > 0 then n = buffer.readu8(data, (lx - 1) + lz * CS + y * LAYER) else n = getBlock(base + lx - 1, y, baseZ + lz) end
	if neighborVisible(id, n) then return true end
	if lz + 1 < CS then n = buffer.readu8(data, lx + (lz + 1) * CS + y * LAYER) else n = getBlock(base + lx, y, baseZ + lz + 1) end
	if neighborVisible(id, n) then return true end
	if lz > 0 then n = buffer.readu8(data, lx + (lz - 1) * CS + y * LAYER) else n = getBlock(base + lx, y, baseZ + lz - 1) end
	return neighborVisible(id, n)
end

local function makePart(id, x, y, z)
	local block = Blocks.ById[id]
	local part = templates[id]:Clone()
	if block.Size then
		part.CFrame = CFrame.new((x + 0.5) * B, y * B + block.Size.Y * B / 2, (z + 0.5) * B)
	else
		part.CFrame = CFrame.new((x + 0.5) * B, (y + 0.5) * B, (z + 0.5) * B)
	end
	return part
end

-- Blocks that don't count as "ground" when measuring how deep something is buried
local notGround = {}
for _, name in ipairs({ "water", "leaves", "log" }) do
	notGround[Blocks.IdOf(name)] = true
end

local function groundTop(x, z)
	for y = H - 1, 0, -1 do
		local id = getBlock(x, y, z)
		if id ~= 0 and not notGround[id] then return y end
	end
	return 0
end

-- full = true renders caves too (chunks next to a player); false renders only the
-- outside surface, which is far fewer Parts for distant chunks
local function renderChunk(c, full)
	full = full ~= false
	if c.Rendered and c.Full == full then return end
	-- load the 4 neighbours first so the loop below never yields
	getChunk(c.X + 1, c.Z)
	getChunk(c.X - 1, c.Z)
	getChunk(c.X, c.Z + 1)
	getChunk(c.X, c.Z - 1)
	if c.Rendered and c.Full == full then return end
	if chunks[c.Key] ~= c then return end -- unloaded while we were waiting

	local baseX, baseZ = c.X * CS, c.Z * CS
	if full then
		c.MinY = nil
	else
		local tops = {}
		for lx = -1, CS do
			for lz = -1, CS do
				tops[lx .. "," .. lz] = groundTop(baseX + lx, baseZ + lz)
			end
		end
		local minY = {}
		for lx = 0, CS - 1 do
			for lz = 0, CS - 1 do
				minY[lx + lz * CS] = math.min(
					tops[lx .. "," .. lz], tops[(lx + 1) .. "," .. lz], tops[(lx - 1) .. "," .. lz],
					tops[lx .. "," .. (lz + 1)], tops[lx .. "," .. (lz - 1)]
				) - 2
			end
		end
		c.MinY = minY
	end

	local folder = Instance.new("Folder")
	folder.Name = c.Key
	local parts = {}
	local data = c.Data
	for y = 0, H - 1 do
		local layer = y * LAYER
		for lz = 0, CS - 1 do
			for lx = 0, CS - 1 do
				local index = lx + lz * CS + layer
				local id = buffer.readu8(data, index)
				if id ~= 0 and shouldRender(c, lx, y, lz, id) then
					local part = makePart(id, baseX + lx, y, baseZ + lz)
					part.Parent = folder
					parts[index] = part
				end
			end
		end
	end
	-- swap in the new parts before removing the old ones so there's no flicker
	local old = c.Folder
	c.Parts = parts
	c.Folder = folder
	c.Rendered = true
	c.Full = full
	folder.Parent = chunkFolder
	if old then old:Destroy() end
end

local function unrenderChunk(c)
	if not c.Rendered then return end
	c.Rendered = false
	if c.Folder then c.Folder:Destroy() end
	c.Folder = nil
	c.Parts = {}
end

-- Re-check one block's Part after something changed
local function updateRender(x, y, z)
	if y < 0 or y >= H then return end
	local cx, cz = math.floor(x / CS), math.floor(z / CS)
	local c = chunks[cx .. "," .. cz]
	if not c or not c.Rendered then return end
	local lx, lz = x - cx * CS, z - cz * CS
	local index = lx + lz * CS + y * LAYER
	local id = buffer.readu8(c.Data, index)
	local part = c.Parts[index]
	local visible = id ~= 0 and shouldRender(c, lx, y, lz, id)
	if part and (not visible or part.Name ~= Blocks.ById[id].Name) then
		part:Destroy()
		c.Parts[index] = nil
		part = nil
	end
	if visible and not part then
		part = makePart(id, x, y, z)
		part.Parent = c.Folder
		c.Parts[index] = part
	end
end

-- Editing -----------------------------------------------------------------------

function WorldService.SetBlock(x, y, z, id)
	if y < 0 or y >= H then return false end
	local cx, cz = math.floor(x / CS), math.floor(z / CS)
	local c = getChunk(cx, cz)
	local index = (x - cx * CS) + (z - cz * CS) * CS + y * LAYER
	local old = buffer.readu8(c.Data, index)
	if old == id then return false end
	buffer.writeu8(c.Data, index, id)

	local chunkEdits = edits[c.Key]
	if not chunkEdits then
		chunkEdits = {}
		edits[c.Key] = chunkEdits
	end
	chunkEdits[index] = id
	local rk = regionKeyOf(cx, cz)
	regionChunks[rk] = regionChunks[rk] or {}
	regionChunks[rk][c.Key] = true
	dirtyRegions[rk] = (dirtyRegions[rk] or 0) + 1

	updateRender(x, y, z)
	updateRender(x + 1, y, z)
	updateRender(x - 1, y, z)
	updateRender(x, y + 1, z)
	updateRender(x, y - 1, z)
	updateRender(x, y, z + 1)
	updateRender(x, y, z - 1)

	for _, fn in ipairs(blockChangedListeners) do
		task.spawn(fn, x, y, z, old, id)
	end
	return true
end

function WorldService.GetSurfaceY(x, z, peek)
	for y = H - 1, 0, -1 do
		local id
		if peek then
			id = WorldService.PeekBlock(x, y, z)
			if id == nil then return nil end
		else
			id = getBlock(x, y, z)
		end
		if id ~= 0 then
			local block = Blocks.ById[id]
			if block.Solid then
				return y, id
			end
		end
	end
	return 0, BEDROCK
end

-- Streaming ---------------------------------------------------------------------

local function playerChunks()
	local list = {}
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root then
			local cx, cz = math.floor(root.Position.X / B / CS), math.floor(root.Position.Z / B / CS)
			table.insert(list, { cx, cz })
		end
	end
	return list
end

local function distanceToPlayers(cx, cz, centres)
	local best = math.huge
	for _, p in ipairs(centres) do
		local dx, dz = cx - p[1], cz - p[2]
		local d = math.sqrt(dx * dx + dz * dz)
		if d < best then best = d end
	end
	return best
end

local function refresh()
	local centres = playerChunks()
	local R = W.RenderDistance

	-- unload
	for key, c in pairs(chunks) do
		local d = distanceToPlayers(c.X, c.Z, centres)
		if c.Rendered and d > W.UnloadDistance + 0.5 then
			unrenderChunk(c)
		elseif not c.Rendered and d > W.UnloadDistance + 3 then
			chunks[key] = nil -- data is regenerated from seed + edits next time
		end
	end

	-- queue
	local queue, seen = {}, {}
	for _, p in ipairs(centres) do
		for dx = -R, R do
			for dz = -R, R do
				if dx * dx + dz * dz <= R * R + 1 then
					local cx, cz = p[1] + dx, p[2] + dz
					local key = cx .. "," .. cz
					if not seen[key] then
						seen[key] = true
						local c = chunks[key]
						local d = distanceToPlayers(cx, cz, centres)
						local full = d <= 1.5
						if not (c and c.Rendered and c.Full == full) then
							table.insert(queue, { cx, cz, d, full })
						end
					end
				end
			end
		end
	end
	table.sort(queue, function(a, b) return a[3] < b[3] end)
	renderQueue = queue
end

function WorldService.EnsureArea(position, radius)
	local cx, cz = math.floor(position.X / B / CS), math.floor(position.Z / B / CS)
	for dx = -radius, radius do
		for dz = -radius, radius do
			renderChunk(getChunk(cx + dx, cz + dz), math.max(math.abs(dx), math.abs(dz)) <= 1)
		end
	end
end

function WorldService.Start()
	task.spawn(function()
		while true do
			refresh()
			task.wait(0.5)
		end
	end)
	task.spawn(function()
		while true do
			local built = 0
			while #renderQueue > 0 and built < W.ChunksPerStep do
				local item = table.remove(renderQueue, 1)
				local c = getChunk(item[1], item[2])
				if not c.Rendered or c.Full ~= item[4] then
					renderChunk(c, item[4])
					built += 1
				end
			end
			task.wait()
		end
	end)
end

-- Saving ------------------------------------------------------------------------

local function buildRegion(rk)
	local data = {}
	for chunkKey in pairs(regionChunks[rk] or {}) do
		local e = edits[chunkKey]
		if e and next(e) then
			data[chunkKey] = WorldSave.Encode(e)
		end
	end
	return data
end

function WorldService.Save()
	local saved = 0
	for rk, version in pairs(dirtyRegions) do
		if regionFailed[rk] then
			warn("[World] Region " .. rk .. " failed to load earlier; not saving it to protect the old data")
		else
			local rx, rz = string.match(rk, "^(-?%d+),(-?%d+)$")
			if WorldSave.SaveRegion(tonumber(rx), tonumber(rz), buildRegion(rk)) then
				saved += 1
				if dirtyRegions[rk] == version then
					dirtyRegions[rk] = nil
				end
			end
		end
	end
	return saved
end

function WorldService.BackupNow()
	local regions = {}
	for rk in pairs(regionChunks) do
		if not regionFailed[rk] then
			local data = buildRegion(rk)
			if next(data) then
				regions[rk] = data
			end
		end
	end
	return WorldSave.Backup(regions)
end

function WorldService.SaveMeta(extra)
	local meta = WorldService.Meta
	for k, v in pairs(extra or {}) do
		meta[k] = v
	end
	return WorldSave.SaveMeta(meta)
end

function WorldService.GetEdits(chunkKey)
	return edits[chunkKey]
end

return WorldService
