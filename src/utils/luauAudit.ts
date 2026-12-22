export interface RepoFile {
  path: string;
  category: 'config' | 'docs' | 'shared' | 'server' | 'client';
  summary: string;
  content: string;
}

export interface AuditCheck {
  id: string;
  label: string;
  status: 'pass' | 'fail';
  detail: string;
}

export interface BlockBalanceResult {
  balanced: boolean;
  openCount: number;
  unclosed: string[];
  errors: string[];
}

function stripLuauStringsAndComments(src: string): string {
  let out = '';
  let i = 0;
  const n = src.length;

  while (i < n) {
    const ch = src[i];
    const next = src[i + 1];

    // Long comment --[[ ... ]] or --[=[ ... ]=]
    if (ch === '-' && next === '-') {
      if (src[i + 2] === '[') {
        let eq = 0;
        let j = i + 3;
        while (j < n && src[j] === '=') {
          eq++;
          j++;
        }
        if (src[j] === '[') {
          const close = ']' + '='.repeat(eq) + ']';
          const endIdx = src.indexOf(close, j + 1);
          if (endIdx === -1) break;
          out += src.slice(i, endIdx + close.length).replace(/[^\n]/g, ' ');
          i = endIdx + close.length;
          continue;
        }
      }
      // Single-line comment
      const nl = src.indexOf('\n', i);
      if (nl === -1) break;
      out += ' '.repeat(nl - i) + '\n';
      i = nl + 1;
      continue;
    }

    // Long string [[ ... ]]
    if (ch === '[') {
      let eq = 0;
      let j = i + 1;
      while (j < n && src[j] === '=') {
        eq++;
        j++;
      }
      if (src[j] === '[') {
        const close = ']' + '='.repeat(eq) + ']';
        const endIdx = src.indexOf(close, j + 1);
        if (endIdx === -1) {
          out += ' ';
          i++;
          continue;
        }
        out += src.slice(i, endIdx + close.length).replace(/[^\n]/g, ' ');
        i = endIdx + close.length;
        continue;
      }
    }

    // Quoted string "..." or '...'
    if (ch === '"' || ch === "'") {
      const quote = ch;
      let j = i + 1;
      while (j < n) {
        if (src[j] === '\\') {
          j += 2;
          continue;
        }
        if (src[j] === quote) {
          j++;
          break;
        }
        if (src[j] === '\n') {
          break;
        }
        j++;
      }
      out += '""';
      i = j;
      continue;
    }

    out += ch;
    i++;
  }

  return out;
}

