-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Admin
	-----
	Chat commands. Type them in the normal chat, e.g. "/give me iron_pickaxe".
	Who can use what is set in Config.Permissions.Commands.

	Add a command:
	  Commands.heal = {
	      Usage = "/heal [player]", Description = "Fully heal someone",
	      Run = function(caller, args) ... return "message for the caller" end,
	  }
	and give it a level in Config.Permissions.Commands.
]]

local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Items = require(Shared.Items)
local Voxel = require(Shared.Voxel)
local Net = require(Shared.Net)

local Services = script.Parent
local PlayerData = require(Services.PlayerData)
local Inventory = require(Services.Inventory)
local WorldService = require(Services.WorldService)
local Environment = require(Services.Environment)
local Permissions = require(Services.Permissions)
local PlayerService = require(Services.PlayerService)
local Mobs = require(Services.Mobs)

local Admin = {}

local Aliases = { gm = "gamemode", cmds = "help", commands = "help" }

local function reply(player, text, kind)
	Net.Fire(player, "Notify", text, kind or "info")
	Net.Fire(player, "SystemMessage", text)
end

function Admin.Announce(text)
	Net.FireAll("Notify", text, "announce")
	Net.FireAll("SystemMessage", "[Server] " .. text)
end

-- "me", exact name, or the start of a name / display name
local function findPlayer(caller, query)
	if not query then return nil end
	query = string.lower(query)
	if query == "me" or query == "@s" then return caller end
	for _, p in ipairs(Players:GetPlayers()) do
		if string.lower(p.Name) == query then return p end
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if string.sub(string.lower(p.Name), 1, #query) == query or string.sub(string.lower(p.DisplayName), 1, #query) == query then
			return p
		end
	end
	return nil
end

local function findItem(query)
	if not query then return nil end
	query = string.lower(query)
	if Items.Get(query) then return Items.Get(query) end
	for _, item in ipairs(Items.List) do
		if string.lower((string.gsub(item.DisplayName, " ", "_"))) == query then
			return item
		end
	end
	return nil
end

local function rootOf(player)
	return player.Character and player.Character:FindFirstChild("HumanoidRootPart")
end

local function outranks(caller, target)
	return caller == target or Permissions.GetLevel(caller) > Permissions.GetLevel(target)
end

local function userIdFrom(query)
	local n = tonumber(query)
	if n then return n end
	local ok, id = pcall(function()
		return Players:GetUserIdFromNameAsync(query)
	end)
	return ok and id or nil
end

local Commands = {}
Admin.Commands = Commands

Commands.help = {
	Usage = "/help", Description = "List the commands you can use",
	Run = function(caller)
		local lines = {}
		for name, cmd in pairs(Commands) do
			if Permissions.Has(caller, name) then
				table.insert(lines, cmd.Usage)
			end
		end
		table.sort(lines)
		Net.Fire(caller, "SystemMessage", "Commands: " .. table.concat(lines, "  |  "))
		return nil
	end,
}

Commands.spawn = {
	Usage = "/spawn", Description = "Go to the world spawn",
	Run = function(caller)
		PlayerService.Teleport(caller, WorldService.Spawn)
		return "Teleported to spawn."
	end,
}

Commands.sethome = {
	Usage = "/sethome", Description = "Save your current position as home",
	Run = function(caller)
		local root = rootOf(caller)
		local profile = PlayerData.Get(caller)
		if not root or not profile then return "You need to be alive." end
		local p = root.Position
		profile.Home = { p.X, p.Y, p.Z }
		return "Home set."
	end,
}

Commands.home = {
	Usage = "/home", Description = "Go to your home",
	Run = function(caller)
		local profile = PlayerData.Get(caller)
		if not profile or not profile.Home then return "You have no home yet. Use /sethome." end
		PlayerService.Teleport(caller, Vector3.new(profile.Home[1], profile.Home[2], profile.Home[3]))
		return "Welcome home."
	end,
}

Commands.tp = {
	Usage = "/tp <player> [target]  or  /tp [player] <x> <y> <z>", Description = "Teleport",
	Run = function(caller, args)
		local who, coords = caller, args
		if #args == 4 or (#args == 2) then
			who = findPlayer(caller, args[1])
			if not who then return "Player not found." end
			coords = { table.unpack(args, 2) }
		end
		if #coords == 3 then
			local x, y, z = tonumber(coords[1]), tonumber(coords[2]), tonumber(coords[3])
			if not (x and y and z) then return "Usage: " .. Commands.tp.Usage end
			x, y, z = math.floor(x), math.floor(y), math.floor(z)
			PlayerService.Teleport(who, Voxel.ToWorld(x, y, z))
			return ("Teleported %s to %d %d %d."):format(who.Name, x, y, z)
		end
		local target = findPlayer(caller, coords[1])
		local targetRoot = target and rootOf(target)
		if not targetRoot then return "Target not found." end
		PlayerService.Teleport(who, targetRoot.Position)
		return ("Teleported %s to %s."):format(who.Name, target.Name)
	end,
}

Commands.give = {
	Usage = "/give <player> <item> [count]", Description = "Give items",
	Run = function(caller, args)
		local target = findPlayer(caller, args[1])
		if not target then return "Player not found." end
		local item = findItem(args[2])
		if not item then return "Unknown item. Item ids look like iron_pickaxe or planks." end
		local count = math.clamp(math.floor(tonumber(args[3]) or 1), 1, 640)
		local left = Inventory.Add(target, item.Id, count)
		return ("Gave %d %s to %s%s."):format(count - left, item.DisplayName, target.Name, left > 0 and " (inventory full)" or "")
	end,
}

Commands.gamemode = {
	Usage = "/gamemode <survival|creative> [player]", Description = "Change gamemode",
	Run = function(caller, args)
		local modes = { s = "survival", survival = "survival", ["0"] = "survival", c = "creative", creative = "creative", ["1"] = "creative" }
		local mode = modes[string.lower(args[1] or "")]
		if not mode then return "Usage: " .. Commands.gamemode.Usage end
		local target = args[2] and findPlayer(caller, args[2]) or caller
		if not target then return "Player not found." end
		PlayerService.SetGamemode(target, mode)
		return target.Name .. " is now in " .. mode .. "."
	end,
}

Commands.time = {
	Usage = "/time <day|noon|night|midnight|0-24>", Description = "Set the time",
	Run = function(caller, args)
		local value = string.lower(args[1] == "set" and (args[2] or "") or (args[1] or ""))
		local named = { day = 7, noon = 12, sunset = 18, night = 20, midnight = 0 }
		local clock = named[value] or tonumber(value)
		if not clock then return "Usage: " .. Commands.time.Usage end
		Environment.SetTime(clock)
		return ("Time set to %.1f."):format(clock % 24)
	end,
}

Commands.weather = {
	Usage = "/weather <clear|rain|thunder> [seconds]", Description = "Set the weather",
	Run = function(caller, args)
		local kind = string.lower(args[1] or "")
		if not Environment.SetWeather(kind, tonumber(args[2])) then return "Usage: " .. Commands.weather.Usage end
		return "Weather set to " .. kind .. "."
	end,
}

Commands.kick = {
	Usage = "/kick <player> [reason]", Description = "Kick a player",
	Run = function(caller, args)
		local target = findPlayer(caller, args[1])
		if not target then return "Player not found." end
		if not outranks(caller, target) then return "You can't kick someone with the same or higher rank." end
		local reason = table.concat(args, " ", 2)
		target:Kick(reason ~= "" and reason or "Kicked by a moderator.")
		return "Kicked " .. target.Name .. "."
	end,
}

Commands.ban = {
	Usage = "/ban <player|userId> [reason]", Description = "Ban a player (saved)",
	Run = function(caller, args)
		local target = findPlayer(caller, args[1])
		local userId = target and target.UserId or userIdFrom(args[1] or "")
		if not userId then return "Player not found." end
		if target and not outranks(caller, target) then return "You can't ban someone with the same or higher rank." end
		local reason = table.concat(args, " ", 2)
		reason = reason ~= "" and reason or "Banned by a moderator."
		Permissions.Ban(userId, reason, caller.Name)
		if target then target:Kick("You are banned: " .. reason) end
		return "Banned " .. (target and target.Name or tostring(userId)) .. "."
	end,
}

Commands.unban = {
	Usage = "/unban <userId|name>", Description = "Remove a ban",
	Run = function(caller, args)
		local userId = userIdFrom(args[1] or "")
		if not userId then return "User not found." end
		Permissions.Unban(userId)
		return "Unbanned " .. tostring(userId) .. "."
	end,
}

Commands.announce = {
	Usage = "/announce <message>", Description = "Message everyone",
	Run = function(caller, args)
		local text = table.concat(args, " ")
		if text == "" then return "Usage: " .. Commands.announce.Usage end
		Admin.Announce(text)
		return nil
	end,
}

Commands.pvp = {
	Usage = "/pvp <on|off>", Description = "Turn PvP on or off",
	Run = function(caller, args)
		local on = string.lower(args[1] or "") == "on"
		ReplicatedStorage:SetAttribute("PvP", on)
		Admin.Announce("PvP is now " .. (on and "ON" or "OFF") .. ".")
		return nil
	end,
}

Commands.mobs = {
	Usage = "/mobs <on|off|clear>", Description = "Toggle creature spawning",
	Run = function(caller, args)
		local value = string.lower(args[1] or "")
		if value == "clear" then
			Mobs.Clear()
			return "All creatures removed."
		end
		ReplicatedStorage:SetAttribute("MobsEnabled", value == "on")
		if value ~= "on" then Mobs.Clear() end
		return "Creature spawning " .. (value == "on" and "on" or "off") .. "."
	end,
}

Commands.save = {
	Usage = "/save", Description = "Save the world and all players now",
	Run = function(caller)
		PlayerService.SaveAll()
		local regions = WorldService.Save()
		return ("Saved (%d world regions)."):format(regions)
	end,
}

Commands.backup = {
	Usage = "/backup", Description = "Write a world backup now",
	Run = function(caller)
		local ok, slot = WorldService.BackupNow()
		return ok and ("Backup written to slot " .. tostring(slot) .. ".") or "Backup failed (is saving on?)."
	end,
}

Commands.rank = {
	Usage = "/rank <player> <0-3>", Description = "Set someone's rank (0 Player, 1 Mod, 2 Admin, 3 Owner)",
	Run = function(caller, args)
		local target = findPlayer(caller, args[1])
		local level = tonumber(args[2])
		if not target or not level then return "Usage: " .. Commands.rank.Usage end
		level = math.clamp(math.floor(level), 0, 3)
		target:SetAttribute("Rank", level)
		Permissions.SetSavedLevel(target.UserId, level)
		reply(target, "Your rank is now " .. Permissions.Names[level] .. ".")
		return target.Name .. " is now " .. Permissions.Names[level] .. "."
	end,
}

function Admin.Run(player, text)
	if type(text) ~= "string" or string.sub(text, 1, 1) ~= "/" then return end
	local args = {}
	for word in string.gmatch(string.sub(text, 2), "%S+") do
		table.insert(args, word)
	end
	local name = string.lower(table.remove(args, 1) or "")
	name = Aliases[name] or name
	local cmd = Commands[name]
	if not cmd then
		reply(player, "Unknown command. Type /help.", "error")
		return
	end
	if not Permissions.Has(player, name) then
		reply(player, "You don't have permission to use /" .. name .. ".", "error")
		return
	end
	local ok, result = pcall(cmd.Run, player, args)
	if not ok then
		warn("[Admin] /" .. name .. " failed: " .. tostring(result))
		reply(player, "That command failed. Check the server output.", "error")
	elseif result then
		reply(player, result)
	end
end

local function hookTextChat()
	local folder = Instance.new("Folder")
	folder.Name = "KitsuneCommands"
	folder.Parent = TextChatService

	-- our /help replaces the built-in one
	task.spawn(function()
		local defaults = TextChatService:WaitForChild("TextChatCommands", 10)
		local builtIn = defaults and defaults:FindFirstChild("RBXHelpCommand")
		if builtIn then builtIn.Enabled = false end
	end)

	local aliasesFor = {}
	for alias, target in pairs(Aliases) do
		aliasesFor[target] = alias
	end

	for name in pairs(Commands) do
		local command = Instance.new("TextChatCommand")
		command.Name = "Kitsune_" .. name
		command.PrimaryAlias = "/" .. name
		if aliasesFor[name] then
			command.SecondaryAlias = "/" .. aliasesFor[name]
		end
		command.Triggered:Connect(function(source, text)
			local player = Players:GetPlayerByUserId(source.UserId)
			if player then
				Admin.Run(player, text)
			end
		end)
		command.Parent = folder
	end
end

function Admin.Start()
	if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
		hookTextChat()
	else
		-- Legacy chat fallback
		local function hook(player)
			player.Chatted:Connect(function(message)
				Admin.Run(player, message)
			end)
		end
		Players.PlayerAdded:Connect(hook)
		for _, p in ipairs(Players:GetPlayers()) do hook(p) end
	end

	local A = Config.Announcements
	if A.Interval > 0 and #A.Messages > 0 then
		task.spawn(function()
			local i = 0
			while true do
				task.wait(A.Interval)
				i = i % #A.Messages + 1
				Admin.Announce(A.Messages[i])
			end
		end)
	end
end

return Admin
