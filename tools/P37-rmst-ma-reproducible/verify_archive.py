# Archive self-check (no R needed):  python verify_archive.py   (from the archive root)
# 1. inventory: every file listed in SOURCE_SHA256.json exists with that SHA-256 and nothing else is present;
# 2. app snapshots: every file in app/ matches app/source-manifest.json (sha256 and size);
# 3. patch replay: app/original/<repo> + app/<repo>-fix.patch (page files only) reproduces app/fixed/<repo> byte for byte;
# 4. expected/paper_values.json gate entries are internally consistent (each planted defect failed; fixed scope A N/N).
# Exits 1 on any problem.
import hashlib, json, os, shutil, subprocess, sys, tempfile

problems = []
sha = lambda p: hashlib.sha256(open(p, 'rb').read()).hexdigest()
pins = json.load(open('SOURCE_SHA256.json', encoding='utf-8'))
present = []
for d, dirs, files in os.walk('.'):
    dirs[:] = [x for x in dirs if not (d == '.' and x in ('.git', '.validate-work'))]
    for f in files:
        rel = os.path.relpath(os.path.join(d, f), '.').replace(os.sep, '/')
        if rel != 'SOURCE_SHA256.json':
            present.append(rel)
if set(present) != set(pins):
    problems.append(f'inventory mismatch: missing {sorted(set(pins) - set(present))[:3]} extra {sorted(set(present) - set(pins))[:3]}')
for rel, h in pins.items():
    if os.path.exists(rel) and sha(rel) != h:
        problems.append('sha256 mismatch ' + rel)
man = json.load(open('app/source-manifest.json', encoding='utf-8'))
for m in man['files']:
    p = m['archive_path']
    if not os.path.exists(p) or sha(p) != m['sha256'] or os.path.getsize(p) != m['bytes']:
        problems.append('app snapshot mismatch ' + p)
for repo, patch in [('allmeta', 'app/allmeta-fix.patch'), ('rmst-meta', 'app/rmst-meta-fix.patch')]:
    page_files = [m['path'] for m in man['files'] if m['repo'] == repo and m['archive_path'].startswith('app/original/')]
    with tempfile.TemporaryDirectory() as t:
        shutil.copytree(f'app/original/{repo}', os.path.join(t, 'w'))
        inc = sum([['--include', f] for f in page_files], [])
        r = subprocess.run(['git', '-c', 'core.autocrlf=false', '-c', 'core.eol=lf', 'apply', '--whitespace=nowarn', *inc, os.path.abspath(patch)], cwd=os.path.join(t, 'w'), capture_output=True, text=True)
        if r.returncode:
            problems.append(f'{patch} does not apply: {r.stderr.strip()[:200]}')
        else:
            for f in page_files:
                if sha(os.path.join(t, 'w', f)) != sha(f'app/fixed/{repo}/{f}'):
                    problems.append(f'patch replay differs for {repo}/{f}')
pv = json.load(open('expected/paper_values.json', encoding='utf-8'))
g = pv['gate']
for p in ['perturb', 'drop', 'string']:
    if g[f'plant_{p}']['exit_status'] == 0:
        problems.append(f'planted defect {p} recorded as passing')
if not any(l.startswith('Scope A') and l.split(': ')[1].split()[0].split('/')[0] == l.split(': ')[1].split()[0].split('/')[1] for l in g['fixed']['lines']):
    problems.append('fixed scope A is not N/N in expected values')
print('\n'.join(problems) if problems else f'ARCHIVE PASS ({len(pins)} files; app snapshots {len(man["files"])}; 2 patches replayed)')
sys.exit(1 if problems else 0)
