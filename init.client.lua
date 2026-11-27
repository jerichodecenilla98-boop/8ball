--!nocheck
--[[
	GOD AIM - modular billiards aiming assistant (client).
	Place as a LocalScript named "GodAim" in StarterPlayerScripts, with the
	ModuleScripts in this folder as its children (see README.md).

	  Adapter  <-->  AimEngine (smooth rotation)  -->  adapter:SetAim
	     |                                                 
	     +--> AimAssist (Physics) --> Visuals (local guides, never shoots)
	  UI edits settings; this script wires everything together.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Config = require(script.Config)
local Physics = require(script.Physics)
local AimEngine = require(script.AimEngine)
local AimAssist = require(script.AimAssist)
local Visuals = require(script.Visuals)
local UI = require(script.UI)
local Registry = require(script.AdapterRegistry)

local player = Players.LocalPlayer
local settings = Config.newSettings()

local STEP_NAME = "GodAimStep"
local FEATURES = { "Trajectory", "Collision", "Bank", "Ghost", "Pocket" }

local active = nil -- current session table, or nil when unsupported
local ui
local connections = {}

-- effective feature flags = user setting OR mode-forced, AND allowed by game Policy
local flags, flagsRev = {}, -1
local function updateFlags(policy)
	if flagsRev == settings.Revision then
		return
	end
	flagsRev = settings.Revision
	local mode = Config.Modes[settings:Get("Mode")] or Config.Modes.Free
	for _, k in FEATURES do
		local allowed = policy[k] ~= false
		local forced = mode.Force ~= nil and mode.Force[k] == true
		flags[k] = allowed and (forced or settings:Get("Show" .. k)) or false
	end
	flags.Align = policy.Align ~= false
end

local function unbind()
	pcall(RunService.UnbindFromRenderStep, RunService, STEP_NAME)
	local a = active
	active = nil
	if a then
		a.Visuals:Destroy()
		a.Adapter:Destroy()
	end
end

-- Every adapter call is protected; too many consecutive errors disables the adapter.
local function wrap(adapter, onFail)
	local proxy = {
		Name = adapter.Name,
		Policy = adapter.Policy or {},
		Capabilities = adapter.Capabilities or {},
	}
	local failures = 0
	for _, method in { "GetTable", "GetBalls", "IsMyTurn", "GetAim", "SetAim" } do
		proxy[method] = function(_, ...)
			local fn = adapter[method]
			if not fn then
				return nil
			end
			local ok, r1, r2 = pcall(fn, adapter, ...)
			if ok then
				failures = 0
				return r1, r2
			end
			failures += 1
			if failures >= 20 then
				onFail(tostring(r1))
			end
			return nil
		end
	end
	function proxy:Destroy()
		if adapter.Destroy then
			pcall(adapter.Destroy, adapter)
		end
	end
	return proxy
end

local function buildDebug(a, dt)
	local e, st = a.Engine, a.State
	local lines = {
		("adapter  %s"):format(a.Name),
		("fps      %d   calc %.2f ms"):format(math.floor(1 / math.max(dt, 1e-4) + 0.5), a.CalcMs or 0),
		("yaw      %.1f deg   pitch %.1f deg"):format(math.deg(e.Yaw), math.deg(e.Pitch)),
		("target   %.1f deg   vel %.1f deg/s"):format(math.deg(e.TargetYaw), math.deg(e.YawVel)),
	}
	if st then
		local hit = st.Prediction.FirstHit
		table.insert(lines, ("segments %d   first hit %s"):format(#st.Prediction.Segments, hit and tostring(hit.Ball.Id) or "none"))
		if hit then
			table.insert(lines, ("cut angle %.1f deg"):format(math.deg(hit.CutAngle)))
		end
		local s = st.Suggestion
		if s then
			table.insert(lines, ("suggest  %s -> pocket %d, cut %.1f deg, %s"):format(
				tostring(s.Target.Id), s.PocketIndex, math.deg(s.CutAngle),
				s.Feasible and "clear" or (s.Blocked and "blocked" or "too steep")))
		end
	else
		table.insert(lines, "no table / cue-ball data (assist off, not your turn, or adapter returned nil)")
	end
	return table.concat(lines, "\n")
end

local function step(dt)
	local a = active
	if not a then
		return
	end
	local engine, adapter = a.Engine, a.Adapter

	-- follow the game if it moved the cue by itself
	if a.ReadBack then
		local gy, gp = adapter:GetAim()
		if gy and math.abs(Physics.wrapAngle(gy - a.LastYaw)) > 1e-3 then
			engine:Reset(gy, gp or engine.Pitch)
			a.LastYaw = gy
		end
	end

	engine:PollKeyboard(dt)
	if engine:Step(dt) then
		adapter:SetAim(engine.Yaw, engine.Pitch)
		a.LastYaw = engine.Yaw
	end
	if active ~= a then return end

	updateFlags(adapter.Policy)
	local show = settings:Get("AssistEnabled") and adapter:IsMyTurn() ~= false
	if active ~= a then return end

	if show then
		local t0 = os.clock()
		local state = a.Assist:Update(engine.Yaw, flags)
		if active ~= a then return end
		if state ~= a.Rendered or flagsRev ~= a.RenderedRev then
			a.Visuals:Render(state, flags)
			a.Rendered, a.RenderedRev = state, flagsRev
		end
		a.State = state
		a.CalcMs = (os.clock() - t0) * 1000
	else
		a.Visuals:Hide()
		a.Rendered, a.State = nil, nil
	end

	-- low-rate housekeeping (no extra loops)
	a.Clock += dt
	if a.Clock >= 0.25 then
		a.Clock = 0
		ui:SetDebug(buildDebug(a, dt))
		a.OptClock += 1
		if a.OptClock >= 4 then
			a.OptClock = 0
			local tb = settings:Get("TargetBall")
			if tb ~= "Auto" and not table.find(a.Assist.TargetIds, tb) then
				settings:Set("TargetBall", "Auto") -- that ball is gone
			end
			ui:RefreshOptions()
		end
	end
end

local function bind()
	unbind()
	local adapter, info = Registry.Detect(script:FindFirstChild("Adapters"))
	if not adapter then
		ui:SetUnsupported(
			"This game isn't supported.\n\n"
				.. "GOD AIM only works through a game adapter that exposes the table, the balls and the cue "
				.. "through an authorized interface. None was found here, so nothing was changed.\n\n"
				.. "(" .. tostring(info) .. ")"
		)
		return
	end

	local proxy = wrap(adapter, function(message)
		warn("[GodAim] adapter disabled after repeated errors: " .. message)
		unbind()
		ui:SetUnsupported("The adapter was disabled after repeated errors:\n\n" .. message)
	end)

	local engine = AimEngine.new(settings)
	engine.PitchEnabled = proxy.Capabilities.Pitch == true
	local yaw, pitch = proxy:GetAim()
	yaw, pitch = yaw or 0, pitch or 0
	engine:Reset(yaw, pitch)

	local a = {
		Name = proxy.Name,
		Adapter = proxy,
		Engine = engine,
		Assist = AimAssist.new(settings, proxy),
		Visuals = Visuals.new(),
		HomeYaw = yaw,
		HomePitch = pitch,
		LastYaw = yaw,
		ReadBack = proxy.Capabilities.ReadBack ~= false,
		RebindOnRespawn = proxy.Capabilities.RebindOnRespawn == true,
		Clock = 0,
		OptClock = 0,
	}
	active = a
	flagsRev = -1

	if adapter.Attach then
		pcall(adapter.Attach, adapter, {
			AddInput = function(dx, dy) if active == a then engine:AddInput(dx, dy) end end,
			AddYaw = function(r) if active == a then engine:AddYaw(r) end end,
			AddPitch = function(r) if active == a then engine:AddPitch(r) end end,
			SetTargetYaw = function(r) if active == a then engine:SetTargetYaw(r) end end,
		})
	end

	ui:SetSupported()
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 1, step)
end

-- UI ----------------------------------------------------------------------------------
ui = UI.new(settings, {
	OnAimInput = function(dx, dy)
		if active then active.Engine:AddInput(dx, dy) end
	end,
	OnReset = function()
		local a = active
		if a then
			a.Engine:SetTargetYaw(a.HomeYaw)
			a.Engine:SetTargetPitch(a.HomePitch)
		end
	end,
	OnAlign = function()
		local a = active
		if a and flags.Align then
			local angle = a.Assist:GetSuggestedAngle()
			if angle then a.Engine:SetTargetYaw(angle) end
		end
	end,
	OnRetry = bind,
	GetTargetOptions = function()
		local list = { { Value = "Auto", Label = "Auto" } }
		if active then
			for _, id in active.Assist.TargetIds do
				table.insert(list, { Value = id, Label = tostring(id) })
			end
		end
		return list
	end,
	GetPocketOptions = function()
		local list = { { Value = "Auto", Label = "Auto" } }
		if active then
			for i = 1, active.Assist.PocketCount do
				table.insert(list, { Value = i, Label = "Pocket " .. i })
			end
		end
		return list
	end,
})

-- respawn: keep the session, just re-sync (adapters may opt into a full rebind)
table.insert(connections, player.CharacterAdded:Connect(function()
	task.defer(function()
		local a = active
		if not a or a.RebindOnRespawn then
			bind()
		else
			a.Assist:InvalidateTable()
			local y, p = a.Adapter:GetAim()
			if y then
				a.Engine:Reset(y, p or 0)
				a.LastYaw = y
			end
		end
	end)
end))

script.Destroying:Connect(function()
	unbind()
	ui:Destroy()
	for _, c in connections do c:Disconnect() end
	settings:Destroy()
end)

bind()
