import { useMemo, useState } from 'react';
import { Check, Copy, Download, FileCode, Search } from 'lucide-react';
import { REPO_FILES } from './data/repoManifest';
import { runRepositoryAudit, type RepoFile } from './utils/luauAudit';
import { buildZipBlob } from './utils/zipBuilder';
import { ArenaBlueprint } from './components/ArenaBlueprint';
import { AuditPanel } from './components/AuditPanel';

type ActiveTab = 'files' | 'arena' | 'audit';

const CATEGORY_ORDER: Array<{ key: RepoFile['category']; label: string }> = [
  { key: 'docs', label: 'Docs' },
  { key: 'config', label: 'Rojo Config' },
  { key: 'shared', label: 'src/shared' },
  { key: 'server', label: 'src/server' },
  { key: 'client', label: 'src/client' },
];

export default function App() {
  const [activeTab, setActiveTab] = useState<ActiveTab>('files');
  const [selectedPath, setSelectedPath] = useState<string>('src/server/CombatService.luau');
  const [searchQuery, setSearchQuery] = useState<string>('');
  const [copiedPath, setCopiedPath] = useState<string | null>(null);

  const auditChecks = useMemo(() => runRepositoryAudit(REPO_FILES), []);
  const passedChecks = auditChecks.filter((c) => c.status === 'pass').length;
  const totalLines = useMemo(
    () => REPO_FILES.reduce((sum, f) => sum + f.content.split('\n').length, 0),
    []
  );

  const filteredFiles = useMemo(() => {
    const q = searchQuery.trim().toLowerCase();
    if (!q) return REPO_FILES;
    return REPO_FILES.filter(
      (f) => f.path.toLowerCase().includes(q) || f.summary.toLowerCase().includes(q)
    );
  }, [searchQuery]);

  const selectedFile =
    REPO_FILES.find((f) => f.path === selectedPath) ?? filteredFiles[0] ?? REPO_FILES[0];

  const handleCopyFile = async (file: RepoFile) => {
    try {
      await navigator.clipboard.writeText(file.content);
      setCopiedPath(file.path);
      window.setTimeout(() => {
        setCopiedPath((prev) => (prev === file.path ? null : prev));
      }, 1500);
    } catch {
      // Clipboard may be restricted in headless contexts.
    }
  };

  const handleDownloadFile = (file: RepoFile) => {
    const blob = new Blob([file.content], { type: 'text/plain;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = file.path.split('/').pop() ?? file.path;
    document.body.appendChild(a);
    a.click();
    a.remove();
    URL.revokeObjectURL(url);
  };

  const handleDownloadZip = () => {
    const blob = buildZipBlob(
      REPO_FILES.map((f) => ({
        path: `country-war-roblox-mvp/${f.path}`,
        content: f.content,
      }))
    );
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = 'country-war-roblox-mvp.zip';
    document.body.appendChild(a);
    a.click();
    a.remove();
    URL.revokeObjectURL(url);
  };

  const lines = selectedFile.content.split('\n');

  return (
    <div className="min-h-screen bg-slate-50 text-slate-900">
      {/* 3-zone top bar contract */}
      <header className="bg-white border-b border-slate-200 sticky top-0 z-20">
        <div className="max-w-[1280px] mx-auto px-4 sm:px-6 h-14 flex items-center justify-between gap-4 sm:gap-8">
          <a
            href="#top"
            onClick={(e) => {
              e.preventDefault();
              setActiveTab('files');
            }}
            className="text-base font-bold tracking-tight text-slate-900 whitespace-nowrap shrink-0"
          >
            country-war-roblox-mvp
          </a>

          <nav className="hidden sm:flex items-center gap-6 text-sm font-medium text-slate-600">
            <button
              type="button"
              onClick={() => setActiveTab('files')}
              className={`py-1 border-b-2 transition-colors whitespace-nowrap shrink-0 ${
                activeTab === 'files'
                  ? 'border-slate-900 text-slate-900'
                  : 'border-transparent hover:text-slate-900'
              }`}
            >
              Files
            </button>
            <button
              type="button"
              onClick={() => setActiveTab('arena')}
              className={`py-1 border-b-2 transition-colors whitespace-nowrap shrink-0 ${
                activeTab === 'arena'
                  ? 'border-slate-900 text-slate-900'
                  : 'border-transparent hover:text-slate-900'
              }`}
            >
              Arena Blueprint
            </button>
            <button
              type="button"
              onClick={() => setActiveTab('audit')}
              className={`py-1 border-b-2 transition-colors whitespace-nowrap shrink-0 ${
                activeTab === 'audit'
                  ? 'border-slate-900 text-slate-900'
                  : 'border-transparent hover:text-slate-900'
              }`}
            >
              Audit Checks
            </button>
          </nav>

          <button
            type="button"
            onClick={handleDownloadZip}
            className="inline-flex items-center gap-2 px-4 py-2 text-xs font-semibold text-white bg-slate-900 rounded-md hover:bg-slate-800 transition-colors whitespace-nowrap shrink-0 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-slate-900"
          >
            <Download className="w-3.5 h-3.5" aria-hidden="true" />
            Download ZIP
          </button>
        </div>

        {/* Mobile navigation row */}
        <nav className="sm:hidden flex items-center gap-4 px-4 pb-2.5 text-sm font-medium text-slate-600 overflow-x-auto">
          <button
            type="button"
            onClick={() => setActiveTab('files')}
            className={`pb-1 border-b-2 whitespace-nowrap shrink-0 ${
              activeTab === 'files' ? 'border-slate-900 text-slate-900' : 'border-transparent'
            }`}
          >
            Files
          </button>
          <button
            type="button"
            onClick={() => setActiveTab('arena')}
            className={`pb-1 border-b-2 whitespace-nowrap shrink-0 ${
              activeTab === 'arena' ? 'border-slate-900 text-slate-900' : 'border-transparent'
            }`}
          >
            Arena Blueprint
          </button>
          <button
            type="button"
            onClick={() => setActiveTab('audit')}
            className={`pb-1 border-b-2 whitespace-nowrap shrink-0 ${
              activeTab === 'audit' ? 'border-slate-900 text-slate-900' : 'border-transparent'
            }`}
          >
            Audit Checks
          </button>
        </nav>
      </header>

      <main className="max-w-[1280px] mx-auto px-4 sm:px-6 py-6 sm:py-8">
        <div className="mb-6 flex flex-col sm:flex-row sm:items-baseline sm:justify-between gap-2 pb-5 border-b border-slate-200">
          <div>
            <h1 className="text-xl sm:text-2xl font-bold tracking-tight text-slate-900">
              Rojo-Ready Roblox Hitscan Shooter MVP
            </h1>
            <p className="mt-1 text-sm text-slate-600">
              6-Continent v1 codebase (NA, SA, EU, AS, AF, OC) with server-validated hitscan, batched weekly leaderboards, touch auto-fire, and procedural greybox arena.
            </p>
          </div>
          <p className="text-xs text-slate-500 font-mono tabular-nums whitespace-nowrap shrink-0">
            {REPO_FILES.length} files · {totalLines.toLocaleString()} lines · {passedChecks}/{auditChecks.length} checks passing
          </p>
        </div>

        {activeTab === 'files' && (
          <div className="grid grid-cols-1 lg:grid-cols-12 gap-6 items-start">
            {/* Sidebar file tree */}
            <aside className="lg:col-span-4 xl:col-span-3 bg-white border border-slate-200 rounded-lg overflow-hidden">
              <div className="p-3 border-b border-slate-200">
                <label htmlFor="file-filter" className="sr-only">
                  Filter repository files
                </label>
                <div className="relative">
                  <Search
                    className="w-3.5 h-3.5 text-slate-400 absolute left-3 top-1/2 -translate-y-1/2"
                    aria-hidden="true"
                  />
                  <input
                    id="file-filter"
                    type="text"
                    value={searchQuery}
                    onChange={(e) => setSearchQuery(e.target.value)}
                    placeholder="Filter files..."
                    className="w-full pl-8 pr-3 py-1.5 text-sm bg-slate-50 border border-slate-200 rounded-md text-slate-900 placeholder:text-slate-400 focus:outline-none focus:ring-2 focus:ring-slate-900/15 focus:border-slate-400"
                  />
                </div>
              </div>

              <div className="divide-y divide-slate-100">
                {filteredFiles.length === 0 ? (
                  <div className="p-4 text-sm text-slate-500">
                    No files match &ldquo;{searchQuery}&rdquo;.
                  </div>
                ) : (
                  CATEGORY_ORDER.map((cat) => {
                    const group = filteredFiles.filter((f) => f.category === cat.key);
                    if (group.length === 0) return null;
                    return (
                      <div key={cat.key} className="py-2">
                        <p className="px-3 pb-1 text-xs font-medium text-slate-400">
                          {cat.label}
                        </p>
                        <ul>
                          {group.map((file) => {
                            const active = file.path === selectedFile.path;
                            const fileName = file.path.split('/').pop() ?? file.path;
                            return (
                              <li key={file.path}>
                                <button
                                  type="button"
                                  onClick={() => setSelectedPath(file.path)}
                                  className={`w-full text-left px-3 py-1.5 flex items-center gap-2 text-xs font-mono transition-colors ${
                                    active
                                      ? 'bg-slate-900 text-white'
                                      : 'text-slate-700 hover:bg-slate-100'
                                  }`}
                                >
                                  <FileCode className="w-3.5 h-3.5 shrink-0 opacity-75" aria-hidden="true" />
                                  <span className="truncate">{fileName}</span>
                                </button>
                              </li>
                            );
                          })}
                        </ul>
                      </div>
                    );
                  })
                )}
              </div>
            </aside>

            {/* Code viewer pane */}
            <section className="lg:col-span-8 xl:col-span-9 bg-white border border-slate-200 rounded-lg overflow-hidden min-w-0">
              <div className="px-4 py-3 border-b border-slate-200 flex flex-wrap items-center justify-between gap-3">
                <div className="min-w-0">
                  <p className="font-mono text-sm font-semibold text-slate-900 truncate">
                    {selectedFile.path}
                  </p>
                  <p className="text-xs text-slate-500 mt-0.5">
                    {selectedFile.summary}
                  </p>
                </div>

                <div className="flex items-center gap-2 shrink-0">
                  <button
                    type="button"
                    onClick={() => handleCopyFile(selectedFile)}
                    aria-label={`Copy ${selectedFile.path}`}
                    className="inline-flex items-center gap-1.5 px-3 py-1.5 text-xs font-medium text-slate-700 bg-white border border-slate-200 rounded-md hover:bg-slate-50 transition-colors whitespace-nowrap shrink-0"
                  >
                    {copiedPath === selectedFile.path ? (
                      <>
                        <Check className="w-3.5 h-3.5 text-green-700" aria-hidden="true" />
                        Copied
                      </>
                    ) : (
                      <>
                        <Copy className="w-3.5 h-3.5" aria-hidden="true" />
                        Copy
                      </>
                    )}
                  </button>
                  <button
                    type="button"
                    onClick={() => handleDownloadFile(selectedFile)}
                    aria-label={`Download ${selectedFile.path}`}
                    className="inline-flex items-center gap-1.5 px-3 py-1.5 text-xs font-medium text-slate-700 bg-white border border-slate-200 rounded-md hover:bg-slate-50 transition-colors whitespace-nowrap shrink-0"
                  >
                    <Download className="w-3.5 h-3.5" aria-hidden="true" />
                    Save file
                  </button>
                </div>
              </div>

              <div className="bg-slate-950 text-slate-100 overflow-x-auto max-h-[660px] overflow-y-auto">
                <table className="w-full border-collapse font-mono text-[12.5px] leading-[1.6]">
                  <tbody>
                    {lines.map((line, idx) => (
                      <tr key={idx} className="hover:bg-slate-900/80">
                        <td className="select-none text-right align-top pl-4 pr-4 py-0 text-slate-500 tabular-nums w-12">
                          {idx + 1}
                        </td>
                        <td className="pr-6 py-0 whitespace-pre">{line || ' '}</td>
                      </tr>
                    ))}
                  </tbody>
                </table>
              </div>
            </section>
          </div>
        )}

        {activeTab === 'arena' && <ArenaBlueprint />}

        {activeTab === 'audit' && (
          <AuditPanel
            checks={auditChecks}
            fileCount={REPO_FILES.length}
            totalLines={totalLines}
          />
        )}
      </main>
    </div>
  );
}
