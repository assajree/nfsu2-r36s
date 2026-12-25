---
name: nfsu2-runtime-relink-verify
description: >-
  Fast-relink (~20s) NFSU2 ARM64 runtime changes (`src/runtime/`, `ports/r36s/`)
  against cached guest objects in Docker (`nfsu2-r36s-work`), port lifted x87
  or D3DX functions to bit-exact native C (`native_scene.c`, `native_math.c`,
  `world_cull.c`, `fx_cache.c`), and run A/B or `NFSU2_NATIVE_SCENE=2` /
  `NFSU2_NATIVE_SETUP=2` verification on physical R36H via `ssh r36h`
  (`playos.local` / `setup_playos_net.py`).
---

# NFSU2 Runtime Fast Relink, Native C Porting & R36H Verification

## 1. Fast Docker Runtime Relink (~20s on Linux Host)

Never use `build.py --native` on hosts with `glibc >= 2.29` (e.g. Linux Mint 22.3 / `glibc 2.39`), as it fails the `GLIBC_2.18` symbol check. Invoke `docker run` **directly** (do **not** wrap in `sg docker`, which fails with `setgroups: Operation not permitted` in sandboxed shells; `svvv` is already in group `docker`). When modifying only runtime C/C++ files (`src/runtime/*.c`, `ports/r36s/**`, `android/app/src/main/cpp/**`), link directly against the cached 113 guest `.o` files in Docker volume `nfsu2-r36s-work`:

```bash
docker run --rm -v nfsu2-r36s-work:/work -v /mnt/d/r36h/nfsu2/source/nfsu2-recompiled-r36s:/src nfsu2-r36s-build bash -c 'rm -rf /work/host-v10 && GUEST_DIR=/work/guest-v10 NFS_EXE_VARIANT_H=/work/nfsu2-v10/src/recomp/gen/nfs_exe_variant.h OUT=/work/host-v10 bash /src/ports/r36s/build_cross.sh && cp /work/host-v10/package/nfsu2.aarch64 /src/build/r36s/nfsu2-v10.aarch64 && cp /work/host-v10/package/nfsu2.aarch64.debug /src/build/r36s/nfsu2-v10.aarch64.debug && sha1sum /src/build/r36s/nfsu2-v10.aarch64 | cut -d" " -f1 > /src/build/r36s/nfsu2-v10.aarch64.sha1'
```

* If adding a **newly wrapped** lifted function to `WRAP_V10` in `ports/r36s/build_guest_vm.sh`, re-run `build_guest_vm.sh` inside `nfsu2-r36s-build` first so its definition is renamed to `sub_XXXXXXXX_orig`. Functions already in `WRAP_V10` only need the fast relink above.
* On the active `develop` branch with `hud_half.c` car-detail wraps (`sub_0048AC80`, `sub_00616060`, `sub_00620860`), use `GUEST_DIR=/work/guest-v10-cardetail` and `OUT=/work/host-v10-cardetail` (`/work/guest-v10` lacks those renamed `*_orig` symbols and fails at link time).
* When linking the `develop` branch against a copy of `/work/guest-v10`, copy `recomp_0017.o` and `recomp_0022.o` from `/work/guest-v10-develop` (otherwise `ld` fails on duplicate/undefined `sub_0050CEF0` / `sub_005535F0`).
* When deploying a freshly relinked `nfsu2-v10.aarch64` for end-user play (outside clean upstream performance PRs), copy it to `ports/nfsu2/nfsu2.aarch64.v10` and apply all 4 downstream patchers (`patch_subtitles.py`, `patch_video.py`, `patch_gps.py`, `patch_attract.py`), then `--verify`. Instruction-sequence patchers on relinked binaries must mask PC-relative `adrp`/`add` relocation immediates (e.g., `patch_video.py` Patch 5A masks `words 15, 16, 37, 38` in `sub_006FFAA7`) because every relink shifts `.bss`/`.data` offsets.
* When adding new launch env vars (`nfsu2.cfg` / `NFSU2_REGISTRY`), keep `ports/NFSU2.sh`, `source/nfsu2-recompiled-r36s/ports/r36s/package/NFSU2.sh`, and `tools/nfsu2_thai/NFSU2_Settings.sh` aligned so user TUI toggles remain consistent with launcher exports.
* **Single-File Guest Re-Wrap Gotchas:**
  * When cloning a cached guest dir via `cp -al`, always `rm -f` destination `.wrap.c` and `.o` **before** `cp`/`sed -i` so hardlinked source directories remain intact.
  * `.flags` in `/work/guest-v10-*` **already starts with `aarch64-linux-gnu-gcc`**. Invoke `$FLAGS -c <file> -o <out>` directly — never prefix with `$CC`.
  * `.flags` in `/work/guest-v10-*` contains literal `ROOT` and `PCRECOMP` placeholders — expand with `sed -e "s|ROOT|/work/nfsu2-v10|g" -e "s|PCRECOMP|/work/pcrecomp|g" "$G/.flags"` before invoking `$FLAGS -c`.
* **Develop Branch Patchers:** On relinked `develop` builds (which already wrap `sub_0050CEF0` / `sub_005535F0` natively), do not run `patch_subtitles.py` (it fails to locate the lifted branch); deploy `nfsu2-v10.aarch64` directly.
* When committing in `source/nfsu2-recompiled-r36s`, if `git commit` reports `Author identity unknown`, read the branch author via `git log -n 1 --format="%an <%ae>"` and pass `-c user.name=... -c user.email=...`.

