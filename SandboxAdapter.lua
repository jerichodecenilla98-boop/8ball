--!nocheck
--[[
	SandboxAdapter - a self-contained demo table so you can test GodAim in Studio
	with no real game. It builds a LOCAL pool table at (0, 6, 0), a static rack,
	a cue ball and a cue stick that follows SetAim().

	It is only active in Studio (or when workspace:SetAttribute("GodAimSandbox", true)).
	In a published game it reports "unsupported" and does nothing.
]]

local RunService = game:GetService("RunService")

local Sandbox = { Name = "Sandbox (demo table)", Priority = -100 }

function Sandbox.IsSupported()
	return RunService:IsStudio() or workspace:GetAttribute("GodAimSandbox") == true
end

function Sandbox.Create()
	local CENTER = Vector3.new(0, 6, 0)
	local CX, CZ, R = 20, 10, 0.5 -- cushion faces at +-CX / +-CZ, ball radius
	local STICK_LEN = 14

	local root = Instance.new("Folder")
	root.Name = "GodAimSandboxTable"
	root.Parent = workspace

	local function part(name, size, cframe, color, shape)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.Size = size
		p.CFrame = cframe
		p.Color = color
		p.Material = Enum.Material.SmoothPlastic
		if shape then p.Shape = shape end
		p.Parent = root
		return p
	end

	-- table body
	part("Felt", Vector3.new(CX * 2 + 4, 1, CZ * 2 + 4), CFrame.new(CENTER - Vector3.new(0, 0.5, 0)), Color3.fromRGB(20, 110, 70))
	local wood = Color3.fromRGB(90, 55, 35)
	for _, sx in { -1, 1 } do
		part("RailX", Vector3.new(2, 1.5, CZ * 2 + 4), CFrame.new(CENTER + Vector3.new(sx * (CX + 1), 0.25, 0)), wood)
	end
	for _, sz in { -1, 1 } do
		part("RailZ", Vector3.new(CX * 2, 1.5, 2), CFrame.new(CENTER + Vector3.new(0, 0.25, sz * (CZ + 1))), wood)
	end

	-- pockets
	local pockets = {}
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			table.insert(pockets, CENTER + Vector3.new(sx * CX, 0, sz * CZ))
		end
		table.insert(pockets, CENTER + Vector3.new(0, 0, sx * CZ))
	end
	for i, pos in pockets do
		part("Pocket" .. i, Vector3.new(0.1, 2.4, 2.4), CFrame.new(pos + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, 0, math.pi / 2),
			Color3.fromRGB(8, 8, 8), Enum.PartType.Cylinder)
	end

	-- balls (static demo layout)
	local colors = {
		Color3.fromRGB(240, 200, 40), Color3.fromRGB(40, 90, 220), Color3.fromRGB(220, 50, 50),
		Color3.fromRGB(130, 50, 170), Color3.fromRGB(240, 130, 30), Color3.fromRGB(30, 160, 80),
		Color3.fromRGB(140, 30, 40), Color3.fromRGB(20, 20, 20),
	}
	local ballY = CENTER.Y + R
	local layout = { { "Cue", -10, 0 } }
	local n = 0
	for row = 0, 2 do
		for j = 0, row do
			n += 1
			table.insert(layout, { "B" .. n, 8 + row * 0.9, (j - row / 2) * 1.02 })
		end
	end
	table.insert(layout, { "B7", 0, 5 })
	table.insert(layout, { "B8", -3, -6 })

	local ballParts, list = {}, {}
	for i, b in layout do
		local color = (b[1] == "Cue") and Color3.new(1, 1, 1) or colors[((i - 2) % #colors) + 1]
		local p = part(b[1], Vector3.new(R * 2, R * 2, R * 2), CFrame.new(CENTER.X + b[2], ballY, CENTER.Z + b[3]), color, Enum.PartType.Ball)
		ballParts[i] = p
		list[i] = { Id = b[1], Position = p.Position, IsCue = b[1] == "Cue" }
	end

	-- cue stick
	local stick = part("CueStick", Vector3.new(0.22, 0.22, STICK_LEN), CFrame.new(), Color3.fromRGB(205, 170, 110))
	local yaw, pitch = 0, 0
	local function updateStick()
		local cue = ballParts[1].Position
		local forward = Vector3.new(math.cos(pitch) * math.cos(yaw), -math.sin(pitch), math.cos(pitch) * math.sin(yaw))
		local tip = cue - forward * (R + 0.25)
		stick.CFrame = CFrame.lookAt(tip - forward * (STICK_LEN / 2), tip)
	end
	updateStick()

	local tableInfo = {
		SurfaceY = CENTER.Y,
		Center = CENTER,
		HalfX = CX - R, -- extents for ball CENTRES
		HalfZ = CZ - R,
		BallRadius = R,
		PocketRadius = 1.6,
		Pockets = pockets,
	}

	local adapter = {
		Name = Sandbox.Name,
		Capabilities = { Pitch = true },
		Policy = {}, -- every assist feature allowed
	}
	function adapter:GetTable() return tableInfo end
	function adapter:GetBalls()
		for i, p in ballParts do list[i].Position = p.Position end
		return list
	end
	function adapter:IsMyTurn() return true end
	function adapter:GetAim() return yaw, pitch end
	function adapter:SetAim(y, p)
		yaw, pitch = y, p or pitch
		updateStick()
	end
	function adapter:Destroy() root:Destroy() end

	print("[GodAim] Sandbox table created at (0, 6, 0). Walk up to it and use the Aim Pad / arrow keys.")
	return adapter
end

return Sandbox
