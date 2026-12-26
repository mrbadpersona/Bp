-- Bloody Playground: Fist Aura (Uber Combat + Combat). Standalone.
local env = (getgenv and getgenv()) or _G
if env.BPFistAuraUnload then pcall(env.BPFistAuraUnload) end

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

local CONFIG = {
	Range = 15, -- studs
	Delay = 0.12, -- seconds between swings
	IncludeNPCs = false,
	FistTools = { "Uber Combat", "Combat" }, -- [dump]
	ComboParts = { "Head", "Right Arm", "Left Arm" }, -- [dump] hit 1/2/3, 3rd = knockback
	HumansFolder = "Humans", -- [dump]
}

local Swing = ReplicatedStorage:WaitForChild("Remotes", 10)
Swing = Swing and Swing:WaitForChild("Swing", 10)
if not Swing then
	warn("[FistAura] ReplicatedStorage.Remotes.Swing not found.")
	return
end

local enabled = true
local alive = true

local function getRoot(m)
	return m and (m:FindFirstChild("HumanoidRootPart") or m:FindFirstChild("Torso"))
end

local function findFist()
	local char = LocalPlayer.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then return nil end
	for _, name in ipairs(CONFIG.FistTools) do
		local t = char:FindFirstChild(name)
		if t then return t end
	end
	local bp = LocalPlayer:FindFirstChildOfClass("Backpack")
	if bp then
		for _, name in ipairs(CONFIG.FistTools) do
			local t = bp:FindFirstChild(name)
			if t then
				pcall(hum.EquipTool, hum, t)
				return t
			end
		end
	end
	return nil
end

local function targetsInRange()
	local myRoot = getRoot(LocalPlayer.Character)
	local out, seen = {}, {}
	if not myRoot then return out end
	local function consider(m)
		if not m or seen[m] or m == LocalPlayer.Character or not m:IsA("Model") then return end
		seen[m] = true
		local hum = m:FindFirstChildOfClass("Humanoid")
		local r = getRoot(m)
		if not (hum and r) or hum.Health <= 0 then return end
		if not Players:GetPlayerFromCharacter(m) and not CONFIG.IncludeNPCs then return end
		if (r.Position - myRoot.Position).Magnitude <= CONFIG.Range then out[#out + 1] = m end
	end
	local folder = Workspace:FindFirstChild(CONFIG.HumansFolder)
	if folder then
		for _, m in ipairs(folder:GetChildren()) do consider(m) end
	end
	for _, p in ipairs(Players:GetPlayers()) do consider(p.Character) end
	return out
end

-- Toggle button (draggable, touch friendly)
local function guiParent()
	local ok, hui = pcall(function() return gethui and gethui() end)
	if ok and hui then return hui end
	return LocalPlayer:WaitForChild("PlayerGui")
end

local Gui = Instance.new("ScreenGui")
Gui.Name = "BPFistAura"
Gui.ResetOnSpawn = false
Gui.IgnoreGuiInset = true
Gui.DisplayOrder = 999

local Btn = Instance.new("TextButton")
Btn.Size = UDim2.fromOffset(110, 44)
Btn.Position = UDim2.new(1, -130, 0, 80)
Btn.Font = Enum.Font.GothamBold
Btn.TextSize = 14
Btn.TextColor3 = Color3.new(1, 1, 1)
Btn.BackgroundTransparency = 0.2
Btn.Parent = Gui
Instance.new("UICorner", Btn).CornerRadius = UDim.new(0, 12)
local stroke = Instance.new("UIStroke", Btn)
stroke.Color = Color3.new(1, 1, 1)
stroke.Transparency = 0.6
Gui.Parent = guiParent()

local function render()
	Btn.Text = enabled and "Aura: ON" or "Aura: OFF"
	Btn.BackgroundColor3 = enabled and Color3.fromRGB(60, 180, 120) or Color3.fromRGB(70, 76, 98)
end
render()

-- Tap toggles; dragging moves the button.
local UserInputService = game:GetService("UserInputService")
local dragging, moved, startPos, startInput = false, false, nil, nil
Btn.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging, moved = true, false
		startInput = input.Position
		startPos = Btn.Position
	end
end)
local conn1 = UserInputService.InputChanged:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local d = input.Position - startInput
		if d.Magnitude > 8 then moved = true end
		if moved then
			Btn.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
		end
	end
end)
local conn2 = UserInputService.InputEnded:Connect(function(input)
	if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
		dragging = false
		if not moved then
			enabled = not enabled
			render()
		end
	end
end)

env.BPFistAuraUnload = function()
	alive = false
	conn1:Disconnect()
	conn2:Disconnect()
	Gui:Destroy()
	env.BPFistAuraUnload = nil
end

-- Main loop. [UNVERIFIED] Uber Combat "Hit" packet is assumed identical to Combat's (dump only had its swing).
local comboIndex = 1
task.spawn(function()
	while alive do
		if enabled then
			local ok, err = pcall(function()
				local tool = findFist()
				if not tool then return end
				local partName = CONFIG.ComboParts[comboIndex]
				for _, m in ipairs(targetsInRange()) do
					if tool.Name == "Uber Combat" then Swing:FireServer(tool) end
					local part = m:FindFirstChild(partName) or getRoot(m)
					if part then Swing:FireServer(tool, "Hit", part) end
				end
				comboIndex = comboIndex % #CONFIG.ComboParts + 1
			end)
			if not ok then warn("[FistAura] " .. tostring(err)) end
		end
		task.wait(math.max(0.05, CONFIG.Delay))
	end
end)
