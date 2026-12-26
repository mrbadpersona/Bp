-- Mobile Hub v3 + Grab powers (Carry rush / Camera cannon / Sky drop / Grab timer bar) - Luau
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local lp = Players.LocalPlayer

-- UI library (official loadstring, as the repo's README allows)
local okLib, LiquidGlass = pcall(function()
	return loadstring(game:HttpGet("https://raw.githubusercontent.com/fischgesichtert/LiquidGlass/main/dist/LiquidGlass.lua"))()
end)
if not okLib or not LiquidGlass then
	warn("[Hub] LiquidGlass failed to load: " .. tostring(LiquidGlass))
	return
end

local CONFIG = {
	CIRCLE_SIZE = 80,
	BEHIND_DIST = 3,
	RUN_SPEED = 60,
	FACE_DIRECTION = true,
	FORCE_UNANCHOR = true,

	-- launch (higher than v2: ~435 studs peak at defaults, was ~150)
	CHARGE_TIME = 0.3,
	RISE_TIME = 3.2,
	LAUNCH_SPEED = 340,
	SPIRAL_SPEED = 35,
	SPIRAL_RATE = 8,
	SPIN = 25,
	HANG_TIME = 0.35,
	FLIP_RATE = -8,
	MAX_FALL_SPEED = 90,
	SOFT_LAND_HEIGHT = 60,
	UPRIGHT_HEIGHT = 30,
	MIN_LAND_SPEED = 8,
	FOV_BOOST = 35,
	LAUNCH_COOLDOWN = 1,
	LAUNCH_TIMEOUT = 30,

	-- orbit combo
	ORBIT_SPEED = 45,        -- rad/s around the target (higher = more "double" look)
	ORBIT_SPEEDUP = 0.4,     -- extra speed gained by the end of the spiral (0.4 = +40%)
	ORBIT_START_RADIUS = 16,
	ORBIT_END_RADIUS = 4,
	ORBIT_BOB = 0,           -- vertical wobble in studs (0 = stay level, keeps the humanoid grounded)
	ORBIT_BOB_RATE = 7,
	ORBIT_MIN_TIME = 3,      -- the tp happens at a random moment in this range (seconds)
	ORBIT_MAX_TIME = 6,
	STICK_TIME = 1,          -- seconds locked behind the target after the tp

	-- under-target (sticky bomb helper)
	UNDER_OFFSET = 3,        -- studs below the target's root part (3 is roughly foot level)
	HITBOX_RESIZE = false,   -- client-side resize of the target's HumanoidRootPart while under
	HITBOX_SIZE = 8,         -- studs per side when HITBOX_RESIZE is on

	-- new abilities
	SLAM_SPEED = 220,        -- dive speed (studs/s)
	DASH_SPEED = 130,
	DASH_TIME = 0.25,
	FLY_SPEED = 70,

	WHEELCHAIR_COOLDOWN = 1, -- seconds between throws

	-- dive (tap Launch again mid-flight) and kamikaze
	DIVE_START_SPEED = 120,  -- studs/s the dive starts at (or your current fall speed if higher)
	DIVE_ACCEL = 1200,       -- studs/s^2
	DIVE_MAX_SPEED = 450,    -- very high values can tunnel through thin floors
	KAMI_HEIGHT = 800,       -- studs above where you stand
	KAMI_KILL_ON_IMPACT = true,

	-- grab powers (you tap the power right after you press Grab)
	GRAB_TIME = 3.65,        -- seconds from the Grab tap to the release (from your video: ~3.65s, +-0.05)
	RELEASE_OFFSET = 0,      -- seconds added to GRAB_TIME: negative = fire earlier, positive = later
	CARRY_SPEED = 140,       -- carry rush: horizontal speed while carrying
	CANNON_AIM_TIME = 0.6,   -- cannon: seconds before the release where you lock facing onto the camera
	CANNON_SPEED = 300,      -- cannon: speed given to the grabbed player along the camera direction
	CANNON_BURST = 0.35,     -- cannon: seconds the push is re-applied after the release
	CANNON_PUSH_TARGET = true, -- needs your client to own their physics; if they don't move, it only aims
	AUTO_GRAB = false,       -- fire the Grab remote for you when you tap a grab power
	GRAB_RANGE = 15,         -- studs: nearest player within this range counts as the grabbed one
	SKY_SPEED = 400,         -- sky drop: takeoff speed (peak height = SKY_SPEED * rise time / 2)
	SKY_RISE_FRACTION = 0.4, -- share of the grab spent going up (rest is the dive)
	SKY_DIVE_DEPTH = 0.6,    -- how much of the peak height you have fallen at the release (0.6 = mid-dive)
	LAND_GUARD = true,       -- after sky drop: soften your own landing so you take no fall damage
	LAND_GUARD_DELAY = 0.25, -- seconds the release keeps full speed before the fall cap applies
}

local function myParts()
	local char = lp.Character
	return char,
		char and char:FindFirstChildOfClass("Humanoid"),
		char and char:FindFirstChild("HumanoidRootPart")
end

-- state
local runOn, locked = false, false
local targetName = nil -- nil = nearest

-- targeting
local function aliveRoot(plr)
	local c = plr and plr.Character
	local h = c and c:FindFirstChildOfClass("Humanoid")
	local r = c and c:FindFirstChild("HumanoidRootPart")
	if h and r and h.Health > 0 then return r end
end

-- returns root, player
local function getTarget()
	local _, _, myRoot = myParts()
	if not myRoot then return nil end
	if targetName then
		local plr = Players:FindFirstChild(targetName)
		local r = plr and aliveRoot(plr)
		if r then return r, plr end
	end
	local best, bestPlr, bestDist = nil, nil, math.huge
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= lp then
			local r = aliveRoot(plr)
			if r then
				local d = (r.Position - myRoot.Position).Magnitude
				if d < bestDist then best, bestPlr, bestDist = r, plr, d end
			end
		end
	end
	return best, bestPlr
end

local function cycleTarget()
	local list = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= lp then table.insert(list, plr.Name) end
	end
	table.sort(list)
	local idx = 0
	for i, n in ipairs(list) do if n == targetName then idx = i end end
	targetName = list[idx + 1]
	return targetName
end

-- POWER: TP behind
local function tpBehind()
	local _, _, myRoot = myParts()
	local tr = getTarget()
	if not (myRoot and tr) then return false end
	local pos = (tr.CFrame * CFrame.new(0, 0, CONFIG.BEHIND_DIST)).Position
	myRoot.CFrame = CFrame.lookAt(pos, Vector3.new(tr.Position.X, pos.Y, tr.Position.Z))
	myRoot.AssemblyLinearVelocity = Vector3.zero
	return true
end

-- POWER: nonstop run
local runConn
local onRunChanged = function() end

local function setRun(on)
	runOn = on
	if runConn then runConn:Disconnect() runConn = nil end
	onRunChanged()
	if not on then return end
	runConn = RunService.Stepped:Connect(function()
		local _, hum, root = myParts()
		local cam = Workspace.CurrentCamera
		if not (hum and root and cam) or hum.Health <= 0 then return end
		local look = cam.CFrame.LookVector * Vector3.new(1, 0, 1)
		if look.Magnitude < 0.01 then return end
		local dir = look.Unit
		if CONFIG.FORCE_UNANCHOR and root.Anchored then root.Anchored = false end
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(dir.X * CONFIG.RUN_SPEED, v.Y, dir.Z * CONFIG.RUN_SPEED)
		if CONFIG.FACE_DIRECTION and not hum.PlatformStand then
			root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
		end
	end)
end

-- POWER: orbit combo (fast spiral around target -> random tp behind -> stick ~1s)
local grabCancel = nil  -- non-nil while a grab power is running
local orbitCancel = nil -- non-nil while a combo is running
local underCancel = nil -- non-nil while "under target" mode is active
local onUnderChanged = function() end

local function orbitCombo()
	if orbitCancel then orbitCancel() return true end -- second tap cancels
	if underCancel then underCancel() end

	local _, hum, myRoot = myParts()
	if not (hum and myRoot) or hum.Health <= 0 then return false end
	local tRoot, plr = getTarget()
	if not tRoot then return false end

	local minT = math.min(CONFIG.ORBIT_MIN_TIME, CONFIG.ORBIT_MAX_TIME)
	local maxT = math.max(CONFIG.ORBIT_MIN_TIME, CONFIG.ORBIT_MAX_TIME)
	local duration = minT + math.random() * (maxT - minT)
	local angle = math.random() * math.pi * 2
	local now0 = os.clock()
	local last = now0
	local phase, phaseStart = "orbit", now0
	local conn

	-- never touch PlatformStand (it disables the game's abilities/grab);
	-- just stop the humanoid from tripping/ragdolling while we move it by CFrame
	local BLOCKED = {
		Enum.HumanoidStateType.FallingDown,
		Enum.HumanoidStateType.Ragdoll,
		Enum.HumanoidStateType.PlatformStanding,
	}
	local prevEnabled = {}
	for _, s in ipairs(BLOCKED) do
		pcall(function()
			prevEnabled[s] = hum:GetStateEnabled(s)
			hum:SetStateEnabled(s, false)
		end)
	end

	local function finish()
		if conn then conn:Disconnect() conn = nil end
		orbitCancel = nil
		pcall(function()
			for _, s in ipairs(BLOCKED) do
				if prevEnabled[s] ~= nil then hum:SetStateEnabled(s, prevEnabled[s]) end
			end
			myRoot.AssemblyLinearVelocity = Vector3.zero
			myRoot.AssemblyAngularVelocity = Vector3.zero
		end)
	end
	orbitCancel = finish

	conn = RunService.Stepped:Connect(function()
		local now = os.clock()
		local dt = math.min(now - last, 0.1)
		last = now

		local tr = aliveRoot(plr)
		if not tr or not myRoot.Parent or hum.Health <= 0 then
			finish()
			return
		end
		local tp = tr.Position
		local t = now - phaseStart

		if phase == "orbit" then
			local a = math.min(t / duration, 1)
			local radius = CONFIG.ORBIT_START_RADIUS + (CONFIG.ORBIT_END_RADIUS - CONFIG.ORBIT_START_RADIUS) * a
			angle += CONFIG.ORBIT_SPEED * (1 + CONFIG.ORBIT_SPEEDUP * a) * dt
			local height = math.sin(t * CONFIG.ORBIT_BOB_RATE) * CONFIG.ORBIT_BOB
			local pos = tp + Vector3.new(math.cos(angle) * radius, height, math.sin(angle) * radius)
			myRoot.CFrame = CFrame.lookAt(pos, Vector3.new(tp.X, pos.Y, tp.Z))
			myRoot.AssemblyLinearVelocity = Vector3.zero
			myRoot.AssemblyAngularVelocity = Vector3.zero
			if a >= 1 then
				phase, phaseStart = "stick", now
			end

		else -- "stick": locked behind the target every frame, so sprinting doesn't shake us off
			local pos = (tr.CFrame * CFrame.new(0, 0, CONFIG.BEHIND_DIST)).Position
			myRoot.CFrame = CFrame.lookAt(pos, Vector3.new(tp.X, pos.Y, tp.Z))
			myRoot.AssemblyLinearVelocity = Vector3.zero
			myRoot.AssemblyAngularVelocity = Vector3.zero
			if t >= CONFIG.STICK_TIME then finish() end
		end
	end)
	return true
end

-- POWER: go under target. TP only: you stick the bomb yourself, then press Ready.
-- While active you follow the target (noclip, trip states blocked) so a moving target can't leave you behind.
local function underStart()
	if underCancel then return true end
	if orbitCancel then orbitCancel() end

	local char, hum, myRoot = myParts()
	if not (char and hum and myRoot) or hum.Health <= 0 then return false end
	local tRoot, plr = getTarget()
	if not tRoot then return false end

	local origCF = myRoot.CFrame
	local conn

	-- optional client-side hitbox resize of the target's root part (restored on Ready)
	local hbOrigSize, hbOrigCollide
	if CONFIG.HITBOX_RESIZE then
		hbOrigSize, hbOrigCollide = tRoot.Size, tRoot.CanCollide
		tRoot.Size = Vector3.one * CONFIG.HITBOX_SIZE
		tRoot.CanCollide = false
	end

	-- noclip our own parts so we don't push the target
	local parts, origCollide = {}, {}
	for _, p in ipairs(char:GetDescendants()) do
		if p:IsA("BasePart") then
			table.insert(parts, p)
			origCollide[p] = p.CanCollide
		end
	end

	-- block trip/ragdoll states (never PlatformStand: it kills abilities)
	local BLOCKED = {
		Enum.HumanoidStateType.FallingDown,
		Enum.HumanoidStateType.Ragdoll,
		Enum.HumanoidStateType.PlatformStanding,
	}
	local prevEnabled = {}
	for _, s in ipairs(BLOCKED) do
		pcall(function()
			prevEnabled[s] = hum:GetStateEnabled(s)
			hum:SetStateEnabled(s, false)
		end)
	end

	local function finish()
		if conn then conn:Disconnect() conn = nil end
		underCancel = nil
		onUnderChanged()
		pcall(function()
			if hbOrigSize then
				tRoot.Size = hbOrigSize
				tRoot.CanCollide = hbOrigCollide
			end
		end)
		-- put us back on top of the ground before collisions return (behind the target, or where we started)
		pcall(function()
			local tr = aliveRoot(plr)
			if tr then
				local pos = (tr.CFrame * CFrame.new(0, 0, CONFIG.BEHIND_DIST)).Position
				myRoot.CFrame = CFrame.lookAt(pos, Vector3.new(tr.Position.X, pos.Y, tr.Position.Z))
			else
				myRoot.CFrame = origCF
			end
			myRoot.AssemblyLinearVelocity = Vector3.zero
			myRoot.AssemblyAngularVelocity = Vector3.zero
		end)
		for p, c in pairs(origCollide) do
			pcall(function() p.CanCollide = c end)
		end
		for _, s in ipairs(BLOCKED) do
			pcall(function()
				if prevEnabled[s] ~= nil then hum:SetStateEnabled(s, prevEnabled[s]) end
			end)
		end
	end
	underCancel = finish
	onUnderChanged()

	conn = RunService.Stepped:Connect(function()
		local tr = aliveRoot(plr)
		if not tr or not myRoot.Parent or hum.Health <= 0 then
			finish()
			return
		end
		for _, p in ipairs(parts) do
			if p.Parent then p.CanCollide = false end
		end
		local _, yaw = tr.CFrame:ToEulerAnglesYXZ()
		local pos = tr.Position - Vector3.new(0, CONFIG.UNDER_OFFSET, 0)
		myRoot.CFrame = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
		myRoot.AssemblyLinearVelocity = Vector3.zero
		myRoot.AssemblyAngularVelocity = Vector3.zero
	end)
	return true
end

-- POWER: epic self-launch
local launchBusy = false
local launchCancel = nil
local launchDive = nil -- non-nil while a launch is running; calling it starts the dive

local function groundDistance(root, char)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { char }
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character and plr.Character ~= char then table.insert(ignore, plr.Character) end
	end
	local humans = Workspace:FindFirstChild("Humans") -- this game keeps characters/NPCs here
	if humans then table.insert(ignore, humans) end
	params.FilterDescendantsInstances = ignore
	local res = Workspace:Raycast(root.Position, Vector3.new(0, -2000, 0), params)
	return res and (root.Position.Y - res.Position.Y) or math.huge
end

local function shockwave(root)
	local ring = Instance.new("Part")
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.4, 4, 4)
	ring.CFrame = CFrame.new(root.Position - Vector3.new(0, 2.8, 0)) * CFrame.Angles(0, 0, math.rad(90))
	ring.Anchored, ring.CanCollide, ring.CanQuery, ring.CanTouch = true, false, false, false
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(120, 200, 255)
	ring.Transparency = 0.3
	ring.Parent = Workspace
	TweenService:Create(ring, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.4, 45, 45), Transparency = 1,
	}):Play()
	task.delay(0.7, function() ring:Destroy() end)
