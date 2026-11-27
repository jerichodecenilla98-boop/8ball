--!nocheck
--[[
	GodAim / Physics
	Pure 2D geometry on the table plane. No Roblox instances are touched here.

	Conventions
	  * Positions are Vector2 (x = world X, y = world Z).
	  * Angles: direction = (cos a, sin a).
	  * Table.HalfX / HalfZ are the extents available to ball CENTRES
	    (cushion face minus ball radius).
	  * Model: ideal elastic equal-mass balls, no friction, no spin.
	    It predicts GEOMETRY (directions, contact points, rebounds), not speed.
]]

local Physics = {}

local EPS = 1e-6

function Physics.angleToDir(a)
	return Vector2.new(math.cos(a), math.sin(a))
end

function Physics.dirToAngle(d)
	return math.atan2(d.Y, d.X)
end

function Physics.wrapAngle(a)
	return (a + math.pi) % (2 * math.pi) - math.pi
end

function Physics.reflect(d, normal)
	return d - normal * (2 * d:Dot(normal))
end

-- first t >= 0 where origin + dir*t touches the circle (dir must be unit length)
function Physics.rayCircle(origin, dir, center, radius)
	local f = origin - center
	local b = f:Dot(dir)
	local c = f:Dot(f) - radius * radius
	local disc = b * b - c
	if disc < 0 then
		return nil
	end
	local t = -b - math.sqrt(disc)
	if t < 0 then
		return nil
	end
	return t
end

function Physics.distPointSegment(p, a, b)
	local ab = b - a
	local len2 = ab:Dot(ab)
	if len2 < EPS then
		return (p - a).Magnitude, 0
	end
	local t = math.clamp((p - a):Dot(ab) / len2, 0, 1)
	return (p - (a + ab * t)).Magnitude, t
end

-- nearest cushion hit from inside the playable rectangle; returns t, inward normal
function Physics.rayCushion(origin, dir, tbl)
	local best, normal = math.huge, nil
	local minX, maxX = tbl.Center.X - tbl.HalfX, tbl.Center.X + tbl.HalfX
	local minY, maxY = tbl.Center.Y - tbl.HalfZ, tbl.Center.Y + tbl.HalfZ

	if dir.X > EPS then
		local t = (maxX - origin.X) / dir.X
		if t > EPS and t < best then best, normal = t, Vector2.new(-1, 0) end
	elseif dir.X < -EPS then
		local t = (minX - origin.X) / dir.X
		if t > EPS and t < best then best, normal = t, Vector2.new(1, 0) end
	end
	if dir.Y > EPS then
		local t = (maxY - origin.Y) / dir.Y
		if t > EPS and t < best then best, normal = t, Vector2.new(0, -1) end
	elseif dir.Y < -EPS then
		local t = (minY - origin.Y) / dir.Y
		if t > EPS and t < best then best, normal = t, Vector2.new(0, 1) end
	end
	return best, normal
end

-- index of the first pocket whose capture circle the segment passes through
function Physics.pocketOnSegment(a, b, tbl)
	local bestT, bestIdx = nil, nil
	for i, p in tbl.Pockets do
		local d, t = Physics.distPointSegment(p, a, b)
		if d <= tbl.PocketRadius and (not bestT or t < bestT) then
			bestT, bestIdx = t, i
		end
	end
	return bestIdx
end

-- Equal-mass elastic hit. `dir` is the (unit) cue direction at the ghost position.
-- Returns post-hit velocity vectors scaled by the unit incoming speed:
--   object ball -> along the line of centres, magnitude cos(cut)
--   cue ball    -> tangent line, magnitude sin(cut)
function Physics.collisionResponse(dir, ghost, objCenter)
	local n = objCenter - ghost
	local m = n.Magnitude
	if m < EPS then
		return dir, Vector2.zero
	end
	n = n / m
	local along = dir:Dot(n)
	local objVel = n * along
	return dir - objVel, objVel
end