## 2a. Frame-Rate Cap & VP6 Intro Invariant (`guest_runtime.cpp` / `widescreen.c`)

* Host frame pacing (`frameLimit` in `guest_runtime.cpp`) supports `15..240 FPS` (e.g. `20 FPS` for `3:3` VSync on the 60 Hz R36H panel).
* **Critical Invariant:** Always clamp the value passed to `nfs_widescreen_set_frame_rate()` to **`>= 30`** (`std::max(30u, frameLimit)`). Writing `1/20 s` into guest `0x007875BC` (`video mode frame time`) breaks VP6 substep timing (`0x00579DAE`) and crashes immediately at `blank.vp6` during intro boot.

## 2b. VP6 Cutscene & GLES Async Texture Invariants

* **GLES `GetDesc()` Pool/Usage Preservation (`d3d9_gles_resources.h` / `d3d9_gles.cpp`):** `GLTextureObject` must store the actual `usage` and `pool` passed to `CreateTexture()` and return them from `IDirect3DSurface9GLES::GetDesc()`. Hardcoding `Pool = D3DPOOL_DEFAULT` / `Usage = 0` causes `rt::textureLockAsync()` to reject every uncompressed texture (including `MovieTexture`), falling back to synchronous `kind3/m19` & `m20` (`sync ~6.6 ms/frame`).
* **Async Texture Re-Lock Invariant (`d3d9_render_thread.inc` `textureLockAsync`):** Never drop the `!fresh && !(flags & D3DLOCK_DISCARD)` → synchronous fallback. The async guest buffer does not hold the texture's current pixels, so read-modify-write re-locks (car skin vinyl & custom rim compositing) render blank/stock. Only exempt `D3DPOOL_DEFAULT + D3DUSAGE_DYNAMIC` streaming textures (MovieTexture relocks with `Flags=0`). Regression check: vinyls + custom rims visible in Garage; quick A/B with `export NFSU2_ASYNC_TEX=0`.
* **On2 VP6 6.1.0.5 Indirect Kernels (`overrides.c`):** All core VP6 block kernels (`0x8B9C54..0x8B9EAC`: `IDctSlow/10/1`, `ReconIntra`, `ReconInter`, `ReconInterHalfPixel2`, `ReconBlock`, `FilterBlock2d`, `FilterBlock2dBilid`, `ClearSysState`) are called through `RECOMP_ICALL` (no guest `.o` rebuild needed when added to `k_overrides[]`) and sit at exact `+0x2B0` offset in `v12` (verify against `ports/nfsu2/nfsu2.aarch64.v12`).
* **VP6 Bit-Exact Quirks:** `IDctSlow` (`0x0071D757`) truncates each 1D row pass output to `(int16_t)` before the column pass (`+ 8 >> 4`). `ReconInterHalfPixel2` (`0x0071D216`) uses truncating average `(ref1 + ref2) >> 1` (`vhadd_u8`, **not** `vrhadd_u8`).
* **VP6 Native Frame Rate:** Retail NFSU2 `.vp6` cutscenes (`FMVOpening.vp6`, `Scene01.vp6`, `PSA.vp6`, `ealogo.vp6`) are `512x512` at `25.00 FPS` (`819175/32767`). Verify via `ffprobe` on R36H when interpreting `[NFSU2 HITCH]` periodicity (every 6 frames under 30 FPS cap = `25/30` sync cadence).

## 2c. v10 Localization, Subtitle & Cross-Target Wrap Invariants (`guest_runtime.cpp` / `overrides.c`)

* **Language ID vs. Region/SKU ID (`0x007FCA00` vs. `0x00864F24`):** On US retail v1.0 `SPEED2.EXE`, guest `0x007FCA00` holds the active **Language ID** (`0x0B` = Thai, set at `0x005B76BD`), whereas `0x00864F24` (read by `sub_005706C0`) holds the **Region/SKU ID** (always `0` on US v1.0). Auto-detecting active language (e.g. `NFSU2_SUBTITLES` auto-thai mode) must read `MEM32(0x007FCA00u)`, while checking whether `sub_005535F0_orig()` runs its native subtitle branch must match `MEM32(0x00864F24u)`.
* **R36S v10-Only Wraps in Shared Files (`overrides.c`):** `src/runtime/overrides.c` is compiled by both R36S (`build_cross.sh`) and Android (`android/app/src/main/cpp/CMakeLists.txt`), for both `v10` and `v12`. Guard any R36S v10-only wrapped `sub_XXXXXXXX` definitions with `#if defined(NFS_R36S) && (NFS_EXE_VARIANT == NFS_EXE_V10)` and append them to `WRAP` in `ports/r36s/build_guest_vm.sh` only when `exe_variant.py current` is `v10` so `v12` and Android builds never fail.

## 2d. GLES `ps_1_x` Shader & Mali-G31 Invariants (`d3d9_gles`)

