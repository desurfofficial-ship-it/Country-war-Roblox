import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import path from 'node:path';
import {
  checkLuauBlockBalance,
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
    return x
  end
  return 0
end
`;
  const res = checkLuauBlockBalance(sample);
  assert.equal(res.balanced, true, JSON.stringify(res));
});

test('fake asset ID detector flags numeric rbxassetid URLs', () => {
  assert.deepEqual(findFakeAssetIds('FlagAssetId = ""'), []);
  assert.deepEqual(findFakeAssetIds('Image = "rbxassetid://123456"'), ['rbxassetid://123456']);
});

test('crc32 matches standard IEEE test vector', () => {
  const bytes = new TextEncoder().encode('123456789');
  assert.equal(crc32(bytes), 0xcbf43926);
});