end

local function addTrail(root)
	local a0 = Instance.new("Attachment")
	a0.Position = Vector3.new(0, 1.5, 0)
	a0.Parent = root
	local a1 = Instance.new("Attachment")
	a1.Position = Vector3.new(0, -1.5, 0)
	a1.Parent = root
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a0, a1
	trail.Lifetime = 0.7
	trail.LightEmission = 1
	trail.Color = ColorSequence.new(Color3.fromRGB(120, 200, 255), Color3.fromRGB(255, 120, 255))
	trail.Transparency = NumberSequence.new(0, 1)
	trail.Parent = root
	return function()
		task.delay(1.5, function()
			trail:Destroy(); a0:Destroy(); a1:Destroy()
		end)
	end
end

local function shake(amount)
	return Vector3.new(math.random() - 0.5, math.random() - 0.5, 0) * 2 * amount
end

local function launch()
	local char, hum, root = myParts()
	local cam = Workspace.CurrentCamera
	if not (hum and root and cam) or hum.Health <= 0 then return false end

	launchBusy = true
	local origFov = cam.FieldOfView
	local _, yaw0 = root.CFrame:ToEulerAnglesYXZ()
	local cleanupTrail = addTrail(root)
	local startAll = os.clock()
	local phase, phaseStart = "charge", startAll
	local uprighted, finished = false, false
	local diveRequested, diveSpeed = false, 0
	local lastStep = startAll
	local conn

	shockwave(root)

	local function finish()
		if finished then return end
		finished = true
		launchCancel = nil
		launchDive = nil
		if conn then conn:Disconnect() end
		pcall(function()
			hum.PlatformStand = false
			hum.CameraOffset = Vector3.zero
		end)
		TweenService:Create(cam, TweenInfo.new(0.4), { FieldOfView = origFov }):Play()
		cleanupTrail()
		task.delay(CONFIG.LAUNCH_COOLDOWN, function() launchBusy = false end)
	end

	launchCancel = finish
	launchDive = function()
		if phase ~= "charge" then diveRequested = true end -- ignored during the 0.3s charge
	end

	conn = RunService.Stepped:Connect(function()
		if not root.Parent or not char.Parent or hum.Health <= 0
			or os.clock() - startAll > CONFIG.LAUNCH_TIMEOUT then
			finish()
			return
		end
		local now = os.clock()
		local t = now - phaseStart
		local dt = math.min(now - lastStep, 0.1)
		lastStep = now

		-- second tap on Launch: switch to a head-first dive with big acceleration
		if diveRequested and phase ~= "dive" then
			diveRequested = false
			phase, phaseStart = "dive", now
			t = 0
			diveSpeed = math.max(-root.AssemblyLinearVelocity.Y, CONFIG.DIVE_START_SPEED)
			hum.PlatformStand = true
			hum.CameraOffset = Vector3.zero
			TweenService:Create(cam, TweenInfo.new(0.25), { FieldOfView = origFov + CONFIG.FOV_BOOST }):Play()
		end

		if phase == "dive" then
			diveSpeed = math.min(diveSpeed + CONFIG.DIVE_ACCEL * dt, CONFIG.DIVE_MAX_SPEED)
			local dist = groundDistance(root, char)
			if dist <= diveSpeed * dt + 6 then
				-- impact: stop on the ground, upright, double shockwave + camera shake
				root.CFrame = CFrame.new(root.Position - Vector3.new(0, math.max(dist - 3, 0), 0))
					* CFrame.Angles(0, yaw0, 0)
				root.AssemblyLinearVelocity = Vector3.zero
				root.AssemblyAngularVelocity = Vector3.zero
				shockwave(root)
				task.delay(0.12, function() if root.Parent then shockwave(root) end end)
				finish()
				task.spawn(function()
					local s = os.clock()
					while os.clock() - s < 0.4 do
						pcall(function() hum.CameraOffset = shake(1.2 * (1 - (os.clock() - s) / 0.4)) end)
						RunService.Heartbeat:Wait()
					end
					pcall(function() hum.CameraOffset = Vector3.zero end)
				end)
			else
				-- face straight down, accelerate straight down
				root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, yaw0, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
				root.AssemblyLinearVelocity = Vector3.new(0, -diveSpeed, 0)
				root.AssemblyAngularVelocity = Vector3.zero
			end

		elseif phase == "charge" then
			root.AssemblyLinearVelocity = Vector3.zero
			hum.CameraOffset = shake(0.4)
			if t >= CONFIG.CHARGE_TIME then
				phase, phaseStart = "rise", now
				hum.PlatformStand = true
				shockwave(root)
				TweenService:Create(cam, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{ FieldOfView = origFov + CONFIG.FOV_BOOST }):Play()
			end

		elseif phase == "rise" then
			local a = math.min(t / CONFIG.RISE_TIME, 1)
			local vy = CONFIG.LAUNCH_SPEED * (1 - a) ^ 1.5 + 4
			local ang = t * CONFIG.SPIRAL_RATE
			root.AssemblyLinearVelocity = Vector3.new(
				math.cos(ang) * CONFIG.SPIRAL_SPEED, vy, math.sin(ang) * CONFIG.SPIRAL_SPEED)
			root.AssemblyAngularVelocity = Vector3.new(0, CONFIG.SPIN, 0)
			hum.CameraOffset = shake(0.5 * (1 - a))
			if a >= 1 then
				phase, phaseStart = "hang", now
				hum.CameraOffset = Vector3.zero
			end

		elseif phase == "hang" then
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			if t >= CONFIG.HANG_TIME then
				phase, phaseStart = "fall", now
				root.AssemblyAngularVelocity = Vector3.new(CONFIG.FLIP_RATE, 0, 0)
				TweenService:Create(cam, TweenInfo.new(0.5), { FieldOfView = origFov }):Play()
			end

		elseif phase == "fall" then
			local dist = groundDistance(root, char)
			local vy = math.max(root.AssemblyLinearVelocity.Y, -CONFIG.MAX_FALL_SPEED)
			if dist < CONFIG.SOFT_LAND_HEIGHT then
				vy = math.max(vy, -math.max(CONFIG.MIN_LAND_SPEED, dist * 1.2))
			end
			if not uprighted and dist < CONFIG.UPRIGHT_HEIGHT then
				uprighted = true
				root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, yaw0, 0)
				root.AssemblyAngularVelocity = Vector3.zero
				hum.PlatformStand = false
				hum:ChangeState(Enum.HumanoidStateType.Freefall)
			end
			root.AssemblyLinearVelocity = Vector3.new(0, vy, 0)
			if uprighted and hum.FloorMaterial ~= Enum.Material.Air then
				root.AssemblyLinearVelocity = Vector3.zero
				finish()
			end
		end
	end)
	return true
