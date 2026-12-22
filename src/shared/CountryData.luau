--!strict

export type ContinentEntry = {
	Code: string,
	Name: string,
	TeamColor: Color3,
	IconAssetId: string,
}

local CountryData = {}

CountryData.Order = { "NA", "SA", "EU", "AS", "AF", "OC" }

-- Replace IconAssetId = "" with your uploaded Roblox Decal/Image asset ID (e.g. "rbxassetid://<ASSET_ID>").
-- Whenever IconAssetId is "", UI elements cleanly fall back to text badges like "[NA]".
CountryData.Entries = {
	NA = { Code = "NA", Name = "North America", TeamColor = Color3.fromRGB(59, 130, 246), IconAssetId = "" },
	SA = { Code = "SA", Name = "South America", TeamColor = Color3.fromRGB(34, 197, 94), IconAssetId = "" },
	EU = { Code = "EU", Name = "Europe", TeamColor = Color3.fromRGB(129, 140, 248), IconAssetId = "" },
	AS = { Code = "AS", Name = "Asia", TeamColor = Color3.fromRGB(234, 179, 8), IconAssetId = "" },
	AF = { Code = "AF", Name = "Africa", TeamColor = Color3.fromRGB(249, 115, 22), IconAssetId = "" },
	OC = { Code = "OC", Name = "Oceania", TeamColor = Color3.fromRGB(20, 184, 166), IconAssetId = "" },
} :: { [string]: ContinentEntry }

-- ISO 3166-1 alpha-2 country code -> Continent code mapping for LocalizationService auto-detection.
CountryData.IsoToContinent = {
	-- North America (NA)
	US = "NA", CA = "NA", MX = "NA", GT = "NA", CR = "NA",
	PA = "NA", JM = "NA", DO = "NA", PR = "NA", CU = "NA",
	HN = "NA", SV = "NA", NI = "NA", TT = "NA", BS = "NA",
	-- South America (SA)
	BR = "SA", AR = "SA", CO = "SA", CL = "SA", PE = "SA",
	VE = "SA", EC = "SA", UY = "SA", PY = "SA", BO = "SA",
	GY = "SA", SR = "SA",
	-- Europe (EU)
	GB = "EU", FR = "EU", DE = "EU", ES = "EU", IT = "EU",
	PL = "EU", NL = "EU", BE = "EU", SE = "EU", NO = "EU",
	DK = "EU", FI = "EU", PT = "EU", IE = "EU", CH = "EU",
	AT = "EU", CZ = "EU", RO = "EU", HU = "EU", GR = "EU",
	UA = "EU", RU = "EU", BG = "EU", HR = "EU", RS = "EU",
	SK = "EU",
	-- Asia (AS)
	PH = "AS", ID = "AS", IN = "AS", JP = "AS", KR = "AS",
	CN = "AS", TW = "AS", HK = "AS", SG = "AS", MY = "AS",
	TH = "AS", VN = "AS", PK = "AS", BD = "AS", SA = "AS",
	AE = "AS", TR = "AS", IL = "AS", IQ = "AS", IR = "AS",
	KZ = "AS", NP = "AS", LK = "AS", MM = "AS", KH = "AS",
	-- Africa (AF)
	GH = "AF", NG = "AF", ZA = "AF", KE = "AF", EG = "AF",
	MA = "AF", DZ = "AF", TN = "AF", ET = "AF", TZ = "AF",
	UG = "AF", CM = "AF", CI = "AF", SN = "AF", ZW = "AF",
	ZM = "AF", AO = "AF", RW = "AF", SD = "AF", LY = "AF",
	-- Oceania (OC)
	AU = "OC", NZ = "OC", FJ = "OC", PG = "OC", WS = "OC",
	TO = "OC",
} :: { [string]: string }

local cachedList: { ContinentEntry }? = nil

function CountryData.NormalizeCode(rawCode: any): string?
	if typeof(rawCode) ~= "string" then
		return nil
	end
	local trimmed = string.upper(string.gsub(rawCode, "%s+", ""))
	if CountryData.Entries[trimmed] ~= nil then
		return trimmed
	end
	return nil
end

function CountryData.getContinentForIso(isoCode: string): string?
	if typeof(isoCode) ~= "string" then
		return nil
	end
	local trimmed = string.upper(string.gsub(isoCode, "%s+", ""))
	return CountryData.IsoToContinent[trimmed]
end

function CountryData.IsValid(rawCode: any): boolean
	return CountryData.NormalizeCode(rawCode) ~= nil
end

function CountryData.Get(rawCode: any): ContinentEntry?
	local normalized = CountryData.NormalizeCode(rawCode)
	if normalized == nil then
		return nil
	end
	return CountryData.Entries[normalized]
end

function CountryData.GetBadgeText(rawCode: any): string
	local entry = CountryData.Get(rawCode)
	if entry ~= nil then
		return "[" .. entry.Code .. "]"
	end
	return "[??]"
end

function CountryData.GetIconAssetId(rawCode: any): string
	local entry = CountryData.Get(rawCode)
	if entry ~= nil then
		return entry.IconAssetId
	end
	return ""
end

function CountryData.GetTeamColor(rawCode: any): Color3
	local entry = CountryData.Get(rawCode)
	if entry ~= nil then
		return entry.TeamColor
	end
	return Color3.fromRGB(148, 163, 184)
end

function CountryData.GetSortedList(): { ContinentEntry }
	if cachedList ~= nil then
		return cachedList
	end

	local list: { ContinentEntry } = {}
	for _, code in CountryData.Order do
		local entry = CountryData.Entries[code]
		if entry ~= nil then
			table.insert(list, entry)
		end
	end

	cachedList = list
	return list
end

return CountryData
