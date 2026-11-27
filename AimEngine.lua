--!nocheck
--[[
	GodAim / AimEngine
	Turns raw input into smooth, frame-independent cue rotation.

	  input -> TargetYaw/TargetPitch -> critically damped spring -> Yaw/Pitch

	* Critically damped spring, solved in closed form: identical result at any
	  frame rate, never overshoots, accelerates and decelerates smoothly.
	* Smoothing 0..100 maps to the spring frequency (see Config.SmoothingToOmega).
	* Max rotation speed clamps the step (smoothed modes only).
	* Smoothing off = instant response (no spring, no clamp).
	* Yaw is kept unwrapped so the cue always takes the shortest path.
]]

local UserInputService = game:GetService("UserInputService")

local Config = require(script.Parent.Config)
local Physics = require(script.Parent.Physics)

local AimEngine = {}
AimEngine.__index = AimEngine

local function stepAxis(x, v, target, omega, maxSpeed, dt)
	local e = math.exp(-omega * dt)
	local delta = x - target
	local temp = (v + omega * delta) * dt
	local nx = target + (delta + temp) * e
	local nv = (v - omega * temp) * e

	local maxStep = maxSpeed * dt
	local stepSize = nx - x
	if math.abs(stepSize) > maxStep then
		nx = x + math.sign(stepSize) * maxStep
		nv = math.clamp(nv, -maxSpeed, maxSpeed)
	end

	if math.abs(nx - target) < 1e-5 and math.abs(nv) < 1e-4 then
		return target, 0
	end
	return nx, nv
end

function AimEngine.new(settings)
	local self = setmetatable({}, AimEngine)
	self.Settings = settings
	self.Yaw, self.YawVel, self.TargetYaw = 0, 0, 0
	self.Pitch, self.PitchVel, self.TargetPitch = 0, 0, 0
	self.PitchEnabled = false
	return self
end

function AimEngine:Reset(yaw, pitch)
	self.Yaw, self.TargetYaw, self.YawVel = yaw, yaw, 0
	pitch = math.clamp(pitch or 0, 0, Config.MaxPitch)
	self.Pitch, self.TargetPitch, self.PitchVel = pitch, pitch, 0
end

function AimEngine:_sensMult()
	local s = self.Settings
	local mode = s:Get("Mode")
	local profile = Config.Modes[mode] or Config.Modes.Free
	local m = profile.SensMult
	if mode == "Sniper" then
		m = s:Get("SniperReduction")
	end
	if s:Get("FineAim") or UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
		m *= s:Get("FineMultiplier")
	end
	return m
end

function AimEngine:AddYaw(radians)
	self.TargetYaw += radians
end

function AimEngine:AddPitch(radians)
	if self.PitchEnabled and self.Settings:Get("VerticalAim") then
		self.TargetPitch = math.clamp(self.TargetPitch + radians, 0, Config.MaxPitch)
	end
end

-- dx, dy in pixels (mouse / touch drag deltas)
function AimEngine:AddInput(dx, dy)
	local s = self.Settings
	local mult = self:_sensMult()
	local x = dx * Config.BaseRadiansPerPixel * s:Get("Sensitivity") * mult
	local y = dy * Config.BaseRadiansPerPixel * s:Get("VerticalSens") * mult
	if s:Get("InvertX") then x = -x end
	if s:Get("InvertY") then y = -y end
	self:AddYaw(x)
	self:AddPitch(-y)
end

-- Rotate toward an absolute angle by the shortest path (e.g. "align to suggestion").
function AimEngine:SetTargetYaw(angle)
	self.TargetYaw = self.Yaw + Physics.wrapAngle(angle - self.Yaw)
end

function AimEngine:SetTargetPitch(p)
	self.TargetPitch = math.clamp(p, 0, Config.MaxPitch)
end

-- Arrow keys: Left/Right = yaw, Up/Down = elevation. Frame-independent.
function AimEngine:PollKeyboard(dt)
	if UserInputService:GetFocusedTextBox() then
		return
	end
	local right = (UserInputService:IsKeyDown(Enum.KeyCode.Right) and 1 or 0)
		- (UserInputService:IsKeyDown(Enum.KeyCode.Left) and 1 or 0)
	local up = (UserInputService:IsKeyDown(Enum.KeyCode.Up) and 1 or 0)
		- (UserInputService:IsKeyDown(Enum.KeyCode.Down) and 1 or 0)
	if right == 0 and up == 0 then
		return
	end
	local s = self.Settings
	local rate = Config.KeyboardRate * self:_sensMult() * dt
	if right ~= 0 then
		self:AddYaw(right * rate * s:Get("Sensitivity"))
	end
	if up ~= 0 then
		self:AddPitch(up * rate * s:Get("VerticalSens"))
	end
end

-- Returns true when yaw or pitch changed this frame.
function AimEngine:Step(dt)
	dt = math.min(dt, 0.1) -- ignore hitches
	local s = self.Settings
	local profile = Config.Modes[s:Get("Mode")] or Config.Modes.Free
	local oldYaw, oldPitch = self.Yaw, self.Pitch

	local smoothing = 0
	if s:Get("SmoothEnabled") then
		smoothing = math.max(s:Get("Smoothing"), profile.SmoothFloor)
	end

	if smoothing <= 0 then
		self.Yaw, self.YawVel = self.TargetYaw, 0
		self.Pitch, self.PitchVel = self.TargetPitch, 0
	else
		local omega = Config.SmoothingToOmega(smoothing)
		local maxSpeed = math.rad(s:Get("MaxRotationSpeed")) * profile.SpeedMult
		self.Yaw, self.YawVel = stepAxis(self.Yaw, self.YawVel, self.TargetYaw, omega, maxSpeed, dt)
		if self.PitchEnabled then
			self.Pitch, self.PitchVel = stepAxis(self.Pitch, self.PitchVel, self.TargetPitch, omega,
				maxSpeed * 0.6, dt)
		end
	end

	return self.Yaw ~= oldYaw or self.Pitch ~= oldPitch
end

return AimEngine
