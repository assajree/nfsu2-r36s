#!/bin/bash
# ==============================================================================
# Tool: NFSU2 Graphic Tuner v1.1 (R36H / playOS / ArkOS)
# Description: Standalone interactive ncurses TUI to configure:
#                1. Frame Rate Limit      (20 / 30 / 60 FPS)
#                2. Graphics Profile      (ultra_performance / performance / balanced / quality)
#                3. Performance Trade-offs (Car Reflect, Distant AI, Crowd, Particles)
# Archetype: Multi-Config Interactive TUI Tool (Flat Side-by-Side)
# Standard: Native /dev/tty1 Console + gptokeyb (Zero fb0_mirror)
# UI Language: 100% Pure ASCII English (Console Font Invariant)
# ==============================================================================

# 1. Root Privilege Escalation
if [ "$(id -u)" -ne 0 ]; then
    exec sudo -E "$0" "$@"
fi

# ------------------------------------------------------------------------------
# Dynamic Location & Target Resolution (PortMaster Standard)
# ------------------------------------------------------------------------------
REAL_SCRIPT="$(realpath "$0" 2>/dev/null || readlink -f "$0" 2>/dev/null || echo "$0")"
SCRIPT_DIR="$(cd "$(dirname "$REAL_SCRIPT")" && pwd)"
SCRIPT_NAME="$(basename "$REAL_SCRIPT")"

# ------------------------------------------------------------------------------
# Environment Detection & Gamepad Input Setup (Native /dev/tty1 + gptokeyb)
# ------------------------------------------------------------------------------
IS_SSH=0
if [ -n "$SSH_TTY" ] || [ -n "$SSH_CLIENT" ] || [ -n "$SSH_CONNECTION" ]; then
    IS_SSH=1
fi

GPTOKEYB_PID=""
GPTOKEYB_BIN=""
CHOICE_TMP="/tmp/nfsu2_gfx_choice.$$"
PREVIEW_TMP="/tmp/nfsu2_gfx_preview.$$"
DIALOGRC_TMP="/tmp/nfsu2_gfx_dialogrc.$$"
GPTK_CONF="/tmp/nfsu2_gfx_keys.gptk"

cleanup() {
    rm -f "$CHOICE_TMP" "$PREVIEW_TMP" "$DIALOGRC_TMP" "$GPTK_CONF" 2>/dev/null || true
    if [ -n "$GPTOKEYB_PID" ]; then
        kill -9 "$GPTOKEYB_PID" 2>/dev/null || true
    fi
    pkill -9 -f "gptokeyb" 2>/dev/null || true
    killall -9 gptokeyb 2>/dev/null || true

    if [ "$IS_SSH" -eq 0 ]; then
        printf "\033c\e[?25h" > /dev/tty1 2>/dev/null || true
    fi
}
trap cleanup EXIT INT TERM HUP

if [ "$IS_SSH" -eq 0 ]; then
    if [ -x "/opt/inttools/gptokeyb" ]; then
        GPTOKEYB_BIN="/opt/inttools/gptokeyb"
    elif [ -x "/usr/local/bin/gptokeyb" ]; then
        GPTOKEYB_BIN="/usr/local/bin/gptokeyb"
    elif command -v gptokeyb >/dev/null 2>&1; then
        GPTOKEYB_BIN="$(command -v gptokeyb)"
    fi

    if [ -n "$GPTOKEYB_BIN" ]; then
        chmod 666 /dev/uinput 2>/dev/null || true
        export SDL_GAMECONTROLLERCONFIG_FILE="/opt/inttools/gamecontrollerdb.txt"
        pkill -9 -f "gptokeyb" 2>/dev/null || true
        killall -9 gptokeyb 2>/dev/null || true
        sleep 0.1

        # Resolve Dynamic A/B Button Mapping
        SWAP_AB=0
        if [ -f "/home/ark/.config/playfe/playfe.cfg" ]; then
            if grep -iq "^swap_ab=true" "/home/ark/.config/playfe/playfe.cfg" 2>/dev/null; then
                SWAP_AB=1
            fi
        elif [ -f "/var/cache/Switch_AB" ] || grep -iq 'InvertButtons.*value="true"' "/home/ark/.emulationstation/es_settings.cfg" 2>/dev/null; then
            SWAP_AB=1
        fi

        if [ "$SWAP_AB" -eq 1 ]; then
            A_BIND="enter"
            B_BIND="esc"
        else
            A_BIND="esc"
            B_BIND="enter"
        fi

        cat << EOF > "$GPTK_CONF"
up = up
down = down
left = left
right = right
a = $A_BIND
b = $B_BIND
x = space
y = space
select = tab
start = enter
EOF

        TARGET_NAME="$SCRIPT_NAME"
        [ "$TARGET_NAME" = "bash" ] || [ "$TARGET_NAME" = "sh" ] && TARGET_NAME="NFSU2_Graphics.sh"
        "$GPTOKEYB_BIN" -1 "$TARGET_NAME" -c "$GPTK_CONF" >/dev/null 2>&1 &
        GPTOKEYB_PID=$!
        sleep 0.2
    fi

    setfont /usr/share/consolefonts/Lat7-TerminusBold20x10.psf.gz -C /dev/tty1 2>/dev/null || \
    setfont /usr/share/consolefonts/Lat7-Terminus16.psf.gz -C /dev/tty1 2>/dev/null || true
    printf "\033c\e[?25l" > /dev/tty1 2>/dev/null || true

    DIALOG_IN="/dev/tty1"
    DIALOG_OUT="/dev/tty1"
    export TERM=linux