end

-- POWER: ground slam (short hop, then a fast dive; double shockwave + camera shake on impact)
local slamBusy = false

local function slam()
	local char, hum, root = myParts()
	local cam = Workspace.CurrentCamera
	if not (hum and root and cam) or hum.Health <= 0 then return false end

	slamBusy = true
	local cleanupTrail = addTrail(root)
	local origFov = cam.FieldOfView
	local startAll = os.clock()
	local phase, phaseStart = "wind", startAll
	local finished = false
	local conn

	local function finish()
		if finished then return end
		finished = true
		if conn then conn:Disconnect() end
		cleanupTrail()
		TweenService:Create(cam, TweenInfo.new(0.4), { FieldOfView = origFov }):Play()
		task.delay(0.8, function() slamBusy = false end)
	end

	TweenService:Create(cam, TweenInfo.new(0.2), { FieldOfView = origFov + CONFIG.FOV_BOOST }):Play()

	conn = RunService.Stepped:Connect(function()
		if not root.Parent or hum.Health <= 0 or os.clock() - startAll > 10 then
			pcall(function() hum.CameraOffset = Vector3.zero end)
			finish()
			return
		end
		local now = os.clock()
		local t = now - phaseStart

		if phase == "wind" then
			root.AssemblyLinearVelocity = Vector3.new(0, 25, 0)
			hum.CameraOffset = shake(0.3)
			if t >= 0.25 then phase, phaseStart = "dive", now end
		else
			root.AssemblyLinearVelocity = Vector3.new(0, -CONFIG.SLAM_SPEED, 0)
			local dist = groundDistance(root, char)
			if dist < 8 then
				-- snap to the ground so the shockwave isn't floating
				root.CFrame = root.CFrame - Vector3.new(0, math.max(dist - 3, 0), 0)
				root.AssemblyLinearVelocity = Vector3.zero
				shockwave(root)
				task.delay(0.12, function() if root.Parent then shockwave(root) end end)
				finish()
				task.spawn(function()
					local s = os.clock()
					while os.clock() - s < 0.4 do
						pcall(function() hum.CameraOffset = shake(1.2 * (1 - (os.clock() - s) / 0.4)) end)
						RunService.Heartbeat:Wait()
					end
					pcall(function() hum.CameraOffset = Vector3.zero end)
				end)
			end
		end
	end)
	return true
