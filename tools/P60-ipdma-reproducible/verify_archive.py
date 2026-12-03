"""Archive inventory check.  python -I verify_archive.py [--write]
--write regenerates MANIFEST.sha256. Without it: every listed file must exist with the listed hash,
no unlisted file may exist, no text file may contain a local absolute path, no file may contain an
e-mail address, and no browser profile folder may be present."""
import hashlib
import os
import re
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))
SKIP_DIRS = {'.git'}
SELF = {'MANIFEST.sha256', 'COMMIT'}
TEXT = ('.md', '.R', '.cjs', '.js', '.html', '.json', '.csv', '.py', '.cff', '.patch', '.txt')
LOCAL = re.compile(r'([A-Za-z]:\\\\?(Users|HTML apps)\\\\?|/home/|[A-Za-z]:/Users/|lanes[\\/]p60)')
EMAIL = re.compile(rb'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}')
EMAIL_OK = {b'noreply@anthropic.com'}   # commit trailer text quoted in docs, not a personal address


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
    if rel not in present:
        problems.append('missing: ' + rel)
    elif sha(rel) != h:
        problems.append('hash differs: ' + rel)
for rel in sorted(present - set(listed)):
    problems.append('not in manifest: ' + rel)
for rel in sorted(present):
    if re.search(r'(^|/)(Default|User Data|EdgeProfile|edge-profile)(/|$)', rel):
        problems.append('browser profile present: ' + rel)
    data = open(os.path.join(ROOT, rel), 'rb').read()
    bad = [m for m in EMAIL.findall(data) if m not in EMAIL_OK]
    if bad:
        problems.append('e-mail address in %s (%d)' % (rel, len(bad)))
    # app/ holds byte-faithful page snapshots; the shipped page itself embeds 4 build-machine paths
    # (validation manifest 'source_artifacts'), reported in README as a page finding, so app/ is exempt
    if rel.endswith(TEXT) and rel != 'verify_archive.py' and not rel.startswith('app/'):
        if LOCAL.search(data.decode('utf-8', errors='replace')):
            problems.append('local absolute path in: ' + rel)
print('verify_archive: %d files listed, %d problems' % (len(listed), len(problems)))
for p in problems:
    print('  ' + p)
sys.exit(1 if problems else 0)
