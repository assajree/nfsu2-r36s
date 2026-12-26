# NFSU2 R36H — `dialog` TUI & Graphics Tuner UX Invariants

## 1. R36H 640×480 Console Budget & `dialog` Styling (`Lat7-TerminusBold20x10`)
- Terminal `/dev/tty1` on R36H with `TerminusBold20x10` is **64 columns × 24 rows**.
- Keep `dialog --menu` width `<= 62` and height `<= 20` so boxes fit cleanly without clipping.
- **2-Column Main Menu (`NFSU2_Graphics.sh`)**: Use `<tag>` for the setting name and `<item>` for the current value (no `1..N` numbering, no `--no-tags`, and no `--colors` `\Z` escapes). Export a temporary `DIALOGRC` setting `tag_color`, `tag_selected_color`, `tag_key_color`, and `tag_key_selected_color` equal to `item_color` / `item_selected_color` so left/right columns share uniform, clean text colors.
- **1-Column Submenus**: Pass `--no-tags` to hide internal config keys (`potato_1`, `0..3`, `default`), and omit meaningless internal numeric suffixes like `(0)`, `(1)`, `(2)`, `(3)` from user-facing labels.
- **Scrollable Preset Confirmation (`dialog --textbox`)**: Use `--exit-label "OK"` (left, rc `0`) and `--extra-button --extra-label "Exit"` (right, rc `3` -> `exit 0`; `ESC` rc `255` returns to the preset list) so bottom buttons match the global `OK` / `Exit` standard while preserving D-pad scrolling.
- **Uniform 2-Button Standard (`OK` / `Exit`) & In-List `Back` Item**:
  - Every `dialog --menu` (main menu, submenus, leaf pickers) uses **only** `--ok-label "OK" --cancel-label "Exit"` with no `--extra-button`.
  - Append a `Back` item at the **bottom** of every submenu and leaf picker with **no trailing description text**: `"Back" ""` (tagged menus) or `"__BACK__" "Back"` (`--no-tags` menus). On `main_menu`, append `"Exit" ""` at the bottom.
  - Because `playfe` (`swap_ab=false`) maps physical button `A` to `ESC` (`rc == 255`) and `B` to `Enter` (`rc == 0`), trigger `exit 0` **only on `rc == 1`** (bottom `< Exit >` button) in submenus/pickers; treat `rc == 255` (`A` / `ESC`) and in-list `Back` as returning one level up. On `main_menu` (no parent), both `rc == 1` and `rc == 255` call `exit 0`. For subshell pickers (e.g., `pick_button()`), return `2` for Exit (`rc == 1`) and `1` for Back (`rc == 255` or `Back`) so the parent shell calls `exit 0`.
- **Keep Native `dialog` (No Custom Wrap-Around)**: `dialog 1.3-20250116` on R36H has no built-in wrap-around flag. Do not replace `dialog --menu` with a custom curses/ANSI wrap-around widget; keep native `dialog` for simplicity.

## 2. Graphics Tuner Menu Structure & Pure Preset Switching (`NFSU2_Graphics.sh`)
- Expose all tunable graphic options directly on the flat main menu (no separate `Performance Trade-offs` submenu) and keep the `Confirm Graphics Preset` preview 1:1 aligned in naming and order (`Resolution`, `Draw Distance`, `Texture Size`, `Texture Filter`, `World Detail`, `Car Detail`, `Car Reflection`, `Car Headlights`, `Roadside Crowd`, `Particles`, `Shadows`, `Car Lighting`, `Road Reflect`).
- Map internal `NFSU2_GRAPHICS` IDs to friendly `GFX_LABEL` names (`Potato`, `Anime`, `PS1`, `Lite`, `Fast 30 FPS`, `Balanced`, `High Quality`) across the main menu, backtitle, preview, and completion dialog.
- Selecting and confirming a `Graphics Profile` **must clear all graphic override keys** (`NFSU2_POTATO`, `NFSU2_POTATO_NEAR_DIST`, `NFSU2_TOON`, `NFSU2_TOON_STYLE`, `NFSU2_TOON_WORLD`, `NFSU2_OUTLINE`, `NFSU2_OUTLINE_WIDTH`, `NFSU2_DRAW_DIST`, `NFSU2_DRAW_BUDGET`, `NFSU2_RENDER_SCALE`, `NFSU2_CAR_REFLECT`, `NFSU2_HALF_REFLECT`, `NFSU2_HEADLIGHTS`, `NFSU2_CROWD`, `NFSU2_PARTICLES`, `NFSU2_DISTANT_AI_*`, plus `g_CarLodLevel`, `g_WorldLodLevel`, `g_TextureFiltering`, `g_CarShadowEnable`, `g_CarLightingEnable`, `g_RoadReflectionEnable` in `NFSU2_REGISTRY_EXTRA`), preserving only `NFSU2_FPS` and `NFSU2_LANG`.
- **Non-Zero Preset Default Override Guard (`anime`):** When a graphics preset supplies non-zero defaults in `NFSU2.sh` (e.g. `anime` sets `NFSU2_TOON=3`, `NFSU2_OUTLINE=2`), choosing `Off (0)` in `NFSU2_Settings.sh` must explicitly write `=0` via `set_cfg_key` (not `del_cfg_key`), otherwise the launcher re-applies the preset's non-zero default on next boot.
- Never expose mutually overriding knobs (`Draw Distance` vs `Draw Call Budget`) as separate menus; combine them into `Draw Distance` where `Fixed` sets `NFSU2_DRAW_BUDGET=0`.
- Do not enable `NFSU2_DISTANT_AI_RATE` in Potato presets or expose `Distant AI Throttle` in `NFSU2_Graphics.sh` (throttling AI controllers causes corner overshoots, wall crashes, and reverse loops).