* **`ps_1_x` `D3DTTFF_PROJECTED` (`d3d9_gles.cpp` / `d3d9_gles_shaders.h`):** NFSU2 sets `D3DTSS_TEXTURETRANSFORMFLAGS = D3DTTFF_PROJECTED` (`0x100`, without `D3DTTFF_COUNT*`) on `ps_1_x` stages `1`, `2`, and `3` (headlight cookie projection and screen-space planar road reflection). Do not handle `D3DTTFF_PROJECTED` only in `ffpPixelSource()`; encode 2 bits per stage at `kProjShift = 20` (stages `0..5`: `0=off`, `1=.w`, `2=.z`, `3=.y`), skip cube map stages (`!(key & (1u << s))`), and rewrite `texture2D(ps_sN, ps_tN.xy)` to `texture2D(ps_sN, ps_tN.xy / max(ps_tN<q>, 1e-5))`. (Merged in `develop` as `0d4e6e5`; standalone PR branch `fix/ps1-projected-textures` at `5a011d3`.)
* **Dump Compiled GLSL Before Speculative Shader Tweaks (`NFSU2_DUMP_SHADERS=1`):** When diagnosing missing lighting, broken reflections, or visual artifacts across all presets (`potato`/`balanced`/`quality`), add `export NFSU2_DUMP_SHADERS=1` temporarily to `/roms/ports/nfsu2/nfsu2.cfg` and inspect the paired `VS` + `PS` GLSL outputs in `log.txt` before rebuilding test toggles (e.g. `NO_RGB565` or `FS_HIGHP`). Remove the export after capturing the log.
* **Mali-G31 `r13p0` Extension Check:** Even though `strings /usr/lib/aarch64-linux-gnu/libmali.so` contains `GL_EXT_texture_filter_anisotropic`, the live OpenGL ES 3.2 `r13p0` context on R36H does not expose it (`aniso=0.0`). Always verify driver extensions from runtime `[D3D9 GLES] caps:` logs rather than binary string scans.
* **Potato Mode (`NFSU2_POTATO >= 2`) `GL_TEXTURE_BASE_LEVEL` Exemption (`d3d9_gles.cpp` `applySamplerParams`):** Always exempt both alpha-tested draws (`m_rs[D3DRS_ALPHATESTENABLE] && m_rs[D3DRS_ALPHAFUNC] != D3DCMP_ALWAYS`) and projective stages (`stage < kMaxTSS && (m_tss[stage][D3DTSS_TEXTURETRANSFORMFLAGS] & D3DTTFF_PROJECTED) != 0`) from `maxDim=32`/`8` mipmap clamping. Otherwise foliage turns into solid dark rectangles and headlight cones/road reflections vanish. Verified on R36H with `potato_3` (`8px` textures) + `NFSU2_HALF_REFLECT=static` (~28–30 FPS).
* **Diagnose Fog/Draw Artifacts with `NFSU2_TRACE_FRAME` Before Speculative Edits:** Export `NFSU2_TRACE_FRAME=<present_index>` (e.g. `1200`) temporarily in `nfsu2.cfg` (no rebuild required) to print `fog=0/1`, `table/start/end/density`, and `color=%08lx` for every draw call in that frame. Remove the export from `nfsu2.cfg` after capturing `log.txt`.
* **Culled Horizon Gap Black Silhouettes (`d3d9_gles.cpp` `Clear()`):** Sharp flat `#000000` shapes behind fog/signs when `NFSU2_DRAW_DIST` / `NFSU2_DRAW_BUDGET` culling is active are raw `Clear()` color peeking through culled terrain/horizon gaps (unaffected by `NFSU2_POTATO=0` or forcing fog on `fog=0` opaque draws). Fix with zero FPS cost by caching the last non-zero `D3DRS_FOGCOLOR` (`g_lastFogColor`) and replacing `(clearCol & 0xFFFFFFu) == 0` on the main backbuffer (`!m_rtFlip`) when `nfs_effective_draw_dist() > 0.0f`.

## 2e. Non-Player Car Rendering & LOD Invariants (`hud_half.c` / `native_scene.c`)

* **Car Render Dispatch & Classification (`v10`):**
  * `sub_00631450` walks the `CarRenderConn` doubly-linked list at `0x00890080` (`CarRenderInfo*` at `[conn + 0x554]`). Only apply reductions when `GameFlowState` (`0x008654A4`) is `6` (In-Game/Racing) and `nfsGuestDriving()` is true.
  * **Player 1/2:** `[conn + 0x18]` equals `M32(0x008900B4)` or `M32(0x008900B8)` — always return level `0`.
  * **Traffic:** `[ [conn + 0x14] + 0x4 ] == 3` dispatches to `sub_00616060` (`recomp_0034_part_000.c`, ~4–6 models: body + 4 wheels). Use `NFSU2_TRAFFIC_MAX_MODELS=6` (`Optimized`) to keep all 4 wheels intact while disabling shadow/envmap/lighting/headlights (`3` drops the rear-left wheel at some angles with `<0.3 FPS` gain).
  * **AI Racers:** dispatch to `sub_00620860` (`recomp_0034_part_001.c`, up to ~28 models at LOD A) with `typeId == 2` and `p18 == 0` (URL/Circuit AI also have a non-null `p1c` with stride `0x1F0`). Traffic car assets are **not loaded** in closed-track races (`traf=0`, `MemAvailable ~127 MB`), so dummy-swapping traffic onto AI racers only works in Free Roam.
* **Prefer `eView::GetPixelSize` Clamping (`sub_0048AC80`) Over `model` Index Filtering:**
  * Filtering `sub_005C5600` to 1 model for close-up AI racers fails because `idx=0` at LOD A is `BASE`/interior/roof cage (`solids=10..11`), while exterior body panels follow at `idx=1..4` and wheels at `idx=8..13`.
  * Wrap `sub_0048AC80` (`recomp_0009.c`), call `sub_0048AC80_orig()` first (preserves behind-camera culling `g_eax == 0`), and clamp `g_eax` to `NFSU2_AI_LOD_PX` (e.g. `15`) only when rendering an AI racer. This forces the car's own low-poly mesh with all 4 wheels intact (`23` → `0.3–0.6` models/AI car, **28.5–29.6 FPS** in URL Race on R36H).
