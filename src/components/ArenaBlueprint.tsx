import { useState } from 'react';

interface RectPart {
  id: string;
  label: string;
  x: number;
  z: number;
  w: number;
  d: number;
  fill: string;
  stroke: string;
  height: number;
}

// Exact coordinates matching src/server/GreyboxMapBuilder.luau (220 x 220 studs).
const COVER_PARTS: RectPart[] = [
  { id: 'pedestal', label: 'Central Pedestal (34x34)', x: 0, z: 0, w: 34, d: 34, fill: '#e2e8f0', stroke: '#94a3b8', height: 2 },
  { id: 'pillar', label: 'Monument Pillar (10x10)', x: 0, z: 0, w: 10, d: 10, fill: '#475569', stroke: '#1e293b', height: 22 },
  { id: 'p1', label: 'Center Parapet NW', x: -12, z: -12, w: 8, d: 2.5, fill: '#64748b', stroke: '#334155', height: 3 },
  { id: 'p2', label: 'Center Parapet NE', x: 12, z: -12, w: 8, d: 2.5, fill: '#64748b', stroke: '#334155', height: 3 },
  { id: 'p3', label: 'Center Parapet SW', x: -12, z: 12, w: 8, d: 2.5, fill: '#64748b', stroke: '#334155', height: 3 },
  { id: 'p4', label: 'Center Parapet SE', x: 12, z: 12, w: 8, d: 2.5, fill: '#64748b', stroke: '#334155', height: 3 },
  { id: 'mn', label: 'Mid Cover North', x: 0, z: -38, w: 26, d: 3, fill: '#94a3b8', stroke: '#475569', height: 7 },
  { id: 'ms', label: 'Mid Cover South', x: 0, z: 38, w: 26, d: 3, fill: '#94a3b8', stroke: '#475569', height: 7 },
  { id: 'mw', label: 'Mid Cover West', x: -38, z: 0, w: 3, d: 26, fill: '#94a3b8', stroke: '#475569', height: 7 },
  { id: 'me', label: 'Mid Cover East', x: 38, z: 0, w: 3, d: 26, fill: '#94a3b8', stroke: '#475569', height: 7 },
  // Quadrant flank bunkers + crates
  { id: 'f1a', label: 'NW Flank Wall A', x: -64, z: -34, w: 20, d: 3, fill: '#64748b', stroke: '#334155', height: 8 },
  { id: 'f1b', label: 'NW Flank Wall B', x: -34, z: -64, w: 3, d: 20, fill: '#64748b', stroke: '#334155', height: 8 },
  { id: 'c1', label: 'NW Crate Block', x: -54, z: -54, w: 8, d: 8, fill: '#cbd5e1', stroke: '#64748b', height: 5 },
  { id: 'f2a', label: 'NE Flank Wall A', x: 64, z: -34, w: 20, d: 3, fill: '#64748b', stroke: '#334155', height: 8 },
  { id: 'f2b', label: 'NE Flank Wall B', x: 34, z: -64, w: 3, d: 20, fill: '#64748b', stroke: '#334155', height: 8 },
  { id: 'c2', label: 'NE Crate Block', x: 54, z: -54, w: 8, d: 8, fill: '#cbd5e1', stroke: '#64748b', height: 5 },
  { id: 'f3a', label: 'SW Flank Wall A', x: -64, z: 34, w: 20, d: 3, fill: '#64748b', stroke: '#334155', height: 8 },
  { id: 'f3b', label: 'SW Flank Wall B', x: -34, z: 64, w: 3, d: 20, fill: '#64748b', stroke: '#334155', height: 8 },
  { id: 'c3', label: 'SW Crate Block', x: -54, z: 54, w: 8, d: 8, fill: '#cbd5e1', stroke: '#64748b', height: 5 },
  { id: 'f4a', label: 'SE Flank Wall A', x: 64, z: 34, w: 20, d: 3, fill: '#64748b', stroke: '#334155', height: 8 },
  { id: 'f4b', label: 'SE Flank Wall B', x: 34, z: 64, w: 3, d: 20, fill: '#64748b', stroke: '#334155', height: 8 },
  { id: 'c4', label: 'SE Crate Block', x: 54, z: 54, w: 8, d: 8, fill: '#cbd5e1', stroke: '#64748b', height: 5 },
];

