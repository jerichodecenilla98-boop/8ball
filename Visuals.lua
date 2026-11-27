--!nocheck
--[[
	GodAim / Visuals
	Local-only guides (never replicated): pooled neon line parts + a few markers.
	Everything is created once and reused, so there is no per-frame allocation.
]]

local Visuals = {}
Visuals.__index = Visuals

local LINE_W = 0.14
local COLORS = {
	Cue = Color3.fromRGB(120, 200, 255),
	Object = Color3.fromRGB(255, 200, 80),
	CueDeflect = Color3.fromRGB(200, 200, 215),
	Suggest = Color3.fromRGB(90, 255, 150),
	Scratch = Color3.fromRGB(255, 90, 90),
}

local function newPart(shape)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Material = Enum.Material.Neon
	p.Shape = shape or Enum.PartType.Block
	p.Transparency = 1
	return p
end

function Visuals.new()
	local self = setmetatable({}, Visuals)
	self.Folder = Instance.new("Folder")
	self.Folder.Name = "GodAimVisuals"
	self.Folder.Parent = workspace
	self._lines = {}
	self._markers = {}
	self._usedLines = 0
	self._shown = false
	return self
end

function Visuals:_line(i, a, b, color, alpha)
	local p = self._lines[i]
	if not p then
		p = newPart()
		p.Parent = self.Folder
		self._lines[i] = p
	end
	local len = (b - a).Magnitude
	if len < 0.02 then
		p.Transparency = 1
		return
	end
	p.Color = color
	p.Transparency = alpha
	p.Size = Vector3.new(LINE_W, LINE_W, len)
	p.CFrame = CFrame.lookAt((a + b) / 2, b)
end

function Visuals:_marker(name, pos, diameter, color, alpha)
	local p = self._markers[name]
	if not p then
		p = newPart(Enum.PartType.Ball)
		p.Parent = self.Folder
		self._markers[name] = p
	end
	if not pos then
		p.Transparency = 1
		return
	end
	p.Color = color
	p.Transparency = alpha
	p.Size = Vector3.new(diameter, diameter, diameter)
	p.Position = pos
end

function Visuals:Hide()
	if not self._shown then
		return
	end
	self._shown = false
	for _, p in self._lines do p.Transparency = 1 end
	for _, p in self._markers do p.Transparency = 1 end
	self._usedLines = 0
end

-- state from AimAssist:Update (or nil), f = effective feature flags
function Visuals:Render(state, f)
	if not state then
		self:Hide()
		return
	end
	self._shown = true

	local R = state.BallRadius
	local y = state.Table.SurfaceY + R
	local function v3(p) return Vector3.new(p.X, y, p.Y) end

	local n = 0
	if f.Trajectory then
		for _, seg in state.Prediction.Segments do
			if seg.Kind == "Cue" or f.Collision then
				n += 1
				self:_line(n, v3(seg.From), v3(seg.To), COLORS[seg.Kind] or COLORS.Cue,
					seg.Kind == "CueDeflect" and 0.55 or 0.15)
			end
		end
	end

	local sug = state.Suggestion
	if f.Pocket and sug then
		local col = sug.Feasible and COLORS.Suggest or COLORS.Scratch
		n += 1
		self:_line(n, v3(state.Cue.Pos), v3(sug.Ghost), col, 0.5)
		n += 1
		self:_line(n, v3(sug.Target.Pos), v3(sug.PocketPos), col, 0.5)
	end
	for i = n + 1, self._usedLines do
		local p = self._lines[i]
		if p then p.Transparency = 1 end
	end
	self._usedLines = n

	-- markers
	local hit = state.Prediction.FirstHit
	if f.Ghost and hit then
		self:_marker("Ghost", v3(hit.Ghost), R * 2, COLORS.Cue, 0.65)
	else
		self:_marker("Ghost", nil)
	end
	if f.Collision and hit then
		self:_marker("Contact", v3(hit.Contact), R * 0.7, Color3.new(1, 1, 1), 0.1)
	else
		self:_marker("Contact", nil)
	end
	if f.Pocket and sug then
		self:_marker("SugGhost", v3(sug.Ghost), R * 2, COLORS.Suggest, 0.75)
		self:_marker("SugPocket", v3(sug.PocketPos), R * 1.6, COLORS.Suggest, 0.4)
	else
		self:_marker("SugGhost", nil)
		self:_marker("SugPocket", nil)
	end

	local r = 0
	for _, ev in state.Prediction.Events do
		if ev.Type == "Rebound" and f.Bank and f.Trajectory and r < 6 then
			r += 1
			self:_marker("Rebound" .. r, v3(ev.Pos), R * 0.6, COLORS.Cue, 0.3)
		elseif ev.Type == "Pocket" and f.Trajectory and ev.Kind == "Cue" then
			self:_marker("ScratchWarn", v3(ev.Pos), R * 2, COLORS.Scratch, 0.35)
		end
	end
	for i = r + 1, 6 do
		if self._markers["Rebound" .. i] then self:_marker("Rebound" .. i, nil) end
	end
	local scratch = false
	for _, ev in state.Prediction.Events do
		if ev.Type == "Pocket" and ev.Kind == "Cue" then scratch = true end
	end
	if not scratch then self:_marker("ScratchWarn", nil) end
end

function Visuals:Destroy()
	self.Folder:Destroy()
end

return Visuals