* **TUI & Visual Notes:**
  * `NFSU2_Settings.sh` deploys flat to `/roms/tools/NFSU2_Settings.sh` on R36H.
  * **Potato Building LOD & Fog Coupling (`native_scene.c` / `world_cull.c`):** For `NFSU2_POTATO > 0`, reuse `d2` from `pixelSize(..., double* outD2)` (no extra `sqrt()` or `dx/dy/dz` math) and select `info + 0x34` (with `0x38` fallback) when `d2 <= (D + rad)^2`, else `info + 0x38`. Update `D = effDist * 0.60f` once per `sceneWalk()` (matches the `0.60 * effDist` fog fade-in in `d3d9_gles_shaders.h`; supports `NFSU2_POTATO_NEAR_DIST` override and `{0, 80, 55, 35}` fallback when `effDist <= 0`). Keep `world_cull.c` auto-scale smoothed (`minDist = 80.0f`, shrink `0.985f`, grow `1.01f`) to prevent fog breathing. Verified at **28.2–29.6 FPS** on R36H.
* **Player Car LOD, Combined Hotkey & OSD Toast (`hud_half.c` / `main.cpp` / `d3d9_gles.cpp`):**
  * `NFSU2_PLAYER_LOD_PX` uses the same `sub_0048AC80` clamp as `NFSU2_AI_LOD_PX` via `g_inPlayerCarRender`, strictly gated on `GameFlowState == 6 && nfsGuestDriving()` (Garage/Customization/Frontend stay `FULL`). Default is `0` across all presets.
  * On R36H (`GO-Super Gamepad`, `a:b0,b:b1,y:b2,x:b3`), physical **X (Top / `b2`)** maps to `SDL_CONTROLLER_BUTTON_Y`. `Select + X` calls `nfs_cycle_player_lod_px()` to cycle **both** Player + AI LOD together in RAM (`0 -> 60 -> 30 -> 15 -> 0`, without modifying `nfsu2.cfg`) and displays a 2-second OSD toast via `showD3D9OsdToast()` / `drawOsdToast()` stacked beneath the FPS counter.
  * `NFSU2.sh` applies per-profile defaults when unset: `potato_1` (`AI_LOD_PX=30`, `TRAFFIC_MAX_MODELS=6`), `potato_2`/`potato_3` (`AI_LOD_PX=15`, `TRAFFIC_MAX_MODELS=6`), and `performance`/`balanced`/`quality` (`0`).
* **60 FPS Cap Benchmark & Physics Note (URL Race, 1 Player + 5 AI, `potato_1`, `Traffic=6`):**
  * Close AI: `Full/Full` = `40.1–41.7 FPS` (`445–453` draws/f), `30px/15px` = `36.4–41.9 FPS`, `60px/15px` = `42.6–46.4 FPS`, `15px/15px` = **`47.4–49.6 FPS`** (`313–331` draws/f, **+7.5–8.5 FPS**). Only `15px` drops AI models down to `0.3–0.6`/car.
  * Running with `NFSU2_FPS=60` can trigger occasional AI physics launch/rocket glitches; keep `NFSU2_FPS=30` for normal gameplay.
* **AI Shadow/Reflection Guards & A/B Toggles (`hud_half.c` / `recomp_0034.c`):**
  * Inside `sub_00620860`, `g_CarShadowEnable` (`0x00870CC0`) gates both the projected shadow (`0x006216C8` -> `sub_0060D250` when `> 1`) and the under-car shadow blob (`0x00621E83` when `!= 0`). `cdRunCarRender()` already zeroes `0x00870CC0`, `0x00870CB8` (`g_CarEnvironmentMapEnable`), and `0x00870CC8` when `level >= 1` (`NFSU2_AI_LOD_PX > 0`).
  * `NFSU2_AI_SHADOW=0|1` and `NFSU2_AI_REFLECT=0|1|low` (`low` clamps `<= 1`) expose independent A/B control for AI racers without altering the player car.
* **Start Grid Benchmark (`potato_1`, `NFSU2_FPS=60`):**
  * `AI_LOD_PX=30` + `STYLE=soft` = `19.4–21.7 FPS` (`767–800 draws/f`, `models=10,051`).
  * `AI_LOD_PX=15` + `STYLE=opaque_ps1` = **`27.2–27.8 FPS`** (`627–665 draws/f`, `models=488–1,292`).
* **Car LOD Tiers & Front-Priority Nearest-N AI LOD (`hud_half.c` / `sub_0048AC80`):**
  * NFSU2 cars have 4 mesh tiers (`LOD A..D`), selected by comparing `sub_0048AC80(pos, 3.0f)` pixel size against float thresholds (`0x7A66FC`, `0x7A6700`, culled below `4 px`). There is no discrete `"30 px"` mesh; `30 px` keeps higher/mid tiers while `15 px` forces the low-poly tier.
  * **Avoid draw-call hysteresis auto-LOD:** Toggling all AI cars via `frameDraws` (`580/480`) failed on R36H because normal racing sits at `513–601 draws/f`, leaving bots stuck at `15 px`.
  * Use **Front-Priority Nearest-N** instead: `NFSU2_AI_HI_LOD_COUNT` (e.g. `2`), `NFSU2_AI_HI_LOD_DIST` (`10 m`), and `NFSU2_AI_FAR_LOD_PX` (`15`). Read AI world pos from `[esp + 4]` of `sub_0048AC80` and project `(car - player)` onto camera forward `[g_ecx + 0x40] + 0x50..0x58`. Cars behind the player (`fwdDot <= 0`) get sentinel `1e30f` so they always use `farPx` and never consume top-N slots.
  * Verified on R36H (`plr=30, near=30, hiCnt=2, hiDist=10m, far=15`): Free Roam **`27.2–28.9 FPS`** (`474–574 draws/f`), Launch **`22.2–28.0 FPS`** (`581–656 draws/f`, `models=3,519 / 1,500 AI cars ≈ 2.35/car`). Synced in `ports/NFSU2.sh`, `package/NFSU2.sh`, and `tools/nfsu2_thai/NFSU2_Settings.sh` (`AI Racer Detail` submenu).

