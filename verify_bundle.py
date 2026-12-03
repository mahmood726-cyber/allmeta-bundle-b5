#!/usr/bin/env python3
"""Verify this bundle archive (Python 3, standard library only).

Checks:
  1. every file listed in MANIFEST.sha256 exists and has the listed SHA-256;
  2. no file is missing from, or extra to, MANIFEST.sha256 (the .git folder and
     MANIFEST.sha256 itself are not listed);
  3. for every tool in SOURCES.json, the number of files under its folder equals
     the recorded file count of the pinned commit.
Usage: python verify_bundle.py [bundle_dir]    (default: the folder holding this script)
Exit code 0 = all checks pass, 1 = any problem.
"""
import hashlib
import json
import os
import sys

root = os.path.abspath(sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.abspath(__file__)))
problems = []


def sha256(path):
    h = hashlib.sha256()
    with open(path, 'rb') as f:
        for chunk in iter(lambda: f.read(1 << 20), b''):
            h.update(chunk)
    return h.hexdigest()


def walk(base):
    out = []
    for d, dirs, files in os.walk(base):
        rel_d = os.path.relpath(d, root)
        if rel_d == '.':
            dirs[:] = [x for x in dirs if x != '.git']
        for name in files:
            rel = os.path.relpath(os.path.join(d, name), root).replace(os.sep, '/')
            out.append(rel)
    return out


manifest_path = os.path.join(root, 'MANIFEST.sha256')
listed = {}
try:
    with open(manifest_path, 'r', encoding='utf-8', newline='') as f:
        for n, line in enumerate(f, 1):
            line = line.rstrip('\n')
            if not line:
                continue
            if len(line) < 67 or line[64:66] != '  ':
                problems.append('MANIFEST line %d malformed' % n)
                continue
            digest, rel = line[:64], line[66:]
            if rel in listed:
                problems.append('MANIFEST lists %s twice' % rel)
            listed[rel] = digest
except OSError as e:
    print('FAIL: cannot read MANIFEST.sha256: %s' % e)
    sys.exit(1)

present = set(walk(root)) - {'MANIFEST.sha256'}
for rel in sorted(set(listed) - present):
    problems.append('missing: ' + rel)
for rel in sorted(present - set(listed)):
    problems.append('not in MANIFEST: ' + rel)
checked = 0
for rel in sorted(set(listed) & present):
    if sha256(os.path.join(root, *rel.split('/'))) != listed[rel]:
        problems.append('hash mismatch: ' + rel)
    checked += 1

try:
    sources = json.load(open(os.path.join(root, 'SOURCES.json'), encoding='utf-8'))
    tools = sources['tools']
    if not tools:
        problems.append('SOURCES.json lists no tools')
    for t in tools:
        folder = os.path.join(root, *t['folder'].split('/'))
        if not os.path.isdir(folder):
            problems.append('tool folder missing: ' + t['folder'])
            continue
        n = sum(len(fs) for _, _, fs in os.walk(folder))
        if n != t['file_count']:
            problems.append('%s: %d files, SOURCES.json says %d' % (t['folder'], n, t['file_count']))
        else:
            print('ok  %s  %d files (commit %s)' % (t['folder'], n, t['commit'][:12]))
except (OSError, ValueError, KeyError) as e:
    problems.append('SOURCES.json unreadable: %s' % e)

print('hashed %d files against MANIFEST.sha256 (%d listed)' % (checked, len(listed)))
if problems:
    for p in problems[:200]:
        print('FAIL: ' + p)
    print('BUNDLE FAIL (%d problems)' % len(problems))
    sys.exit(1)
print('BUNDLE PASS')
sys.exit(0)
