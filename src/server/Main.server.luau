--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteSetup = require(ReplicatedStorage.Shared.RemoteSetup)
local GreyboxMapBuilder = require(script.Parent.GreyboxMapBuilder)
local CountryService = require(script.Parent.CountryService)
local LeaderboardService = require(script.Parent.LeaderboardService)
local RoundService = require(script.Parent.RoundService)
local CombatService = require(script.Parent.CombatService)

local remotes = RemoteSetup.InitServer()
local mapRefs = GreyboxMapBuilder.Build()

CountryService.Init(remotes)
LeaderboardService.Init(remotes, mapRefs.LeaderboardRows, mapRefs.LeaderboardSubtitle)
CombatService.Init(remotes, CountryService, LeaderboardService, RoundService)
RoundService.SetOnPlayerRespawned(CombatService.OnPlayerRespawned)
RoundService.Init(remotes, mapRefs, CountryService, LeaderboardService)