## 2f. Dynamic VBO Ring Buffer & Particle Quad Batcher Invariants (`d3d9_gles` / `hud_half.c`)

* **Mali-G31 `D3DLOCK_DISCARD` Churn (`d3d9_gles_resources.h` / `d3d9_gles.cpp`):**
  * 100% of NFSU2 dynamic VB updates (`30–100/f`, writing `~180 B` into the `96,240`-byte quad VB `0x0086B7A4`) pass `D3DLOCK_DISCARD | D3DLOCK_NOSYSLOCK` (`0x2800`).
  * Keep `NFSU2_VBO_STREAM=2` (default: 256 KB `GL_STREAM_DRAW` ring bump-allocator using `glMapBufferRange(GL_MAP_WRITE_BIT | GL_MAP_UNSYNCHRONIZED_BIT)`, 64-byte aligned cursor, bypassing the static VAO cache for `isRingStreamed()` buffers) to eliminate `glBufferData(NULL)` orphan churn (`82–100/f` → `0/f`, `bridge` wait `6–16 ms` → `0.30–0.52 ms`).
  * `NFSU2_VBO_STREAM=0` falls back to legacy `glBufferSubData`; `=1` uses per-unlock orphan + map.
* **Particle Emit vs. Quad Draw Path (`hud_half.c`, `v10`):**
  * `sub_00491E10` (`recomp_0009.c`, `ret 0xc`): main particle emitter (`spec = [emitter+0x1C]`, priority `int8 [spec+0x1F]` `0..3`, alwaysOn `uint8 [spec+0x21]`).
  * `sub_0061EEA0` (`recomp_0034_part_001.c`, `ret`): rain render pass (`NFSU2_PARTICLES_RAIN`).
  * `sub_005C0AE0` (`recomp_0029.c`, `cdecl`, 21+ inlined callers at `0x0048C620`, struct `0x58` bytes: `tex=[q+0]`, `fx=[q+4]`) + `sub_005CDE20` (`recomp_0029.c`, flush): billboard/particle quad batcher (`0x0086B7A4`, `maxQuads=1000`, stride `0x18`).
  * Even when `uniq_texfx` is only `0.9–2.8`, the engine flushes `23–29/f`. Use `NFSU2_PARTICLES_BATCH=2` (default in `NFSU2.sh` / `package/NFSU2.sh`, `0` in raw `hud_half.c`) for stable `(fx, tex)` sort+merge replay (`flushes 28.7 → 1.0`, `dyn VB 30 → 2`, **+13 FPS** on `frame=2760` bursts: `16.7 → 29.9 FPS`).
  * Per-profile defaults in `NFSU2.sh` when `NFSU2_PARTICLES_PRESET` is unset: `potato_3=off`, `potato_2=low`, `potato_1=medium`, `performance=medium`, `balanced=high`, `quality=full`.
* **In-Game Toggle Boundary (`hud_half.c`):** Do not write `0x00870CEC` (`g_ParticleSystemEnable`) or `0x00870CD0` (`g_CrowdEnable`) per frame in `nfs_reflect_on_present()` / `nfs_particles_on_present()`, and do not let `partApplyPreset()` force-enable/disable `g_ParticleSystemEnable`, `g_partRain`, or `g_partDensity=0` (`off`). Keep boot defaults in `NFSU2_REGISTRY` and let in-game Display menu toggles persist across Free Roam ↔ Race transitions.
* **Diagnostic Flag:** `NFSU2_PARTICLES_LOG=1` prints `calls/kept/skip_dens/skip_cap/skip_prio/rain_skip | quads: calls/kept/skip/flushes/adj_same/uniq_texfx` every 120 frames. Remove from `nfsu2.cfg` after testing.
* **`ParticleQuad` Struct Layout & Shared Race Icons (`hud_half.c`, `sub_005C0AE0`):**
  * `[q+0x20..0x2C]` (`R, G, B, A`) are floats in **`0.0..255.0`** (converted via `ftol` `sub_0075BC00` to `uint8`), **not** `0.0..1.0`. Always clamp boosted alpha (`NFSU2_PARTICLES_ALPHA`) to **`255.0f`** (clamping to `1.0f` renders all particles and floating race icons invisible at `1/255`).
  * `[q+0x30]` / `[q+0x34]` scale camera right/up extents (`NFSU2_PARTICLES_SCALE`, `%`).
  * `[q+0x10..0x18]` is world position used for `NFSU2_PARTICLES_NEAR_CULL` against player camera (`MF(view+0x60..0x68)` recorded in `native_scene.c` when `M32(view+0x84) == 1`).
  * **Shared Usage:** `sub_005C0AE0` also renders **floating street race event icons**. Low `MAX_QUADS` caps (e.g. `24`) can starve launch smoke (`107–219 quads/f`) or race icons; keep `MAX_QUADS=0` or `>= 48` when both must stay visible.
