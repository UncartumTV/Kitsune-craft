-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Voxel
	-----
	Coordinate helpers. "Block coordinates" are whole numbers (x, y, z).
	Block (x, y, z) fills the cube from (x, y, z) * BlockSize to (x + 1, y + 1, z + 1) * BlockSize studs.
]]

local Config = require(script.Parent.Config)

local Voxel = {}

local B = Config.World.BlockSize
local CS = Config.World.ChunkSize
local H = Config.World.Height

Voxel.BlockSize = B
Voxel.ChunkSize = CS
Voxel.Height = H
Voxel.ChunkVolume = CS * CS * H

Voxel.Faces = {
	Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0),
	Vector3.new(0, 1, 0), Vector3.new(0, -1, 0),
	Vector3.new(0, 0, 1), Vector3.new(0, 0, -1),
}

-- World position (studs) -> block coordinates
function Voxel.ToBlock(pos)
	return math.floor(pos.X / B), math.floor(pos.Y / B), math.floor(pos.Z / B)
end

-- Block coordinates -> centre of the block in studs
function Voxel.ToWorld(x, y, z)
	return Vector3.new((x + 0.5) * B, (y + 0.5) * B, (z + 0.5) * B)
end

function Voxel.ChunkOf(x, z)
	return math.floor(x / CS), math.floor(z / CS)
end

function Voxel.Local(x, z)
	return x % CS, z % CS
end

-- local x/z (0-15), y (0-H-1) -> 0-based index into the chunk buffer
function Voxel.Index(lx, y, lz)
	return lx + lz * CS + y * CS * CS
end

function Voxel.FromIndex(index)
	local y = math.floor(index / (CS * CS))
	local rest = index - y * CS * CS
	local lz = math.floor(rest / CS)
	local lx = rest - lz * CS
	return lx, y, lz
end

function Voxel.Key(cx, cz)
	return cx .. "," .. cz
end

function Voxel.BlockKey(x, y, z)
	return x .. "," .. y .. "," .. z
end

function Voxel.IsInt(n)
	return type(n) == "number" and n == n and n == math.floor(n) and math.abs(n) < 1e7
end

return Voxel