end

-- POWER: dash (quick burst in the camera direction, with a trail)
local dashBusy = false

local function dash()
	local _, hum, root = myParts()
	local cam = Workspace.CurrentCamera
	if not (hum and root and cam) or hum.Health <= 0 then return false end
	local dir = cam.CFrame.LookVector * Vector3.new(1, 0, 1)
	if dir.Magnitude < 0.01 then dir = root.CFrame.LookVector * Vector3.new(1, 0, 1) end
	if dir.Magnitude < 0.01 then return false end
	dir = dir.Unit

	dashBusy = true
	local cleanupTrail = addTrail(root)
	local start = os.clock()
	local conn

	local function finish()
		if conn then conn:Disconnect() conn = nil end
		pcall(function()
			local v = root.AssemblyLinearVelocity
			root.AssemblyLinearVelocity = Vector3.new(v.X * 0.2, v.Y, v.Z * 0.2)
		end)
		cleanupTrail()
		task.delay(0.35, function() dashBusy = false end)
	end

	conn = RunService.Stepped:Connect(function()
		if not root.Parent or hum.Health <= 0 or os.clock() - start >= CONFIG.DASH_TIME then
			finish()
			return
		end
		local v = root.AssemblyLinearVelocity
		root.AssemblyLinearVelocity = Vector3.new(dir.X * CONFIG.DASH_SPEED, v.Y, dir.Z * CONFIG.DASH_SPEED)
		root.CFrame = CFrame.lookAt(root.Position, root.Position + dir)
	end)
	return true
end

-- POWER: fly (joystick moves you; push forward while looking up/down to climb/dive; let go to hover)
local flyOn, flyConn = false, nil
local onFlyChanged = function() end

local function setFly(on)
	flyOn = on
	if flyConn then flyConn:Disconnect() flyConn = nil end
	onFlyChanged()
	if not on then
		local _, _, root = myParts()
		if root then root.AssemblyLinearVelocity = Vector3.zero end
		return
	end
	flyConn = RunService.Stepped:Connect(function()
		local _, hum, root = myParts()
		local cam = Workspace.CurrentCamera
		if not (hum and root and cam) or hum.Health <= 0 then return end
		local move = hum.MoveDirection
		local vel = Vector3.zero
		if move.Magnitude > 0.05 then
			local look = cam.CFrame.LookVector
			local flat = look * Vector3.new(1, 0, 1)
			local fwd = 0
			if flat.Magnitude > 0.01 then fwd = move:Dot(flat.Unit) end
			vel = move * CONFIG.FLY_SPEED + Vector3.new(0, look.Y * fwd * CONFIG.FLY_SPEED, 0)
		end
		if CONFIG.FORCE_UNANCHOR and root.Anchored then root.Anchored = false end
		root.AssemblyLinearVelocity = vel
	end)
end

-- PANIC: stop everything and hand control back
local function panicAll()
	if grabCancel then grabCancel() end
	if orbitCancel then orbitCancel() end
	if underCancel then underCancel() end
	if launchCancel then launchCancel() end
	setRun(false)
	setFly(false)
	local _, hum, root = myParts()
	pcall(function()
		hum.PlatformStand = false
		hum.CameraOffset = Vector3.zero
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end)
end

-- POWER: kamikaze (self-termination): tp high above where you stand, then dive straight down with big acceleration
local kamiBusy = false

local function kamikaze()
	local char, hum, root = myParts()
	local cam = Workspace.CurrentCamera
	if not (hum and root and cam) or hum.Health <= 0 then return false end

	panicAll() -- clear Orbit/Under/Launch/Run/Fly first
	kamiBusy = true

	local _, yaw0 = root.CFrame:ToEulerAnglesYXZ()
	local origFov = cam.FieldOfView
	local startAll = os.clock()
	local last = startAll
	local speed = CONFIG.DIVE_START_SPEED
	local finished = false
	local conn

	hum.PlatformStand = true
	root.CFrame = CFrame.new(root.Position + Vector3.new(0, CONFIG.KAMI_HEIGHT, 0))
		* CFrame.Angles(0, yaw0, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero

	local cleanupTrail = addTrail(root)
	TweenService:Create(cam, TweenInfo.new(0.3), { FieldOfView = origFov + CONFIG.FOV_BOOST }):Play()

	local function finish()
		if finished then return end
		finished = true
		if conn then conn:Disconnect() end
		pcall(function() hum.PlatformStand = false end)
		TweenService:Create(cam, TweenInfo.new(0.4), { FieldOfView = origFov }):Play()
		cleanupTrail()
		task.delay(1.5, function() kamiBusy = false end)
	end

	conn = RunService.Stepped:Connect(function()
		local now = os.clock()
		local dt = math.min(now - last, 0.1)
		last = now
		if not root.Parent or hum.Health <= 0 or now - startAll > 20 then
			finish()
			return
		end
		speed = math.min(speed + CONFIG.DIVE_ACCEL * dt, CONFIG.DIVE_MAX_SPEED)
		local dist = groundDistance(root, char)
		if dist <= speed * dt + 6 then
			root.CFrame = root.CFrame - Vector3.new(0, math.max(dist - 3, 0), 0)
			root.AssemblyLinearVelocity = Vector3.zero
			shockwave(root)
			task.delay(0.12, function() if root.Parent then shockwave(root) end end)
			if CONFIG.KAMI_KILL_ON_IMPACT then
				pcall(function() hum.Health = 0 end)
			end
			finish()
		else
			root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, yaw0, 0) * CFrame.Angles(-math.pi / 2, 0, 0)
			root.AssemblyLinearVelocity = Vector3.new(0, -speed, 0)
			root.AssemblyAngularVelocity = Vector3.zero
		end
	end)
	return true
end

-- POWER: wheelchair
-- From your log: workspace.Vehicles.Wheelchair.Remote:FireServer("ThrowingOut")
-- What the server does with it (who gets thrown, whether you must be seated) is NOT verified.
local lastWheelchair = 0

local function getWheelchair()
	local vehicles = Workspace:FindFirstChild("Vehicles")
	return vehicles and vehicles:FindFirstChild("Wheelchair")
end

-- returns ok, reason
local function wheelchairThrow()
	if os.clock() - lastWheelchair < CONFIG.WHEELCHAIR_COOLDOWN then return false, "cooldown" end
	local wc = getWheelchair()
	local remote = wc and wc:FindFirstChild("Remote")
	if not (remote and remote:IsA("RemoteEvent")) then return false, "not found" end
	lastWheelchair = os.clock()
	local ok = pcall(function() remote:FireServer("ThrowingOut") end)
	if not ok then return false, "fire failed" end
	return true
end

local function tpToWheelchair()
	local _, _, myRoot = myParts()
	local wc = getWheelchair()
	if not (myRoot and wc) then return false end
	local cf
	if wc:IsA("Model") then
		cf = wc:GetPivot()
	elseif wc:IsA("BasePart") then
		cf = wc.CFrame
	end
	if not cf then return false end
	myRoot.CFrame = cf + Vector3.new(0, 4, 0)
	myRoot.AssemblyLinearVelocity = Vector3.zero
	return true