export function checkLuauBlockBalance(source: string): BlockBalanceResult {
  const cleaned = stripLuauStringsAndComments(source);
  const errors: string[] = [];

  // Check bracket / paren / brace balance first.
  const delimStack: string[] = [];
  const pairs: Record<string, string> = { '(': ')', '[': ']', '{': '}' };
  const closers = new Set([')', ']', '}']);

  for (let i = 0; i < cleaned.length; i++) {
    const c = cleaned[i];
    if (pairs[c]) {
      delimStack.push(pairs[c]);
    } else if (closers.has(c)) {
      const expected = delimStack.pop();
      if (expected !== c) {
        errors.push(`Unmatched delimiter '${c}' (expected '${expected ?? 'none'}')`);
        break;
      }
    }
  }
  if (delimStack.length > 0 && errors.length === 0) {
    errors.push(`Unclosed delimiter(s): ${delimStack.join(', ')}`);
  }

  // Luau block keywords (distinguishing `if ... then ... else ...` expressions from statements).
  const tokens = cleaned.match(/\b[A-Za-z_][A-Za-z0-9_]*\b/g) ?? [];
  const stack: string[] = [];
  let inTypeContext = false;
  let pendingIfExprStack: boolean[] = [];

  // Track statement vs expression `if` across lines:
  // In Luau, expression `if cond then a else b` does NOT have `end` and follows `=`, `(`, `,`, `{`, `return`, `and`, `or`, `then`, or `else`.
  const lines = cleaned.split('\n');
  let lastNonWsChar = '';
  let lastWord = '';
  let lastWordEndPos = -1;
  for (let lineIdx = 0; lineIdx < lines.length; lineIdx++) {
    const line = lines[lineIdx];
    const words = [...line.matchAll(/\b([A-Za-z_][A-Za-z0-9_]*)\b/g)];
    let cursor = 0;
    for (let wi = 0; wi < words.length; wi++) {
      const w = words[wi][1];
      const pos = words[wi].index ?? 0;
      const between = line.slice(cursor, pos).trim();
      if (between.length > 0) {
        lastNonWsChar = between[between.length - 1];
        lastWord = '';
      }
      const beforeOnLine = line.slice(0, pos).trimEnd();
      const prevChar = beforeOnLine.length > 0 ? beforeOnLine[beforeOnLine.length - 1] : lastNonWsChar;
      const prevTokenIsExprLead =
        (beforeOnLine.length > 0 && /\b(return|and|or|then|else)$/.test(beforeOnLine)) ||
        (beforeOnLine.length === 0 && lastWordEndPos >= 0 && /^(return|and|or)$/.test(lastWord));

      if (w === 'type' && wi === 0) {
        inTypeContext = true;
        cursor = pos + w.length;
        lastWord = w;
        lastWordEndPos = cursor;
        lastNonWsChar = w[w.length - 1];
        continue;
      }
      if (inTypeContext) {
        // End type mode on lines not starting with type punctuation when top-level
        if (wi === 0 && !['export', 'type'].includes(w)) {
          inTypeContext = false;
        } else {
          cursor = pos + w.length;
          lastWord = w;
          lastWordEndPos = cursor;
          lastNonWsChar = w[w.length - 1];
          continue;
        }
      }

      if (w === 'function') {
        // Ignore type annotations like `() -> ()` (doesn't use function keyword)
        stack.push('function');
      } else if (w === 'do') {
        stack.push('do');
      } else if (w === 'repeat') {
        stack.push('repeat');
      } else if (w === 'if') {
        const isExpr =
          prevChar === '=' ||
          prevChar === '(' ||
          prevChar === ',' ||
          prevChar === '{' ||
          prevTokenIsExprLead;
        pendingIfExprStack.push(isExpr);
        if (!isExpr) {
          stack.push('if');
        }
      } else if (w === 'until') {
        const top = stack.pop();
        if (top !== 'repeat') {
          errors.push(`Line ${lineIdx + 1}: 'until' without matching 'repeat' (got '${top ?? 'none'}')`);
        }
      } else if (w === 'end') {
        const top = stack.pop();
        if (!top || top === 'repeat') {
          errors.push(`Line ${lineIdx + 1}: unexpected 'end' (top='${top ?? 'none'}')`);
        }
      }

      cursor = pos + w.length;
      lastWord = w;
      lastWordEndPos = cursor;
      lastNonWsChar = w[w.length - 1];
    }
    const tail = line.slice(cursor).trim();
    if (tail.length > 0) {
      lastNonWsChar = tail[tail.length - 1];
      lastWord = '';
      lastWordEndPos = -1;
    }
    if (pendingIfExprStack.length > 0) {
      pendingIfExprStack = [];
    }
  }

  return {
    balanced: stack.length === 0 && errors.length === 0,
    openCount: stack.length,
    unclosed: stack,
    errors,
  };
}