const SPAWN_PADS = [
  { id: 1, x: -86, z: -86 },
  { id: 2, x: 0, z: -90 },
  { id: 3, x: 86, z: -86 },
  { id: 4, x: -90, z: -24 },
  { id: 5, x: 90, z: -24 },
  { id: 6, x: -90, z: 24 },
  { id: 7, x: 90, z: 24 },
  { id: 8, x: -86, z: 82 },
  { id: 9, x: 86, z: 82 },
  { id: 10, x: 0, z: 62 },
];

const DUMMIES = [
  { id: 1, x: -36, z: -48 },
  { id: 2, x: 0, z: -68 },
  { id: 3, x: 36, z: -48 },
];

export function ArenaBlueprint() {
  const [selected, setSelected] = useState<string>('Central monument & 220 x 220 symmetrical greybox arena');

  return (
    <div className="grid grid-cols-1 lg:grid-cols-12 gap-8 items-start">
      <div className="lg:col-span-8 bg-white border border-slate-200 rounded-lg p-5">
        <div className="flex flex-wrap items-baseline justify-between gap-2 pb-4 border-b border-slate-100">
          <h2 className="text-base font-semibold text-slate-900">Top-Down Arena Schematic</h2>
          <p className="text-xs text-slate-500 font-mono tabular-nums">
            220 × 220 studs · 10 spawns · 3 dummies
          </p>
        </div>

        <div className="mt-4 flex justify-center">
          <svg
            viewBox="-124 -124 248 248"
            className="w-full max-w-[600px] h-auto select-none"
            role="img"
            aria-label="Symmetrical greybox arena schematic showing cover walls, 10 spawn pads, 3 target dummies, central landmark, and leaderboard wall"
          >
            {/* Floor */}
            <rect x={-110} y={-110} width={220} height={220} fill="#f1f5f9" stroke="#334155" strokeWidth={3.5} />

            {/* Subtle coordinate grid */}
            {[-60, -30, 0, 30, 60].map((v) => (
              <g key={v}>
                <line x1={v} y1={-110} x2={v} y2={110} stroke="#e2e8f0" strokeWidth={v === 0 ? 1.5 : 0.6} />
                <line x1={-110} y1={v} x2={110} y2={v} stroke="#e2e8f0" strokeWidth={v === 0 ? 1.5 : 0.6} />
              </g>
            ))}

            {/* Cover geometry */}
            {COVER_PARTS.map((p) => (
              <rect
                key={p.id}
                x={p.x - p.w / 2}
                y={p.z - p.d / 2}
                width={p.w}
                height={p.d}
                fill={p.fill}
                stroke={p.stroke}
                strokeWidth={0.8}
                className="cursor-pointer transition-opacity hover:opacity-80"
                onClick={() =>
                  setSelected(`${p.label} — center (${p.x}, ${p.z}) · height ${p.height} studs`)
                }
              />
            ))}

            {/* In-world SurfaceGui Leaderboard wall */}
            <rect
              x={-14}
              y={86.4}
              width={28}
              height={3.2}
              fill="#0f172a"
              stroke="#1e293b"
              strokeWidth={0.8}
              className="cursor-pointer"
              onClick={() =>
                setSelected('In-World SurfaceGui Leaderboard Wall — center (0, 88), facing North (-Z)')
              }
            />
            <text
              x={0}
              y={96}
              textAnchor="middle"
              fontSize={5.2}
              fill="#0f172a"
              fontFamily="JetBrains Mono, monospace"
            >
              CONTINENTS BOARD
            </text>

            {/* 10 Spawn pads */}
            {SPAWN_PADS.map((s) => (
              <g
                key={s.id}
                className="cursor-pointer"
                onClick={() =>
                  setSelected(`Spawn Pad ${s.id} — (${s.x}, 0.25, ${s.z}) · LOS-safe picker target`)
                }
              >
                <rect
                  x={s.x - 3.5}
                  y={s.z - 3.5}
                  width={7}
                  height={7}
                  fill="#1d4ed8"
                  stroke="#ffffff"
                  strokeWidth={0.8}
                />
                <text
                  x={s.x}
                  y={s.z + 1.9}
                  textAnchor="middle"
                  fontSize={4.2}
                  fill="#ffffff"
                  fontFamily="JetBrains Mono, monospace"
                >
                  {s.id}
                </text>
              </g>
            ))}

            {/* 3 Target dummies */}
            {DUMMIES.map((d) => (
              <g
                key={d.id}
                className="cursor-pointer"
                onClick={() =>
                  setSelected(`Target Dummy ${d.id} — (${d.x}, 0, ${d.z}) · IsDummy = true · resets in 3.0s`)
                }
              >
                <circle cx={d.x} cy={d.z} r={5} fill="#d97706" stroke="#ffffff" strokeWidth={0.9} />
                <text
                  x={d.x}
                  y={d.z + 1.6}
                  textAnchor="middle"
                  fontSize={4.2}
                  fill="#ffffff"
                  fontFamily="JetBrains Mono, monospace"
                >
                  D{d.id}
                </text>
              </g>
            ))}

            {/* Compass markers */}
            <text x={0} y={-115} textAnchor="middle" fontSize={5.5} fill="#64748b" fontFamily="JetBrains Mono, monospace">
              NORTH (-Z)
            </text>
            <text x={0} y={120} textAnchor="middle" fontSize={5.5} fill="#64748b" fontFamily="JetBrains Mono, monospace">
              SOUTH (+Z)
            </text>
          </svg>
        </div>

        <p className="mt-4 pt-3 border-t border-slate-100 text-xs text-slate-600 font-mono">
          {selected}
        </p>
      </div>

      <div className="lg:col-span-4 space-y-6">
        <section className="bg-white border border-slate-200 rounded-lg p-5">
          <h3 className="text-sm font-semibold text-slate-900">Map Legend</h3>
          <ul className="mt-3 space-y-2.5 text-sm text-slate-600">
            <li className="flex items-center gap-3">
              <span className="w-3.5 h-3.5 bg-slate-600 shrink-0" aria-hidden="true" />
              <span>Anchored greybox cover &amp; monument</span>
            </li>
            <li className="flex items-center gap-3">
              <span className="w-3.5 h-3.5 bg-blue-700 shrink-0" aria-hidden="true" />
              <span>10 spread-out spawn pads (LOS-safe)</span>
            </li>
            <li className="flex items-center gap-3">
              <span className="w-3.5 h-3.5 rounded-full bg-amber-600 shrink-0" aria-hidden="true" />
              <span>3 target dummies (IsDummy = true)</span>
            </li>
            <li className="flex items-center gap-3">
              <span className="w-3.5 h-2 bg-slate-900 shrink-0" aria-hidden="true" />
              <span>In-world SurfaceGui 6-Continent board</span>
            </li>
          </ul>
        </section>

        <section className="bg-white border border-slate-200 rounded-lg p-5">
          <h3 className="text-sm font-semibold text-slate-900">Round &amp; Spawn Rules</h3>
          <dl className="mt-3 divide-y divide-slate-100 text-sm">
            <div className="flex justify-between py-2 gap-4">
              <dt className="text-slate-500">Round duration</dt>
              <dd className="font-mono tabular-nums text-slate-900">300s</dd>
            </div>
            <div className="flex justify-between py-2 gap-4">
              <dt className="text-slate-500">Intermission</dt>
              <dd className="font-mono tabular-nums text-slate-900">15s</dd>
            </div>
            <div className="flex justify-between py-2 gap-4">
              <dt className="text-slate-500">Respawn delay</dt>
              <dd className="font-mono tabular-nums text-slate-900">2.5s</dd>
            </div>
            <div className="flex justify-between py-2 gap-4">
              <dt className="text-slate-500">Dummy reset</dt>
              <dd className="font-mono tabular-nums text-slate-900">3.0s</dd>
            </div>
            <div className="flex justify-between py-2 gap-4">
              <dt className="text-slate-500">Victory bonus</dt>
              <dd className="font-mono tabular-nums text-slate-900">+5 pts</dd>
            </div>
            <div className="flex justify-between pt-2 gap-4">
              <dt className="text-slate-500">Bonus gate</dt>
              <dd className="font-mono tabular-nums text-slate-900">4+ players, 2+ continents</dd>
            </div>
          </dl>
        </section>
      </div>
    </div>
  );
}