* **Smoke / Overdraw Style Presets (`NFSU2_PARTICLES_STYLE`, orthogonal to `NFSU2_PARTICLES_PRESET`):**
  * `soft` (`alpha=100, near=0, opaque=0`), `dense` (`alpha=150, near=1.5, opaque=0`), `opaque_ps1` (`alpha=150, near=1.5, opaque=40`), `custom`. Never override `MAX_QUADS` from `STYLE`.
  * `opaque_ps1` targets only `INVSRCALPHA` ring-streamed `stride=24` draws (`GL_BLEND` off + `ZWRITE=1` + `D3DCMP_GREATER`) so additive nitro/sparks remain unaffected. Smoke texture alpha sits around `25–115/255` (`ref=128` discards almost everything; use `ref=25..60`, default `40`).
  * `near_cull=3.0m` drops rear-tire burnout/launch smoke behind the chase camera; keep `1.5m` for `dense`/`opaque_ps1`.
* **Do Not Defer `sub_005CDE20()` Across `EndScene`:** Hooking `method 42` (`EndScene`) in `d3d9_render_thread.inc` next to `createTextureAsync` misses the actual queued path, leaving `flushes=0.0` and hiding all smoke + race icons. Always flush inside `sub_005CDE20()`.
* **Outer Repo Staging:** `ports/NFSU2.sh` is tracked despite `ports` in `.gitignore`; use `git add -u <files>` when committing outer-repo changes.
* **AI/Bot Wheel Particle Culling (`sub_00491E10` / `sub_0061F880` / `nfs_ov_physics_update`, `v10`):**
  * **Emitter Offset:** `emitter + 0x70..0x78` is world position (`m[3][0..2]`, verified via `sub_0043CE80(ebx + 0x70)`); `emitter + 0x80..0x88` is **velocity** (comparing `+0x80` against `aiPlayerPos` yields `d2 ≈ 6.9M` and drops 100% of emitters including the player's).
  * **4 Callers of `sub_00491E10`:** `sub_00492DD0` (`0x00492E4C`, world/icon emitters), `sub_00615A40` (`0x00616008`, wheel/tire particles via `sub_0061F880`/`sub_0061F920`), `sub_004330E0` (`0x004331FF`), and `sub_005DC230` (`0x005DC2E2`). In `sub_00439650`, `*(0x00890080) + idx*4 + 0x1C` is a surface/effect slot, **not** a car pointer.
  * **Preserve Race Icons & Ground Rings:** Wrap `sub_0061F880` (`recomp_0034_part_001.wrap.c`) with `g_inWheelEmitter = 1`, and apply `NFSU2_PARTICLES_AI` / `AI_DIST` culling **only** when `g_inWheelEmitter && !(g_partAlwaysOn && alwaysOn)`.
  * **Side-by-Side Bot Culling (Voronoi Nearest-Car):** Always install `ov_put(0x005B6FF0u, nfs_ov_physics_update)` on `v10` (keep physics scaling gated on `aiRate >= 2`) to track `aiPlayerPos` (`cls == 1`) and `g_botTrack[24]` (`cls == 2..4`) from frame 1. In `sub_00491E10`, treat an emitter as bot-owned if `d2 > plrRadiusSq` (`3.0 m`) **or** any active bot satisfies `bd2 < d2`.
* **Smoke vs. Race Icon Identification & Per-`(tex, fx)` `MAX_QUADS` (`hud_half.c`, `sub_005C0AE0`):**
  * `[NFSU2 PARTICLE TEX]` on R36H proved that **tire/launch smoke** accounts for `~92.7%` of quads (`cnt=51,950`), is **1:1 square** (`avgSz=(sx, sx)`), and bursts up to `178 quads/f`, whereas **floating street race event icons** are **2:1 non-square** (`avgSz=(2.86, 1.43)` / `(3.01, 1.51)`, low volume).
  * `M32(tex + 4)` is always `1` and `fx` is a dynamic guest heap pointer — **never hardcode `fx` addresses**.
  * `NFSU2_PARTICLES_MAX_QUADS` tracks counts **per-`(tex, fx)` per frame** (`NFSU2_QCAP_SLOTS=32`) and exempts non-square billboards (`|sx - sy| > 0.05 * max(sx, sy)`). Verified on R36H with `MAX_QUADS=32` (`44%` of launch smoke bursts skipped, `flushes=0.7`, race icons and ground rings 100% intact).
* **Rain Render Gate (`ports/NFSU2.sh` / `sub_0061EEA0`):**
  * `ports/NFSU2.sh` hardcodes `g_RainEnable=0` in `COMMON=` for every preset (override via `NFSU2_REGISTRY_EXTRA="...;g_RainEnable=1"`). Inside `sub_0061EEA0`, the engine checks `GameFlowState == 6` (`0x8654A4`) and calls `sub_00570ED0(MEM32(0x865154))` to decide whether weather emits rain.

## 2g. Rain System, `StretchRect` & Lens Drop Invariants (`hud_half.c` / `d3d9_gles` / `d3d9_render_thread.inc`)

* **Rain Entry Gate (`sub_005CB13B` -> `sub_0061EEA0`, `v10`):**
  * `sub_005CB13B` calls `sub_0061EEA0(view->mRain)` only when `GameFlowState` (`0x008654A4`) is `6` **and** `g_ParticleSystemEnable` (`0x00870CEC`) is non-zero. Enabling `g_RainEnable=1` alone on `potato_1` leaves rain inactive unless `NFSU2_PARTICLES=1` is also set.
  * Inside `sub_0061EEA0` / `sub_00613730`: `0x007FAA50` is `Rain::Enabled` (defaults to `1`); when `0x008A1D38` is non-zero, `sub_00613730` loads `*(float*)0x00803968` into `[rain + 0x1F0]` and computes `activeDrops = 400 - (1.0 - intensity) * 400` in `[rain + 0x1F4]`.
  * `NFSU2_FORCE_RAIN=0|1` forces rain on for testing; `NFSU2_RAIN_DENSITY=0..100` scales `0x00803968` and clamps natural rain intensity/drop count. Diagnostic `[NFSU2 RAIN]` prints with `NFSU2_PARTICLES_LOG=1`.
* **Black Lens Raindrops & `sync=1.0` Stall (`StretchRect`, `kind2/m34`):**
  * While raining, NFSU2 calls `IDirect3DDevice9::StretchRect` (`BB 640x480 -> dst tex 640x480`) every frame for camera-lens raindrop refraction. Leaving `StretchRect` as a no-op stub renders solid black raindrops on glass and causes a `sync=1.0` stall (`bridge ~1.1–10.1 ms/f`).
  * Keep the real `glCopyTexSubImage2D` implementation in `ports/r36s/d3d9_gles/d3d9_gles.cpp` (toggle: `NFSU2_STRETCH_RECT=0|1`) and async `case 34` deferral in `android/app/src/main/cpp/d3d9_render_thread.inc` (toggle: `NFSU2_ASYNC_STRETCH=0|1`, drops `sync` to `0.0`).
  * Use `NFSU2_STRETCH_RATE=4` (1/4 frame divider, keeps the previous copy valid so drops never turn black) to cut Mali-G31 tile-flush cost (`bridge present` `2.4–8.4 ms` → `0.42–0.78 ms`).
* **`NFSU2.sh` Per-Preset Export Order & R36H Baseline (`feat/rain-opt`):**
  * `NFSU2.sh` runs `for v in ... export $v` **before** `COMMON=`/`PROFILE=`. Any per-preset default assigned later (such as `NFSU2_RAIN_DENSITY` / `NFSU2_STRETCH_RATE`) must be explicitly re-exported after the `case "$NFSU2_GRAPHICS"` block.
  * `g_RoadReflectionEnable=1` adds only `~1.5 FPS` on Mali-G31. Verified on R36H (`potato_1`, `NFSU2_FPS=60`): `NFSU2_RAIN_DENSITY=30` (`121` drops) + `NFSU2_STRETCH_RATE=4` + `g_RoadReflectionEnable=1` = **`27.3–33.5 FPS` (~30.8 FPS avg)**, `sync=0.0`, transparent refractive drops.
  * Preset defaults in `NFSU2.sh`: `potato_1` (`Rain=1, RoadRefl=1, DENS=30, RATE=4`), `potato_2|3` (`Rain=0, RoadRefl=0, DENS=0`), `performance` (`Rain=1, RoadRefl=0, DENS=30, RATE=4`), `balanced` (`Rain=1, RoadRefl=0, DENS=50, RATE=4`), `quality` (`Rain=1, RoadRefl=1, DENS=100, RATE=4`).

## 2. Bit-Exact Native C Porting from Lifted Code (`native_scene.c` / `native_math.c` / `world_cull.c` / `fx_cache.c`)

1. **Extract Lifted C Source from Docker Volume:**
   Inspect the exact lifted C code in `/work/guest-v10/recomp_*.wrap.c` (or `/work/nfsu2-v10/src/recomp/gen/recomp_*.c`) rather than guessing from x86 assembly alone. Always quote globs inside `bash -c '...'` and use `grep -nE` + `awk` (~3–5s; avoid Python regex scans over all `recomp_*.c`, which time out):
   ```bash
   docker run --rm -v nfsu2-r36s-work:/work nfsu2-r36s-build bash -c 'grep -nE "^void sub_005BC940\(" /work/nfsu2-v10/src/recomp/gen/recomp_*.c'
   docker run --rm -v nfsu2-r36s-work:/work nfsu2-r36s-build bash -c 'awk "/^void sub_005BC940\(void\)/,/^}/" /work/nfsu2-v10/src/recomp/gen/recomp_0030.c'
   ```
2. **Match x87 Double-Precision Order & FPU Status Flags:**
   - Lifted x87 arithmetic operates in `double` precision and rounds to `float` only on `fstp dword ptr`. Preserve exact operand grouping (e.g., `(dx * dx + dz * dz) + dy * dy`).
   - Translate `FPU_CMP(a, b)` + `fnstsw ax` patterns accurately:
     - `test ah, 0x41; jne` (`C3 | C0`): branches when `!(a > b)` (`a <= b` or NaN).
     - `test ah, 0x01; jne` (`C0`): branches when `!(a >= b)` (`a < b` or NaN).
     - `test ah, 0x05; jp` (`C2 | C0` even parity): branches when `a >= b` or NaN; falls through only when `a < b`.
3. **Write-Log Verification Invariant (`NFSU2_NATIVE_SCENE=2`):**
   - Record all heap/global writes via `W32(addr, val)`.
   - Before calling `sub_XXXXXXXX_orig()`, save `const int nl = nlog; undoLog(); nlog = -1;` so nested calls inside `*_orig()` do not touch `wlog`, then call `checkLog(k, nl)`.
   - Compare output cursors (e.g. `M32(view + 0x4C)`, `M32(0x82DA5C)`) after `*_orig()` to catch false-cull early exits where native code wrote 0 entries (`nl == 0`) while `*_orig()` wrote an entry.
4. **D3DX Effect Setup & `CommitChanges` Invariants (`fx_cache.c` / `world_cull.c` / `NFSU2_NATIVE_SETUP=2`):**
   - **Disable Secondary Fast-Paths During Verify (`mode == 2`):** Gate `ov_fx_method()` native `Set*` shortcuts (`overrides.c`) and lazy `CommitChanges` (`hud_half.c`) on `nfs_fx_setup_mode() == 1` so `=2` verifies against authentic lifted D3DX execution.
   - **Post-Loop `_controlfp` Restore in `CommitChanges`:** `guestApply` (preshader VM `sub_00664743`) can set bit `0` of `[fx + 0x118]` *during* the dirty loop. Always check `M8(fx + 0x118) & 1` after the loop (and when `n == 0`), restore `g_fpu_cw` matching CRT `_controlfp([fx + 0x114], 0x30000)` (`g_fpu_cw = (g_fpu_cw & 0x1C3Fu) | pcBits`), and clear `M32(fx + 0x118) &= ~1u`. Save/restore/compare `g_fpu_cw` in the verify harness.
   - **Device-Call Capture Comparison (`naOf`):** When comparing captured D3D9 device calls between native and lifted runs, only compare arguments `1 .. naOf(method) - 1` (e.g., `SetTexture` method `65` and `SetRenderState` method `57` have 3 args `a[0..2]`; comparing `a[3]` reads stale guest stack words from lifted `RECOMP_ICALL`).
5. **R36S Threaded `Present` Hook & Potato Mode Invariants:**
   - With `NFSU2_RENDER_THREAD=1` on R36S, `Op::Present` executes in `android/app/src/main/cpp/d3d9_render_thread.inc` rather than `d3d9_bridge.cpp`. Any per-frame hook or divider (such as `nfs_reflect_on_present()`) must be called in both `d3d9_render_thread.inc` and `d3d9_bridge.cpp` or it will never tick on hardware.
   - For car cubemap throttling (`NFSU2_HALF_REFLECT`), only gate cubemap schedule table `0x7FEEA0`; never skip `view4 + 8` (`L_005CA805`), which jumps to `L_005CB7BB` and skips the entire main world view.
   - In `d3d9_gles.cpp` (`prepareDraw`), classify 2D/UI draws as `is2DUI = hasPositionT || (upData != nullptr) || !m_rs[D3DRS_ZENABLE]` before clamping `GL_TEXTURE_BASE_LEVEL` (`NFSU2_POTATO >= 2`); checking `hasPositionT` alone breaks the rotating minimap, World Map roads, and loading backgrounds.
   - In `native_scene.c`, gate the `potato_3` `vflags & 0x1800u` skip on `M32(0x00870CB8u) == 0u` so `Car Reflection` (`NFSU2_CAR_REFLECT=1`) can still render cubemaps when enabled.

## 3. R36H Deployment & Benchmark Runbook

1. **Passwordless SSH/SCP (`ssh r36h`):**
   - The Linux host `~/.ssh/config` has `Host r36h playos playos.local 192.168.1.47` configured with ED25519 key auth (`ark`), static IP on `svvv_5g`, `avahi-daemon` (`playos.local`), and Wi-Fi Power Save disabled.
   - If `ssh r36h` (`192.168.1.47`) fails with `No route to host`, fall back to `ssh ark@playos.local` (mDNS) before running `setup_playos_net.py`.
   - If `ssh ark@playos.local` fails with `Connection timed out` or `No route to host`, run `ping -c 2 -W 2 playos.local` first to wake ARP/Wi-Fi before retrying or falling back to `setup_playos_net.py`.
   - If playOS is freshly flashed/reinstalled or `ssh r36h` fails, run `python3 /mnt/d/r36h/nfsu2/setup_playos_net.py` once to auto-discover the device and re-apply all network/SSH settings.
2. **Deploy & Verify via `scp` / `ssh r36h`:**
   - Back up `/roms/ports/nfsu2/nfsu2.aarch64.v10` to `.bak_stock` once before overwriting both `nfsu2.aarch64.v10` and `nfsu2.aarch64`.
   - **Fast Wi-Fi Binary Transfer:** Prefer `gzip -1 -c ports/nfsu2/nfsu2.aarch64.v10 | ssh r36h 'gunzip > /roms/ports/nfsu2/nfsu2.aarch64.v10.new && ...'` (~11s for 84 MB) instead of raw `scp` (which frequently stalls over R36H Wi-Fi).
   - If the game may be running (`ETXTBSY`), upload via `nfsu2.aarch64.v10.new`, `chmod 755`, then atomically `mv -f` to `nfsu2.aarch64.v10` and `cp -f` to `nfsu2.aarch64`.
   - For verification runs, append `export NFSU2_NATIVE_SCENE=2` (check `[NFSU2 SCENE] verify: ... 0 bad`) or `export NFSU2_NATIVE_SETUP=2` (check `[NFSU2 SETUP] verify: ... 0 bad`) to `/roms/ports/nfsu2/nfsu2.cfg`.
   - For timing / A/B runs, append `export NFSU2_SCENE_TIMING=1` or `export NFSU2_SETUP_TIMING=1` (with `NFSU2_NATIVE_SETUP=1` vs `0`) and check `[NFSU2 SCENE] timing` / `[NFSU2 SETUP] timing`.
   - Always remove temporary `export NFSU2_*` lines from `/roms/ports/nfsu2/nfsu2.cfg` via `sed -i` immediately after pulling `log.txt`.