## 3. R36H Deployment & Launcher Service Policy
- On `playos.local`, `/roms/tools/NFSU2_Graphics.sh` and `/roms/00_tools/NFSU2_Graphics.sh` are symlinked to the same file; uploading to `/roms/tools/NFSU2_Graphics.sh` updates both.
- On `playos.local`, `/roms/tools/NFSU2_Settings.sh` and `/roms/00_tools/NFSU2_Settings.sh` share the same file (same inode); uploading to `/roms/tools/NFSU2_Settings.sh` updates both.
- If SSH alias `r36h` / `playos.local` times out due to a stale IP in `~/.ssh/config`, ping `playos.local` for the live IP and connect with `ssh -F /dev/null ark@<ip>`.
- Always assign `GAMEDATA="$(resolve_gamedata "$NFSU2_DIR")"` after resolving `NFSU2_DIR` (since `resolve_gamedata` echoes the path); leaving `GAMEDATA` unset turns `MOVIES_DIR` into `/MOVIES` and falsely reports `Intro Movies: Deleted`.
- In `ports/NFSU2.sh`, do not stop or restart background services (`smbd`, `nmbd`, `filebrowser`) on launch/exit; keep only CPU/GPU/DMC `performance` governors and `vm.swappiness=10`.

## 4. In-Game Settings Boundary (No Per-Frame Runtime Overrides)
- **Never override in-game toggles from runtime hooks or presets**: Any graphic option that can already be toggled in the in-game Display menu (e.g., `g_ParticleSystemEnable` at `0x00870CEC`, `g_CrowdEnable` at `0x00870CD0`, `Rain`) must remain under in-game menu control after boot.
- **Boot-time seeding only**: Use `NFSU2_REGISTRY` (in `NFSU2.sh`) strictly as the initial boot value; never overwrite those globals every frame in `nfs_reflect_on_present()` / `nfs_particles_on_present()` (`partOvr`, `crowdOvr`, `g_partForceEnable`), otherwise changes made in Free Roam or a Race revert on the next scene transition.
- **Preset scope**: Runtime presets such as `NFSU2_PARTICLES_PRESET` must only tune supplemental parameters not exposed by the in-game UI (e.g., `density`, `max_frame`, `batch`, `scale`, `alpha`, `near_cull`, `opaque`, `AI cull`) when the feature is enabled in-game — never force-enable/disable `g_ParticleSystemEnable`, force `g_partRain=0`, or block emission with `g_partDensity=0` on `preset=off`.

## 5. `Intro Movies` Menu Policy (`NFSU2_Settings.sh`)
- Control `Intro Movies` strictly via `NFSU2_SKIP_INTRO` (`1` = `Skipped`, `0` = `Normal`) in `nfsu2.cfg` using a `dialog --menu` picker (`Skip (Fast Boot)` / `Normal (Play intro movies)`).
- Do **not** rename/delete `.vp6` files or prompt/patch `Title Attract Mode` from the `Intro Movies` menu; leave `NFSU2_ATTRACT_MODE` to its dedicated menu item.
