import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  checkLuauBlockBalance,
  countContinentEntries,
  countIsoMappings,
  findDeprecatedApis,
  findFakeAssetIds,
  runRepositoryAudit,
  type RepoFile,
} from './luauAudit';
import { crc32 } from './zipBuilder';

const EXPECTED_FILES: Array<{ path: string; category: RepoFile['category'] }> = [
  { path: 'default.project.json', category: 'config' },
  { path: 'README.md', category: 'docs' },
  { path: 'src/shared/CountryData.luau', category: 'shared' },
  { path: 'src/shared/WeaponConfig.luau', category: 'shared' },
  { path: 'src/shared/RemoteSetup.luau', category: 'shared' },
  { path: 'src/server/Main.server.luau', category: 'server' },
  { path: 'src/server/CountryService.luau', category: 'server' },
  { path: 'src/server/LeaderboardService.luau', category: 'server' },
  { path: 'src/server/CombatService.luau', category: 'server' },
  { path: 'src/server/RoundService.luau', category: 'server' },
  { path: 'src/server/GreyboxMapBuilder.luau', category: 'server' },
  { path: 'src/client/Main.client.luau', category: 'client' },
  { path: 'src/client/CombatClient.luau', category: 'client' },
  { path: 'src/client/MobileControls.luau', category: 'client' },
  { path: 'src/client/HudClient.luau', category: 'client' },
];

function loadRepoFiles(): RepoFile[] {
  return EXPECTED_FILES.map((item) => ({
    path: item.path,
    category: item.category,
    summary: item.path,
    content: fs.readFileSync(path.resolve(process.cwd(), item.path), 'utf8'),
  }));
}

test('all 15 required Rojo repository files pass every static audit check', () => {
  const files = loadRepoFiles();
  const checks = runRepositoryAudit(files);
  const failures = checks.filter((c) => c.status === 'fail');
  assert.deepEqual(
    failures,
    [],
    `Audit failures:\n${failures.map((f) => `- ${f.label}: ${f.detail}`).join('\n')}`
  );
});

test('CountryData defines all 6 continents and required ISO 3166-1 alpha-2 mappings', () => {
  const src = fs.readFileSync(path.resolve(process.cwd(), 'src/shared/CountryData.luau'), 'utf8');
  assert.equal(countContinentEntries(src), 6);
  assert.equal(countIsoMappings(src), 104);

  const expectedSamples: Record<string, string> = {
    US: 'NA', CA: 'NA', MX: 'NA', BS: 'NA',
    BR: 'SA', AR: 'SA', CO: 'SA', SR: 'SA',
    GB: 'EU', FR: 'EU', DE: 'EU', SK: 'EU',
    PH: 'AS', JP: 'AS', IN: 'AS', KH: 'AS',
    GH: 'AF', NG: 'AF', ZA: 'AF', LY: 'AF',
    AU: 'OC', NZ: 'OC', FJ: 'OC', TO: 'OC',
  };
  for (const [iso, continent] of Object.entries(expectedSamples)) {
    assert.match(src, new RegExp(`\\b${iso}\\s*=\\s*"${continent}"`));
  }
});

test('deprecated API scanner catches wait(), spawn(), delay(), FindPartOnRay, BodyVelocity but ignores task.* variants', () => {
  assert.deepEqual(findDeprecatedApis('task.wait(1)\ntask.spawn(fn)\ntask.delay(1, fn)\nWorkspace:Raycast(a, b, p)'), []);
  assert.deepEqual(findDeprecatedApis('wait(1)\nspawn(fn)\ndelay(2, fn)\nFindPartOnRay(r)\nInstance.new("BodyVelocity")'), [
    'wait()',
    'spawn()',
    'delay()',
    'FindPartOnRay',
    'BodyVelocity',
  ]);
});

test('block balance handles Luau if-then-else expressions cleanly', () => {
  const sample = `
local function pick(flag: boolean): number
  local x = if flag then 10 else 20
  if x > 5 then
    if flag then
      addStroke(
        row,
        if flag then 1 else 2,
        1
      )
    end
    return x
  end
  return 0
end
`;
  const res = checkLuauBlockBalance(sample);
  assert.equal(res.balanced, true, JSON.stringify(res));
});

test('fake asset ID detector flags numeric rbxassetid URLs', () => {
  assert.deepEqual(findFakeAssetIds('IconAssetId = ""'), []);
  assert.deepEqual(findFakeAssetIds('Image = "rbxassetid://123456"'), ['rbxassetid://123456']);
});

test('crc32 matches standard IEEE test vector', () => {
  const bytes = new TextEncoder().encode('123456789');
  assert.equal(crc32(bytes), 0xcbf43926);
});