end

-- ===== circle buttons (plain Roblox UI, draggable) =====
local function isPointer(i)
	return i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1
end

-- hold-drag; quick tap calls onTap. Returns a disconnect function.
local function makeDraggable(handle, target, onTap)
	local dragInput, dragStart, startPos, moved
	local c1 = handle.InputBegan:Connect(function(input)
		if dragInput or not isPointer(input) then return end
		dragInput, moved = input, false
		dragStart, startPos = input.Position, target.Position
	end)
	local c2 = UIS.InputChanged:Connect(function(input)
		if not dragInput then return end
		if input == dragInput or input.UserInputType == Enum.UserInputType.MouseMovement then
			local d = dragInput.Position - dragStart
			if d.Magnitude > 8 then moved = true end
			if moved and handle:GetAttribute("NoDrag") ~= true then
				target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
					startPos.Y.Scale, startPos.Y.Offset + d.Y)
			end
		end
	end)
	local c3 = UIS.InputEnded:Connect(function(input)
		if input ~= dragInput then return end
		dragInput = nil
		if not moved and onTap then onTap() end
	end)
	return function() c1:Disconnect(); c2:Disconnect(); c3:Disconnect() end
end

local parentGui = (gethui and gethui()) or lp:WaitForChild("PlayerGui")
local gui = Instance.new("ScreenGui")
gui.Name = "MobileHubV3Circles"
gui.ResetOnSpawn = false
gui.Parent = parentGui

-- ===== GRAB POWERS =====
-- The game does not tell the script when you pressed Grab, so you tap the power right after pressing Grab.
-- Everything runs for GRAB_TIME + RELEASE_OFFSET seconds and does its finishing move at the end.

local function grabDuration()
	return math.max(0.3, CONFIG.GRAB_TIME + CONFIG.RELEASE_OFFSET)
end

-- nearest alive player within GRAB_RANGE (the one on you during a grab), ignoring the selected target
local function grabbedRoot()
	local _, _, myRoot = myParts()
	if not myRoot then return nil end
	local best, bestDist = nil, CONFIG.GRAB_RANGE
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= lp then
			local r = aliveRoot(plr)
			if r then
				local d = (r.Position - myRoot.Position).Magnitude
				if d <= bestDist then best, bestDist = r, d end
			end
		end
	end
	return best
end

-- block trip/ragdoll states while we drive the character (never PlatformStand: it kills abilities)
local function blockTripStates(hum)
	local BLOCKED = {
		Enum.HumanoidStateType.FallingDown,
		Enum.HumanoidStateType.Ragdoll,
		Enum.HumanoidStateType.PlatformStanding,
	}
	local prev = {}
	for _, s in ipairs(BLOCKED) do
		pcall(function()
			prev[s] = hum:GetStateEnabled(s)
			hum:SetStateEnabled(s, false)
		end)
	end
	return function()
		for _, s in ipairs(BLOCKED) do
			pcall(function()
				if prev[s] ~= nil then hum:SetStateEnabled(s, prev[s]) end
			end)
		end
	end
end

-- glass-style countdown bar (draggable)
local timerBar = {}
do
	local frame = Instance.new("Frame")
	frame.Name = "GrabTimer"
	frame.Size = UDim2.fromOffset(230, 40)
	frame.Position = UDim2.new(0.5, -115, 0, 14)
	frame.BackgroundColor3 = Color3.fromRGB(20, 22, 32)
	frame.BackgroundTransparency = 0.3
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = gui
	Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 12)
	local fs = Instance.new("UIStroke", frame)
	fs.Color, fs.Transparency, fs.Thickness = Color3.new(1, 1, 1), 0.6, 1.5

	local label = Instance.new("TextLabel")
	label.Size = UDim2.new(1, -16, 0, 20)
	label.Position = UDim2.fromOffset(8, 2)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 13
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Parent = frame

	local track = Instance.new("Frame")
	track.Size = UDim2.new(1, -16, 0, 8)
	track.Position = UDim2.new(0, 8, 1, -14)
	track.BackgroundColor3 = Color3.fromRGB(60, 65, 85)
	track.BackgroundTransparency = 0.3
	track.BorderSizePixel = 0
	track.Parent = frame
	Instance.new("UICorner", track).CornerRadius = UDim.new(1, 0)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(120, 200, 255)
	fill.BorderSizePixel = 0
	fill.Parent = track
	Instance.new("UICorner", fill).CornerRadius = UDim.new(1, 0)

	makeDraggable(frame, frame, nil)

	local token = 0

	function timerBar.start(duration, name)
		token += 1
		local my = token
		local t0 = os.clock()
		frame.Visible = true
		fill.BackgroundColor3 = Color3.fromRGB(120, 200, 255)
		fill.Size = UDim2.fromScale(1, 1)
		TweenService:Create(fill, TweenInfo.new(duration, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(0, 1) }):Play()
		task.spawn(function()
			while token == my and frame.Parent do
				local left = math.max(duration - (os.clock() - t0), 0)
				label.Text = string.format("%s  %.2fs", name, left)
				if left < 0.6 then fill.BackgroundColor3 = Color3.fromRGB(255, 120, 120) end
				task.wait(0.03)
			end
		end)
	end

	function timerBar.stop(natural)
		token += 1
		local my = token
		if natural then
			label.Text = "RELEASE!"
			fill.BackgroundColor3 = Color3.fromRGB(90, 230, 130)
			fill.Size = UDim2.fromScale(1, 1)
			task.delay(0.7, function() if token == my then frame.Visible = false end end)
		else
			frame.Visible = false
		end
	end
end

-- From your remote spy log: OUT ReplicatedStorage.Remotes.Swing "Grabmove", nil
-- NOT verified: that firing it from the script starts a real grab (the server may check range/state).
local function pressGrab()
	local folder = game:GetService("ReplicatedStorage"):FindFirstChild("Remotes")
	local swing = folder and folder:FindFirstChild("Swing")
	if not swing then return false end
	if swing:IsA("RemoteEvent") then
		return pcall(function() swing:FireServer("Grabmove", nil) end)
	elseif swing:IsA("RemoteFunction") then
		task.spawn(function() pcall(function() swing:InvokeServer("Grabmove", nil) end) end)
		return true
	end
	return false
end

-- shared runner: one grab power at a time, second tap cancels.
-- builder(ctx) returns step(t, dt) [return true to release early] and optional onEnd(natural)
local function startGrabPower(name, builder)
	if grabCancel then grabCancel() return true end
	local char, hum, root = myParts()
	if not (char and hum and root) or hum.Health <= 0 then return false end

	local D = grabDuration()
	local restore = blockTripStates(hum)
	local step, onEnd = builder({ char = char, hum = hum, root = root, D = D })
	if not step then restore() return false end
	if CONFIG.AUTO_GRAB then pressGrab() end

	local start = os.clock()
	local last = start
	local finished = false
	local conn

	local function finish(natural)
		if finished then return end
		finished = true
		if conn then conn:Disconnect() conn = nil end
		grabCancel = nil
		timerBar.stop(natural)
		if onEnd then pcall(onEnd, natural) end
		restore()
	end
	grabCancel = finish
	timerBar.start(D, name)

	conn = RunService.Stepped:Connect(function()
		local now = os.clock()
		local dt = math.min(now - last, 0.1)
		last = now
		local t = now - start
		if not root.Parent or hum.Health <= 0 then finish(false) return end
		if t >= D then finish(true) return end
		local ok, early = pcall(step, t, dt)
		if not ok then warn("[Hub] grab power error: " .. tostring(early)) finish(false) return end
		if early then finish(true) end
	end)
	return true
end

