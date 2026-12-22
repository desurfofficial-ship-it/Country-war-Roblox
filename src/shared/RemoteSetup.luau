--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

export type Remotes = {
	Folder: Folder,
	FireRequest: RemoteEvent,
	ReloadRequest: RemoteEvent,
	SelectWeapon: RemoteEvent,
	ConfirmCountry: RemoteEvent,
	CountryPrompt: RemoteEvent,
	TracerEvent: UnreliableRemoteEvent,
	HitConfirm: RemoteEvent,
	KillfeedEvent: RemoteEvent,
	RoundState: RemoteEvent,
	LeaderboardUpdate: RemoteEvent,
	AmmoState: RemoteEvent,
}

local FOLDER_NAME = "CountryWarRemotes"

local RemoteSetup = {}

local function getOrCreateEvent(parent: Instance, name: string, className: string): Instance
	local existing = parent:FindFirstChild(name)
	if existing ~= nil then
		if existing.ClassName == className then
			return existing
		end
		existing:Destroy()
	end
	local instance = Instance.new(className)
	instance.Name = name
	instance.Parent = parent
	return instance
end

function RemoteSetup.InitServer(): Remotes
	local existingFolder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	local folder: Folder
	if existingFolder ~= nil and existingFolder:IsA("Folder") then
		folder = existingFolder
	else
		local newFolder = Instance.new("Folder")
		newFolder.Name = FOLDER_NAME
		newFolder.Parent = ReplicatedStorage
		folder = newFolder
	end

	return {
		Folder = folder,
		FireRequest = getOrCreateEvent(folder, "FireRequest", "RemoteEvent") :: RemoteEvent,
		ReloadRequest = getOrCreateEvent(folder, "ReloadRequest", "RemoteEvent") :: RemoteEvent,
		SelectWeapon = getOrCreateEvent(folder, "SelectWeapon", "RemoteEvent") :: RemoteEvent,
		ConfirmCountry = getOrCreateEvent(folder, "ConfirmCountry", "RemoteEvent") :: RemoteEvent,
		CountryPrompt = getOrCreateEvent(folder, "CountryPrompt", "RemoteEvent") :: RemoteEvent,
		TracerEvent = getOrCreateEvent(folder, "TracerEvent", "UnreliableRemoteEvent") :: UnreliableRemoteEvent,
		HitConfirm = getOrCreateEvent(folder, "HitConfirm", "RemoteEvent") :: RemoteEvent,
		KillfeedEvent = getOrCreateEvent(folder, "KillfeedEvent", "RemoteEvent") :: RemoteEvent,
		RoundState = getOrCreateEvent(folder, "RoundState", "RemoteEvent") :: RemoteEvent,
		LeaderboardUpdate = getOrCreateEvent(folder, "LeaderboardUpdate", "RemoteEvent") :: RemoteEvent,
		AmmoState = getOrCreateEvent(folder, "AmmoState", "RemoteEvent") :: RemoteEvent,
	}
end

function RemoteSetup.WaitClient(): Remotes
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder

	return {
		Folder = folder,
		FireRequest = folder:WaitForChild("FireRequest") :: RemoteEvent,
		ReloadRequest = folder:WaitForChild("ReloadRequest") :: RemoteEvent,
		SelectWeapon = folder:WaitForChild("SelectWeapon") :: RemoteEvent,
		ConfirmCountry = folder:WaitForChild("ConfirmCountry") :: RemoteEvent,
		CountryPrompt = folder:WaitForChild("CountryPrompt") :: RemoteEvent,
		TracerEvent = folder:WaitForChild("TracerEvent") :: UnreliableRemoteEvent,
		HitConfirm = folder:WaitForChild("HitConfirm") :: RemoteEvent,
		KillfeedEvent = folder:WaitForChild("KillfeedEvent") :: RemoteEvent,
		RoundState = folder:WaitForChild("RoundState") :: RemoteEvent,
		LeaderboardUpdate = folder:WaitForChild("LeaderboardUpdate") :: RemoteEvent,
		AmmoState = folder:WaitForChild("AmmoState") :: RemoteEvent,
	}
end

return RemoteSetup
