-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	WorldGen
	--------
	Turns a seed into terrain. Pure and deterministic: the same seed and chunk
	always produce the same blocks, so only player edits need to be saved.

	Generate(cx, cz) -> buffer of block ids (see Voxel.Index for layout)

	Customize: tweak the numbers in Config.World, or edit columnHeight / biomeAt
	below for new biomes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Blocks = require(Shared.Blocks)
local Voxel = require(Shared.Voxel)

local WorldGen = {}

local W = Config.World
local CS, H = Voxel.ChunkSize, Voxel.Height
local SEA = W.SeaLevel

local ID = {}
for _, name in ipairs({
	"grass_block", "dirt", "stone", "sand", "log", "leaves", "water", "bedrock",
}) do
	ID[name] = Blocks.IdOf(name)
end

local oreList = {}
for _, ore in ipairs(W.Ores) do
	table.insert(oreList, {
		Id = Blocks.IdOf(ore.Block),
		MinY = ore.MinY, MaxY = ore.MaxY,
		Chance = ore.Chance * W.ResourceMultiplier,
	})
end

local seed = 1
local ox, oz, oy = 0, 0, 0

function WorldGen.SetSeed(newSeed)
	seed = newSeed
	local rng = Random.new(newSeed)
	ox = rng:NextNumber(-10000, 10000)
	oz = rng:NextNumber(-10000, 10000)
	oy = rng:NextNumber(-100, 100)
end

function WorldGen.GetSeed()
	return seed
end

-- Deterministic hash -> [0, 1)
local function hash(x, y, z, salt)
	-- keep every term well below 2^52 so the maths stays exact
	local h = bit32.bxor(x * 73856093, y * 19349663, z * 83492791, (seed % 1000003) * 40503 + salt * 97)
	h = bit32.bxor(h, bit32.rshift(h, 13))
	h = (h * 1274126177) % 4294967296
	h = bit32.bxor(h, bit32.rshift(h, 16))
	return h / 4294967296
end
WorldGen.Hash = hash

local function noise(x, z, scale, layer)
	return math.noise(x / scale + ox + layer * 31.7, z / scale + oz - layer * 17.3, oy + layer)
end

local function fbm(x, z, scale, layer)
	return (noise(x, z, scale, layer)
		+ noise(x, z, scale / 2, layer + 1) * 0.5
		+ noise(x, z, scale / 4, layer + 2) * 0.25) / 1.75
end

-- Height of the top solid block in a column
local function columnHeight(x, z)
	local continent = fbm(x, z, 160, 1)
	local hills = fbm(x, z, 48, 4) * W.HeightAmplitude
	local mountain = math.max(0, noise(x, z, 240, 8) * 2.2 - 0.35) * W.MountainAmplitude
	local h = W.BaseHeight + continent * 10 + hills + mountain

	if continent < -0.2 then
		h -= (-0.2 - continent) * W.OceanDepth * 3
	end

	if W.Rivers then
		local r = math.abs(noise(x, z, 120, 12))
		local width = 0.04
		if r < width and h > SEA - 3 then
			local t = (r / width) ^ 2
			h = (SEA - 3) + (h - (SEA - 3)) * t
		end
	end

	return math.clamp(math.floor(h), 3, H - 12)
end
WorldGen.ColumnHeight = columnHeight

-- "plains" | "forest" | "desert" | "beach" | "ocean"
local function biomeAt(x, z, h)
	if h < SEA then
		return "ocean"
	end
	if h <= SEA + 1 then
		return "beach"
	end
	if noise(x, z, 320, 20) > 0.28 then
		return "desert"
	end
	if noise(x, z, 90, 24) > 0.05 then
		return "forest"
	end
	return "plains"
end
WorldGen.BiomeAt = biomeAt

local treeChance = { forest = 0.055, plains = 0.006 }

-- Tree layout relative to the base log. Shared with sapling growth (Farming.lua).
-- rand(i) must return a deterministic number in [0, 1).
function WorldGen.TreeShape(height, rand)
	local blocks = {}
	for dy = 1, height do
		table.insert(blocks, { 0, dy, 0, "log" })
	end
	for dy = height - 2, height + 1 do
		local radius = dy >= height and 1 or 2
		for dx = -radius, radius do
			for dz = -radius, radius do
				local corner = math.abs(dx) == radius and math.abs(dz) == radius
				if not (dx == 0 and dz == 0 and dy <= height) then
					if not corner or rand(dx * 7 + dz * 13 + dy * 31) > 0.55 then
						table.insert(blocks, { dx, dy, dz, "leaves" })
					end
				end
			end
		end
	end
	return blocks