-- softens your own landing after sky drop (the grabbed player is NOT touched)
local function landingGuard(char, hum, root)
	task.spawn(function()
		local start = os.clock()
		while root.Parent and hum.Health > 0 and os.clock() - start < 8 do
			RunService.Stepped:Wait()
			local dist = groundDistance(root, char)
			local v = root.AssemblyLinearVelocity
			local vy = v.Y
			if os.clock() - start > CONFIG.LAND_GUARD_DELAY then
				vy = math.max(vy, -CONFIG.MAX_FALL_SPEED)
			end
			if dist < CONFIG.SOFT_LAND_HEIGHT then
				vy = math.max(vy, -math.max(CONFIG.MIN_LAND_SPEED, dist * 1.2))
			end
			root.AssemblyLinearVelocity = Vector3.new(v.X, vy, v.Z)
			if os.clock() - start > 0.4 and hum.FloorMaterial ~= Enum.Material.Air then break end
		end
	end)
end

-- POWER: carry rush (run at CARRY_SPEED in the direction you walk; the release inherits the momentum)
local function carryRush()
	return startGrabPower("CARRY RUSH", function(c)
		local cleanupTrail = addTrail(c.root)
		local lastDir
		return function(t)
			local md = c.hum.MoveDirection
			local dir = Vector3.new(md.X, 0, md.Z)
			if dir.Magnitude < 0.05 then
				dir = lastDir
				if not dir then
					local cam = Workspace.CurrentCamera
					dir = cam and cam.CFrame.LookVector * Vector3.new(1, 0, 1)
				end
			end
			if not dir or dir.Magnitude < 0.01 then return end
			dir = dir.Unit
			lastDir = dir
			if CONFIG.FORCE_UNANCHOR and c.root.Anchored then c.root.Anchored = false end
			local speed = CONFIG.CARRY_SPEED * math.min(1, 0.4 + t / 0.6) -- short ramp-up
			local v = c.root.AssemblyLinearVelocity
			c.root.AssemblyLinearVelocity = Vector3.new(dir.X * speed, v.Y, dir.Z * speed)
			c.root.CFrame = CFrame.lookAt(c.root.Position, c.root.Position + dir)
		end, function()
			cleanupTrail()
		end
	end)
end

-- POWER: camera cannon (face the camera before the release, then push the grabbed player along the camera direction)
local function cameraCannon()
	return startGrabPower("CAMERA CANNON", function(c)
		local cam = Workspace.CurrentCamera
		if not cam then return nil end
		local victim = grabbedRoot() -- re-checked at the release as well
		return function(t)
			if t >= c.D - CONFIG.CANNON_AIM_TIME then
				local flat = cam.CFrame.LookVector * Vector3.new(1, 0, 1)
				if flat.Magnitude > 0.01 then
					c.root.CFrame = CFrame.lookAt(c.root.Position, c.root.Position + flat.Unit)
				end
			end
		end, function(natural)
			if not natural or not CONFIG.CANNON_PUSH_TARGET then return end
			local aim = cam.CFrame.LookVector
			local target = grabbedRoot() or victim
			if not target then return end
			task.spawn(function()
				local s = os.clock()
				while os.clock() - s < CONFIG.CANNON_BURST and target.Parent do
					target.AssemblyLinearVelocity = aim * CONFIG.CANNON_SPEED
					RunService.Heartbeat:Wait()
				end
			end)
		end
	end)
end

-- POWER: sky drop (rise while holding them, dive, release mid-dive at high speed)
local function skyDrop()
	return startGrabPower("SKY DROP", function(c)
		local rise = c.D * CONFIG.SKY_RISE_FRACTION
		local dive = c.D - rise
		local peak = CONFIG.SKY_SPEED * rise / 2
		local accel = (CONFIG.SKY_DIVE_DEPTH * peak) / (0.5 * dive * dive) -- depth reached exactly at the release
		local speed = 0
		local cleanupTrail = addTrail(c.root)
		shockwave(c.root)
		return function(t, dt)
			if t < rise then
				local a = t / rise
				c.root.AssemblyLinearVelocity = Vector3.new(0, CONFIG.SKY_SPEED * (1 - a) + 2, 0)
			else
				speed += accel * dt
				local dist = groundDistance(c.root, c.char)
				if dist < speed * dt + 12 then return true end -- ground is close: release now
				c.root.AssemblyLinearVelocity = Vector3.new(0, -speed, 0)
			end
			c.root.AssemblyAngularVelocity = Vector3.zero
		end, function(natural)
			cleanupTrail()
			if CONFIG.LAND_GUARD then landingGuard(c.char, c.hum, c.root) end
		end
	end)
end

-- POWER: timer only (just the countdown bar, you do the rest by hand)
local function timerOnly()
	return startGrabPower("GRAB", function()
		return function() end
	end)
end

local circles = {} -- id -> { btn, destroy }

local function flashText(btn, text, back)
	btn.Text = text
	task.delay(1, function() if btn.Parent then btn.Text = back end end)
end

-- grab powers: tap starts, tap again cancels; the circle shows STOP while running
local function grabTap(label, startFn)
	return function(btn)
		if grabCancel then grabCancel() return end
		if not startFn() then flashText(btn, "N/A", label) return end
		btn.Text = "STOP"
		task.spawn(function()
			while grabCancel and btn.Parent do task.wait(0.1) end
			if btn.Parent then btn.Text = label end
		end)
	end
end

local POWERS = {
	launch = {
		label = "LAUNCH", color = Color3.fromRGB(120, 200, 255),
		-- first tap launches, tap again while it's flying = DIVE
		tap = function(btn)
			if launchBusy then
				if launchDive then launchDive() end
				return
			end
			if not launch() then
				flashText(btn, "N/A", "LAUNCH")
			else
				btn.Text = "DIVE!"
				task.spawn(function()
					while launchBusy and btn.Parent do task.wait(0.1) end
					if btn.Parent then btn.Text = "LAUNCH" end
				end)
			end
		end,
	},
	tp = {
		label = "TP\nBEHIND", color = Color3.fromRGB(255, 120, 255),
		tap = function(btn)
			if not tpBehind() then flashText(btn, "NO\nTARGET", "TP\nBEHIND") end
		end,
	},
	orbit = {
		label = "ORBIT", color = Color3.fromRGB(255, 90, 90),
		tap = function(btn)
			if not orbitCombo() then flashText(btn, "NO\nTARGET", "ORBIT") end
		end,
	},
	under = {
		label = "UNDER", color = Color3.fromRGB(180, 120, 255),
		-- one button: first tap goes under, second tap = Ready (release)
		tap = function(btn)
			if underCancel then
				underCancel()
			elseif not underStart() then
				flashText(btn, "NO\nTARGET", "UNDER")
			end
		end,
	},
	slam = {
		label = "SLAM", color = Color3.fromRGB(255, 140, 60),
		tap = function(btn)
			if slamBusy then return end
			if not slam() then flashText(btn, "N/A", "SLAM") end
		end,
	},
	dash = {
		label = "DASH", color = Color3.fromRGB(80, 220, 255),
		tap = function(btn)
			if dashBusy then return end
			if not dash() then flashText(btn, "N/A", "DASH") end
		end,
	},
	fly = {
		label = "FLY", color = Color3.fromRGB(150, 255, 150),
		tap = function() setFly(not flyOn) end,
	},
	panic = {
		label = "PANIC", color = Color3.fromRGB(255, 60, 60),
		tap = function() panicAll() end,
	},
	kami = {
		label = "KAMI", color = Color3.fromRGB(255, 40, 120),
		tap = function(btn)
			if kamiBusy then return end
			if not kamikaze() then flashText(btn, "N/A", "KAMI") end
		end,
	},
	wheel = {
		label = "WHEEL", color = Color3.fromRGB(255, 230, 120),
		tap = function(btn)
			local ok, reason = wheelchairThrow()
			if not ok and reason ~= "cooldown" then flashText(btn, "NOT\nFOUND", "WHEEL") end
		end,
	},
	carry = {
		label = "CARRY", color = Color3.fromRGB(255, 160, 90),
		tap = function(btn) grabTap("CARRY", carryRush)(btn) end,
	},
	cannon = {
		label = "CANNON", color = Color3.fromRGB(255, 100, 160),
		tap = function(btn) grabTap("CANNON", cameraCannon)(btn) end,
	},
	sky = {
		label = "SKY", color = Color3.fromRGB(120, 170, 255),
		tap = function(btn) grabTap("SKY", skyDrop)(btn) end,
	},
	timer = {
		label = "TIMER", color = Color3.fromRGB(150, 255, 200),
		tap = function(btn) grabTap("TIMER", timerOnly)(btn) end,
	},
	run = {
		label = "RUN", color = Color3.fromRGB(255, 200, 80),
		tap = function() setRun(not runOn) end,
	},
}
local ORDER = { "launch", "tp", "orbit", "under", "slam", "dash", "fly", "panic", "kami", "wheel", "run", "carry", "cannon", "sky", "timer" }
local NAMES = {
	launch = "Launch / Dive", tp = "TP Behind", orbit = "Orbit", under = "Under / Ready",
	slam = "Slam", dash = "Dash", fly = "Fly", panic = "Panic", kami = "Kamikaze",
	wheel = "Wheelchair", run = "Run",
	carry = "Carry rush", cannon = "Camera cannon", sky = "Sky drop", timer = "Grab timer",
}

