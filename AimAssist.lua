--!nocheck
--[[
	GodAim / AimAssist
	Reads table + balls through the adapter, runs Physics, and produces a
	display-only state (prediction + pocket suggestion). It never fires a shot.
]]

local Physics = require(script.Parent.Physics)

local AimAssist = {}
AimAssist.__index = AimAssist

local TABLE_REFRESH = 2 -- seconds between re-reading static table geometry

function AimAssist.new(settings, adapter)
	return setmetatable({
		Settings = settings,
		Adapter = adapter,
		Table = nil,
		TableStamp = 0,
		LastSig = nil,
		LastRev = nil,
		State = nil,
		TargetIds = {},
		PocketCount = 0,
	}, AimAssist)
end

function AimAssist:InvalidateTable()
	self.Table = nil
	self.LastSig = nil
end

function AimAssist:_readTable()
	local info = self.Adapter:GetTable()
	if type(info) ~= "table" or not info.Pockets then
		return nil
	end
	local pockets = {}
	for i, p in info.Pockets do
		pockets[i] = Vector2.new(p.X, p.Z)
	end
	return {
		Center = Vector2.new(info.Center.X, info.Center.Z),
		HalfX = info.HalfX,
		HalfZ = info.HalfZ,
		Pockets = pockets,
		PocketRadius = info.PocketRadius or 1.5,
		SurfaceY = info.SurfaceY,
		BallRadius = info.BallRadius,
	}
end

function AimAssist:_solve(ctx, cue)
	local s = self.Settings
	local wantedTarget = s:Get("TargetBall")
	local wantedPocket = s:Get("Pocket")
	local best, bestScore = nil, math.huge
	local fallback, fallbackScore = nil, math.huge

	for _, ball in ctx.Balls do
		if not ball.IsCue and ball.Legal and (wantedTarget == "Auto" or wantedTarget == ball.Id) then
			for idx, pocketPos in ctx.Table.Pockets do
				if wantedPocket == "Auto" or wantedPocket == idx then
					local sol = Physics.solvePocketShot(ctx, cue, ball, pocketPos)
					if sol then
						-- lower is better: prefer easy cuts, short distances
						local score = sol.CutAngle + sol.Distance * 0.004
						sol.Target, sol.PocketIndex, sol.PocketPos = ball, idx, pocketPos
						if sol.Feasible and score < bestScore then
							best, bestScore = sol, score
						elseif not sol.Feasible and score < fallbackScore then
							fallback, fallbackScore = sol, score
						end
					end
				end
			end
		end
	end
	return best or fallback
end

function AimAssist:GetSuggestedAngle()
	local st = self.State
	return st and st.Suggestion and st.Suggestion.Angle or nil
end

-- flags = { Trajectory, Collision, Bank, Ghost, Pocket } (already merged with policy)
function AimAssist:Update(aimYaw, flags)
	local adapter, settings = self.Adapter, self.Settings

	local now = os.clock()
	if not self.Table or now - self.TableStamp > TABLE_REFRESH then
		self.Table = self:_readTable()
		self.TableStamp = now
		if not self.Table then
			self.State = nil
			return nil
		end
		self.PocketCount = #self.Table.Pockets
	end

	local raw = adapter:GetBalls()
	if type(raw) ~= "table" then
		self.State = nil
		return nil
	end

	-- cheap change detection: skip all maths if nothing moved
	local sig = aimYaw * 997
	for i, b in raw do
		sig += (b.Position.X * 13.7 + b.Position.Z * 7.3) * i
	end
	if sig == self.LastSig and settings.Revision == self.LastRev and #raw == self._lastCount then
		return self.State
	end
	self.LastSig, self.LastRev, self._lastCount = sig, settings.Revision, #raw

	local balls, cue = table.create(#raw), nil
	local ids = {}
	for i, b in raw do
		local entry = {
			Id = b.Id,
			Pos = Vector2.new(b.Position.X, b.Position.Z),
			IsCue = b.IsCue == true,
			Legal = b.Legal ~= false,
		}
		balls[i] = entry
		if entry.IsCue then
			cue = entry
		elseif entry.Legal then
			table.insert(ids, entry.Id)
		end
	end
	self.TargetIds = ids
	if not cue then
		self.State = nil
		return nil
	end

	local ctx = {
		Table = self.Table,
		Balls = balls,
		BallRadius = self.Table.BallRadius,
		MaxBounces = flags.Bank and settings:Get("MaxBounces") or 0,
		ObjectBounces = flags.Bank and 1 or 0,
		MaxDepth = flags.Collision and 2 or 0,
		MaxCutAngle = settings:Get("MaxCutAngle"),
	}

	self.State = {
		Table = self.Table,
		BallRadius = ctx.BallRadius,
		Cue = cue,
		Prediction = Physics.predict(ctx, cue, aimYaw),
		Suggestion = flags.Pocket and self:_solve(ctx, cue) or nil,
	}
	return self.State
end

return AimAssist
