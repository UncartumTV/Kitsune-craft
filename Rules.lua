-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Rules
	-----
	Gameplay maths shared by the server (which enforces it) and the client
	(which uses it to show the mining progress bar). Keep them identical.
]]

local Rules = {}

-- Can this held item collect drops from this block?
function Rules.CanHarvest(block, item)
	if block.Tier <= 0 then
		return true
	end
	if not item or item.Kind ~= "tool" or item.ToolType ~= block.Tool then
		return false
	end
	return (item.Tier or 0) >= block.Tier
end

-- Seconds needed to break a block. Returns math.huge for unbreakable blocks.
function Rules.BreakTime(block, item, gamemode)
	if block.Hardness < 0 then
		return math.huge
	end
	if gamemode == "creative" then
		return 0
	end
	if block.Hardness == 0 then
		return 0.05
	end
	local time = block.Hardness * (Rules.CanHarvest(block, item) and 1.5 or 5)
	if item and item.Kind == "tool" and block.Tool and item.ToolType == block.Tool then
		time = time / (item.Speed or 1)
	end
	return math.max(0.05, time)
end

-- Fraction of damage blocked by armor points (Minecraft-style, capped at 80%)
function Rules.ArmorReduction(points)
	return math.clamp(points * 0.04, 0, 0.8)
end

return Rules