--[[
	ctx = {
	  Table, Balls = { {Id, Pos, IsCue, Legal} }, BallRadius,
	  MaxBounces, ObjectBounces, MaxDepth,
	}
	out = { Segments = { {From, To, Kind} }, Events = { {Type, Pos, ...} } }
	Kinds: "Cue", "Object", "CueDeflect"
	Event types: "Ghost", "Contact", "Rebound", "Pocket"
]]
function Physics.trace(ctx, origin, dir, movingId, kind, maxBounces, depth, out)
	local tbl, R = ctx.Table, ctx.BallRadius
	local pos, d = origin, dir
	local bounces = 0
	local result = { Event = "None" }

	for _ = 1, maxBounces + 2 do
		local ballT, ball = math.huge, nil
		for _, b in ctx.Balls do
			if b.Id ~= movingId then
				local t = Physics.rayCircle(pos, d, b.Pos, 2 * R)
				if t and t < ballT then
					ballT, ball = t, b
				end
			end
		end
		local wallT, wallN = Physics.rayCushion(pos, d, tbl)
		local endT = math.min(ballT, wallT)
		if endT == math.huge then
			break
		end
		local hit = pos + d * endT

		local pIdx = Physics.pocketOnSegment(pos, hit, tbl)
		if pIdx then
			local pp = tbl.Pockets[pIdx]
			table.insert(out.Segments, { From = pos, To = pp, Kind = kind })
			table.insert(out.Events, { Type = "Pocket", Pos = pp, Index = pIdx, Kind = kind })
			return { Event = "Pocket", Index = pIdx }
		end

		table.insert(out.Segments, { From = pos, To = hit, Kind = kind })

		if ballT < wallT then
			local n = (ball.Pos - hit).Unit
			local contact = hit + n * R
			local cut = math.acos(math.clamp(d:Dot(n), -1, 1))
			result = { Event = "Ball", Ball = ball, Ghost = hit, Contact = contact, CutAngle = cut, Kind = kind }
			table.insert(out.Events, { Type = "Ghost", Pos = hit, Kind = kind })
			table.insert(out.Events, { Type = "Contact", Pos = contact, Kind = kind })

			if depth < ctx.MaxDepth then
				local cueVel, objVel = Physics.collisionResponse(d, hit, ball.Pos)
				if objVel.Magnitude > 0.02 then
					result.ObjectResult = Physics.trace(ctx, ball.Pos, objVel.Unit, ball.Id, "Object",
						ctx.ObjectBounces, depth + 1, out)
				end
				if cueVel.Magnitude > 0.02 then
					-- the struck ball has moved off; leave it out of the deflection trace
					local filtered = {}
					for _, b in ctx.Balls do
						if b.Id ~= ball.Id then table.insert(filtered, b) end
					end
					local sub = setmetatable({ Balls = filtered }, { __index = ctx })
					result.DeflectResult = Physics.trace(sub, hit, cueVel.Unit, movingId, "CueDeflect", 0, depth + 1, out)
				end
			end
			return result
		end

		-- cushion
		bounces += 1
		if bounces > maxBounces then
			return { Event = "Wall", Point = hit }
		end
		table.insert(out.Events, { Type = "Rebound", Pos = hit, Kind = kind })
		pos = hit
		d = Physics.reflect(d, wallN)
	end
	return result
end

function Physics.predict(ctx, cueBall, aimAngle)
	local out = { Segments = {}, Events = {} }
	local res = Physics.trace(ctx, cueBall.Pos, Physics.angleToDir(aimAngle), cueBall.Id, "Cue",
		ctx.MaxBounces, 0, out)
	out.FirstHit = (res.Event == "Ball") and res or nil
	out.Result = res
	return out
end

-- Ghost-ball solution that sends `target` into `pocketPos`.
function Physics.solvePocketShot(ctx, cueBall, target, pocketPos)
	local R = ctx.BallRadius
	local toPocket = pocketPos - target.Pos
	local dist = toPocket.Magnitude
	if dist < EPS then
		return nil
	end
	local u = toPocket / dist
	local ghost = target.Pos - u * (2 * R)
	local aimVec = ghost - cueBall.Pos
	local aimDist = aimVec.Magnitude
	if aimDist < EPS then
		return nil
	end
	local aimDir = aimVec / aimDist
	local cut = math.acos(math.clamp(aimDir:Dot(u), -1, 1))

	local blocked = false
	for _, b in ctx.Balls do
		if b.Id ~= cueBall.Id and b.Id ~= target.Id then
			if Physics.distPointSegment(b.Pos, cueBall.Pos, ghost) < 2 * R - 1e-3
				or Physics.distPointSegment(b.Pos, target.Pos, pocketPos) < 2 * R - 1e-3 then
				blocked = true
				break
			end
		end
	end

	return {
		Angle = Physics.dirToAngle(aimDir),
		Ghost = ghost,
		CutAngle = cut,
		Distance = aimDist + dist,
		Blocked = blocked,
		Feasible = (cut < math.rad(ctx.MaxCutAngle)) and not blocked,
	}
end

return Physics