else
    DIALOG_IN="/dev/stdin"
    DIALOG_OUT="/dev/stdout"
fi

if ! command -v dialog >/dev/null 2>&1; then
    echo "[!] ERROR: 'dialog' package is not installed." >&2
    [ "$IS_SSH" -eq 0 ] && printf "\n[!] ERROR: 'dialog' package is not installed.\n" > /dev/tty1 2>/dev/null && sleep 4
    exit 1
fi

cat << 'EOF' > "$DIALOGRC_TMP"
tag_color = item_color
tag_selected_color = item_selected_color
tag_key_color = item_color
tag_key_selected_color = item_selected_color
EOF
export DIALOGRC="$DIALOGRC_TMP"

# ------------------------------------------------------------------------------
# 2. Locate NFSU2 Port Directory (SD1 / SD2 / Custom Mounts + Interactive Picker)
# ------------------------------------------------------------------------------
resolve_gamedata() {
    local base="$1"
    if [ -d "$base/gamedata" ]; then
        echo "$base/gamedata"
        return 0
    elif [ -d "$base/GAMEDATA" ]; then
        echo "$base/GAMEDATA"
        return 0
    fi
    return 1
}

NFSU2_DIR=""
for root in "$SCRIPT_DIR" /roms/ports /roms2/ports; do
    [ -d "$root" ] || continue
    for cand in "$root"/*; do
        [ -d "$cand" ] || continue
        if [ "$(basename "$cand" | tr '[:upper:]' '[:lower:]')" = "nfsu2" ]; then
            if resolve_gamedata "$cand" >/dev/null; then
                NFSU2_DIR="$(cd "$cand" && pwd)"
                break 2
            fi
        fi
    done
done

if [ -z "$NFSU2_DIR" ]; then
    while true; do
        CAND_DIRS=()
        MENU_ITEMS=()
        IDX=1
        for root in /roms/ports /roms2/ports; do
            [ -d "$root" ] || continue
            for sub in "$root"/*; do
                [ -d "$sub" ] || continue
                CAND_DIRS+=("$sub")
                MENU_ITEMS+=("$IDX" "$sub")
                IDX=$((IDX + 1))
            done
        done

        if [ ${#CAND_DIRS[@]} -eq 0 ]; then
            dialog --backtitle "NFSU2 Graphic Tuner" --title "Game Not Found" \
                --msgbox "\n  [!] NFSU2 game folder (with gamedata/) was not found.\n\n  Checked:\n    - /roms/ports/nfsu2\n    - /roms2/ports/nfsu2\n\n  Press A or Enter to exit." \
                12 60 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
            exit 1
        fi

        dialog \
            --backtitle "NFSU2 Graphic Tuner | Folder Not Auto-Detected" \
            --title "Select NFSU2 Game Folder" \
            --ok-label "Select" \
            --cancel-label "Exit" \
            --menu "\nCould not auto-detect NFSU2 (gamedata/).\nSelect your NFSU2 port folder below:" \
            16 64 7 \
            "${MENU_ITEMS[@]}" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

        RET=$?
        PICK=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
        rm -f "$CHOICE_TMP"

        if [ $RET -ne 0 ] || [ -z "$PICK" ]; then
            exit 1
        fi

        PICK_DIR="${CAND_DIRS[$((PICK - 1))]}"
        if resolve_gamedata "$PICK_DIR" >/dev/null; then
            NFSU2_DIR="$(cd "$PICK_DIR" && pwd)"
            break
        else
            dialog --backtitle "NFSU2 Graphic Tuner" --title "Invalid Folder" \
                --msgbox "\n  [!] 'gamedata/' not found inside:\n  $PICK_DIR\n\n  Press A or Enter to try again." \
                10 60 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
        fi
    done
fi

CFG_FILE="$NFSU2_DIR/nfsu2.cfg"

# ------------------------------------------------------------------------------
# 3. Config Helpers
# ------------------------------------------------------------------------------
ensure_cfg() {
    if [ ! -f "$CFG_FILE" ]; then
        cat << 'EOF' > "$CFG_FILE"
NFSU2_GRAPHICS=performance
NFSU2_FPS=30
NFSU2_LANG=English
NFSU2_DRAW_DIST=200
NFSU2_REGISTRY_EXTRA=""
EOF
    fi
}

set_cfg_key() {
    local key="$1"
    local val="$2"
    ensure_cfg
    if grep -q "^${key}=" "$CFG_FILE"; then
        sed -i "s|^${key}=.*|${key}=${val}|" "$CFG_FILE"
    else
        echo "${key}=${val}" >> "$CFG_FILE"
    fi
    sync
}

del_cfg_key() {
    local key="$1"
    [ -f "$CFG_FILE" ] || return 0
    sed -i "/^${key}=/d" "$CFG_FILE"
    sync
}

read_cfg_key() {
    local key="$1"
    [ -f "$CFG_FILE" ] || return 0
    grep "^${key}=" "$CFG_FILE" 2>/dev/null | tail -n1 | cut -d= -f2- | tr -d ' "\r'
}

read_reg_extra_val() {
    local target_key="$1"
    local raw
    [ -f "$CFG_FILE" ] || return 0
    raw=$(grep "^NFSU2_REGISTRY_EXTRA=" "$CFG_FILE" 2>/dev/null | tail -n1 | cut -d= -f2- | tr -d '"\r')
    [ -z "$raw" ] && return 0
    echo "$raw" | tr ';' '\n' | grep "^${target_key}=" | tail -n1 | cut -d= -f2 | tr -d ' '
}

set_reg_extra_val() {
    local target_key="$1"
    local target_val="$2"
    local raw="" new_extra="" item
    ensure_cfg
    raw=$(grep "^NFSU2_REGISTRY_EXTRA=" "$CFG_FILE" 2>/dev/null | tail -n1 | cut -d= -f2- | tr -d '"\r')
    IFS=';' read -ra items <<< "$raw"
    for item in "${items[@]}"; do
        [ -z "$item" ] && continue
        case "$item" in
            "${target_key}="*) continue ;;
        esac
        new_extra="${new_extra:+${new_extra};}${item}"
    done
    if [ -n "$target_val" ]; then
        new_extra="${new_extra:+${new_extra};}${target_key}=${target_val}"
    fi
    set_cfg_key "NFSU2_REGISTRY_EXTRA" "\"${new_extra}\""
}

scan_status() {
    CURRENT_FPS="30"
    CURRENT_GFX="performance"
    CURRENT_DIST=""
    CURRENT_BUDGET=""
    CURRENT_SCALE=""
    CURRENT_REFL="0"
    CURRENT_POTATO="default"
    CURRENT_AI_DETAIL="0"
    CURRENT_TRAF_DETAIL="0"
    CURRENT_AI_MODELS="0"
    CURRENT_TRAF_MODELS="0"
    CURRENT_AI_LOD_PX="0"
    CURRENT_PLR_LOD_PX="0"

    if [ -f "$CFG_FILE" ]; then
        local v
        v="$(read_cfg_key NFSU2_FPS)";                [ -n "$v" ] && CURRENT_FPS="$v"
        v="$(read_cfg_key NFSU2_GRAPHICS)";           [ -n "$v" ] && CURRENT_GFX="$v"
        v="$(read_cfg_key NFSU2_DRAW_DIST)";          [ -n "$v" ] && CURRENT_DIST="$v"
        v="$(read_cfg_key NFSU2_DRAW_BUDGET)";        [ -n "$v" ] && CURRENT_BUDGET="$v"
        v="$(read_cfg_key NFSU2_RENDER_SCALE)";       [ -n "$v" ] && CURRENT_SCALE="$v"
        v="$(read_cfg_key NFSU2_HALF_REFLECT)";       [ -n "$v" ] && CURRENT_REFL="$v"
        v="$(read_cfg_key NFSU2_POTATO)";             [ -n "$v" ] && CURRENT_POTATO="$v"
        v="$(read_cfg_key NFSU2_AI_CAR_DETAIL)";      [ -n "$v" ] && CURRENT_AI_DETAIL="$v"
        v="$(read_cfg_key NFSU2_TRAFFIC_DETAIL)";     [ -n "$v" ] && CURRENT_TRAF_DETAIL="$v"
        v="$(read_cfg_key NFSU2_AI_MAX_MODELS)";      [ -n "$v" ] && CURRENT_AI_MODELS="$v"
        v="$(read_cfg_key NFSU2_TRAFFIC_MAX_MODELS)"; [ -n "$v" ] && CURRENT_TRAF_MODELS="$v"
        v="$(read_cfg_key NFSU2_AI_LOD_PX)";          [ -n "$v" ] && CURRENT_AI_LOD_PX="$v"
        v="$(read_cfg_key NFSU2_PLAYER_LOD_PX)";      [ -n "$v" ] && CURRENT_PLR_LOD_PX="$v"
    fi

    case "$CURRENT_GFX" in
        potato_3)    GFX_LABEL="Potato" ;;
        potato_2)    GFX_LABEL="PS1" ;;
        potato_1)    GFX_LABEL="Lite" ;;
        performance) GFX_LABEL="Fast 30 FPS" ;;
        balanced)    GFX_LABEL="Balanced" ;;
        quality)     GFX_LABEL="High Quality" ;;
        *)           GFX_LABEL="$CURRENT_GFX" ;;
    esac

    local def_dist="200" def_budget="0" def_scale="1.0"
    case "$CURRENT_GFX" in
        potato_1) def_dist="200"; def_budget="500"; def_scale="1.0" ;;
        potato_2) def_dist="200"; def_budget="450"; def_scale="1.0" ;;
        potato_3) def_dist="200"; def_budget="400"; def_scale="1.0" ;;
    esac

    local eff_dist="$CURRENT_DIST" eff_budget="$CURRENT_BUDGET"
    [ -z "$eff_dist" ] && eff_dist="$def_dist"
    [ -z "$eff_budget" ] && eff_budget="$def_budget"

    EFF_DIST="$eff_dist"
    EFF_BUDGET="$eff_budget"
    if [ -z "$CURRENT_DIST" ] && [ -z "$CURRENT_BUDGET" ]; then
        VIS_PICK="auto"
        [ "$def_budget" = "0" ] && VIS_LABEL="Auto (${def_dist}m)" || VIS_LABEL="Auto-Scale ${def_budget}"
    elif [ "$eff_budget" != "0" ]; then
        VIS_PICK="scale"
        VIS_LABEL="Auto-Scale ${eff_budget}"
    elif [ "$eff_dist" = "0" ]; then
        VIS_PICK="off"
        VIS_LABEL="OFF"
    else
        VIS_PICK="fixed"
        VIS_LABEL="Fixed ${eff_dist}m"
    fi

    if [ -z "$CURRENT_SCALE" ]; then
        SCALE_PICK="auto"
        CURRENT_SCALE="$def_scale"
        case "$def_scale" in
            0.50|0.5) SCALE_LABEL="Auto (320x240)" ;;
            0.65)     SCALE_LABEL="Auto (416x312)" ;;
            0.75)     SCALE_LABEL="Auto (480x360)" ;;
            0.85)     SCALE_LABEL="Auto (544x408)" ;;
            *)        SCALE_LABEL="Auto (640x480)" ;;
        esac
    else
        SCALE_PICK="$CURRENT_SCALE"
        case "$CURRENT_SCALE" in
            0.50|0.5) SCALE_PICK="0.50"; SCALE_LABEL="0.50x (320x240)" ;;
            0.65)     SCALE_LABEL="0.65x (416x312)" ;;
            0.75)     SCALE_LABEL="0.75x (480x360)" ;;
            0.85)     SCALE_LABEL="0.85x (544x408)" ;;
            1.0|1.00) SCALE_PICK="1.0";  SCALE_LABEL="1.0x (640x480)" ;;
            *)        SCALE_LABEL="${CURRENT_SCALE}x" ;;
        esac
    fi

    # Normalize aliases (1 -> 2)
    [ "$CURRENT_REFL" = "1" ] && CURRENT_REFL="2"

    # Preset defaults for display labels
    local p_refl="OFF" p_tex="Full"
    case "$CURRENT_GFX" in
        potato_3)    p_refl="OFF";    p_tex="8px" ;;
        potato_2)    p_refl="OFF";    p_tex="32px" ;;
        potato_1)    p_refl="OFF";    p_tex="Low LOD" ;;
        performance) p_refl="OFF";    p_tex="Full" ;;
        balanced)    p_refl="Static"; p_tex="Full" ;;
        quality)     p_refl="Full";   p_tex="Full" ;;
    esac

    case "$CURRENT_REFL" in
        static|-1)
            REFL_PICK="static"
            REFL_LABEL="Static (No Update)"
            ;;
        0|"")
            REFL_PICK="default"
            REFL_LABEL="Preset (${p_refl})"
            ;;
        *)
            REFL_PICK="$CURRENT_REFL"
            REFL_LABEL="1/${CURRENT_REFL} Rate"
            ;;
    esac

    case "$CURRENT_POTATO" in
        "0") TEX_SIZE_LABEL="Full / Off" ;;
        "1") TEX_SIZE_LABEL="Low LOD" ;;
        "2") TEX_SIZE_LABEL="32px PS1" ;;
        "3") TEX_SIZE_LABEL="8px Clay" ;;
        *)   CURRENT_POTATO="default"; TEX_SIZE_LABEL="Preset (${p_tex})" ;;
    esac

    if [ "$CURRENT_AI_LOD_PX" != "0" ] && [ -n "$CURRENT_AI_LOD_PX" ]; then
        case "$CURRENT_AI_LOD_PX" in
            "15") AI_DETAIL_LABEL="Lowest LOD (15px)" ;;
            "30") AI_DETAIL_LABEL="Low LOD (30px)" ;;
            "60") AI_DETAIL_LABEL="Medium LOD (60px)" ;;
            *)    AI_DETAIL_LABEL="LOD ${CURRENT_AI_LOD_PX}px" ;;
        esac
    elif [ "$CURRENT_AI_MODELS" != "0" ] && [ -n "$CURRENT_AI_MODELS" ]; then
        AI_DETAIL_LABEL="${CURRENT_AI_MODELS} parts"
    else
        case "$CURRENT_AI_DETAIL" in
            "1") AI_DETAIL_LABEL="1 - Effects Off" ;;
            "2") AI_DETAIL_LABEL="2 - Low + Wheels" ;;
            "3") AI_DETAIL_LABEL="3 - Body Only" ;;
            *)   CURRENT_AI_DETAIL="0"; AI_DETAIL_LABEL="Full (Default)" ;;
        esac
    fi

    if [ "$CURRENT_TRAF_MODELS" != "0" ] && [ -n "$CURRENT_TRAF_MODELS" ]; then
        TRAF_DETAIL_LABEL="Optimized"
    else
        case "$CURRENT_TRAF_DETAIL" in
            "1"|"2"|"3") TRAF_DETAIL_LABEL="Optimized" ;;
            *)           CURRENT_TRAF_DETAIL="0"; TRAF_DETAIL_LABEL="Full" ;;
        esac
    fi

    case "$CURRENT_PLR_LOD_PX" in
        "15")   PLR_DETAIL_LABEL="Lowest LOD (15px)" ;;
        "30")   PLR_DETAIL_LABEL="Low LOD (30px)" ;;
        "60")   PLR_DETAIL_LABEL="Medium LOD (60px)" ;;
        ""|"0") CURRENT_PLR_LOD_PX="0"; PLR_DETAIL_LABEL="Full (Default)" ;;
        *)      PLR_DETAIL_LABEL="LOD ${CURRENT_PLR_LOD_PX}px" ;;
    esac
}

# ------------------------------------------------------------------------------
# 4. Core Submenus
# ------------------------------------------------------------------------------
do_select_fps() {
    dialog \
        --backtitle "NFSU2 Graphic Tuner | Current: ${CURRENT_FPS} FPS" \
        --title "Select Frame Rate Limit" \
        --no-tags \
        --ok-label "Apply" \
        --cancel-label "Back" \
        --default-item "$CURRENT_FPS" \
        --menu "\nCurrent: ${CURRENT_FPS} FPS" \
        13 58 3 \
        "60" "60 FPS" \
        "30" "30 FPS (Recommended)" \
        "20" "20 FPS" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local rc=$?
    local new_fps
    new_fps=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"

    if [ $rc -ne 0 ] || [ -z "$new_fps" ]; then
        return
    fi

    set_cfg_key "NFSU2_FPS" "$new_fps"
    dialog --backtitle "NFSU2 Graphic Tuner" --title "Frame Rate Updated" \
        --msgbox "\n  [OK] Frame Rate Limit set to: ${new_fps} FPS\n\n  Press A or Enter to continue." \
        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
}

get_preset_preview() {
    local gfx="$1"
    local p_title p_dist p_tex p_refl p_ai p_traf
    case "$gfx" in
        potato_3)
            p_title="Potato"
            p_dist="Auto-Scale 400 items"
            p_tex="8px Clay"
            p_refl="OFF"
            p_ai="Lowest LOD (15px)"
            p_traf="Optimized"
            ;;
        potato_2)
            p_title="PS1"
            p_dist="Auto-Scale 450 items"
            p_tex="32px PS1"
            p_refl="OFF"
            p_ai="Lowest LOD (15px)"
            p_traf="Optimized"
            ;;
        potato_1)
            p_title="Lite"
            p_dist="Auto-Scale 500 items"
            p_tex="Low LOD"
            p_refl="OFF"
            p_ai="Low LOD (30px)"
            p_traf="Optimized"
            ;;
        performance)
            p_title="Fast 30 FPS"
            p_dist="Auto (200m)"
            p_tex="Full / Off"
            p_refl="OFF"
            p_ai="Full"
            p_traf="Full"
            ;;
        balanced)
            p_title="Balanced"
            p_dist="Auto (200m)"
            p_tex="Full / Off"
            p_refl="Static"
            p_ai="Full"
            p_traf="Full"
            ;;
        quality)
            p_title="High Quality"
            p_dist="Auto (200m)"
            p_tex="Full / Off"
            p_refl="Full"
            p_ai="Full"
            p_traf="Full"
            ;;
    esac

    cat << EOF
 Graphics Profile : ${p_title}
 --------------------------------------------------
  Resolution       : Auto (640x480)
  Draw Distance    : ${p_dist}
  Texture Size     : ${p_tex}
  Car Reflect Rate : ${p_refl}
  AI Racer Detail  : ${p_ai}
  Traffic Detail   : ${p_traf}
 --------------------------------------------------
  [!] Custom overrides & in-game Display settings
      will reset to this preset.
      (FPS Limit and Language will be kept)
EOF
}

clear_graphic_overrides() {
    del_cfg_key "NFSU2_POTATO"
    del_cfg_key "NFSU2_DRAW_DIST"
    del_cfg_key "NFSU2_DRAW_BUDGET"
    del_cfg_key "NFSU2_RENDER_SCALE"
    del_cfg_key "NFSU2_CAR_REFLECT"
    del_cfg_key "NFSU2_HALF_REFLECT"
    del_cfg_key "NFSU2_HEADLIGHTS"
    del_cfg_key "NFSU2_CROWD"
    del_cfg_key "NFSU2_PARTICLES"
    del_cfg_key "NFSU2_DISTANT_AI_RATE"
    del_cfg_key "NFSU2_DISTANT_AI_DIST"
    del_cfg_key "NFSU2_AI_CAR_DETAIL"
    del_cfg_key "NFSU2_TRAFFIC_DETAIL"
    del_cfg_key "NFSU2_AI_MAX_MODELS"
    del_cfg_key "NFSU2_TRAFFIC_MAX_MODELS"
    del_cfg_key "NFSU2_AI_LOD_PX"
    del_cfg_key "NFSU2_PLAYER_LOD_PX"
    set_reg_extra_val "g_CarLodLevel" ""
    set_reg_extra_val "g_WorldLodLevel" ""
    set_reg_extra_val "g_TextureFiltering" ""
    set_reg_extra_val "g_CarShadowEnable" ""
    set_reg_extra_val "g_CarLightingEnable" ""
    set_reg_extra_val "g_RoadReflectionEnable" ""
}

do_select_graphics() {
    while true; do
        dialog \
            --backtitle "NFSU2 Graphic Tuner | Current: $GFX_LABEL" \
            --title "Select Graphics Profile" \
            --no-tags \
            --ok-label "Preview" \
            --cancel-label "Back" \
            --default-item "$CURRENT_GFX" \
            --menu "\nCurrent: $GFX_LABEL" \
            16 58 6 \
            "potato_3"    "Potato" \
            "potato_2"    "PS1" \
            "potato_1"    "Lite" \
            "performance" "Fast 30 FPS" \
            "balanced"    "Balanced" \
            "quality"     "High Quality" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

        local rc=$?
        local new_gfx
        new_gfx=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
        rm -f "$CHOICE_TMP"

        if [ $rc -ne 0 ] || [ -z "$new_gfx" ]; then
            return
        fi

        get_preset_preview "$new_gfx" > "$PREVIEW_TMP"

        dialog \
            --backtitle "NFSU2 Graphic Tuner | Up/Down: Scroll | Left/Right: Button" \
            --title "Confirm Graphics Preset" \
            --exit-label "Confirm" \
            --extra-button \
            --extra-label "Back" \
            --textbox "$PREVIEW_TMP" \
            16 60 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null

        local confirm_rc=$?
        rm -f "$PREVIEW_TMP"

        if [ $confirm_rc -eq 0 ]; then
            set_cfg_key "NFSU2_GRAPHICS" "$new_gfx"
            clear_graphic_overrides
            scan_status

            dialog --backtitle "NFSU2 Graphic Tuner" --title "Graphics Profile Updated" \
                --msgbox "\n  [OK] Graphics Profile set to: $GFX_LABEL\n\n  Press A or Enter to continue." \
                9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
            return
        fi
    done
}

do_select_fixed_dist() {
    dialog \
        --backtitle "NFSU2 Graphic Tuner | Draw Distance: $VIS_LABEL" \
        --title "Fixed Draw Distance" \
        --no-tags \
        --ok-label "Apply" \
        --cancel-label "Back" \
        --default-item "$EFF_DIST" \
        --menu "\nCurrent: $VIS_LABEL\nHigher distance = more performance drop:" \
        19 58 8 \
        "50"  "50m" \
        "60"  "60m" \
        "70"  "70m" \
        "80"  "80m" \
        "90"  "90m" \
        "100" "100m" \
        "120" "120m" \
        "150" "150m" \
        "200" "200m (Recommended)" \
        "250" "250m" \
        "300" "300m" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local rc=$?
    local val
    val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"
    [ $rc -ne 0 ] || [ -z "$val" ] && return 1

    set_cfg_key "NFSU2_DRAW_DIST" "$val"
    set_cfg_key "NFSU2_DRAW_BUDGET" "0"
    dialog --backtitle "NFSU2 Graphic Tuner" --title "Draw Distance Updated" \
        --msgbox "\n  [OK] Draw Distance set to: Fixed ${val}m\n\n  Press A or Enter to continue." \
        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
    return 0
}

do_select_autoscale() {
    dialog \
        --backtitle "NFSU2 Graphic Tuner | Draw Distance: $VIS_LABEL" \
        --title "Auto-Scale (Draw Budget)" \
        --no-tags \
        --ok-label "Apply" \
        --cancel-label "Back" \
        --default-item "$EFF_BUDGET" \
        --menu "\nMax items/frame (cap 200m)\nHigher limit = more performance drop:" \
        19 58 8 \
        "200" "200 items" \
        "240" "240 items" \
        "280" "280 items" \
        "320" "320 items" \
        "360" "360 items" \
        "400" "400 items (Recommended)" \
        "450" "450 items" \
        "500" "500 items" \
        "600" "600 items" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local rc=$?
    local val
    val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"
    [ $rc -ne 0 ] || [ -z "$val" ] && return 1

    set_cfg_key "NFSU2_DRAW_DIST" "200"
    set_cfg_key "NFSU2_DRAW_BUDGET" "$val"
    dialog --backtitle "NFSU2 Graphic Tuner" --title "Draw Distance Updated" \
        --msgbox "\n  [OK] Draw Distance set to: Auto-Scale ${val}\n\n  Press A or Enter to continue." \
        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
    return 0
}

do_select_draw_distance() {
    while true; do
        scan_status
        dialog \
            --backtitle "NFSU2 Graphic Tuner | Draw Distance: $VIS_LABEL" \
            --title "Draw Distance" \
            --no-tags \
            --ok-label "Select" \
            --cancel-label "Back" \
            --default-item "$VIS_PICK" \
            --menu "\nCurrent: $VIS_LABEL" \
            13 58 4 \
            "auto"  "Auto" \
            "fixed" "Fixed Distance" \
            "scale" "Auto-Scale" \
            "off"   "OFF" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

        local rc=$?
        local val
        val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
        rm -f "$CHOICE_TMP"
        [ $rc -ne 0 ] || [ -z "$val" ] && return

        case "$val" in
            auto)
                del_cfg_key "NFSU2_DRAW_DIST"
                del_cfg_key "NFSU2_DRAW_BUDGET"
                dialog --backtitle "NFSU2 Graphic Tuner" --title "Draw Distance Updated" \
                    --msgbox "\n  [OK] Draw Distance set to: Auto\n\n  Press A or Enter to continue." \
                    9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
                return
                ;;
            fixed)
                do_select_fixed_dist && return
                ;;
            scale)
                do_select_autoscale && return
                ;;
            off)
                set_cfg_key "NFSU2_DRAW_DIST" "0"
                set_cfg_key "NFSU2_DRAW_BUDGET" "0"
                dialog --backtitle "NFSU2 Graphic Tuner" --title "Draw Distance Updated" \
                    --msgbox "\n  [OK] Draw Distance set to: OFF\n\n  Press A or Enter to continue." \
                    9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
                return
                ;;
        esac
    done
}

do_select_resolution() {
    dialog \
        --backtitle "NFSU2 Graphic Tuner | Resolution: $SCALE_LABEL" \
        --title "Select Render Resolution" \
        --no-tags \
        --ok-label "Apply" \
        --cancel-label "Back" \
        --default-item "$SCALE_PICK" \
        --menu "\nCurrent: $SCALE_LABEL" \
        15 58 6 \
        "auto" "Auto (Profile)" \
        "1.0"  "640x480 (1.00x)" \
        "0.85" "544x408 (0.85x)" \
        "0.75" "480x360 (0.75x)" \
        "0.65" "416x312 (0.65x)" \
        "0.50" "320x240 (0.50x)" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local rc=$?
    local val
    val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"
    [ $rc -ne 0 ] || [ -z "$val" ] && return

    local lbl="Auto (Profile Default)"
    if [ "$val" = "auto" ]; then
        del_cfg_key "NFSU2_RENDER_SCALE"
    else
        set_cfg_key "NFSU2_RENDER_SCALE" "$val"
        case "$val" in
            1.0)  lbl="1.00x (640x480)" ;;
            0.85) lbl="0.85x (544x408)" ;;
            0.75) lbl="0.75x (480x360)" ;;
            0.65) lbl="0.65x (416x312)" ;;
            0.50) lbl="0.50x (320x240)" ;;
            *)    lbl="${val}x" ;;
        esac
    fi

    dialog --backtitle "NFSU2 Graphic Tuner" --title "Resolution Updated" \
        --msgbox "\n  [OK] Render Resolution set to: $lbl\n\n  Press A or Enter to continue." \
        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
}

# ------------------------------------------------------------------------------
# 5. Runtime-Only Enhancements (Not Configurable In-Game)
# ------------------------------------------------------------------------------
do_select_half_reflect() {
    dialog \
        --backtitle "NFSU2 Graphic Tuner | Reflect Rate: $REFL_LABEL" \
        --title "Car Reflect Rate" \
        --no-tags \
        --ok-label "Apply" \
        --cancel-label "Back" \
        --default-item "$REFL_PICK" \
        --menu "\nCurrent: $REFL_LABEL\n(In-game ON/OFF is controlled in Display menu)" \
        17 58 6 \
        "default" "Preset Default" \
        "static"  "Static (No Update)" \
        "2"       "1/2 Rate" \
        "4"       "1/4 Rate" \
        "8"       "1/8 Rate" \
        "16"      "1/16 Rate" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local rc=$?
    local val
    val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"
    [ $rc -ne 0 ] || [ -z "$val" ] && return

    # Never override in-game Car Reflection ON/OFF switch
    del_cfg_key "NFSU2_CAR_REFLECT"

    local lbl="Preset Default"
    case "$val" in
        default)
            del_cfg_key "NFSU2_HALF_REFLECT"
            ;;
        static)
            set_cfg_key "NFSU2_HALF_REFLECT" "static"
            lbl="Static (No Update)"
            ;;
        2|3|4|8|16)
            set_cfg_key "NFSU2_HALF_REFLECT" "$val"
            lbl="1/${val} Rate"
            ;;
    esac

    dialog --backtitle "NFSU2 Graphic Tuner" --title "Car Reflect Rate Updated" \
        --msgbox "\n  [OK] Car Reflect Rate set to: $lbl\n\n  Press A or Enter to continue." \
        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
}

do_select_texture_size() {
    dialog \
        --backtitle "NFSU2 Graphic Tuner | Texture Size: $TEX_SIZE_LABEL" \
        --title "Texture Size" \
        --no-tags \
        --ok-label "Apply" \
        --cancel-label "Back" \
        --default-item "$CURRENT_POTATO" \
        --menu "\nCurrent: $TEX_SIZE_LABEL" \
        14 58 5 \
        "default" "Preset Default" \
        "0"       "Full / Off" \
        "1"       "Low LOD" \
        "2"       "32px PS1" \
        "3"       "8px Clay" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local rc=$?
    local val
    val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"
    [ $rc -ne 0 ] || [ -z "$val" ] && return

    local lbl="Preset Default"
    case "$val" in
        default) del_cfg_key "NFSU2_POTATO" ;;
        0) set_cfg_key "NFSU2_POTATO" "0"; lbl="Full / Off" ;;
        1) set_cfg_key "NFSU2_POTATO" "1"; lbl="Low LOD" ;;
        2) set_cfg_key "NFSU2_POTATO" "2"; lbl="32px PS1" ;;
        3) set_cfg_key "NFSU2_POTATO" "3"; lbl="8px Clay" ;;
    esac

    dialog --backtitle "NFSU2 Graphic Tuner" --title "Texture Size Updated" \
        --msgbox "\n  [OK] Texture Size set to: $lbl\n\n  Press A or Enter to continue." \
        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
}

do_select_car_detail() {
    local target="$1"
    local title key_m key_d cur lbl_cur
    if [ "$target" = "ai" ]; then
        title="AI Racer Detail"
        key_m="NFSU2_AI_LOD_PX"
        key_d="NFSU2_AI_CAR_DETAIL"
        cur="$CURRENT_AI_LOD_PX"
        lbl_cur="$AI_DETAIL_LABEL"

        dialog \
            --backtitle "NFSU2 Graphic Tuner | ${title}: ${lbl_cur}" \
            --title "$title" \
            --no-tags \
            --ok-label "Apply" \
            --cancel-label "Back" \
            --default-item "$cur" \
            --menu "\nCurrent: ${lbl_cur}\n(Player car always stays full detail)" \
            14 60 4 \
            "0"  "Full (Default)" \
            "60" "Medium LOD (60px, no FX)" \
            "30" "Low LOD (30px, complete car)" \
            "15" "Lowest LOD (15px, fastest)" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
    elif [ "$target" = "player" ]; then
        title="Player Car Detail"
        key_m="NFSU2_PLAYER_LOD_PX"
        key_d=""
        cur="$CURRENT_PLR_LOD_PX"
        lbl_cur="$PLR_DETAIL_LABEL"

        dialog \
            --backtitle "NFSU2 Graphic Tuner | ${title}: ${lbl_cur}" \
            --title "$title" \
            --no-tags \
            --ok-label "Apply" \
            --cancel-label "Back" \
            --default-item "$cur" \
            --menu "\nCurrent: ${lbl_cur}\n(Garage/Customization always stays Full)" \
            14 60 4 \
            "0"  "Full (Default)" \
            "60" "Medium LOD (60px)" \
            "30" "Low LOD (30px)" \
            "15" "Lowest LOD (15px, fastest)" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
    else
        title="Traffic Car Detail"
        key_m="NFSU2_TRAFFIC_MAX_MODELS"
        key_d="NFSU2_TRAFFIC_DETAIL"
        cur="$CURRENT_TRAF_MODELS"
        [ "$cur" != "0" ] && cur="6"
        lbl_cur="$TRAF_DETAIL_LABEL"

        dialog \
            --backtitle "NFSU2 Graphic Tuner | ${title}: ${lbl_cur}" \
            --title "$title" \
            --no-tags \
            --ok-label "Apply" \
            --cancel-label "Back" \
            --default-item "$cur" \
            --menu "\nCurrent: ${lbl_cur}\n(Player car always stays full detail)" \
            12 58 2 \
            "0" "Full (Default)" \
            "6" "Optimized (All 4 wheels, no FX)" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
    fi

    local rc=$?
    local val
    val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"
    [ $rc -ne 0 ] || [ -z "$val" ] && return

    set_cfg_key "$key_m" "$val"
    [ -n "$key_d" ] && set_cfg_key "$key_d" "0"
    [ "$target" = "ai" ] && set_cfg_key "NFSU2_AI_MAX_MODELS" "0"

    local lbl
    if [ "$target" = "ai" ] || [ "$target" = "player" ]; then
        case "$val" in
            "15") lbl="Lowest LOD (15px)" ;;
            "30") lbl="Low LOD (30px)" ;;
            "60") lbl="Medium LOD (60px)" ;;
            "0"|"") lbl="Full (Default)" ;;
            *)    lbl="LOD ${val}px" ;;
        esac
    else
        lbl="Full"
        [ "$val" != "0" ] && lbl="Optimized"
    fi
    dialog --backtitle "NFSU2 Graphic Tuner" --title "${title} Updated" \
        --msgbox "\n  [OK] ${title} set to: ${lbl}\n\n  Press A or Enter to continue." \
        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
}

# ------------------------------------------------------------------------------
# 6. Main Interactive Loop
# ------------------------------------------------------------------------------
LAST_CHOICE="Graphics Profile"

while true; do
    scan_status

    dialog \
        --backtitle "NFSU2 Graphic Tuner | $NFSU2_DIR" \
        --title "NFSU2 Graphic Tuner v1.5" \
        --default-item "$LAST_CHOICE" \
        --ok-label "Select" \
        --cancel-label "Exit" \
        --menu "\nRuntime-only settings (in-game Display options save automatically):" \
        19 62 9 \
        "Graphics Profile"   "${GFX_LABEL}" \
        "Resolution"         "${SCALE_LABEL}" \
        "FPS Limit"          "${CURRENT_FPS} FPS" \
        "Draw Distance"      "${VIS_LABEL}" \
        "Texture Size"       "${TEX_SIZE_LABEL}" \
        "Car Reflect Rate"   "${REFL_LABEL}" \
        "Player Car Detail"  "${PLR_DETAIL_LABEL}" \
        "AI Racer Detail"    "${AI_DETAIL_LABEL}" \
        "Traffic Car Detail" "${TRAF_DETAIL_LABEL}" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    RET=$?
    CHOICE=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n')
    rm -f "$CHOICE_TMP"

    if [ $RET -ne 0 ] || [ -z "$CHOICE" ]; then
        break
    fi

    LAST_CHOICE="$CHOICE"

    case "$CHOICE" in
        "Graphics Profile")   do_select_graphics ;;
        "Resolution")         do_select_resolution ;;
        "FPS Limit")          do_select_fps ;;
        "Draw Distance")      do_select_draw_distance ;;
        "Texture Size")       do_select_texture_size ;;
        "Car Reflect Rate")   do_select_half_reflect ;;
        "Player Car Detail")  do_select_car_detail "player" ;;
        "AI Racer Detail")    do_select_car_detail "ai" ;;
        "Traffic Car Detail") do_select_car_detail "traffic" ;;
    esac
done

exit 0