local function paintRun()
	local c = circles.run
	if not c then return end
	c.btn.BackgroundColor3 = runOn and Color3.fromRGB(40, 140, 80) or Color3.fromRGB(30, 30, 40)
	c.btn.Text = runOn and "RUN\nON" or "RUN"
end
onRunChanged = paintRun

local function paintUnder()
	local c = circles.under
	if not c then return end
	c.btn.BackgroundColor3 = underCancel and Color3.fromRGB(40, 140, 80) or Color3.fromRGB(30, 30, 40)
	c.btn.Text = underCancel and "READY" or "UNDER"
end
onUnderChanged = paintUnder

local function paintFly()
	local c = circles.fly
	if not c then return end
	c.btn.BackgroundColor3 = flyOn and Color3.fromRGB(40, 140, 80) or Color3.fromRGB(30, 30, 40)
	c.btn.Text = flyOn and "FLY\nON" or "FLY"
end
onFlyChanged = paintFly

local function removeCircle(id)
	local c = circles[id]
	if not c then return end
	c.destroy()
	c.btn:Destroy()
	circles[id] = nil
end

local function addCircle(id)
	if circles[id] then return end
	local p = POWERS[id]
	local idx = table.find(ORDER, id)
	local btn = Instance.new("TextButton")
	btn.Name = "Circle_" .. id
	btn.Size = UDim2.fromOffset(CONFIG.CIRCLE_SIZE, CONFIG.CIRCLE_SIZE)
	local col, row = (idx - 1) // 4, (idx - 1) % 4
	btn.Position = UDim2.new(1, -(CONFIG.CIRCLE_SIZE + 20) - col * (CONFIG.CIRCLE_SIZE + 10), 0.1 + 0.2 * row, 0)
	btn.BackgroundColor3 = Color3.fromRGB(30, 30, 40)
	btn.BackgroundTransparency = 0.15
	btn.Text = p.label
	btn.TextColor3 = Color3.new(1, 1, 1)
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 14
	btn.AutoButtonColor = true
	btn.Parent = gui
	Instance.new("UICorner", btn).CornerRadius = UDim.new(1, 0)
	local st = Instance.new("UIStroke", btn)
	st.Color, st.Thickness = p.color, 2.5

	local destroy = makeDraggable(btn, btn, function() p.tap(btn) end)
	circles[id] = { btn = btn, destroy = destroy }
	btn:SetAttribute("NoDrag", locked)
	if id == "run" then paintRun() end
	if id == "under" then paintUnder() end
	if id == "fly" then paintFly() end
end

local function setLocked(v)
	locked = v
	for _, c in pairs(circles) do c.btn:SetAttribute("NoDrag", v) end
end

-- ===== LiquidGlass window =====
local Window = LiquidGlass:CreateWindow({
	Title = "Mobile Hub",
	Subtitle = "v3",
	Icon = "bolt",
})

-- Tab 1: powers
local Powers = Window:AddTab({ Title = "Powers", Icon = "home" })

local CircleSec = Powers:AddSection("Circle buttons")
for _, id in ipairs(ORDER) do
	CircleSec:AddToggle({
		Title = "Circle " .. NAMES[id],
		Callback = function(on)
			if on then addCircle(id) else removeCircle(id) end
		end,
	})
end
CircleSec:AddToggle({
	Title = "Lock circles",
	Callback = function(on) setLocked(on) end,
})

local ActionSec = Powers:AddSection("Actions")
ActionSec:AddButton({
	Title = "Orbit combo (tap again to cancel)",
	Style = "Primary",
	Callback = function()
		if not orbitCombo() then
			LiquidGlass:Notify({ Title = "Orbit", Content = "No target found." })
		end
	end,
})
ActionSec:AddButton({
	Title = "Launch (press again mid-flight = DIVE)",
	Callback = function()
		if launchBusy then
			if launchDive then launchDive() end
			return
		end
		if not launch() then
			LiquidGlass:Notify({ Title = "Launch", Content = "Character not ready." })
		end
	end,
})
ActionSec:AddButton({
	Title = "Kamikaze (tp up, dive down)",
	Callback = function()
		if kamiBusy then return end
		if not kamikaze() then
			LiquidGlass:Notify({ Title = "Kamikaze", Content = "Character not ready." })
		end
	end,
})
ActionSec:AddToggle({
	Title = "Kamikaze: survive impact (off = die)",
	Callback = function(on) CONFIG.KAMI_KILL_ON_IMPACT = not on end,
})
ActionSec:AddButton({
	Title = "TP behind target",
	Callback = function()
		if not tpBehind() then
			LiquidGlass:Notify({ Title = "TP", Content = "No target found." })
		end
	end,
})
ActionSec:AddButton({
	Title = "Under target / Ready (tap to toggle)",
	Callback = function()
		if underCancel then
			underCancel()
		elseif not underStart() then
			LiquidGlass:Notify({ Title = "Under", Content = "No target found." })
		end
	end,
})
ActionSec:AddButton({
	Title = "Ground slam",
	Callback = function()
		if slamBusy then return end
		if not slam() then
			LiquidGlass:Notify({ Title = "Slam", Content = "Character not ready." })
		end
	end,
})
ActionSec:AddButton({
	Title = "Dash",
	Callback = function()
		if dashBusy then return end
		if not dash() then
			LiquidGlass:Notify({ Title = "Dash", Content = "Character not ready." })
		end
	end,
})
ActionSec:AddToggle({
	Title = "Fly",
	Callback = function(on) setFly(on) end,
})
ActionSec:AddButton({
	Title = "PANIC (stop everything)",
	Style = "Primary",
	Callback = function() panicAll() end,
})
ActionSec:AddButton({
	Title = "Wheelchair throw",
	Callback = function()
		local ok, reason = wheelchairThrow()
		if not ok and reason ~= "cooldown" then
			LiquidGlass:Notify({ Title = "Wheelchair", Content = "Remote " .. reason .. "." })
		end
	end,
})
ActionSec:AddButton({
	Title = "TP to wheelchair",
	Callback = function()
		if not tpToWheelchair() then
			LiquidGlass:Notify({ Title = "Wheelchair", Content = "Wheelchair not found." })
		end
	end,
})
ActionSec:AddToggle({
	Title = "Enlarge target hitbox when under",
	Callback = function(on) CONFIG.HITBOX_RESIZE = on end,
})
ActionSec:AddToggle({
	Title = "Run",
	Callback = function(on) setRun(on) end,
})