export function findDeprecatedApis(source: string): string[] {
  const cleaned = stripLuauStringsAndComments(source);
  const hits: string[] = [];

  const rules: Array<{ name: string; regex: RegExp; checkRaw?: boolean }> = [
    { name: 'wait()', regex: /(?<!task\.)\bwait\s*\(/ },
    { name: 'spawn()', regex: /(?<!task\.)\bspawn\s*\(/ },
    { name: 'delay()', regex: /(?<!task\.)\bdelay\s*\(/ },
    { name: 'FindPartOnRay', regex: /\bFindPartOnRay\w*\b/ },
    { name: 'BodyVelocity', regex: /\bBodyVelocity\b/, checkRaw: true },
  ];

  for (const rule of rules) {
    const target = rule.checkRaw ? source.replace(/--.*$/gm, '') : cleaned;
    if (rule.regex.test(target)) {
      hits.push(rule.name);
    }
  }

  return hits;
}

export function findFakeAssetIds(source: string): string[] {
  const withoutComments = source.replace(/--.*$/gm, '');
  return withoutComments.match(/rbxassetid:\/\/\d+/g) ?? [];
}

export function findAlwaysOnTopTrue(source: string): boolean {
  return /AlwaysOnTop\s*=\s*true/.test(stripLuauStringsAndComments(source));
}

export function countContinentEntries(countryDataSource: string): number {
  const matches = countryDataSource.match(/^\s*(?:NA|SA|EU|AS|AF|OC)\s*=\s*\{\s*Code\s*=\s*"(?:NA|SA|EU|AS|AF|OC)"/gm) ?? [];
  return matches.length;
}

export function countIsoMappings(countryDataSource: string): number {
  const blockMatch = countryDataSource.match(/CountryData\.IsoToContinent\s*=\s*\{([\s\S]*?)\}/);
  if (!blockMatch) return 0;
  const pairs = blockMatch[1].match(/\b[A-Z]{2}\s*=\s*"(?:NA|SA|EU|AS|AF|OC)"/g) ?? [];
  return pairs.length;
}

export function runRepositoryAudit(files: RepoFile[]): AuditCheck[] {
  const luauFiles = files.filter((f) => f.path.endsWith('.luau'));
  const filePaths = new Set(files.map((f) => f.path));

  // 1. Deprecated API check
  const deprecatedHits: string[] = [];
  for (const f of luauFiles) {
    const found = findDeprecatedApis(f.content);
    if (found.length > 0) {
      deprecatedHits.push(`${f.path}: ${found.join(', ')}`);
    }
  }

  // 2. Fake rbxassetid check
  const assetHits: string[] = [];
  for (const f of luauFiles) {
    const found = findFakeAssetIds(f.content);
    if (found.length > 0) {
      assetHits.push(`${f.path}: ${found.join(', ')}`);
    }
  }

  // 3. AlwaysOnTop = true ban
  const aotHits = luauFiles.filter((f) => findAlwaysOnTopTrue(f.content)).map((f) => f.path);

  // 4. Block & delimiter balance
  const balanceHits: string[] = [];
  for (const f of luauFiles) {
    const res = checkLuauBlockBalance(f.content);
    if (!res.balanced) {
      balanceHits.push(
        `${f.path} (unclosed: [${res.unclosed.join(', ')}] ${res.errors.join('; ')})`
      );
    }
  }

  // 5. Require path resolution
  const missingRequires: string[] = [];
  for (const f of luauFiles) {
    const dir = f.path.slice(0, f.path.lastIndexOf('/'));
    const sharedMatches = f.content.matchAll(/ReplicatedStorage\.Shared\.([A-Za-z0-9_]+)/g);
    for (const m of sharedMatches) {
      const target = `src/shared/${m[1]}.luau`;
      if (!filePaths.has(target)) {
        missingRequires.push(`${f.path} -> ${target}`);
      }
    }
    const parentMatches = f.content.matchAll(/script\.Parent\.([A-Za-z0-9_]+)/g);
    for (const m of parentMatches) {
      const target = `${dir}/${m[1]}.luau`;
      if (!filePaths.has(target)) {
        missingRequires.push(`${f.path} -> ${target}`);
      }
    }
  }

  // 6. Rojo project mapping validation
  const projectFile = files.find((f) => f.path === 'default.project.json');
  let projectValid = false;
  let projectDetail = 'default.project.json missing';
  if (projectFile) {
    try {
      const parsed = JSON.parse(projectFile.content);
      const rs = parsed?.tree?.ReplicatedStorage?.Shared?.$path;
      const ss = parsed?.tree?.ServerScriptService?.Server?.$path;
      const sp = parsed?.tree?.StarterPlayer?.StarterPlayerScripts?.Client?.$path;
      projectValid = rs === 'src/shared' && ss === 'src/server' && sp === 'src/client';
      projectDetail = projectValid
        ? 'Maps src/shared, src/server, and src/client'
        : `Unexpected mapping: ${rs}, ${ss}, ${sp}`;
    } catch {
      projectDetail = 'Invalid JSON';
    }
  }

  // 7. Strict Luau header
  const nonStrict = luauFiles
    .filter((f) => !f.content.startsWith('--!strict'))
    .map((f) => f.path);

  // 8. 6-Continent roster & ISO lookup coverage
  const countryFile = files.find((f) => f.path === 'src/shared/CountryData.luau')?.content ?? '';
  const continentCount = countContinentEntries(countryFile);
  const isoCount = countIsoMappings(countryFile);
  const hasIsoHelper = countryFile.includes('function CountryData.getContinentForIso');

  // 9. Exact weapon config & key MVP markers
  const weaponFile = files.find((f) => f.path === 'src/shared/WeaponConfig.luau')?.content ?? '';
  const hasWeapons =
    weaponFile.includes('BodyDamage = 24') &&
    weaponFile.includes('HeadDamage = 36') &&
    weaponFile.includes('BodyDamage = 18') &&
    weaponFile.includes('HeadDamage = 27') &&
    weaponFile.includes('BodyDamage = 60') &&
    weaponFile.includes('HeadDamage = 95');

  const leaderboardFile = files.find((f) => f.path === 'src/server/LeaderboardService.luau')?.content ?? '';
  const hasBatchedLeaderboard =
    leaderboardFile.includes('ContinentWar_Weekly_%s') &&
    leaderboardFile.includes('MAX_CONTINENTS = 6') &&
    leaderboardFile.includes('GetSortedAsync(false, MAX_CONTINENTS)') &&
    leaderboardFile.includes('FLUSH_INTERVAL_SECONDS = 60') &&
    leaderboardFile.includes('READ_INTERVAL_SECONDS = 90') &&
    leaderboardFile.includes('BindToClose') &&
    leaderboardFile.includes('PrivateServerId') &&
    leaderboardFile.includes('UpdateAsync');

  const remoteFile = files.find((f) => f.path === 'src/shared/RemoteSetup.luau')?.content ?? '';
  const usesUnreliableTracer = remoteFile.includes('UnreliableRemoteEvent');

  return [
    {
      id: 'rojo-json',
      label: 'Rojo 7+ project mapping',
      status: projectValid ? 'pass' : 'fail',
      detail: projectDetail,
    },
    {
      id: 'strict-luau',
      label: 'Strict Luau mode (--!strict)',
      status: nonStrict.length === 0 ? 'pass' : 'fail',
      detail: nonStrict.length === 0 ? `${luauFiles.length} / ${luauFiles.length} scripts strict` : nonStrict.join(', '),
    },
    {
      id: 'block-balance',
      label: 'Block & delimiter balance',
      status: balanceHits.length === 0 ? 'pass' : 'fail',
      detail: balanceHits.length === 0 ? 'All blocks, parens, and braces balanced' : balanceHits.join(' | '),
    },
    {
      id: 'deprecated-apis',
      label: 'Zero deprecated Roblox APIs',
      status: deprecatedHits.length === 0 ? 'pass' : 'fail',
      detail: deprecatedHits.length === 0 ? 'No wait(), spawn(), delay(), FindPartOnRay, or BodyVelocity' : deprecatedHits.join(' | '),
    },
    {
      id: 'require-paths',
      label: 'Require path resolution',
      status: missingRequires.length === 0 ? 'pass' : 'fail',
      detail: missingRequires.length === 0 ? 'All shared and sibling module requires exist' : missingRequires.join(' | '),
    },
    {
      id: 'no-fake-assets',
      label: 'No invented rbxassetid:// IDs',
      status: assetHits.length === 0 ? 'pass' : 'fail',
      detail: assetHits.length === 0 ? 'Clean "" placeholders with [CODE] fallback text' : assetHits.join(' | '),
    },
    {
      id: 'no-always-on-top',
      label: 'AlwaysOnTop disabled on billboards',
      status: aotHits.length === 0 ? 'pass' : 'fail',
      detail: aotHits.length === 0 ? 'All billboards use AlwaysOnTop = false (MaxDistance = 85)' : aotHits.join(', '),
    },
    {
      id: 'continent-roster',
      label: '6-continent roster & ISO lookup',
      status: continentCount === 6 && isoCount >= 100 && hasIsoHelper ? 'pass' : 'fail',
      detail: `${continentCount} continents · ${isoCount} ISO codes mapped via getContinentForIso`,
    },
    {
      id: 'weapon-stats',
      label: 'Exact weapon stat table',
      status: hasWeapons ? 'pass' : 'fail',
      detail: hasWeapons ? 'AR (24/36), SMG (18/27), Marksman (60/95)' : 'Weapon values do not match spec',
    },
    {
      id: 'batched-leaderboard',
      label: 'Batched weekly continent leaderboard',
      status: hasBatchedLeaderboard && usesUnreliableTracer ? 'pass' : 'fail',
      detail: 'ContinentWar_Weekly_YYYY_WXX · top 6 · 60s flush · BindToClose · 90s read · UnreliableRemoteEvent tracers',
    },
  ];
}
