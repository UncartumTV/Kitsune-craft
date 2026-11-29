-- AI DISCLOSURE: This file was written by an AI (Claude, by Anthropic).
--[[
	Environment
	-----------
	Day/night cycle and weather.
	Weather is published as ReplicatedStorage attribute "Weather" ("clear" | "rain" | "thunder");
	clients draw the rain and lightning flashes, the server tints the lighting.
]]

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)

local Environment = {}

local T, WX = Config.Time, Config.Weather
local atmosphere
local weatherUntil = 0

local looks = {
	clear = { Density = 0.28, Haze = 0.6, Glare = 0.2, Brightness = 2.2, Exposure = 0 },
	rain = { Density = 0.45, Haze = 2.2, Glare = 0, Brightness = 1.4, Exposure = -0.25 },
	thunder = { Density = 0.55, Haze = 3, Glare = 0, Brightness = 1, Exposure = -0.5 },
}

function Environment.IsNight()
	local t = Lighting.ClockTime
	return t < 6.3 or t > 17.8
end

function Environment.SetTime(clock)
	Lighting.ClockTime = clock % 24
end

function Environment.GetWeather()
	return ReplicatedStorage:GetAttribute("Weather") or "clear"
end

function Environment.SetWeather(kind, duration)
	if not looks[kind] then return false end
	ReplicatedStorage:SetAttribute("Weather", kind)
	weatherUntil = os.clock() + (duration or Random.new():NextNumber(WX.MinDuration, WX.MaxDuration))
	local look = looks[kind]
	local info = TweenInfo.new(6, Enum.EasingStyle.Sine)
	TweenService:Create(atmosphere, info, { Density = look.Density, Haze = look.Haze, Glare = look.Glare }):Play()
	TweenService:Create(Lighting, info, { Brightness = look.Brightness, ExposureCompensation = look.Exposure }):Play()
	return true
end

local function pickWeather()
	local roll, acc = math.random(), 0
	for kind, chance in pairs(WX.Chances) do
		acc += chance
		if roll <= acc then return kind end
	end
	return "clear"
end

function Environment.Start(startClock)
	atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmosphere then
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Parent = Lighting
	end
	atmosphere.Color = Color3.fromRGB(199, 210, 230)
	atmosphere.Decay = Color3.fromRGB(106, 112, 125)
	atmosphere.Offset = 0.1
	Lighting.EnvironmentDiffuseScale = 0.5
	Lighting.EnvironmentSpecularScale = 0.3
	Lighting.OutdoorAmbient = Color3.fromRGB(120, 120, 130)
	Lighting.FogEnd = 100000

	Environment.SetTime(startClock or T.StartClockTime)
	Environment.SetWeather("clear", WX.MinDuration)

	local hoursPerSecond = 24 / T.DayLengthSeconds
	RunService.Heartbeat:Connect(function(dt)
		Lighting.ClockTime = (Lighting.ClockTime + dt * hoursPerSecond) % 24
	end)

	if WX.Enabled then
		task.spawn(function()
			while true do
				task.wait(5)
				if os.clock() > weatherUntil then
					Environment.SetWeather(pickWeather())
				end
			end
		end)
	end
end

return Environment