local GrabSec = Powers:AddSection("Grab powers (tap right after you press Grab; tap again = cancel)")
GrabSec:AddButton({ Title = "Carry rush", Callback = function()
	if not carryRush() then LiquidGlass:Notify({ Title = "Carry rush", Content = "Character not ready." }) end
end })
GrabSec:AddButton({ Title = "Camera cannon", Callback = function()
	if not cameraCannon() then LiquidGlass:Notify({ Title = "Camera cannon", Content = "Character not ready." }) end
end })
GrabSec:AddButton({ Title = "Sky drop", Callback = function()
	if not skyDrop() then LiquidGlass:Notify({ Title = "Sky drop", Content = "Character not ready." }) end
end })
GrabSec:AddButton({ Title = "Grab timer only", Callback = function()
	if not timerOnly() then LiquidGlass:Notify({ Title = "Timer", Content = "Character not ready." }) end
end })

local TargetSec = Powers:AddSection("Target")
TargetSec:AddButton({
	Title = "Cycle target (starts at nearest)",
	Callback = function()
		local n = cycleTarget()
		LiquidGlass:Notify({ Title = "Target", Content = n and n or "Nearest player" })
	end,
})

-- Tab 2: tuning
local Tuning = Window:AddTab({ Title = "Tuning", Icon = "bolt" })

local OrbitSec = Tuning:AddSection("Orbit")
OrbitSec:AddSlider({ Title = "Orbit speed", Min = 10, Max = 120, Default = CONFIG.ORBIT_SPEED,
	Callback = function(v) CONFIG.ORBIT_SPEED = v end })
OrbitSec:AddSlider({ Title = "Start radius", Min = 4, Max = 40, Default = CONFIG.ORBIT_START_RADIUS,
	Callback = function(v) CONFIG.ORBIT_START_RADIUS = v end })
OrbitSec:AddSlider({ Title = "End radius", Min = 2, Max = 20, Default = CONFIG.ORBIT_END_RADIUS,
	Callback = function(v) CONFIG.ORBIT_END_RADIUS = v end })
OrbitSec:AddSlider({ Title = "Min time before tp (s)", Min = 1, Max = 10, Default = CONFIG.ORBIT_MIN_TIME,
	Callback = function(v) CONFIG.ORBIT_MIN_TIME = v end })
OrbitSec:AddSlider({ Title = "Max time before tp (s)", Min = 2, Max = 15, Default = CONFIG.ORBIT_MAX_TIME,
	Callback = function(v) CONFIG.ORBIT_MAX_TIME = v end })
OrbitSec:AddSlider({ Title = "Wobble (0 = level)", Min = 0, Max = 6, Default = CONFIG.ORBIT_BOB,
	Callback = function(v) CONFIG.ORBIT_BOB = v end })
OrbitSec:AddSlider({ Title = "Stick time (x0.1s)", Min = 5, Max = 30, Default = CONFIG.STICK_TIME * 10,
	Callback = function(v) CONFIG.STICK_TIME = v / 10 end })

local UnderSec = Tuning:AddSection("Under target")
UnderSec:AddSlider({ Title = "Depth below target", Min = 0, Max = 8, Default = CONFIG.UNDER_OFFSET,
	Callback = function(v) CONFIG.UNDER_OFFSET = v end })
UnderSec:AddSlider({ Title = "Hitbox size", Min = 2, Max = 20, Default = CONFIG.HITBOX_SIZE,
	Callback = function(v) CONFIG.HITBOX_SIZE = v end })

local LaunchSec = Tuning:AddSection("Launch / Run")
LaunchSec:AddSlider({ Title = "Launch power (height)", Min = 100, Max = 700, Default = CONFIG.LAUNCH_SPEED,
	Callback = function(v) CONFIG.LAUNCH_SPEED = v end })
LaunchSec:AddSlider({ Title = "Run speed", Min = 20, Max = 150, Default = CONFIG.RUN_SPEED,
	Callback = function(v) CONFIG.RUN_SPEED = v end })

local MoveSec = Tuning:AddSection("Slam / Dash / Fly")
MoveSec:AddSlider({ Title = "Slam speed", Min = 80, Max = 500, Default = CONFIG.SLAM_SPEED,
	Callback = function(v) CONFIG.SLAM_SPEED = v end })
MoveSec:AddSlider({ Title = "Dash speed", Min = 50, Max = 300, Default = CONFIG.DASH_SPEED,
	Callback = function(v) CONFIG.DASH_SPEED = v end })
MoveSec:AddSlider({ Title = "Fly speed", Min = 20, Max = 200, Default = CONFIG.FLY_SPEED,
	Callback = function(v) CONFIG.FLY_SPEED = v end })

MoveSec:AddSlider({ Title = "Dive max speed", Min = 100, Max = 800, Default = CONFIG.DIVE_MAX_SPEED,
	Callback = function(v) CONFIG.DIVE_MAX_SPEED = v end })
MoveSec:AddSlider({ Title = "Dive acceleration", Min = 200, Max = 3000, Default = CONFIG.DIVE_ACCEL,
	Callback = function(v) CONFIG.DIVE_ACCEL = v end })
MoveSec:AddSlider({ Title = "Kamikaze height", Min = 200, Max = 1500, Default = CONFIG.KAMI_HEIGHT,
	Callback = function(v) CONFIG.KAMI_HEIGHT = v end })
MoveSec:AddSlider({ Title = "Wheelchair cooldown (x0.1s)", Min = 2, Max = 50, Default = CONFIG.WHEELCHAIR_COOLDOWN * 10,
	Callback = function(v) CONFIG.WHEELCHAIR_COOLDOWN = v / 10 end })

local GrabTune = Tuning:AddSection("Grab powers")
GrabTune:AddSlider({ Title = "Grab time (x0.01s)", Min = 200, Max = 500, Default = math.floor(CONFIG.GRAB_TIME * 100 + 0.5),
	Callback = function(v) CONFIG.GRAB_TIME = v / 100 end })
GrabTune:AddSlider({ Title = "Release offset (x0.01s, 50 = none, lower = earlier)", Min = 0, Max = 100, Default = 50,
	Callback = function(v) CONFIG.RELEASE_OFFSET = (v - 50) / 100 end })
GrabTune:AddToggle({ Title = "Auto-press Grab when I tap a grab power",
	Callback = function(on) CONFIG.AUTO_GRAB = on end })
GrabTune:AddSlider({ Title = "Carry speed", Min = 60, Max = 300, Default = CONFIG.CARRY_SPEED,
	Callback = function(v) CONFIG.CARRY_SPEED = v end })
GrabTune:AddSlider({ Title = "Cannon speed", Min = 100, Max = 700, Default = CONFIG.CANNON_SPEED,
	Callback = function(v) CONFIG.CANNON_SPEED = v end })
GrabTune:AddToggle({ Title = "Cannon: aim only (don't push the grabbed player)",
	Callback = function(on) CONFIG.CANNON_PUSH_TARGET = not on end })
GrabTune:AddSlider({ Title = "Sky drop speed", Min = 150, Max = 800, Default = CONFIG.SKY_SPEED,
	Callback = function(v) CONFIG.SKY_SPEED = v end })
GrabTune:AddSlider({ Title = "Sky drop depth at release (%)", Min = 30, Max = 95, Default = math.floor(CONFIG.SKY_DIVE_DEPTH * 100 + 0.5),
	Callback = function(v) CONFIG.SKY_DIVE_DEPTH = v / 100 end })
GrabTune:AddToggle({ Title = "Sky drop: turn OFF my soft landing",
	Callback = function(on) CONFIG.LAND_GUARD = not on end })

Window:AddSettingsTab()

-- unload
Powers:AddSection("Unload"):AddButton({
	Title = "Unload everything",
	Style = "Primary",
	Callback = function()
		if grabCancel then grabCancel() end
		if orbitCancel then orbitCancel() end
		if underCancel then underCancel() end
		if launchCancel then launchCancel() end
		setRun(false)
		setFly(false)
		for id in pairs(circles) do removeCircle(id) end
		gui:Destroy()
		-- destroy-method names are NOT confirmed in the README; each attempt is guarded
		pcall(function() Window:Destroy() end)
		pcall(function() LiquidGlass:Destroy() end)
		pcall(function() LiquidGlass:Unload() end)
	end,
})

LiquidGlass:Notify({ Title = "Loaded", Content = "Hub v3 ready.", Type = "Success" })
