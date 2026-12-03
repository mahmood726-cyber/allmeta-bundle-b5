"""Archive inventory check.  python -I verify_archive.py [--write]
--write regenerates MANIFEST.sha256; without it, every listed file must exist with the listed hash, no unlisted file may
exist, files written by the archive's own scripts must not contain local absolute paths, and no browser profile or e-mail
address may be present.  upstream/ is the pinned repository snapshot (hashed, not path-scanned: it is third-party
content reproduced as committed; see README for the one local path it contains)."""
import hashlib, os, re, sys

ROOT = os.path.dirname(os.path.abspath(__file__))
SKIP_DIRS = {'.git', 'work'}
SELF = {'MANIFEST.sha256', 'COMMIT'}   # COMMIT is written into a git-archive copy (the copy's own sha)
TEXT = ('.md', '.R', '.cjs', '.js', '.html', '.json', '.csv', '.py', '.cff', '.patch', '.txt')
LOCAL = re.compile(r'([A-Za-z]:\\\\?Users\\\\?|/home/|[CF]:/Users/|lanes[\\/]p63)')
EMAIL = re.compile(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.(com|org|net|edu|ac\.uk|co\.uk)\b')

def files():
    for d, sub, fs in os.walk(ROOT):
        sub[:] = sorted(s for s in sub if s not in SKIP_DIRS)
        for f in sorted(fs):
            rel = os.path.relpath(os.path.join(d, f), ROOT).replace(os.sep, '/')
            if rel not in SELF:
                yield rel

def sha(rel):
    return hashlib.sha256(open(os.path.join(ROOT, rel), 'rb').read()).hexdigest()

if '--write' in sys.argv:
    with open(os.path.join(ROOT, 'MANIFEST.sha256'), 'w', newline='\n') as fh:
        for rel in files():
            fh.write(sha(rel) + '  ' + rel + '\n')
    print('MANIFEST.sha256 written')
    sys.exit(0)

problems = []
listed = {}
for line in open(os.path.join(ROOT, 'MANIFEST.sha256'), encoding='utf-8'):
    h, rel = line.rstrip('\n').split('  ', 1)
    listed[rel] = h
present = set(files())
for rel, h in listed.items():
    if rel not in present: problems.append('missing: ' + rel)
    elif sha(rel) != h: problems.append('hash differs: ' + rel)
for rel in sorted(present - set(listed)): problems.append('not in manifest: ' + rel)
for rel in present:
    low = rel.lower()
    if '/user data/' in low or low.startswith('edge') or 'msedge' in low: problems.append('browser profile file: ' + rel)
    if rel.startswith('upstream/') or not rel.endswith(TEXT): continue
    txt = open(os.path.join(ROOT, rel), encoding='utf-8', errors='replace').read()
    if rel != 'verify_archive.py' and LOCAL.search(txt): problems.append('local absolute path in: ' + rel)
    m = EMAIL.search(txt)
    if m and 'noreply@anthropic.com' not in m.group(0): problems.append('e-mail address in: ' + rel)
print('verify_archive: %d files listed, %d problems' % (len(listed), len(problems)))
for p in problems: print('  ' + p)
sys.exit(1 if problems else 0)