end

function WorldGen.Generate(cx, cz)
	local buf = buffer.create(Voxel.ChunkVolume)
	local baseX, baseZ = cx * CS, cz * CS
	local caveSize = W.CaveSize

	local function set(lx, y, lz, id)
		buffer.writeu8(buf, lx + lz * CS + y * CS * CS, id)
	end
	local function get(lx, y, lz)
		return buffer.readu8(buf, lx + lz * CS + y * CS * CS)
	end

	for lx = 0, CS - 1 do
		for lz = 0, CS - 1 do
			local x, z = baseX + lx, baseZ + lz
			local h = columnHeight(x, z)
			local biome = biomeAt(x, z, h)
			local sandy = biome == "desert" or biome == "beach" or biome == "ocean"
			local top = sandy and ID.sand or ID.grass_block
			local filler = sandy and ID.sand or ID.dirt

			for y = 0, math.max(h, SEA) do
				local id
				if y == 0 then
					id = ID.bedrock
				elseif y < h - 3 then
					id = ID.stone
				elseif y < h then
					id = filler
				elseif y == h then
					id = top
				else
					id = ID.water
				end

				-- Caves: two noise fields crossing make winding tunnels
				if W.Caves and id ~= ID.bedrock and id ~= ID.water and y > 2 and y < h - 3 then
					local n1 = math.noise(x / 22 + ox, y / 14 + oy, z / 22 + oz)
					local n2 = math.noise(x / 22 - oz, y / 14 - oy, z / 22 + ox)
					if math.abs(n1) < caveSize and math.abs(n2) < caveSize then
						id = 0
					elseif y < 20 and math.noise(x / 48 + oz, y / 24, z / 48 - ox) > 0.42 then
						id = 0 -- big caverns deep down
					end
				end

				-- Ores grow in small clusters
				if id == ID.stone then
					local cell = hash(math.floor(x / 2), math.floor(y / 2), math.floor(z / 2), 3)
					local acc = 0
					for _, ore in ipairs(oreList) do
						if y >= ore.MinY and y <= ore.MaxY then
							acc += ore.Chance
							if cell < acc then
								if hash(x, y, z, 5) < 0.55 then
									id = ore.Id
								end
								break
							end
						end
					end
				end

				if id ~= 0 then
					set(lx, y, lz, id)
				end
			end
		end
	end

	-- Trees: check a 2-block margin so trees on chunk borders get their leaves
	if W.TreeDensity > 0 then
		for lx = -2, CS + 1 do
			for lz = -2, CS + 1 do
				local x, z = baseX + lx, baseZ + lz
				local h = columnHeight(x, z)
				local biome = biomeAt(x, z, h)
				local chance = (treeChance[biome] or 0) * W.TreeDensity
				if chance > 0 and hash(x, 0, z, 7) < chance and h + 8 < H then
					local height = 4 + math.floor(hash(x, 1, z, 11) * 3)
					local shape = WorldGen.TreeShape(height, function(i)
						return hash(x, i, z, 13)
					end)
					for _, b in ipairs(shape) do
						local bx, by, bz = lx + b[1], h + b[2], lz + b[3]
						if bx >= 0 and bx < CS and bz >= 0 and bz < CS and by < H then
							local current = get(bx, by, bz)
							if b[4] == "log" then
								if current == 0 or current == ID.leaves then
									set(bx, by, bz, ID.log)
								end
							elseif current == 0 then
								set(bx, by, bz, ID.leaves)
							end
						end
					end
					-- dirt under the trunk
					if lx >= 0 and lx < CS and lz >= 0 and lz < CS then
						set(lx, h, lz, ID.dirt)
					end
				end
			end
		end
	end

	return buf
end

-- Finds a dry spot near (0, 0) for the world spawn
function WorldGen.FindSpawn()
	for radius = 0, 200, 4 do
		for i = 0, 7 do
			local angle = i / 8 * math.pi * 2
			local x = math.floor(math.cos(angle) * radius)
			local z = math.floor(math.sin(angle) * radius)
			local h = columnHeight(x, z)
			if h > SEA + 1 then
				return x, h + 1, z
			end
		end
	end
	return 0, H - 10, 0
end

return WorldGen
