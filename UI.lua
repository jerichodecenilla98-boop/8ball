--!nocheck
--[[
	GodAim / UI
	Draggable dark floating window, touch-friendly controls, animated.
	The UI knows nothing about any game: it only edits settings and calls back.

	callbacks = {
	  OnAimInput(dx, dy), OnReset(), OnAlign(), OnRetry(),
	  GetTargetOptions() -> { {Value=, Label=} }, GetPocketOptions() -> { ... },
	}
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")

local Config = require(script.Parent.Config)

local THEME = {
	Bg = Color3.fromRGB(16, 17, 23),
	Panel = Color3.fromRGB(26, 28, 38),
	Row = Color3.fromRGB(33, 36, 49),
	Accent = Color3.fromRGB(88, 140, 255),
	AccentDim = Color3.fromRGB(58, 64, 86),
	Text = Color3.fromRGB(235, 238, 245),
	Sub = Color3.fromRGB(150, 157, 175),
	Bad = Color3.fromRGB(255, 110, 110),
}
local SIZES = { Normal = Vector2.new(330, 440), Large = Vector2.new(400, 580) }
local TITLE_H = 38

local UI = {}
UI.__index = UI

local function make(class, props, parent)
	local inst = Instance.new(class)
	for k, v in props do
		inst[k] = v
	end
	inst.Parent = parent
	return inst
end

local function tween(obj, t, props)
	TweenService:Create(obj, TweenInfo.new(t, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), props):Play()
end

local function isPointer(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function isMoveOf(drag, input)
	return input == drag
		or (drag.UserInputType == Enum.UserInputType.MouseButton1 and input.UserInputType == Enum.UserInputType.MouseMovement)
end

function UI.new(settings, cb)
	local self = setmetatable({}, UI)
	local conns, refreshers, optionRefreshers = {}, {}, {}

	local function bind(signal, fn)
		local c = signal:Connect(fn)
		table.insert(conns, c)
		return c
	end

	local gui = make("ScreenGui", {
		Name = "GodAimUI",
		ResetOnSpawn = false,
		DisplayOrder = 50,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))

	-- window ------------------------------------------------------------------
	local window = make("Frame", {
		Name = "Window",
		BackgroundColor3 = THEME.Bg,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Position = UDim2.fromOffset(40, 80),
		Size = UDim2.fromOffset(SIZES.Normal.X, SIZES.Normal.Y),
	}, gui)
	make("UICorner", { CornerRadius = UDim.new(0, 12) }, window)
	make("UIStroke", { Color = THEME.AccentDim, Thickness = 1 }, window)
	local scale = make("UIScale", { Scale = settings:Get("UIScale") }, window)

	local titleBar = make("Frame", {
		Name = "TitleBar", BackgroundColor3 = THEME.Panel, BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, TITLE_H),
	}, window)
	make("TextLabel", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 0), Size = UDim2.new(1, -90, 1, 0),
		Text = "GOD AIM  ·  Billiards Assistant", Font = Enum.Font.GothamBold, TextSize = 14,
		TextColor3 = THEME.Text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd,
	}, titleBar)

	local function titleButton(text, x)
		local b = make("TextButton", {
			Text = text, Font = Enum.Font.GothamBold, TextSize = 16, TextColor3 = THEME.Text,
			BackgroundColor3 = THEME.AccentDim, AutoButtonColor = true,
			Position = UDim2.new(1, x, 0, 5), Size = UDim2.fromOffset(30, 28),
		}, titleBar)
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
		return b
	end
	local btnMax = titleButton("+", -74)
	local btnMin = titleButton("–", -40)

	local body = make("Frame", {
		Name = "Body", BackgroundTransparency = 1,
		Position = UDim2.fromOffset(0, TITLE_H), Size = UDim2.new(1, 0, 1, -TITLE_H),
	}, window)

	-- tabs + pages ---------------------------------------------------------------
	local tabsFrame = make("Frame", {
		BackgroundColor3 = THEME.Panel, BorderSizePixel = 0,
		Position = UDim2.fromOffset(10, 8), Size = UDim2.new(1, -20, 0, 32),
	}, body)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, tabsFrame)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4) }, tabsFrame)
	make("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingTop = UDim.new(0, 3), PaddingRight = UDim.new(0, 3) }, tabsFrame)

	local pagesFrame = make("Frame", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 48), Size = UDim2.new(1, 0, 1, -48),
	}, body)

	local pages, tabButtons = {}, {}
	local function newPage(name)
		local sf = make("ScrollingFrame", {
			Name = name, BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false,
			Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y,
			ScrollBarThickness = 3, ScrollBarImageColor3 = THEME.AccentDim,
		}, pagesFrame)
		make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, sf)
		make("UIPadding", {
			PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 14),
			PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 12),
		}, sf)
		pages[name] = sf
		local b = make("TextButton", {
			Text = name, Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = THEME.Text,
			BackgroundColor3 = THEME.Panel, AutoButtonColor = false, Size = UDim2.new(0.5, -2, 1, 0),
		}, tabsFrame)
		make("UICorner", { CornerRadius = UDim.new(0, 6) }, b)
		tabButtons[name] = b
		return sf
	end
	local pageMain, pageAdv = newPage("Main"), newPage("Advanced")

	local function selectTab(name)
		for n, b in tabButtons do
			tween(b, 0.15, { BackgroundColor3 = n == name and THEME.Accent or THEME.Panel })
			pages[n].Visible = n == name
		end
	end
	for n, b in tabButtons do
		bind(b.Activated, function() selectTab(n) end)
	end

	-- row builders ---------------------------------------------------------------
	local order = 0
	local function row(page, height)
		order += 1
		local r = make("Frame", {
			BackgroundColor3 = THEME.Row, BorderSizePixel = 0, LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, height),
		}, page)
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, r)
		return r
	end
	local function label(parent, text, pos, size, align, color)
		return make("TextLabel", {
			BackgroundTransparency = 1, Position = pos, Size = size, Text = text,
			Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = color or THEME.Text,
			TextXAlignment = align or Enum.TextXAlignment.Left,
		}, parent)
	end

	local function addToggle(page, text, key)
		local r = row(page, 40)
		label(r, text, UDim2.fromOffset(12, 0), UDim2.new(1, -80, 1, 0))
		local sw = make("TextButton", {
			Text = "", AutoButtonColor = false, BackgroundColor3 = THEME.AccentDim,
			AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -12, 0.5, 0), Size = UDim2.fromOffset(46, 24),
		}, r)
		make("UICorner", { CornerRadius = UDim.new(1, 0) }, sw)
		local knob = make("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1), Position = UDim2.fromOffset(3, 3), Size = UDim2.fromOffset(18, 18),
		}, sw)
		make("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)
		local last
		table.insert(refreshers, function()
			local on = settings:Get(key)
			if on == last then return end
			last = on
			tween(knob, 0.15, { Position = on and UDim2.fromOffset(25, 3) or UDim2.fromOffset(3, 3) })
			tween(sw, 0.15, { BackgroundColor3 = on and THEME.Accent or THEME.AccentDim })
		end)
		bind(sw.Activated, function() settings:Set(key, not settings:Get(key)) end)
	end

	local function addSlider(page, text, key, min, max, step, fmt)
		local r = row(page, 56)
		label(r, text, UDim2.fromOffset(12, 4), UDim2.new(0.6, 0, 0, 22))
		local val = label(r, "", UDim2.new(1, -12, 0, 4), UDim2.new(0.4, 0, 0, 22), Enum.TextXAlignment.Right, THEME.Sub)
		val.AnchorPoint = Vector2.new(1, 0)
		local hit = make("TextButton", {
			Text = "", AutoButtonColor = false, BackgroundTransparency = 1,
			Position = UDim2.fromOffset(12, 28), Size = UDim2.new(1, -24, 0, 24),
		}, r)
		local track = make("Frame", {
			BackgroundColor3 = THEME.AccentDim, AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5), Size = UDim2.new(1, 0, 0, 6),
		}, hit)
		make("UICorner", { CornerRadius = UDim.new(1, 0) }, track)
		local fill = make("Frame", { BackgroundColor3 = THEME.Accent, Size = UDim2.fromScale(0, 1) }, track)
		make("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)
		local knob = make("Frame", {
			BackgroundColor3 = Color3.new(1, 1, 1), AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0, 0.5), Size = UDim2.fromOffset(16, 16),
		}, track)
		make("UICorner", { CornerRadius = UDim.new(1, 0) }, knob)

		table.insert(refreshers, function()
			local v = settings:Get(key)
			local a = math.clamp((v - min) / (max - min), 0, 1)
			fill.Size = UDim2.fromScale(a, 1)
			knob.Position = UDim2.fromScale(a, 0.5)
			val.Text = fmt(v)
		end)

		local dragging
		local function setFromX(x)
			local a = math.clamp((x - hit.AbsolutePosition.X) / math.max(hit.AbsoluteSize.X, 1), 0, 1)
			local v = math.floor((min + a * (max - min)) / step + 0.5) * step
			settings:Set(key, math.clamp(v, min, max))
		end
		bind(hit.InputBegan, function(input)
			if isPointer(input) then
				dragging = input
				page.ScrollingEnabled = false
				setFromX(input.Position.X)
			end
		end)
		bind(UserInputService.InputChanged, function(input)
			if dragging and isMoveOf(dragging, input) then
				setFromX(input.Position.X)
			end
		end)
		bind(UserInputService.InputEnded, function(input)
			if dragging and input.UserInputType == dragging.UserInputType then
				dragging = nil
				page.ScrollingEnabled = true
			end
		end)
	end

	local function addCycle(page, text, getOptions, key)
		local r = row(page, 40)
		label(r, text, UDim2.fromOffset(12, 0), UDim2.new(1, -170, 1, 0))
		local btn = make("TextButton", {
			Text = "", Font = Enum.Font.GothamBold, TextSize = 12, TextColor3 = THEME.Text,
			BackgroundColor3 = THEME.AccentDim, AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -10, 0.5, 0), Size = UDim2.fromOffset(150, 28),
		}, r)
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, btn)
		local function refresh()
			local cur = settings:Get(key)
			local name = tostring(cur)
			for _, o in getOptions() do
				if o.Value == cur then name = o.Label end
			end
			btn.Text = name .. "  ›"
		end
		table.insert(refreshers, refresh)
		table.insert(optionRefreshers, refresh)
		bind(btn.Activated, function()
			local opts = getOptions()
			local idx = 0
			for i, o in opts do
				if o.Value == settings:Get(key) then idx = i end
			end
			settings:Set(key, opts[idx % #opts + 1].Value)
		end)
	end

	local function addButton(page, text, fn, color)
		local r = row(page, 38)
		local b = make("TextButton", {
			Text = text, Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = THEME.Text,
			BackgroundColor3 = color or THEME.AccentDim, Size = UDim2.fromScale(1, 1),
		}, r)
		make("UICorner", { CornerRadius = UDim.new(0, 8) }, b)
		bind(b.Activated, fn)
		return b
	end

	local function pct(v) return string.format("%d%%", v) end
	local function mult(v) return string.format("%.2fx", v) end

	local modeOptions = {}
	for _, m in Config.ModeOrder do
		table.insert(modeOptions, { Value = m, Label = m:upper() })
	end
	local function targetOptions() return cb.GetTargetOptions() end
	local function pocketOptions() return cb.GetPocketOptions() end

	-- Main page
	addToggle(pageMain, "Master Aim Assist", "AssistEnabled")
	addToggle(pageMain, "Smooth Aim", "SmoothEnabled")
	addCycle(pageMain, "Aim Mode", function() return modeOptions end, "Mode")
	addSlider(pageMain, "Sensitivity", "Sensitivity", 0.1, 3, 0.05, mult)
	addSlider(pageMain, "Smoothing", "Smoothing", 0, 100, 1, pct)
	addSlider(pageMain, "Rotation Speed", "MaxRotationSpeed", 30, 720, 10, function(v) return string.format("%d°/s", v) end)
	addToggle(pageMain, "Fine Aim (micro adjust)", "FineAim")
	addButton(pageMain, "Align to Suggested Shot", function() cb.OnAlign() end, THEME.Accent)
	addButton(pageMain, "Reset Aim", function() cb.OnReset() end)

	-- Advanced page
	addCycle(pageAdv, "Target Ball", targetOptions, "TargetBall")
	addCycle(pageAdv, "Pocket", pocketOptions, "Pocket")
	addToggle(pageAdv, "Trajectory Visualization", "ShowTrajectory")
	addToggle(pageAdv, "Collision Prediction", "ShowCollision")
	addToggle(pageAdv, "Bank-Shot Assistance", "ShowBank")
	addToggle(pageAdv, "Ghost-Ball Visualization", "ShowGhost")
	addToggle(pageAdv, "Pocket Suggestion", "ShowPocket")
	addToggle(pageAdv, "Vertical Aim", "VerticalAim")
	addSlider(pageAdv, "Vertical Sensitivity", "VerticalSens", 0.1, 3, 0.05, mult)
	addSlider(pageAdv, "Sniper Reduction", "SniperReduction", 0.03, 0.5, 0.01, mult)
	addSlider(pageAdv, "Interface Scale", "UIScale", 0.7, 1.5, 0.05, mult)
	addToggle(pageAdv, "On-screen Aim Pad", "ShowAimPad")
	addToggle(pageAdv, "Debug Info", "Debug")
	local debugRow = row(pageAdv, 130)
	local debugLabel = make("TextLabel", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 1, -12),
		Font = Enum.Font.Code, TextSize = 12, TextColor3 = THEME.Sub, TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "",
	}, debugRow)

	-- unsupported view --------------------------------------------------------------
	local unsupported = make("Frame", {
		BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false,
	}, body)
	local unsupportedText = make("TextLabel", {
		BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 16), Size = UDim2.new(1, -32, 1, -90),
		Font = Enum.Font.Gotham, TextSize = 13, TextColor3 = THEME.Sub, TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "",
	}, unsupported)
	local retry = make("TextButton", {
		Text = "Retry detection", Font = Enum.Font.GothamBold, TextSize = 13, TextColor3 = THEME.Text,
		BackgroundColor3 = THEME.Accent, AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16), Size = UDim2.new(1, -32, 0, 38),
	}, unsupported)
	make("UICorner", { CornerRadius = UDim.new(0, 8) }, retry)
	bind(retry.Activated, function() cb.OnRetry() end)

	-- aim pad -------------------------------------------------------------------------
	local pad = make("Frame", {
		Name = "AimPad", BackgroundColor3 = THEME.Panel, BackgroundTransparency = 0.35,
		AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -24, 1, -24), Size = UDim2.fromOffset(170, 170),
		Visible = settings:Get("ShowAimPad"),
	}, gui)
	make("UICorner", { CornerRadius = UDim.new(0, 16) }, pad)
	make("UIStroke", { Color = THEME.Accent, Thickness = 1, Transparency = 0.5 }, pad)
	make("TextLabel", {
		BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBold, TextSize = 12,
		TextColor3 = THEME.Sub, Text = "AIM PAD\ndrag to rotate\n(Ctrl = fine)",
	}, pad)
	local padInput
	bind(pad.InputBegan, function(input)
		if isPointer(input) then padInput = input end
	end)
	bind(UserInputService.InputChanged, function(input)
		if padInput and isMoveOf(padInput, input) then
			cb.OnAimInput(input.Delta.X, input.Delta.Y)
		end
	end)
	bind(UserInputService.InputEnded, function(input)
		if padInput and input.UserInputType == padInput.UserInputType then padInput = nil end
	end)

	-- window dragging --------------------------------------------------------------------
	local dragInput, dragStart, startPos
	bind(titleBar.InputBegan, function(input)
		if isPointer(input) then
			dragInput, dragStart, startPos = input, input.Position, window.Position
		end
	end)
	bind(UserInputService.InputChanged, function(input)
		if dragInput and isMoveOf(dragInput, input) then
			local d = input.Position - dragStart
			local screen = gui.AbsoluteSize
			local x = math.clamp(startPos.X.Offset + d.X, -window.AbsoluteSize.X + 80, screen.X - 80)
			local y = math.clamp(startPos.Y.Offset + d.Y, 0, screen.Y - 40)
			window.Position = UDim2.fromOffset(x, y)
		end
	end)
	bind(UserInputService.InputEnded, function(input)
		if dragInput and input.UserInputType == dragInput.UserInputType then dragInput = nil end
	end)

	-- minimize / maximize ------------------------------------------------------------------
	local state = "Normal"
	local function applySize()
		if state == "Minimized" then
			tween(window, 0.22, { Size = UDim2.fromOffset(240, TITLE_H) })
			task.delay(0.22, function()
				if state == "Minimized" then body.Visible = false end
			end)
		else
			body.Visible = true
			local s = SIZES[state]
			tween(window, 0.22, { Size = UDim2.fromOffset(s.X, s.Y) })
		end
	end
	bind(btnMin.Activated, function()
		state = (state == "Minimized") and "Normal" or "Minimized"
		applySize()
	end)
	bind(btnMax.Activated, function()
		state = (state == "Normal") and "Large" or "Normal"
		applySize()
	end)

	-- hotkey + settings sync ------------------------------------------------------------------
	bind(UserInputService.InputBegan, function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.RightShift then
			window.Visible = not window.Visible
		end
	end)

	local function refreshAll()
		for _, f in refreshers do f() end
		scale.Scale = settings:Get("UIScale")
		pad.Visible = settings:Get("ShowAimPad")
		debugRow.Visible = settings:Get("Debug")
	end
	bind(settings.Changed.Event, refreshAll)
	selectTab("Main")
	refreshAll()

	-- public ------------------------------------------------------------------------------------
	function self:RefreshOptions()
		for _, f in optionRefreshers do f() end
	end
	function self:SetDebug(text)
		if settings:Get("Debug") then debugLabel.Text = text end
	end
	function self:SetUnsupported(message)
		tabsFrame.Visible, pagesFrame.Visible = false, false
		unsupported.Visible = true
		unsupportedText.Text = message
	end
	function self:SetSupported()
		tabsFrame.Visible, pagesFrame.Visible = true, true
		unsupported.Visible = false
	end
	function self:Destroy()
		for _, c in conns do c:Disconnect() end
		gui:Destroy()
	end

	return self
end

return UI
