--!nocheck
--[[
	GodAim / Config
	Default settings, mode profiles and a tiny observable settings store.
]]

local Config = {}

Config.Defaults = {
	-- master switches
	AssistEnabled = true,
	SmoothEnabled = true,
	Mode = "Smooth",

	-- aiming feel
	Sensitivity = 1.0,        -- horizontal multiplier
	VerticalSens = 0.6,       -- vertical (cue elevation) multiplier
	Smoothing = 60,           -- 0..100 (0 = instant)
	MaxRotationSpeed = 240,   -- degrees per second (smoothed modes only)
	FineAim = false,          -- micro-adjustment mode
	FineMultiplier = 0.2,     -- sensitivity multiplier while fine aim is on
	SniperReduction = 0.12,   -- sensitivity multiplier used by Sniper mode
	VerticalAim = true,
	InvertX = false,
	InvertY = false,

	-- assist
	TargetBall = "Auto",
	Pocket = "Auto",
	ShowTrajectory = true,
	ShowCollision = true,
	ShowBank = true,
	ShowGhost = true,
	ShowPocket = true,
	MaxBounces = 2,           -- cushion rebounds drawn for the cue ball
	MaxCutAngle = 75,         -- degrees; steeper cuts are not suggested

	-- interface
	UIScale = 1.0,
	ShowAimPad = true,
	Debug = false,
}

-- radians of rotation per pixel of drag at Sensitivity = 1
Config.BaseRadiansPerPixel = 0.0025
-- radians per second for arrow-key aiming at Sensitivity = 1
Config.KeyboardRate = 0.9
Config.MaxPitch = math.rad(55)

Config.ModeOrder = { "Free", "Smooth", "Precision", "Sniper", "Predictive" }

--[[
	SensMult   : multiplies input sensitivity
	SmoothFloor: minimum smoothing (%) the mode enforces when smoothing is on
	SpeedMult  : multiplies the max rotation speed
	Force      : assist features the mode switches on (game Policy still wins)
]]
Config.Modes = {
	Free = { SensMult = 1.0, SmoothFloor = 0, SpeedMult = 1.0,
		Info = "Manual control. Your own sensitivity and smoothing." },
	Smooth = { SensMult = 1.0, SmoothFloor = 55, SpeedMult = 1.0,
		Info = "Natural cue movement with heavy interpolation." },
	Precision = { SensMult = 0.35, SmoothFloor = 70, SpeedMult = 0.5,
		Info = "Fine adjustments, maximum directional stability." },
	Sniper = { SensMult = 0.12, SmoothFloor = 50, SpeedMult = 0.35,
		Info = "Very slow, fine-grained rotation (see Sniper Reduction)." },
	Predictive = { SensMult = 0.8, SmoothFloor = 55, SpeedMult = 0.8,
		Force = { Trajectory = true, Collision = true, Pocket = true, Ghost = true },
		Info = "Shows trajectories, contact points and pocket suggestions." },
}

-- smoothing % -> spring angular frequency (rad/s). Higher = snappier.
function Config.SmoothingToOmega(smoothing)
	local t = math.clamp(smoothing, 0, 100) / 100
	return 45 * (4 / 45) ^ t
end

-- Observable settings store ---------------------------------------------------
function Config.newSettings()
	local values = table.clone(Config.Defaults)
	local self = {
		Revision = 0,
		Changed = Instance.new("BindableEvent"), -- Changed.Event:Connect(function(key, value) end)
	}

	function self:Get(key)
		return values[key]
	end

	function self:Set(key, value)
		if values[key] == value then
			return
		end
		values[key] = value
		self.Revision += 1
		self.Changed:Fire(key, value)
	end

	function self:Destroy()
		self.Changed:Destroy()
	end

	return self
end

return Config
