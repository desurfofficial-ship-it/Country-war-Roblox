--!strict

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CombatClient = require(script.Parent.CombatClient)
local HudClient = require(script.Parent.HudClient)

local AIM_ASSIST_CONE_DEGREES = 6.5
local AIM_ASSIST_DAMPEN_FACTOR = 0.65

local MobileControls = {}

local localPlayer = Players.LocalPlayer
local autoFireEnabled = true -- Auto-Fire ON by default for touch devices.
local prevLookVector: Vector3? = nil

local function styleThumbButton(btn: TextButton, bg: Color3)
	btn.BackgroundColor3 = bg
	btn.BackgroundTransparency = 0.16
	btn.BorderSizePixel = 0
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 13
	btn.TextColor3 = Color3.fromRGB(246, 249, 252)

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = btn

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(108, 124, 148)
	stroke.Thickness = 1.2
	stroke.Transparency = 0.25
	stroke.Parent = btn
end

function MobileControls.IsTouchDevice(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

function MobileControls.Init()
	if not MobileControls.IsTouchDevice() then
		return
	end

	HudClient.SetMobileLayout(true)

	local playerGui = localPlayer:WaitForChild("PlayerGui") :: PlayerGui
	local existing = playerGui:FindFirstChild("CountryWarMobileHud")
	if existing ~= nil then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "CountryWarMobileHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.Parent = playerGui

	-- Positioned clearly above-left of default Roblox jump button and well away from bottom-left thumbstick.
	local reloadBtn = Instance.new("TextButton")
	reloadBtn.Name = "MobileReloadButton"
	reloadBtn.AnchorPoint = Vector2.new(1, 1)
	reloadBtn.Position = UDim2.new(1, -118, 1, -126)
	reloadBtn.Size = UDim2.fromOffset(72, 56)
	reloadBtn.Text = "Reload"
	styleThumbButton(reloadBtn, Color3.fromRGB(28, 36, 48))
	reloadBtn.Parent = gui

	local switchBtn = Instance.new("TextButton")
	switchBtn.Name = "MobileWeaponSwitchButton"
	switchBtn.AnchorPoint = Vector2.new(1, 1)
	switchBtn.Position = UDim2.new(1, -28, 1, -192)
	switchBtn.Size = UDim2.fromOffset(82, 48)
	switchBtn.Text = "Weapon"
	styleThumbButton(switchBtn, Color3.fromRGB(28, 36, 48))
	switchBtn.Parent = gui

	local autoToggleBtn = Instance.new("TextButton")
	autoToggleBtn.Name = "MobileAutoFireToggle"
	autoToggleBtn.AnchorPoint = Vector2.new(1, 1)
	autoToggleBtn.Position = UDim2.new(1, -118, 1, -192)
	autoToggleBtn.Size = UDim2.fromOffset(82, 48)
	autoToggleBtn.Text = "Auto: ON"
	styleThumbButton(autoToggleBtn, Color3.fromRGB(38, 108, 72))
	autoToggleBtn.Parent = gui

	reloadBtn.Activated:Connect(function()
		CombatClient.RequestReload()
	end)

	switchBtn.Activated:Connect(function()
		CombatClient.CycleWeapon()
	end)

	autoToggleBtn.Activated:Connect(function()
		autoFireEnabled = not autoFireEnabled
		autoToggleBtn.Text = if autoFireEnabled then "Auto: ON" else "Auto: OFF"
		autoToggleBtn.BackgroundColor3 = if autoFireEnabled
			then Color3.fromRGB(38, 108, 72)
			else Color3.fromRGB(58, 42, 42)
	end)

	-- Auto-Fire + Soft Aim Assist loop on touch devices (runs strictly after default camera update).
	RunService:BindToRenderStep("CountryWarMobileAssist", Enum.RenderPriority.Camera.Value + 1, function()
		if HudClient.IsCountryModalOpen() then
			prevLookVector = nil
			return
		end

		local def = CombatClient.GetCurrentWeaponDef()
		local range = if def ~= nil then def.Range else 200

		-- Auto-fire continuously when aimed directly at an enemy or dummy inside weapon range.
		if autoFireEnabled and CombatClient.IsEnemyUnderCrosshair(range) then
			CombatClient.TryFire()
		end

		-- Soft Aim Assist: dampen touch camera rotation speed to 0.65x when near an enemy cone.
		local camera = Workspace.CurrentCamera
		if camera ~= nil then
			local currentLook = camera.CFrame.LookVector
			local prev = prevLookVector
			if prev ~= nil and CombatClient.IsEnemyNearCrosshair(range, AIM_ASSIST_CONE_DEGREES) then
				local dot = math.clamp(prev:Dot(currentLook), -1, 1)
				local angle = math.acos(dot)
				-- Only dampen active deliberate drag (ignore idle micro-jitter and huge teleports).
				if angle > 0.002 and angle < 0.25 then
					local blended = prev:Lerp(currentLook, AIM_ASSIST_DAMPEN_FACTOR)
					if blended.Magnitude > 0.001 then
						local camPos = camera.CFrame.Position
						camera.CFrame = CFrame.lookAt(camPos, camPos + blended.Unit, camera.CFrame.UpVector)
						currentLook = blended.Unit
					end
				end
			end
			prevLookVector = currentLook
		end
	end)
end

return MobileControls
