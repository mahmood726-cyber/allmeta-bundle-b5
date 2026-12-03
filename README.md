# Time-to-event and IPD synthesis in the browser: RMST, reconstructed IPD, surrogate endpoints, one/two-stage IPD: validation archive

Bundle B5 of the allmeta paper series (restructure plan of 2 Dec 2026). It collects the per-paper validation archives for the time-to-event and individual participant data tools: each archive checks a browser page against an R reference (metafor, survRM2, IPDfromKM, netmeta and others) under a pre-registered protocol and holds the inputs, reference values, results and its own verifier.

This repository holds, unchanged, the validation archive of each paper in the bundle. Each folder under `tools/` is
the exact file tree of that paper's own archive at the pinned commit (exported with `git archive`, so every file has
the committed bytes). Nothing inside `tools/` was added or edited. Where each archive came from, its commit, git tree
and file count, its own verifier command and the result of running it are in `SOURCES.json`. Papers listed for the
bundle but not included are in `EXCLUDED.md`, with the reason.

## Contents

| Paper | Tool | Folder | Pinned commit | Per-tool DOI | Status |
|---|---|---|---|---|---|
| P37 | allmeta rmst-ma page + repo rmst-meta (metafor, survRM2) | `tools/P37-rmst-ma-reproducible/` | `329f33ccec3a` | none | public, not released; placeholders unfilled |
| P45 | allmeta km-reconstructor page (IPDfromKM) | `tools/P45-km-reconstruction-reproducible/` | `f22ae6890acb` | none | not public; GPL-2.0-only file; placeholders unfilled |
| P49 | allmeta nma-survival-nph page (netmeta) | `tools/P49-nma-survival-reproducible/` | `663c2ade93b3` | none | not public; placeholders unfilled |
| P52 | allmeta surrogate-validation page (R reference) | `tools/P52-surrogate-reproducible/` | `edab49c5efff` | none | not public; placeholders unfilled |
| P60 | IPD-Meta-Pro page (repo ipd-meta-analysis-pro) vs R | `tools/P60-ipdma-reproducible/` | `aefaa18d3be2` | none | not public; placeholders unfilled |
| P63 | registry-ipd pages (repo registry-ipd) vs R | `tools/P63-registryipd-reproducible/` | `0f98799ec335` | none | not public; placeholders unfilled; privacy item |

## How to verify

1. `python verify_bundle.py` (Python 3, standard library only). It re-hashes every file against `MANIFEST.sha256`,
   reports missing or extra files, and checks the file count of every `tools/` folder against `SOURCES.json`.
   It prints `BUNDLE PASS` and exits 0, or lists each problem and exits 1.
2. Each tool's own checks: run the command recorded under `verifier` in `SOURCES.json` from inside that tool's
   folder (some need R, Node.js or Python packages; see the tool's own README).
3. To compare with the source repository: the file tree of `tools/<folder>/` equals `git archive <commit>` of the
   recorded commit, and its git tree hash is recorded in `SOURCES.json`.

## Licence

The bundle tooling (top-level files) is MIT, see `LICENSE`. Each `tools/` folder keeps its own licence; all six carry an MIT LICENSE file. Exception (decision D10, 2 Dec 2026): `tools/P45-km-reconstruction-reproducible/app/fixed/allmeta/shared/km-guyot-v1.js` is a line-by-line translation of the R package IPDfromKM 0.1.10 (Na Liu, J. Jack Lee, Yanhong Zhou; GPL-2) and is licensed GPL-2.0-only; the GPL-2 text is in `LICENSES/GPL-2.0-only.txt` and the exception is listed in `NOTICE`. Because the bundle contains that file, the Zenodo record declares GPL-2.0-only for the bundle as a whole; MIT applies to everything else and is GPL-compatible. The P45 archive itself was not edited: its own LICENSE still says MIT with a prose note on the GPL-2 derivation. Third-party material inside the folders keeps the licence stated there.

## Files at the top level

`README.md`, `SOURCES.json`, `EXCLUDED.md`, `MANIFEST.sha256` (SHA-256 of every file except itself),
`verify_bundle.py`, `.zenodo.json`, `LICENSE`, `.gitattributes` (`* -text`, so no line endings are converted), `NOTICE` and `LICENSES/GPL-2.0-only.txt` (the GPL-2.0-only exception in P45).
