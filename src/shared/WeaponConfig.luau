--!strict

export type WeaponDef = {
	Id: string,
	DisplayName: string,
	BodyDamage: number,
	HeadDamage: number,
	FireRate: number,
	MagSize: number,
	ReloadTime: number,
	Range: number,
	Automatic: boolean,
	RecoilPitch: number,
	RecoilYaw: number,
	TracerColor: Color3,
	FireSoundId: string,
	ReloadSoundId: string,
}

local WeaponConfig = {}

WeaponConfig.DefaultWeaponId = "AR"
WeaponConfig.Order = { "AR", "SMG", "Marksman" }
WeaponConfig.FireRateJitterTolerance = 0.85
WeaponConfig.MaxOriginOffsetStuds = 8
WeaponConfig.HeadshotMultiplier = 1.5

WeaponConfig.Weapons = {
	AR = {
		Id = "AR",
		DisplayName = "AR",
		BodyDamage = 24,
		HeadDamage = 36,
		FireRate = 0.11,
		MagSize = 30,
		ReloadTime = 1.6,
		Range = 250,
		Automatic = true,
		RecoilPitch = 0.014,
		RecoilYaw = 0.006,
		TracerColor = Color3.fromRGB(255, 224, 130),
		FireSoundId = "",
		ReloadSoundId = "",
	},
	SMG = {
		Id = "SMG",
		DisplayName = "SMG",
		BodyDamage = 18,
		HeadDamage = 27,
		FireRate = 0.07,
		MagSize = 35,
		ReloadTime = 1.3,
		Range = 140,
		Automatic = true,
		RecoilPitch = 0.011,
		RecoilYaw = 0.010,
		TracerColor = Color3.fromRGB(160, 220, 255),
		FireSoundId = "",
		ReloadSoundId = "",
	},
	Marksman = {
		Id = "Marksman",
		DisplayName = "Marksman",
		BodyDamage = 60,
		HeadDamage = 95,
		FireRate = 0.75,
		MagSize = 6,
		ReloadTime = 2.0,
		Range = 350,
		Automatic = false,
		RecoilPitch = 0.048,
		RecoilYaw = 0.012,
		TracerColor = Color3.fromRGB(255, 178, 120),
		FireSoundId = "",
		ReloadSoundId = "",
	},
} :: { [string]: WeaponDef }

function WeaponConfig.IsValid(weaponId: any): boolean
	return typeof(weaponId) == "string" and WeaponConfig.Weapons[weaponId] ~= nil
end

function WeaponConfig.Get(weaponId: any): WeaponDef?
	if typeof(weaponId) ~= "string" then
		return nil
	end
	return WeaponConfig.Weapons[weaponId]
end

return WeaponConfig
