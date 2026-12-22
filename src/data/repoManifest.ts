import defaultProjectJson from '../../default.project.json?raw';
import readmeMd from '../../README.md?raw';
import countryDataLuau from '../shared/CountryData.luau?raw';
import weaponConfigLuau from '../shared/WeaponConfig.luau?raw';
import remoteSetupLuau from '../shared/RemoteSetup.luau?raw';
import mainServerLuau from '../server/Main.server.luau?raw';
import countryServiceLuau from '../server/CountryService.luau?raw';
import leaderboardServiceLuau from '../server/LeaderboardService.luau?raw';
import combatServiceLuau from '../server/CombatService.luau?raw';
import roundServiceLuau from '../server/RoundService.luau?raw';
import greyboxMapBuilderLuau from '../server/GreyboxMapBuilder.luau?raw';
import mainClientLuau from '../client/Main.client.luau?raw';
import combatClientLuau from '../client/CombatClient.luau?raw';
import mobileControlsLuau from '../client/MobileControls.luau?raw';
import hudClientLuau from '../client/HudClient.luau?raw';
import type { RepoFile } from '../utils/luauAudit';

export const REPO_FILES: RepoFile[] = [
  {
    path: 'README.md',
    category: 'docs',
    summary: 'PC setup checklist: Rojo serve, Studio API Services, 6 continent emblems, testing, and publish.',
    content: readmeMd,
  },
  {
    path: 'default.project.json',
    category: 'config',
    summary: 'Rojo 7+ DataModel mapping for shared, server, and client script folders.',
    content: defaultProjectJson,
  },
  {
    path: 'src/shared/CountryData.luau',
    category: 'shared',
    summary: '6 continent factions with TeamColor, IconAssetId placeholders, and 104-code ISO-to-Continent lookup.',
    content: countryDataLuau,
  },
  {
    path: 'src/shared/WeaponConfig.luau',
    category: 'shared',
    summary: 'Free AR, SMG, and Marksman stats, jitter tolerance, and origin distance thresholds.',
    content: weaponConfigLuau,
  },
  {
    path: 'src/shared/RemoteSetup.luau',
    category: 'shared',
    summary: 'Creates and resolves all remotes, including UnreliableRemoteEvent for bullet tracers.',
    content: remoteSetupLuau,
  },
  {
    path: 'src/server/Main.server.luau',
    category: 'server',
    summary: 'Server bootstrap wiring remotes, map builder, continent, leaderboard, combat, and rounds.',
    content: mainServerLuau,
  },
  {
    path: 'src/server/CountryService.luau',
    category: 'server',
    summary: 'PlayerProfiles_v1 loader, ISO-to-Continent auto-detect, legacy profile re-prompt, and permanent lock.',
    content: countryServiceLuau,
  },
  {
    path: 'src/server/LeaderboardService.luau',
    category: 'server',
    summary: 'ContinentWar_Weekly OrderedDataStore (top 6) with 60s flushes, BindToClose safety, and 90s reads.',
    content: leaderboardServiceLuau,
  },
  {
    path: 'src/server/CombatService.luau',
    category: 'server',
    summary: 'Server-validated hitscan raycasts, friendly fire off, ForceField break, dummy handling, and anti-farm.',
    content: combatServiceLuau,
  },
  {
    path: 'src/server/RoundService.luau',
    category: 'server',
    summary: '300s round, 15s intermission, 2.5s respawn, LOS-safe spawn picker, and +5 victory bonus rule.',
    content: roundServiceLuau,
  },
  {
    path: 'src/server/GreyboxMapBuilder.luau',
    category: 'server',
    summary: 'Procedural symmetrical arena, central landmark, 10 spawns, 3 dummies, and 6-continent SurfaceGui board.',
    content: greyboxMapBuilderLuau,
  },
  {
    path: 'src/client/Main.client.luau',
    category: 'client',
    summary: 'Client bootstrap initializing HUD, combat controller, and touch controls.',
    content: mainClientLuau,
  },
  {
    path: 'src/client/CombatClient.luau',
    category: 'client',
    summary: 'Immediate recoil kick, muzzle flash, cosmetic beam tracers, auto-reload, and PC input bindings.',
    content: combatClientLuau,
  },
  {
    path: 'src/client/MobileControls.luau',
    category: 'client',
    summary: 'Touch detection, default Auto-Fire ON with toggle, 0.65x soft aim assist, and thumb buttons.',
    content: mobileControlsLuau,
  },
  {
    path: 'src/client/HudClient.luau',
    category: 'client',
    summary: '6-continent card picker modal, crosshair, killfeed, Continent standings drawer, and occluded outlines.',
    content: hudClientLuau,
  },
];

export const CONTINENT_TABLE = [
  { code: 'NA', name: 'North America', color: '#3b82f6', rgb: '59, 130, 246', isoCount: 15 },
  { code: 'SA', name: 'South America', color: '#22c55e', rgb: '34, 197, 94', isoCount: 12 },
  { code: 'EU', name: 'Europe', color: '#818cf8', rgb: '129, 140, 248', isoCount: 26 },
  { code: 'AS', name: 'Asia', color: '#eab308', rgb: '234, 179, 8', isoCount: 25 },
  { code: 'AF', name: 'Africa', color: '#f97316', rgb: '249, 115, 22', isoCount: 20 },
  { code: 'OC', name: 'Oceania', color: '#14b8a6', rgb: '20, 184, 166', isoCount: 6 },
] as const;

export const WEAPON_TABLE = [
  { id: 'AR', role: 'Default', body: 24, head: 36, rate: '0.11s', mag: 30, reload: '1.6s', range: '250 st' },
  { id: 'SMG', role: 'Close-range', body: 18, head: 27, rate: '0.07s', mag: 35, reload: '1.3s', range: '140 st' },
  { id: 'Marksman', role: 'Precision', body: 60, head: 95, rate: '0.75s', mag: 6, reload: '2.0s', range: '350 st' },
] as const;
