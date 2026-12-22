import { Check, X } from 'lucide-react';
import type { AuditCheck } from '../utils/luauAudit';
import { CONTINENT_TABLE, WEAPON_TABLE } from '../data/repoManifest';

interface AuditPanelProps {
  checks: AuditCheck[];
  fileCount: number;
  totalLines: number;
}

export function AuditPanel({ checks, fileCount, totalLines }: AuditPanelProps) {
  const passedCount = checks.filter((c) => c.status === 'pass').length;

  return (
    <div className="space-y-8">
      <section className="grid grid-cols-1 sm:grid-cols-3 gap-6 pb-6 border-b border-slate-200">
        <div>
          <p className="text-xs text-slate-500">Verification Checks</p>
          <p className="mt-1 text-2xl font-semibold font-mono tabular-nums text-slate-900">
            {passedCount} / {checks.length}
          </p>
        </div>
        <div>
          <p className="text-xs text-slate-500">Rojo Repository Files</p>
          <p className="mt-1 text-2xl font-semibold font-mono tabular-nums text-slate-900">
            {fileCount}
          </p>
        </div>
        <div>
          <p className="text-xs text-slate-500">Total Source Lines</p>
          <p className="mt-1 text-2xl font-semibold font-mono tabular-nums text-slate-900">
            {totalLines.toLocaleString()}
          </p>
        </div>
      </section>

      <section className="bg-white border border-slate-200 rounded-lg overflow-hidden">
        <div className="px-5 py-3.5 border-b border-slate-200">
          <h2 className="text-sm font-semibold text-slate-900">6 Continent Factions</h2>
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-left border-collapse text-sm">
            <thead>
              <tr className="border-b border-slate-200 bg-slate-50 text-xs text-slate-600">
                <th className="py-2.5 px-5 font-medium">Code</th>
                <th className="py-2.5 px-4 font-medium">Continent</th>
                <th className="py-2.5 px-4 font-medium">TeamColor (RGB)</th>
                <th className="py-2.5 px-5 font-medium text-right">ISO Codes Mapped</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100 text-xs">
              {CONTINENT_TABLE.map((c) => (
                <tr key={c.code} className="hover:bg-slate-50/70">
                  <td className="py-3 px-5 font-mono font-semibold text-slate-900 whitespace-nowrap">
                    [{c.code}]
                  </td>
                  <td className="py-3 px-4 font-medium text-sm text-slate-900">{c.name}</td>
                  <td className="py-3 px-4 font-mono text-slate-600 whitespace-nowrap">
                    <span className="inline-flex items-center gap-2">
                      <span
                        className="w-3 h-3 rounded-sm shrink-0 border border-slate-300"
                        style={{ backgroundColor: c.color }}
                        aria-hidden="true"
                      />
                      ({c.rgb})
                    </span>
                  </td>
                  <td className="py-3 px-5 text-right font-mono tabular-nums text-slate-800">
                    {c.isoCount}
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>

      <section className="bg-white border border-slate-200 rounded-lg overflow-hidden">
        <div className="px-5 py-3.5 border-b border-slate-200">
          <h2 className="text-sm font-semibold text-slate-900">Static Luau &amp; Scope Audit</h2>
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-left border-collapse text-sm">
            <thead>
              <tr className="border-b border-slate-200 bg-slate-50 text-xs text-slate-600">
                <th className="py-2.5 px-5 font-medium">Check</th>
                <th className="py-2.5 px-4 font-medium">Result</th>
                <th className="py-2.5 px-5 font-medium">Evidence</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100">
              {checks.map((c) => {
                const isPass = c.status === 'pass';
                return (
                  <tr key={c.id} className="hover:bg-slate-50/70">
                    <td className="py-3 px-5 font-medium text-slate-900 whitespace-nowrap">
                      {c.label}
                    </td>
                    <td className="py-3 px-4 whitespace-nowrap">
                      <span
                        className={`inline-flex items-center gap-1.5 text-xs font-semibold ${
                          isPass ? 'text-green-700' : 'text-red-700'
                        }`}
                      >
                        {isPass ? (
                          <Check className="w-3.5 h-3.5" aria-hidden="true" />
                        ) : (
                          <X className="w-3.5 h-3.5" aria-hidden="true" />
                        )}
                        {isPass ? 'Pass' : 'Fail'}
                      </span>
                    </td>
                    <td className="py-3 px-5 text-xs font-mono text-slate-600">{c.detail}</td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </section>

      <section className="bg-white border border-slate-200 rounded-lg overflow-hidden">
        <div className="px-5 py-3.5 border-b border-slate-200">
          <h2 className="text-sm font-semibold text-slate-900">Hitscan Weapon Specification</h2>
        </div>
        <div className="overflow-x-auto">
          <table className="w-full text-left border-collapse text-sm">
            <thead>
              <tr className="border-b border-slate-200 bg-slate-50 text-xs text-slate-600">
                <th className="py-2.5 px-5 font-medium">Weapon</th>
                <th className="py-2.5 px-4 font-medium">Role</th>
                <th className="py-2.5 px-4 font-medium text-right">Body</th>
                <th className="py-2.5 px-4 font-medium text-right">Head</th>
                <th className="py-2.5 px-4 font-medium text-right">Fire Rate</th>
                <th className="py-2.5 px-4 font-medium text-right">Mag</th>
                <th className="py-2.5 px-4 font-medium text-right">Reload</th>
                <th className="py-2.5 px-5 font-medium text-right">Range</th>
              </tr>
            </thead>
            <tbody className="divide-y divide-slate-100 font-mono tabular-nums text-xs">
              {WEAPON_TABLE.map((w) => (
                <tr key={w.id} className="hover:bg-slate-50/70">
                  <td className="py-3 px-5 font-sans font-semibold text-sm text-slate-900">{w.id}</td>
                  <td className="py-3 px-4 font-sans text-slate-600">{w.role}</td>
                  <td className="py-3 px-4 text-right text-slate-800">{w.body}</td>
                  <td className="py-3 px-4 text-right text-slate-800">{w.head}</td>
                  <td className="py-3 px-4 text-right text-slate-800">{w.rate}</td>
                  <td className="py-3 px-4 text-right text-slate-800">{w.mag}</td>
                  <td className="py-3 px-4 text-right text-slate-800">{w.reload}</td>
                  <td className="py-3 px-5 text-right text-slate-800">{w.range}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>
    </div>
  );
}
