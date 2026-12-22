---
name: nfsu2-github-release
description: Build legal-safe xdelta3 binary patches against upstream manuelpllull/nfsu2-recompiled-r36s v1.1.0, package nfsu2-r36s-<ver>-patch.zip and nfsu2-tools-<ver>.zip, bump VERSION/CHANGELOG.md, tag, publish a GitHub Release on assajree/nfsu2-recompiled-r36s, and update local dist/ archives (nfsu2_settings.zip and nfsu2_thai.zip).
---

# NFSU2 GitHub Release & Local `dist/` Update Runbook

## Part A: Legal-Safe GitHub Release (`xdelta3` Hybrid Legal)

### 1. Prerequisites & Known Host Workarounds
- **`xdelta3` without `sudo`**: Run inside `alpine:latest` Docker container (`apk add --no-cache xdelta3`).
- **Git commit author**: Local host may lack global `user.name`/`user.email`. Use the repo's last commit author inline:
  ```bash
  NAME="$(git log -1 --format='%an')"
  EMAIL="$(git log -1 --format='%ae')"
  git -c user.name="$NAME" -c user.email="$EMAIL" commit -m "..."
  ```
- **Upstream base binary (`v1.1.0`)**:
  - URL: `https://github.com/manuelpllull/nfsu2-recompiled-r36s/releases/download/v1.1.0/NFSU2-R36S.zip`
  - ZIP SHA256: `572f3797f91c8238452c75c765f470bdb97338b8f274b0c5f56a80aaddc3599b`
  - `nfsu2/nfsu2.aarch64.v10` SHA256: `dc60024e4b8318c513543874519807f1ecf9e7a1341aa8aa355a95f08e697805`

### 2. Create & Verify `xdelta3` Patch (Bit-Exact Round-Trip)
```bash
docker run --rm \
  -v "$SCRATCH/upstream:/src:ro" \
  -v "/mnt/d/r36h/nfsu2/ports/nfsu2:/tgt:ro" \
  -v "$SCRATCH/patch_out:/out" \
  alpine:latest sh -c '
    set -e
    apk add --no-cache xdelta3 >/dev/null 2>&1
    xdelta3 -f -9 -e -s /src/nfsu2.aarch64.v10 /tgt/nfsu2.aarch64.v10 /out/nfsu2.aarch64.v10.xdelta
    xdelta3 -f -d -s /src/nfsu2.aarch64.v10 /out/nfsu2.aarch64.v10.xdelta /out/reconstructed.v10
    cmp /tgt/nfsu2.aarch64.v10 /out/reconstructed.v10 && echo "ROUND-TRIP BIT-EXACT MATCH!"
    rm -f /out/reconstructed.v10
  '
```

### 3. Package 2 Clean ZIPs + `SHA256SUMS.txt`
1. `nfsu2-r36s-<ver>-patch.zip`: `nfsu2.aarch64.v10.xdelta`, `apply_patch.sh`, `NFSU2.sh`, `nfsu2.cfg`, `nfsu2.gptk`, `README.txt`.
2. `nfsu2-tools-<ver>.zip`: `NFSU2_Settings.sh`, `images/NFSU2_Settings-thumb.png`, `patchers/*.py`, `README.txt`.
3. Verify with `unzip -l` that **zero** copyrighted files (`SPEED2.EXE`, `Thailand.bin`, `LanguageTextures.bin`, `gamedata/`) or full `nfsu2.aarch64*` binaries are included.
4. Generate `sha256sum nfsu2-r36s-<ver>-patch.zip nfsu2-tools-<ver>.zip > SHA256SUMS.txt`.

### 4. Tag & Publish on `assajree/nfsu2-recompiled-r36s`
1. Update `VERSION` and `CHANGELOG.md` in `source/nfsu2-recompiled-r36s`.
2. Commit, tag `-a v<ver>`, and push `develop` + `v<ver>`.
3. Publish with `gh release create v<ver> --repo assajree/nfsu2-recompiled-r36s --title "v<ver>" --notes-file notes.md --latest <zip1> <zip2> SHA256SUMS.txt`.

---

## Part B: Local `dist/` Update (`nfsu2_thai.zip` & `nfsu2_settings.zip`)

> **Note:** Local `dist/` packs are for private/local R36H deployment and may contain Thai localization assets. Never upload them to public GitHub Releases.

### 1. Sync Latest v10 Binary
```bash
cp -f ports/nfsu2/nfsu2.aarch64.v10 ports/nfsu2/nfsu2.aarch64
md5sum ports/nfsu2/nfsu2.aarch64 ports/nfsu2/nfsu2.aarch64.v10
```

### 2. Rebuild `dist/nfsu2_thai.zip` (Drop-In Copy-Paste Pack)
```bash
python3 build_copypaste_pack.py -o dist/nfsu2_thai.zip
```
*(If running on a source-compiled v1.1.0 binary, `patch_subtitles.py` / `patch_video.py` / `patch_gps.py` reporting `unexpected bytes` and leaving the binary untouched is expected because those patches are already compiled into C/C++ source.)*

### 3. Rebuild `dist/nfsu2_settings.zip` (Unified TUI Tool Pack)
```bash
python3 - << 'EOF'
import os, zipfile
from pathlib import Path

src = Path("/mnt/d/r36h/nfsu2/tools/nfsu2_thai")
out_zip = Path("/mnt/d/r36h/nfsu2/dist/nfsu2_settings.zip")
out_zip.unlink(missing_ok=True)
with zipfile.ZipFile(out_zip, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as zf:
    for root, _, files in os.walk(src):
        for fname in sorted(files):
            full = Path(root) / fname
            rel = str(full.relative_to(src)).replace("\\", "/")
            zi = zipfile.ZipInfo.from_file(full, arcname=rel)
            zi.external_attr = ((0o755 if rel.endswith(".sh") else 0o644) << 16) | 0o100000
            zf.writestr(zi, full.read_bytes(), compress_type=zipfile.ZIP_DEFLATED)
print(f"Built {out_zip} ({out_zip.stat().st_size / (1024 * 1024):.2f} MB)")
EOF
```

### 4. Verify `dist/`
```bash
ls -lh dist/
unzip -l dist/nfsu2_settings.zip
```
- Confirm `dist/nfsu2_settings.zip` contains only `NFSU2_Settings.sh` (no legacy `NFSU2_Thai.sh` / `NFSU2_Controls.sh` / `NFSU2_Graphics.sh`).
- Confirm no legacy `dist/nfsu2_thai_copy_paste.zip`, `dist/nfsu2_thai_beta.zip`, or `dist/nfsu2_thai/` directory remains.
