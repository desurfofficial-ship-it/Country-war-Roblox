--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteSetup = require(ReplicatedStorage.Shared.RemoteSetup)
local HudClient = require(script.Parent.HudClient)
local CombatClient = require(script.Parent.CombatClient)
local MobileControls = require(script.Parent.MobileControls)

local remotes = RemoteSetup.WaitClient()

HudClient.Init(remotes, function(weaponId: string)
	CombatClient.SelectWeapon(weaponId)
end)

CombatClient.Init(remotes)
MobileControls.Init()
