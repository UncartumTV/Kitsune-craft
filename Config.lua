-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Config
	------
	Every tweakable setting for Kitsune Craft lives here.
	Change values, press Play. No other file needs editing for basic tuning.

	This module is shared (server + client can read it), so never put secrets in here.
]]

local Config = {}

-- Server identity -----------------------------------------------------------
Config.ServerName = "Kitsune Craft"
Config.Version = "1.0.0"

-- Hard cap enforced by the server (staff can always join).
-- Also set "Max Players" in Game Settings > Places to the same number or higher.
Config.MaxPlayers = 20

-- World generation ----------------------------------------------------------
Config.World = {
	Seed = 0,                -- 0 = pick a random seed the first time the world is created (then saved)
	BlockSize = 3,           -- studs per block
	ChunkSize = 16,          -- blocks per chunk side (keep at 16)
	Height = 64,             -- world height in blocks
	SeaLevel = 22,
	BaseHeight = 26,         -- average ground level
	HeightAmplitude = 9,     -- rolling hills
	MountainAmplitude = 24,  -- extra height in mountain areas
	OceanDepth = 14,         -- how far oceans dip below the base height

	RenderDistance = 3,      -- chunks around each player that are built (3 = 7x7 chunks)
	UnloadDistance = 4,      -- chunks further than this from every player are removed
	ChunksPerStep = 1,       -- how many chunks are built per frame (raise for faster loading, lower for smoother servers)
	CastShadows = false,     -- block shadows look nice but cost performance

	Caves = true,
	CaveSize = 0.07,         -- 0.05 = narrow tunnels, 0.12 = huge caves
	Rivers = true,
	TreeDensity = 1,         -- 0 = no trees, 2 = double

	ResourceMultiplier = 1,  -- scales every ore chance below
	Ores = {
		-- Chance is per stone block inside the height range
		{ Block = "coal_ore", MinY = 4, MaxY = 56, Chance = 0.035 },
		{ Block = "iron_ore", MinY = 3, MaxY = 40, Chance = 0.02 },
		{ Block = "crystal_ore", MinY = 2, MaxY = 14, Chance = 0.006 },
	},
}

-- Gameplay ------------------------------------------------------------------
Config.Gameplay = {
	DefaultGamemode = "survival", -- "survival" or "creative"
	PvP = false,
	AllowBreaking = true,
	AllowPlacing = true,
	SpawnProtectionRadius = 6,   -- blocks around spawn only Moderators+ can edit (0 = off)

	Reach = 5,                    -- blocks
	CreativeReach = 7,
	AttackCooldown = 0.4,
	FistDamage = 1,

	WalkSpeed = 14,
	SprintSpeed = 21,
	SprintMinHunger = 6,          -- can't sprint below this hunger

	MaxHealth = 20,
	FallDamage = true,
	SafeFallBlocks = 3,           -- falls shorter than this do no damage
	RespawnTime = 3,
	RespawnAtHome = false,        -- true = respawn at /sethome location instead of world spawn

	DropItemsOnDeath = true,      -- false = keep inventory
	DirectPickup = false,         -- true = mined blocks go straight to the inventory instead of dropping
	ItemDropLifetime = 300,       -- seconds before dropped items vanish
	PickupDelay = 1,              -- seconds before a dropped item can be picked up
	PickupRadius = 5,             -- studs

	StarterKit = {
		-- Items given to brand-new players, e.g. { Item = "wooden_pickaxe", Count = 1 },
	},
}

Config.Hunger = {
	Max = 20,
	DecayInterval = 45,       -- seconds per hunger point while walking around
	SprintDecayInterval = 12, -- seconds per hunger point while sprinting
	StarveDamageInterval = 4, -- seconds per 1 damage at 0 hunger
	RegenMinHunger = 16,      -- heal only when hunger is at least this
	RegenInterval = 4,        -- seconds per 1 health regenerated
}

-- Creatures -----------------------------------------------------------------
Config.Mobs = {
	Enabled = true,
	MaxPassive = 10,
	MaxHostile = 8,
	SpawnInterval = 6,         -- seconds between spawn attempts
	SpawnMinDistance = 24,     -- studs from a player
	SpawnMaxDistance = 48,
	DespawnDistance = 160,
	HostileOnlyAtNight = true,
}

-- Time & weather ------------------------------------------------------------
Config.Time = {
	DayLengthSeconds = 1200, -- full day/night cycle (20 minutes)
	StartClockTime = 8,      -- 0-24
}

Config.Weather = {
	Enabled = true,
	MinDuration = 180,
	MaxDuration = 480,
	Chances = { clear = 0.6, rain = 0.3, thunder = 0.1 },
}

-- Farming -------------------------------------------------------------------
Config.Farming = {
	TickInterval = 10,       -- seconds between growth checks
	CropGrowChance = 0.18,   -- chance per tick for a crop to advance one stage
	SaplingGrowChance = 0.05,
}

-- Saving --------------------------------------------------------------------
-- Turn on "Enable Studio Access to API Services" in Game Settings > Security to save in Studio.
Config.Saving = {
	Enabled = true,
	WorldName = "main",              -- change to start a fresh world without deleting the old one
	PlayerStore = "KitsunePlayers_v1",
	WorldStore = "KitsuneWorld_v1",
	BackupStore = "KitsuneBackups_v1",
	RankStore = "KitsuneRanks_v1",
	BanStore = "KitsuneBans_v1",
	AutosaveInterval = 120,          -- seconds
	BackupInterval = 900,            -- seconds (0 = off)
	BackupSlots = 3,                 -- rotating backup copies
}

-- Permissions ---------------------------------------------------------------
Config.Permissions = {
	Levels = { Player = 0, Moderator = 1, Admin = 2, Owner = 3 },

	-- Give specific people a rank by UserId. The game's creator is always Owner.
	Ranks = {
		-- [123456789] = 3, -- Owner
		-- [987654321] = 1, -- Moderator
	},

	-- Optional: give ranks from a Roblox group. Set GroupId to 0 to turn off.
	Group = {
		GroupId = 0,
		-- minimum group rank number -> permission level
		Mapping = { [255] = 3, [200] = 2, [100] = 1 },
	},

	StudioIsOwner = true, -- everyone testing in Studio is Owner

	-- Minimum level needed for each command
	Commands = {
		help = 0, spawn = 0, sethome = 0, home = 0,
		tp = 1, kick = 1, announce = 1,
		give = 2, gamemode = 2, time = 2, weather = 2, ban = 2, unban = 2,
		pvp = 2, mobs = 2, save = 2, backup = 2,
		rank = 3,
	},
}

-- Announcements -------------------------------------------------------------
Config.Announcements = {
	Interval = 600, -- seconds (0 = off)
	Messages = {
		"Welcome to Kitsune Craft! Press E for your inventory and crafting.",
		"Join our Discord to report bugs and suggest features.",
		"Use /sethome to save a spot and /home to go back to it.",
	},
}

return Config
