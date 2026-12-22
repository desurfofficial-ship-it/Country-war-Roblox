--!strict

export type CountryEntry = {
	Code: string,
	Name: string,
	FlagAssetId: string,
}

local CountryData = {}

-- Replace FlagAssetId = "" with your uploaded Roblox Decal/Image asset ID (e.g. "rbxassetid://<ASSET_ID>").
-- Whenever FlagAssetId is "", UI elements cleanly fall back to text badges like "[GH]".
CountryData.Entries = {
	US = { Code = "US", Name = "United States", FlagAssetId = "" },
	GH = { Code = "GH", Name = "Ghana", FlagAssetId = "" },
	NG = { Code = "NG", Name = "Nigeria", FlagAssetId = "" },
	GB = { Code = "GB", Name = "United Kingdom", FlagAssetId = "" },
	BR = { Code = "BR", Name = "Brazil", FlagAssetId = "" },
	PH = { Code = "PH", Name = "Philippines", FlagAssetId = "" },
	ID = { Code = "ID", Name = "Indonesia", FlagAssetId = "" },
	DE = { Code = "DE", Name = "Germany", FlagAssetId = "" },
	FR = { Code = "FR", Name = "France", FlagAssetId = "" },
	IN = { Code = "IN", Name = "India", FlagAssetId = "" },
	MX = { Code = "MX", Name = "Mexico", FlagAssetId = "" },
	CA = { Code = "CA", Name = "Canada", FlagAssetId = "" },
	JP = { Code = "JP", Name = "Japan", FlagAssetId = "" },
	KR = { Code = "KR", Name = "South Korea", FlagAssetId = "" },
	ZA = { Code = "ZA", Name = "South Africa", FlagAssetId = "" },
	KE = { Code = "KE", Name = "Kenya", FlagAssetId = "" },
	EG = { Code = "EG", Name = "Egypt", FlagAssetId = "" },
	AU = { Code = "AU", Name = "Australia", FlagAssetId = "" },
	ES = { Code = "ES", Name = "Spain", FlagAssetId = "" },
	IT = { Code = "IT", Name = "Italy", FlagAssetId = "" },
	TR = { Code = "TR", Name = "Turkey", FlagAssetId = "" },
	PL = { Code = "PL", Name = "Poland", FlagAssetId = "" },
	AR = { Code = "AR", Name = "Argentina", FlagAssetId = "" },
	CO = { Code = "CO", Name = "Colombia", FlagAssetId = "" },
	CL = { Code = "CL", Name = "Chile", FlagAssetId = "" },
	PE = { Code = "PE", Name = "Peru", FlagAssetId = "" },
	MY = { Code = "MY", Name = "Malaysia", FlagAssetId = "" },
	SG = { Code = "SG", Name = "Singapore", FlagAssetId = "" },
	TH = { Code = "TH", Name = "Thailand", FlagAssetId = "" },
	VN = { Code = "VN", Name = "Vietnam", FlagAssetId = "" },
	PK = { Code = "PK", Name = "Pakistan", FlagAssetId = "" },
	BD = { Code = "BD", Name = "Bangladesh", FlagAssetId = "" },
	NL = { Code = "NL", Name = "Netherlands", FlagAssetId = "" },
	SE = { Code = "SE", Name = "Sweden", FlagAssetId = "" },
	NO = { Code = "NO", Name = "Norway", FlagAssetId = "" },
	DK = { Code = "DK", Name = "Denmark", FlagAssetId = "" },
	FI = { Code = "FI", Name = "Finland", FlagAssetId = "" },
	CH = { Code = "CH", Name = "Switzerland", FlagAssetId = "" },
	AT = { Code = "AT", Name = "Austria", FlagAssetId = "" },
	BE = { Code = "BE", Name = "Belgium", FlagAssetId = "" },
	PT = { Code = "PT", Name = "Portugal", FlagAssetId = "" },
	GR = { Code = "GR", Name = "Greece", FlagAssetId = "" },
	CZ = { Code = "CZ", Name = "Czechia", FlagAssetId = "" },
	RO = { Code = "RO", Name = "Romania", FlagAssetId = "" },
	HU = { Code = "HU", Name = "Hungary", FlagAssetId = "" },
	UA = { Code = "UA", Name = "Ukraine", FlagAssetId = "" },
	IE = { Code = "IE", Name = "Ireland", FlagAssetId = "" },
	NZ = { Code = "NZ", Name = "New Zealand", FlagAssetId = "" },
	SA = { Code = "SA", Name = "Saudi Arabia", FlagAssetId = "" },
	AE = { Code = "AE", Name = "United Arab Emirates", FlagAssetId = "" },
	MA = { Code = "MA", Name = "Morocco", FlagAssetId = "" },
	TZ = { Code = "TZ", Name = "Tanzania", FlagAssetId = "" },
	UG = { Code = "UG", Name = "Uganda", FlagAssetId = "" },
	SN = { Code = "SN", Name = "Senegal", FlagAssetId = "" },
} :: { [string]: CountryEntry }

CountryData.DEFAULT_FALLBACK_CODE = "US"

local cachedSortedList: { CountryEntry }? = nil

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

function CountryData.IsValid(rawCode: any): boolean
	return CountryData.NormalizeCode(rawCode) ~= nil
end

function CountryData.Get(rawCode: any): CountryEntry?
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

function CountryData.GetFlagAssetId(rawCode: any): string
	local entry = CountryData.Get(rawCode)
	if entry ~= nil then
		return entry.FlagAssetId
	end
	return ""
end

function CountryData.GetSortedList(): { CountryEntry }
	if cachedSortedList ~= nil then
		return cachedSortedList
	end

	local list: { CountryEntry } = {}
	for _, entry in CountryData.Entries do
		table.insert(list, entry)
	end

	table.sort(list, function(a: CountryEntry, b: CountryEntry): boolean
		return a.Name < b.Name
	end)

	cachedSortedList = list
	return list
end

return CountryData
