#!/bin/bash
# ==============================================================================
# Tool: NFSU2 Settings v1.0 (R36H / R36S / playOS / ArkOS)
# Description: Unified interactive ncurses TUI combining:
#                1. Graphic  (Presets, Resolution, FPS, Draw Dist, Texture, Car LOD)
#                2. Controls (PS2 Classic, Modern Trigger, Custom, Reset)
#                3. Language (English/Spanish/French/German/Italian/Thai*, Subtitles)
#                4. Other    (Intro Movies / Fast Boot, Title Attract Mode)
#              * Thai options & Install/Uninstall auto-hide when Thai assets
#                (Thailand.bin) are not present.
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
CHOICE_TMP="/tmp/nfsu2_settings_choice.$$"
PREVIEW_TMP="/tmp/nfsu2_settings_preview.$$"
DIALOGRC_TMP="/tmp/nfsu2_settings_dialogrc.$$"
GPTK_CONF="/tmp/nfsu2_settings_keys.gptk"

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
        [ "$TARGET_NAME" = "bash" ] || [ "$TARGET_NAME" = "sh" ] && TARGET_NAME="NFSU2_Settings.sh"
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
            dialog --backtitle "NFSU2 Settings" --title "Game Not Found" \
                --msgbox "\n  [!] NFSU2 game folder (with gamedata/) was not found.\n\n  Checked:\n    - /roms/ports/nfsu2\n    - /roms2/ports/nfsu2\n\n  Press A or Enter to exit." \
                12 60 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
            exit 1
        fi

        dialog \
            --backtitle "NFSU2 Settings | Folder Not Auto-Detected" \
            --title "Select NFSU2 Game Folder" \
            --ok-label "OK" \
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
            dialog --backtitle "NFSU2 Settings" --title "Invalid Folder" \
                --msgbox "\n  [!] 'gamedata/' not found inside:\n  $PICK_DIR\n\n  Press A or Enter to try again." \
                10 60 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
        fi
    done
fi

GAMEDATA="$(resolve_gamedata "$NFSU2_DIR")"
CFG_FILE="$NFSU2_DIR/nfsu2.cfg"


# Shared paths used by Graphic, Controls, Language, and Other modules
NFSU2_CFG="$CFG_FILE"
CONTROLS_CFG="$NFSU2_DIR/controls.cfg"
BACKUP_DIR="$NFSU2_DIR/.backup_thai"
BACKUP_CTRL_DIR="$NFSU2_DIR/.backup_controls"
MOVIES_DIR="$GAMEDATA/MOVIES"

SAVE_ROOT="$GAMEDATA/AppData/Local/NFS Underground 2"
if [ ! -d "$SAVE_ROOT" ] && [ -d "$NFSU2_DIR/AppData/Local/NFS Underground 2" ]; then
    SAVE_ROOT="$NFSU2_DIR/AppData/Local/NFS Underground 2"
fi

# Locate Thai Game Assets (PortMaster flat directory first, SD1/SD2)
THAI_ASSETS_DIR=""
for cand_assets in \
    "$SCRIPT_DIR/nfsu2thai/gamedata" \
    "$SCRIPT_DIR/gamedata" \
    "/roms/ports/nfsu2thai/gamedata" \
    "/roms2/ports/nfsu2thai/gamedata" \
    "/roms/tools/nfsu2_thai/nfsu2thai/gamedata" \
    "/roms2/tools/nfsu2_thai/nfsu2thai/gamedata" \
    "/roms/tools/nfsu2_thai/gamedata"; do
    if [ -d "$cand_assets" ] && [ -f "$cand_assets/LANGUAGES/Thailand.bin" ]; then
        THAI_ASSETS_DIR="$cand_assets"
        break
    fi
done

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


# ==============================================================================
# MODULE 1: GRAPHIC
# ==============================================================================

gfx_scan_status() {
    CURRENT_FPS="30"
    CURRENT_GFX="performance"
    CURRENT_DIST=""
    CURRENT_BUDGET=""
    CURRENT_SCALE=""
    CURRENT_REFL="0"
    CURRENT_POTATO="default"
    CURRENT_BLDG_LOD=""
    CURRENT_TOON=""
    CURRENT_TOON_STYLE=""
    CURRENT_TOON_WORLD="soft"
    CURRENT_OUTLINE=""
    CURRENT_OUTLINE_WIDTH=""
    CURRENT_AI_DETAIL="0"
    CURRENT_TRAF_DETAIL="0"
    CURRENT_AI_MODELS="0"
    CURRENT_TRAF_MODELS="0"
    CURRENT_AI_LOD_PX="0"
    CURRENT_PLR_LOD_PX="0"
    CURRENT_AI_HI_CNT=""
    CURRENT_AI_HI_DIST="10"
    CURRENT_AI_FAR_PX="15"
    CURRENT_AI_SHADOW="0"
    CURRENT_AI_REFLECT="0"

    if [ -f "$CFG_FILE" ]; then
        local v
        v="$(read_cfg_key NFSU2_FPS)";                [ -n "$v" ] && CURRENT_FPS="$v"
        v="$(read_cfg_key NFSU2_GRAPHICS)";           [ -n "$v" ] && CURRENT_GFX="$v"
        v="$(read_cfg_key NFSU2_DRAW_DIST)";          [ -n "$v" ] && CURRENT_DIST="$v"
        v="$(read_cfg_key NFSU2_DRAW_BUDGET)";        [ -n "$v" ] && CURRENT_BUDGET="$v"
        v="$(read_cfg_key NFSU2_RENDER_SCALE)";       [ -n "$v" ] && CURRENT_SCALE="$v"
        v="$(read_cfg_key NFSU2_HALF_REFLECT)";       [ -n "$v" ] && CURRENT_REFL="$v"
        v="$(read_cfg_key NFSU2_POTATO)";             [ -n "$v" ] && CURRENT_POTATO="$v"
        v="$(read_cfg_key NFSU2_POTATO_NEAR_DIST)";   [ -n "$v" ] && CURRENT_BLDG_LOD="$v"
        v="$(read_cfg_key NFSU2_TOON)";               [ -n "$v" ] && CURRENT_TOON="$v"
        v="$(read_cfg_key NFSU2_TOON_STYLE)";         [ -n "$v" ] && CURRENT_TOON_STYLE="$v"
        v="$(read_cfg_key NFSU2_TOON_WORLD)";         [ -n "$v" ] && CURRENT_TOON_WORLD="$v"
        v="$(read_cfg_key NFSU2_OUTLINE)";            [ -n "$v" ] && CURRENT_OUTLINE="$v"
        v="$(read_cfg_key NFSU2_OUTLINE_WIDTH)";      [ -n "$v" ] && CURRENT_OUTLINE_WIDTH="$v"
        v="$(read_cfg_key NFSU2_AI_CAR_DETAIL)";      [ -n "$v" ] && CURRENT_AI_DETAIL="$v"
        v="$(read_cfg_key NFSU2_TRAFFIC_DETAIL)";     [ -n "$v" ] && CURRENT_TRAF_DETAIL="$v"
        v="$(read_cfg_key NFSU2_AI_MAX_MODELS)";      [ -n "$v" ] && CURRENT_AI_MODELS="$v"
        v="$(read_cfg_key NFSU2_TRAFFIC_MAX_MODELS)"; [ -n "$v" ] && CURRENT_TRAF_MODELS="$v"
        v="$(read_cfg_key NFSU2_AI_LOD_PX)";          [ -n "$v" ] && CURRENT_AI_LOD_PX="$v"
        v="$(read_cfg_key NFSU2_PLAYER_LOD_PX)";      [ -n "$v" ] && CURRENT_PLR_LOD_PX="$v"
        v="$(read_cfg_key NFSU2_AI_HI_LOD_COUNT)";    CURRENT_AI_HI_CNT="${v}"
        v="$(read_cfg_key NFSU2_AI_HI_LOD_DIST)";     [ -n "$v" ] && CURRENT_AI_HI_DIST="$v"
        v="$(read_cfg_key NFSU2_AI_FAR_LOD_PX)";      [ -n "$v" ] && CURRENT_AI_FAR_PX="$v"
        v="$(read_cfg_key NFSU2_AI_SHADOW)";          [ -n "$v" ] && CURRENT_AI_SHADOW="$v"
        v="$(read_cfg_key NFSU2_AI_REFLECT)";         [ -n "$v" ] && CURRENT_AI_REFLECT="$v"
        v="$(read_cfg_key NFSU2_PARTICLES_PRESET)";   CURRENT_PART_PRESET="${v:-auto}"
        v="$(read_cfg_key NFSU2_PARTICLES_DENSITY)";  CURRENT_PART_DENSITY="${v}"
        v="$(read_cfg_key NFSU2_PARTICLES_MAX_FRAME)"; CURRENT_PART_MAX="${v}"
        v="$(read_cfg_key NFSU2_PARTICLES_MAX_QUADS)"; CURRENT_PART_QUADS="${v}"
        v="$(read_cfg_key NFSU2_PARTICLES_BATCH)";     CURRENT_PART_BATCH="${v:-2}"
        v="$(read_cfg_key NFSU2_PARTICLES_SCALE)";     CURRENT_PART_SCALE="${v:-100}"
        v="$(read_cfg_key NFSU2_PARTICLES_STYLE)";     CURRENT_PART_STYLE="${v:-soft}"
        v="$(read_cfg_key NFSU2_PARTICLES_ALPHA)";     CURRENT_PART_ALPHA="${v}"
        v="$(read_cfg_key NFSU2_PARTICLES_NEAR_CULL)"; CURRENT_PART_NEAR="${v}"
        v="$(read_cfg_key NFSU2_PARTICLES_OPAQUE)";    CURRENT_PART_OPAQUE="${v}"
        v="$(read_cfg_key NFSU2_PARTICLES_AI)";        CURRENT_PART_AI="${v:-on}"
        v="$(read_cfg_key NFSU2_PARTICLES_AI_DIST)";   CURRENT_PART_AI_DIST="${v:-0}"
        v="$(read_cfg_key NFSU2_PARTICLES_RAIN)";     CURRENT_PART_RAIN="${v}"
        v="$(read_cfg_key NFSU2_RAIN_DENSITY)";       CURRENT_RAIN_DENS="${v:-30}"
        v="$(read_cfg_key NFSU2_FORCE_RAIN)";         CURRENT_FORCE_RAIN="${v:-0}"
        v="$(read_cfg_key NFSU2_STRETCH_RATE)";       CURRENT_STRETCH_RATE="${v:-4}"
        v="$(read_cfg_key NFSU2_STRETCH_RECT)";       CURRENT_STRETCH_RECT="${v:-1}"
        v="$(read_cfg_key NFSU2_PARTICLES_PRIORITY)"; CURRENT_PART_PRIO="${v}"
        v="$(read_cfg_key NFSU2_PARTICLES_ALWAYSON)"; CURRENT_PART_ALWAYS="${v}"
        v="$(read_cfg_key NFSU2_VBO_STREAM)";         CURRENT_VBO_STREAM="${v:-2}"
    fi
    case "$CURRENT_PART_PRESET" in
        off)    PART_LABEL="Off" ;;
        low)    PART_LABEL="Low (35%, max 8)" ;;
        medium) PART_LABEL="Medium (60%, max 16)" ;;
        high)   PART_LABEL="High (80%, max 32)" ;;
        full)   PART_LABEL="Full (100%)" ;;
        custom) PART_LABEL="Custom" ;;
        *)      PART_LABEL="Auto" ;;
    esac

    case "$CURRENT_GFX" in
        potato_3)    GFX_LABEL="Potato" ;;
        anime)       GFX_LABEL="Anime" ;;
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
        anime)    def_dist="120"; def_budget="0";   def_scale="1.0" ;;
    esac

    if [ "$CURRENT_GFX" = "anime" ]; then
        [ -z "$CURRENT_BLDG_LOD" ]      && CURRENT_BLDG_LOD="0"
        [ -z "$CURRENT_TOON" ]          && CURRENT_TOON="3"
        [ -z "$CURRENT_TOON_STYLE" ]    && CURRENT_TOON_STYLE="modellista"
        [ -z "$CURRENT_OUTLINE" ]       && CURRENT_OUTLINE="2"
        [ -z "$CURRENT_OUTLINE_WIDTH" ] && CURRENT_OUTLINE_WIDTH="3"
    else
        [ -z "$CURRENT_BLDG_LOD" ]      && CURRENT_BLDG_LOD="auto"
        [ -z "$CURRENT_TOON" ]          && CURRENT_TOON="0"
        [ -z "$CURRENT_TOON_STYLE" ]    && CURRENT_TOON_STYLE="lum"
        [ -z "$CURRENT_OUTLINE" ]       && CURRENT_OUTLINE="0"
        [ -z "$CURRENT_OUTLINE_WIDTH" ] && CURRENT_OUTLINE_WIDTH="3"
    fi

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
        anime)       p_refl="OFF";    p_tex="8px" ;;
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

    case "$CURRENT_BLDG_LOD" in
        "0")   BLDG_LOD_LABEL="Low Poly (0m)" ;;
        "auto"|"") CURRENT_BLDG_LOD="auto"; BLDG_LOD_LABEL="Auto (0.6x)" ;;
        *)     BLDG_LOD_LABEL="${CURRENT_BLDG_LOD}m" ;;
    esac

    case "$CURRENT_TOON_STYLE" in
        "posterize"|"comic") CURRENT_TOON_STYLE="posterize"; TOON_STYLE_LABEL="Posterize" ;;
        "anime")             TOON_STYLE_LABEL="Anime" ;;
        "modellista"|"auto") CURRENT_TOON_STYLE="modellista"; TOON_STYLE_LABEL="Modellista" ;;
        *)                   CURRENT_TOON_STYLE="lum"; TOON_STYLE_LABEL="Lum" ;;
    esac
    case "$CURRENT_TOON_WORLD" in
        "off"|"0")  CURRENT_TOON_WORLD="off";  TOON_WORLD_LABEL="Off (Cars only)" ;;
        "full"|"2") CURRENT_TOON_WORLD="full"; TOON_WORLD_LABEL="Full (Hard bands)" ;;
        *)          CURRENT_TOON_WORLD="soft"; TOON_WORLD_LABEL="Soft (Default)" ;;
    esac
    case "$CURRENT_OUTLINE" in
        "1") OUTLINE_LABEL="Soft" ;;
        "2") OUTLINE_LABEL="Car Hull" ;;
        "3") OUTLINE_LABEL="Car Stencil" ;;
        *)   CURRENT_OUTLINE="0"; OUTLINE_LABEL="Off" ;;
    esac
    case "$CURRENT_OUTLINE_WIDTH" in
        "1") OUTLINE_WIDTH_LABEL="1 - Thin" ;;
        "2") OUTLINE_WIDTH_LABEL="2 - Fine" ;;
        "4") OUTLINE_WIDTH_LABEL="4 - Thick" ;;
        "5") OUTLINE_WIDTH_LABEL="5 - Bold" ;;
        *)   CURRENT_OUTLINE_WIDTH="3"; OUTLINE_WIDTH_LABEL="3 - Normal" ;;
    esac
    if [ "$CURRENT_TOON" = "0" ] || [ -z "$CURRENT_TOON" ]; then
        CURRENT_TOON="0"
        TOON_LABEL="Off"
    else
        [ "$CURRENT_TOON" = "1" ] && CURRENT_TOON="4"
        TOON_LABEL="${TOON_STYLE_LABEL} (${CURRENT_TOON}b)"
    fi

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
        --backtitle "NFSU2 Settings | Current: ${CURRENT_FPS} FPS" \
        --title "Select Frame Rate Limit" \
        --no-tags \
        --ok-label "OK" \
        --cancel-label "Exit" \
        --default-item "$CURRENT_FPS" \
        --menu "\nCurrent: ${CURRENT_FPS} FPS" \
        14 58 4 \
        "60" "60 FPS" \
        "30" "30 FPS (Recommended)" \
        "20" "20 FPS" \
        "__BACK__" "Back" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local rc=$?
    local new_fps
    new_fps=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"

    [ $rc -eq 1 ] && exit 0
    if [ -z "$new_fps" ] || [ "$new_fps" = "__BACK__" ] || [ "$new_fps" = "Back" ]; then
        return
    fi

    set_cfg_key "NFSU2_FPS" "$new_fps"
    dialog --backtitle "NFSU2 Settings" --title "Frame Rate Updated" \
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
        anime)
            p_title="Anime"
            p_dist="Fixed 120m + 0m bldg"
            p_tex="8px + Modellista 3b + Hull"
            p_refl="OFF"
            p_ai="Front-2 Hi / Far 15px"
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
    del_cfg_key "NFSU2_POTATO_NEAR_DIST"
    del_cfg_key "NFSU2_TOON"
    del_cfg_key "NFSU2_TOON_STYLE"
    del_cfg_key "NFSU2_TOON_WORLD"
    del_cfg_key "NFSU2_OUTLINE"
    del_cfg_key "NFSU2_OUTLINE_WIDTH"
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
            --backtitle "NFSU2 Settings | Current: $GFX_LABEL" \
            --title "Select Graphics Profile" \
            --no-tags \
            --ok-label "OK" \
            --cancel-label "Exit" \
            --default-item "$CURRENT_GFX" \
            --menu "\nCurrent: $GFX_LABEL" \
            18 58 8 \
            "potato_3"    "Potato" \
            "anime"       "Anime" \
            "potato_2"    "PS1" \
            "potato_1"    "Lite" \
            "performance" "Fast 30 FPS" \
            "balanced"    "Balanced" \
            "quality"     "High Quality" \
            "__BACK__" "Back" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

        local rc=$?
        local new_gfx
        new_gfx=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
        rm -f "$CHOICE_TMP"

        [ $rc -eq 1 ] && exit 0
        if [ -z "$new_gfx" ] || [ "$new_gfx" = "__BACK__" ] || [ "$new_gfx" = "Back" ]; then
            return
        fi

        get_preset_preview "$new_gfx" > "$PREVIEW_TMP"

        dialog \
            --backtitle "NFSU2 Settings | Up/Down: Scroll | Left/Right: Button" \
            --title "Confirm Graphics Preset" \
            --exit-label "OK" \
            --extra-button \
            --extra-label "Exit" \
            --textbox "$PREVIEW_TMP" \
            16 60 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null

        local confirm_rc=$?
        rm -f "$PREVIEW_TMP"

        if [ $confirm_rc -eq 3 ] || [ $confirm_rc -eq 1 ]; then
            exit 0
        fi
        if [ $confirm_rc -eq 0 ]; then
            set_cfg_key "NFSU2_GRAPHICS" "$new_gfx"
            clear_graphic_overrides
            gfx_scan_status

            dialog --backtitle "NFSU2 Settings" --title "Graphics Profile Updated" \
                --msgbox "\n  [OK] Graphics Profile set to: $GFX_LABEL\n\n  Press A or Enter to continue." \
                9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
            return
        fi
    done
}

do_select_fixed_dist() {
    dialog \
        --backtitle "NFSU2 Settings | Draw Distance: $VIS_LABEL" \
        --title "Fixed Draw Distance" \
        --no-tags \
        --ok-label "OK" \
        --cancel-label "Exit" \
        --default-item "$EFF_DIST" \
        --menu "\nCurrent: $VIS_LABEL\nHigher distance = more performance drop:" \
        20 58 9 \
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
        "__BACK__" "Back" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local rc=$?
    local val
    val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"
    [ $rc -eq 1 ] && exit 0
    ( [ -z "$val" ] || [ "$val" = "__BACK__" ] || [ "$val" = "Back" ] ) && return 1

    set_cfg_key "NFSU2_DRAW_DIST" "$val"
    set_cfg_key "NFSU2_DRAW_BUDGET" "0"
    dialog --backtitle "NFSU2 Settings" --title "Draw Distance Updated" \
        --msgbox "\n  [OK] Draw Distance set to: Fixed ${val}m\n\n  Press A or Enter to continue." \
        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
    return 0
}

do_select_autoscale() {
    dialog \
        --backtitle "NFSU2 Settings | Draw Distance: $VIS_LABEL" \
        --title "Auto-Scale (Draw Budget)" \
        --no-tags \
        --ok-label "OK" \
        --cancel-label "Exit" \
        --default-item "$EFF_BUDGET" \
        --menu "\nMax items/frame (cap 200m)\nHigher limit = more performance drop:" \
        20 58 9 \
        "200" "200 items" \
        "240" "240 items" \
        "280" "280 items" \
        "320" "320 items" \
        "360" "360 items" \
        "400" "400 items (Recommended)" \
        "450" "450 items" \
        "500" "500 items" \
        "600" "600 items" \
        "__BACK__" "Back" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local rc=$?
    local val
    val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"
    [ $rc -eq 1 ] && exit 0
    ( [ -z "$val" ] || [ "$val" = "__BACK__" ] || [ "$val" = "Back" ] ) && return 1

    set_cfg_key "NFSU2_DRAW_DIST" "200"
    set_cfg_key "NFSU2_DRAW_BUDGET" "$val"
    dialog --backtitle "NFSU2 Settings" --title "Draw Distance Updated" \
        --msgbox "\n  [OK] Draw Distance set to: Auto-Scale ${val}\n\n  Press A or Enter to continue." \
        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
    return 0
}

do_select_draw_distance() {
    while true; do
        gfx_scan_status
        dialog \
            --backtitle "NFSU2 Settings | Draw Distance: $VIS_LABEL" \
            --title "Draw Distance" \
            --no-tags \
            --ok-label "OK" \
            --cancel-label "Exit" \
            --default-item "$VIS_PICK" \
            --menu "\nCurrent: $VIS_LABEL" \
            14 58 5 \
            "auto"  "Auto" \
            "fixed" "Fixed Distance" \
            "scale" "Auto-Scale" \
            "off"   "OFF" \
            "__BACK__" "Back" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

        local rc=$?
        local val
        val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
        rm -f "$CHOICE_TMP"
        [ $rc -eq 1 ] && exit 0
        ( [ -z "$val" ] || [ "$val" = "__BACK__" ] || [ "$val" = "Back" ] ) && return

        case "$val" in
            auto)
                del_cfg_key "NFSU2_DRAW_DIST"
                del_cfg_key "NFSU2_DRAW_BUDGET"
                dialog --backtitle "NFSU2 Settings" --title "Draw Distance Updated" \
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
                dialog --backtitle "NFSU2 Settings" --title "Draw Distance Updated" \
                    --msgbox "\n  [OK] Draw Distance set to: OFF\n\n  Press A or Enter to continue." \
                    9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
                return
                ;;
        esac
    done
}

do_select_resolution() {
    dialog \
        --backtitle "NFSU2 Settings | Resolution: $SCALE_LABEL" \
        --title "Select Render Resolution" \
        --no-tags \
        --ok-label "OK" \
        --cancel-label "Exit" \
        --default-item "$SCALE_PICK" \
        --menu "\nCurrent: $SCALE_LABEL" \
        16 58 7 \
        "auto" "Auto (Profile)" \
        "1.0"  "640x480 (1.00x)" \
        "0.85" "544x408 (0.85x)" \
        "0.75" "480x360 (0.75x)" \
        "0.65" "416x312 (0.65x)" \
        "0.50" "320x240 (0.50x)" \
        "__BACK__" "Back" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local rc=$?
    local val
    val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"
    [ $rc -eq 1 ] && exit 0
    ( [ -z "$val" ] || [ "$val" = "__BACK__" ] || [ "$val" = "Back" ] ) && return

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

    dialog --backtitle "NFSU2 Settings" --title "Resolution Updated" \
        --msgbox "\n  [OK] Render Resolution set to: $lbl\n\n  Press A or Enter to continue." \
        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
}

# ------------------------------------------------------------------------------
# 5. Runtime-Only Enhancements (Not Configurable In-Game)
# ------------------------------------------------------------------------------
do_select_half_reflect() {
    dialog \
        --backtitle "NFSU2 Settings | Reflect Rate: $REFL_LABEL" \
        --title "Car Reflect Rate" \
        --no-tags \
        --ok-label "OK" \
        --cancel-label "Exit" \
        --default-item "$REFL_PICK" \
        --menu "\nCurrent: $REFL_LABEL\n(In-game ON/OFF is controlled in Display menu)" \
        18 58 7 \
        "default" "Preset Default" \
        "static"  "Static (No Update)" \
        "2"       "1/2 Rate" \
        "4"       "1/4 Rate" \
        "8"       "1/8 Rate" \
        "16"      "1/16 Rate" \
        "__BACK__" "Back" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local rc=$?
    local val
    val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"
    [ $rc -eq 1 ] && exit 0
    ( [ -z "$val" ] || [ "$val" = "__BACK__" ] || [ "$val" = "Back" ] ) && return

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

    dialog --backtitle "NFSU2 Settings" --title "Car Reflect Rate Updated" \
        --msgbox "\n  [OK] Car Reflect Rate set to: $lbl\n\n  Press A or Enter to continue." \
        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
}

do_select_texture_size() {
    dialog \
        --backtitle "NFSU2 Settings | Texture Size: $TEX_SIZE_LABEL" \
        --title "Texture Size" \
        --no-tags \
        --ok-label "OK" \
        --cancel-label "Exit" \
        --default-item "$CURRENT_POTATO" \
        --menu "\nCurrent: $TEX_SIZE_LABEL" \
        15 58 6 \
        "default" "Preset Default" \
        "0"       "Full / Off" \
        "1"       "Low LOD" \
        "2"       "32px PS1" \
        "3"       "8px Clay" \
        "__BACK__" "Back" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local rc=$?
    local val
    val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"
    [ $rc -eq 1 ] && exit 0
    ( [ -z "$val" ] || [ "$val" = "__BACK__" ] || [ "$val" = "Back" ] ) && return

    local lbl="Preset Default"
    case "$val" in
        default) del_cfg_key "NFSU2_POTATO" ;;
        0) set_cfg_key "NFSU2_POTATO" "0"; lbl="Full / Off" ;;
        1) set_cfg_key "NFSU2_POTATO" "1"; lbl="Low LOD" ;;
        2) set_cfg_key "NFSU2_POTATO" "2"; lbl="32px PS1" ;;
        3) set_cfg_key "NFSU2_POTATO" "3"; lbl="8px Clay" ;;
    esac

    dialog --backtitle "NFSU2 Settings" --title "Texture Size Updated" \
        --msgbox "\n  [OK] Texture Size set to: $lbl\n\n  Press A or Enter to continue." \
        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
}

do_select_building_lod() {
    dialog \
        --backtitle "NFSU2 Settings | Building LOD: $BLDG_LOD_LABEL" \
        --title "Building LOD (Potato >= 1)" \
        --no-tags \
        --ok-label "OK" \
        --cancel-label "Exit" \
        --default-item "$CURRENT_BLDG_LOD" \
        --menu "\nDistance where buildings switch from mid to low-poly (0x38):" \
        17 62 7 \
        "auto" "Auto (0.6x Draw Dist)" \
        "0"    "0m - Forced Low Poly (Best FPS / Anime)" \
        "30"   "30m - Low Poly close" \
        "55"   "55m - Balanced" \
        "80"   "80m - Medium" \
        "120"  "120m - High" \
        "__BACK__" "Back" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local rc=$?
    local val
    val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"
    [ $rc -eq 1 ] && exit 0
    ( [ -z "$val" ] || [ "$val" = "__BACK__" ] || [ "$val" = "Back" ] ) && return

    local lbl="Auto (0.6x)"
    case "$val" in
        auto) del_cfg_key "NFSU2_POTATO_NEAR_DIST" ;;
        0)    set_cfg_key "NFSU2_POTATO_NEAR_DIST" "0"; lbl="Low Poly (0m)" ;;
        *)    set_cfg_key "NFSU2_POTATO_NEAR_DIST" "$val"; lbl="${val}m" ;;
    esac

    dialog --backtitle "NFSU2 Settings" --title "Building LOD Updated" \
        --msgbox "\n  [OK] Building LOD set to: $lbl\n\n  Press A or Enter to continue." \
        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
}

menu_cartoon_style() {
    local SUB_LAST="Toon Bands"
    while true; do
        gfx_scan_status
        local bands_lbl="Off"
        [ "$CURRENT_TOON" != "0" ] && bands_lbl="${CURRENT_TOON} bands"

        dialog \
            --backtitle "NFSU2 Settings | Cartoon Style: $TOON_LABEL" \
            --title "Cartoon Style" \
            --default-item "$SUB_LAST" \
            --ok-label "OK" \
            --cancel-label "Exit" \
            --menu "\nConfigure cel-shaded / toon rendering (3D scene only):" \
            17 58 6 \
            "Toon Bands"    "$bands_lbl" \
            "Toon Style"    "$TOON_STYLE_LABEL" \
            "World Toon"    "$TOON_WORLD_LABEL" \
            "Ink Outline"   "$OUTLINE_LABEL" \
            "Outline Width" "$OUTLINE_WIDTH_LABEL" \
            "Back" "" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

        local rc=$?
        local choice
        choice=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n')
        rm -f "$CHOICE_TMP"
        [ $rc -eq 1 ] && exit 0
        [ $rc -eq 1 ] && exit 0
        ( [ -z "$choice" ] || [ "$choice" = "__BACK__" ] || [ "$choice" = "Back" ] ) && return
        SUB_LAST="$choice"

        case "$choice" in
            "Toon Bands")
                dialog \
                    --backtitle "NFSU2 Settings | Toon Bands: $bands_lbl" \
                    --title "Toon Bands" \
                    --no-tags \
                    --ok-label "OK" \
                    --cancel-label "Exit" \
                    --default-item "$CURRENT_TOON" \
                    --menu "\nQuantization bands (skips 2D HUD / Thai text):" \
                    19 58 11 \
                    "0"  "Off (Normal shading)" \
                    "2"  "2 Bands (High contrast)" \
                    "3"  "3 Bands (Comic)" \
                    "4"  "4 Bands (Recommended)" \
                    "5"  "5 Bands" \
                    "6"  "6 Bands (Soft)" \
                    "7"  "7 Bands" \
                    "8"  "8 Bands" \
                    "9"  "9 Bands" \
                    "10" "10 Bands" \
                    "11" "11 Bands" \
                    "12" "12 Bands" \
                    "13" "13 Bands" \
                    "14" "14 Bands" \
                    "15" "15 Bands" \
                    "16" "16 Bands (Subtle)" \
                    "__BACK__" "Back" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                local brc=$?
                local bval
                bval=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
                rm -f "$CHOICE_TMP"
                [ $brc -eq 1 ] && exit 0
                    if [ -n "$bval" ] && [ "$bval" != "__BACK__" ] && [ "$bval" != "Back" ]; then
                    if [ "$bval" = "0" ] && [ "$CURRENT_GFX" != "anime" ]; then
                        del_cfg_key "NFSU2_TOON"
                    else
                        set_cfg_key "NFSU2_TOON" "$bval"
                    fi
                    local blbl="Off"
                    [ "$bval" != "0" ] && blbl="${bval} bands"
                    dialog --backtitle "NFSU2 Settings" --title "Toon Bands Updated" \
                        --msgbox "\n  [OK] Toon Bands set to: $blbl\n\n  Press A or Enter to continue." \
                        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
                fi
                ;;
            "Toon Style")
                dialog \
                    --backtitle "NFSU2 Settings | Toon Style: $TOON_STYLE_LABEL" \
                    --title "Toon Style" \
                    --no-tags \
                    --ok-label "OK" \
                    --cancel-label "Exit" \
                    --default-item "$CURRENT_TOON_STYLE" \
                    --menu "\nSelect cartoon shader style:" \
                    15 60 5 \
                    "lum"        "Lum (Luminance bands, keep hues)" \
                    "posterize"  "Posterize (Comic RGB color blocks)" \
                    "anime"      "Anime (Smooth cel + 1.4x saturation)" \
                    "modellista" "Modellista (Warm/cool + spec + 1.55x)" \
                    "__BACK__" "Back" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                local src=$?
                local sval
                sval=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
                rm -f "$CHOICE_TMP"
                [ $src -eq 1 ] && exit 0
                    if [ -n "$sval" ] && [ "$sval" != "__BACK__" ] && [ "$sval" != "Back" ]; then
                    set_cfg_key "NFSU2_TOON_STYLE" "$sval"
                    local slbl="Lum"
                    case "$sval" in
                        posterize)  slbl="Posterize" ;;
                        anime)      slbl="Anime" ;;
                        modellista) slbl="Modellista" ;;
                    esac
                    dialog --backtitle "NFSU2 Settings" --title "Toon Style Updated" \
                        --msgbox "\n  [OK] Toon Style set to: $slbl\n\n  Press A or Enter to continue." \
                        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
                fi
                ;;
            "World Toon")
                dialog \
                    --backtitle "NFSU2 Settings | World Toon: $TOON_WORLD_LABEL" \
                    --title "World Toon (Road & Buildings)" \
                    --no-tags \
                    --ok-label "OK" \
                    --cancel-label "Exit" \
                    --default-item "$CURRENT_TOON_WORLD" \
                    --menu "\nToon strength on roads/buildings (R2+Y in-game):" \
                    14 60 4 \
                    "soft" "Soft (Smooth road lights, Default)" \
                    "full" "Full (Hard cel bands on roads/buildings)" \
                    "off"  "Off  (Cars only, normal world)" \
                    "__BACK__" "Back" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                local twrc=$?
                local twval
                twval=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
                rm -f "$CHOICE_TMP"
                [ $twrc -eq 1 ] && exit 0
                    if [ -n "$twval" ] && [ "$twval" != "__BACK__" ] && [ "$twval" != "Back" ]; then
                    if [ "$twval" = "soft" ]; then
                        del_cfg_key "NFSU2_TOON_WORLD"
                    else
                        set_cfg_key "NFSU2_TOON_WORLD" "$twval"
                    fi
                    local twlbl="Soft (Default)"
                    case "$twval" in
                        full) twlbl="Full (Hard bands)" ;;
                        off)  twlbl="Off (Cars only)" ;;
                    esac
                    dialog --backtitle "NFSU2 Settings" --title "World Toon Updated" \
                        --msgbox "\n  [OK] World Toon set to: $twlbl\n\n  Press A or Enter to continue." \
                        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
                fi
                ;;
            "Ink Outline")
                dialog \
                    --backtitle "NFSU2 Settings | Ink Outline: $OUTLINE_LABEL" \
                    --title "Ink Outline (Screen-Space)" \
                    --no-tags \
                    --ok-label "OK" \
                    --cancel-label "Exit" \
                    --default-item "$CURRENT_OUTLINE" \
                    --menu "\nAuto Modellista edge ink (R2+X in-game, skips 2D HUD):" \
                    15 60 5 \
                    "0" "Off (Best FPS)" \
                    "1" "Soft (Full-scene half-res)" \
                    "2" "Car Hull (Cars only, 2-pass)" \
                    "3" "Car Stencil (Cars only, mask)" \
                    "__BACK__" "Back" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                local orc=$?
                local oval
                oval=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
                rm -f "$CHOICE_TMP"
                [ $orc -eq 1 ] && exit 0
                    if [ -n "$oval" ] && [ "$oval" != "__BACK__" ] && [ "$oval" != "Back" ]; then
                    if [ "$oval" = "0" ] && [ "$CURRENT_GFX" != "anime" ]; then
                        del_cfg_key "NFSU2_OUTLINE"
                    else
                        set_cfg_key "NFSU2_OUTLINE" "$oval"
                    fi
                    local olbl="Off"
                    case "$oval" in
                        1) olbl="Soft" ;;
                        2) olbl="Car Hull" ;;
                        3) olbl="Car Stencil" ;;
                    esac
                    dialog --backtitle "NFSU2 Settings" --title "Ink Outline Updated" \
                        --msgbox "\n  [OK] Ink Outline set to: $olbl\n\n  Press A or Enter to continue." \
                        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
                fi
                ;;
            "Outline Width")
                dialog \
                    --backtitle "NFSU2 Settings | Outline Width: $OUTLINE_WIDTH_LABEL" \
                    --title "Outline Width" \
                    --no-tags \
                    --ok-label "OK" \
                    --cancel-label "Exit" \
                    --default-item "$CURRENT_OUTLINE_WIDTH" \
                    --menu "\nLine thickness for Car Hull & Car Stencil (R2+A in-game):" \
                    16 62 6 \
                    "1" "1 - Thin   (Hull 0.024 / Stencil 0.75px)" \
                    "2" "2 - Fine   (Hull 0.036 / Stencil 1.00px)" \
                    "3" "3 - Normal (Hull 0.052 / Stencil 1.25px, Default)" \
                    "4" "4 - Thick  (Hull 0.070 / Stencil 1.65px)" \
                    "5" "5 - Bold   (Hull 0.090 / Stencil 2.10px)" \
                    "__BACK__" "Back" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                local wrc=$?
                local wval
                wval=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
                rm -f "$CHOICE_TMP"
                [ $wrc -eq 1 ] && exit 0
                    if [ -n "$wval" ] && [ "$wval" != "__BACK__" ] && [ "$wval" != "Back" ]; then
                    if [ "$wval" = "3" ]; then
                        del_cfg_key "NFSU2_OUTLINE_WIDTH"
                    else
                        set_cfg_key "NFSU2_OUTLINE_WIDTH" "$wval"
                    fi
                    local wlbl="3 - Normal"
                    case "$wval" in
                        1) wlbl="1 - Thin" ;;
                        2) wlbl="2 - Fine" ;;
                        4) wlbl="4 - Thick" ;;
                        5) wlbl="5 - Bold" ;;
                    esac
                    dialog --backtitle "NFSU2 Settings" --title "Outline Width Updated" \
                        --msgbox "\n  [OK] Outline Width set to: $wlbl\n\n  Press A or Enter to continue." \
                        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
                fi
                ;;
        esac
    done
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
            --backtitle "NFSU2 Settings | ${title}: ${lbl_cur}" \
            --title "$title" \
            --no-tags \
            --ok-label "OK" \
            --cancel-label "Exit" \
            --default-item "$cur" \
            --menu "\nCurrent: ${lbl_cur}\n(Player car always stays full detail)" \
            15 60 5 \
            "0"  "Full (Default)" \
            "60" "Medium LOD (60px, no FX)" \
            "30" "Low LOD (30px, complete car)" \
            "15" "Lowest LOD (15px, fastest)" \
            "__BACK__" "Back" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
    elif [ "$target" = "player" ]; then
        title="Player Car Detail"
        key_m="NFSU2_PLAYER_LOD_PX"
        key_d=""
        cur="$CURRENT_PLR_LOD_PX"
        lbl_cur="$PLR_DETAIL_LABEL"

        dialog \
            --backtitle "NFSU2 Settings | ${title}: ${lbl_cur}" \
            --title "$title" \
            --no-tags \
            --ok-label "OK" \
            --cancel-label "Exit" \
            --default-item "$cur" \
            --menu "\nCurrent: ${lbl_cur}\n(Garage/Customization always stays Full)" \
            15 60 5 \
            "0"  "Full (Default)" \
            "60" "Medium LOD (60px)" \
            "30" "Low LOD (30px)" \
            "15" "Lowest LOD (15px, fastest)" \
            "__BACK__" "Back" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
    else
        title="Traffic Car Detail"
        key_m="NFSU2_TRAFFIC_MAX_MODELS"
        key_d="NFSU2_TRAFFIC_DETAIL"
        cur="$CURRENT_TRAF_MODELS"
        [ "$cur" != "0" ] && cur="6"
        lbl_cur="$TRAF_DETAIL_LABEL"

        dialog \
            --backtitle "NFSU2 Settings | ${title}: ${lbl_cur}" \
            --title "$title" \
            --no-tags \
            --ok-label "OK" \
            --cancel-label "Exit" \
            --default-item "$cur" \
            --menu "\nCurrent: ${lbl_cur}\n(Player car always stays full detail)" \
            13 58 3 \
            "0" "Full (Default)" \
            "6" "Optimized (All 4 wheels, no FX)" \
            "__BACK__" "Back" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
    fi

    local rc=$?
    local val
    val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"
    [ $rc -eq 1 ] && exit 0
    ( [ -z "$val" ] || [ "$val" = "__BACK__" ] || [ "$val" = "Back" ] ) && return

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
    dialog --backtitle "NFSU2 Settings" --title "${title} Updated" \
        --msgbox "\n  [OK] ${title} set to: ${lbl}\n\n  Press A or Enter to continue." \
        9 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
}


menu_ai_detail() {
    local LAST="Near LOD"
    while true; do
        gfx_scan_status
        local a_near="$AI_DETAIL_LABEL"
        local a_cnt="Off (All same)"
        [ -n "$CURRENT_AI_HI_CNT" ] && [ "$CURRENT_AI_HI_CNT" != "-1" ] && a_cnt="Top ${CURRENT_AI_HI_CNT} in front"
        local a_dist="${CURRENT_AI_HI_DIST:-10} m"
        local a_far="${CURRENT_AI_FAR_PX:-15} px"
        [ "$CURRENT_AI_FAR_PX" = "0" ] && a_far="Full (0)"
        local a_sh="Off (0)"
        [ "$CURRENT_AI_SHADOW" = "1" ] && a_sh="On (1)"
        local a_rf="Off (0)"
        [ "$CURRENT_AI_REFLECT" = "1" ] && a_rf="On (1)"
        [ "$CURRENT_AI_REFLECT" = "low" ] && a_rf="Low"

        dialog \
            --backtitle "NFSU2 Settings | AI Racer Detail" \
            --title "AI Racer Detail (Front-Priority)" \
            --default-item "$LAST" \
            --ok-label "OK" \
            --cancel-label "Exit" \
            --menu "\nNearest front AI cars use Near LOD; others/behind use Far LOD:" \
            17 64 7 \
            "Near LOD"        "$a_near" \
            "Near Count"      "$a_cnt" \
            "Near Distance"   "$a_dist" \
            "Far/Behind LOD"  "$a_far" \
            "AI Shadow"       "$a_sh" \
            "AI Reflection"   "$a_rf" \
            "Back" "" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

        local rc=$?
        local ch
        ch=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n')
        rm -f "$CHOICE_TMP"
        [ $rc -eq 1 ] && exit 0
        [ $rc -ne 0 ] || [ -z "$ch" ] && break
        LAST="$ch"

        local val
        case "$ch" in
            "Near LOD")
                do_select_car_detail "ai"
                ;;
            "Near Count")
                dialog --backtitle "NFSU2 Settings" --title "AI Near Count (In Front)" \
                    --no-tags --ok-label "OK" --cancel-label "Exit" \
                    --default-item "${CURRENT_AI_HI_CNT:--1}" \
                    --menu "\nMax nearest AI cars IN FRONT allowed Near LOD:" \
                    16 58 7 \
                    "-1" "Off (All AI use Near LOD)" \
                    "0"  "0 cars (All AI use Far LOD)" \
                    "1"  "1 car (Fastest + hero rival)" \
                    "2"  "2 cars (Balanced)" \
                    "3"  "3 cars" \
                    "4"  "4 cars" \
                    "__BACK__" "Back" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                rc=$?; val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n'); rm -f "$CHOICE_TMP"
                [ $rc -eq 1 ] && exit 0
                if [ -n "$val" ] && [ "$val" != "__BACK__" ] && [ "$val" != "Back" ]; then
                    if [ "$val" = "-1" ]; then del_cfg_key "NFSU2_AI_HI_LOD_COUNT"
                    else set_cfg_key "NFSU2_AI_HI_LOD_COUNT" "$val"; fi
                fi
                ;;
            "Near Distance")
                dialog --backtitle "NFSU2 Settings" --title "AI Near Distance" \
                    --no-tags --ok-label "OK" --cancel-label "Exit" \
                    --default-item "${CURRENT_AI_HI_DIST:-10}" \
                    --menu "\nMax distance ahead of player for Near LOD:" \
                    15 58 6 \
                    "5"  "5 m (Very short)" \
                    "10" "10 m (Recommended)" \
                    "15" "15 m" \
                    "20" "20 m" \
                    "30" "30 m" \
                    "__BACK__" "Back" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                rc=$?; val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n'); rm -f "$CHOICE_TMP"
                [ $rc -eq 1 ] && exit 0
                [ -n "$val" ] && [ "$val" != "__BACK__" ] && [ "$val" != "Back" ] && set_cfg_key "NFSU2_AI_HI_LOD_DIST" "$val"
                ;;
            "Far/Behind LOD")
                dialog --backtitle "NFSU2 Settings" --title "AI Far / Behind LOD" \
                    --no-tags --ok-label "OK" --cancel-label "Exit" \
                    --default-item "${CURRENT_AI_FAR_PX:-15}" \
                    --menu "\nLOD for AI cars behind player or beyond distance:" \
                    14 58 5 \
                    "15" "Lowest LOD (15px, fastest)" \
                    "30" "Low LOD (30px)" \
                    "60" "Medium LOD (60px)" \
                    "0"  "Full (Default)" \
                    "__BACK__" "Back" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                rc=$?; val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n'); rm -f "$CHOICE_TMP"
                [ $rc -eq 1 ] && exit 0
                [ -n "$val" ] && [ "$val" != "__BACK__" ] && [ "$val" != "Back" ] && set_cfg_key "NFSU2_AI_FAR_LOD_PX" "$val"
                ;;
            "AI Shadow")
                dialog --backtitle "NFSU2 Settings" --title "AI Car Shadow" \
                    --no-tags --ok-label "OK" --cancel-label "Exit" \
                    --default-item "${CURRENT_AI_SHADOW:-0}" \
                    --menu "\nToggle shadow for AI cars (player stays full):" \
                    12 54 3 \
                    "0" "Off (Faster)" \
                    "1" "On" \
                    "__BACK__" "Back" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                rc=$?; val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n'); rm -f "$CHOICE_TMP"
                [ $rc -eq 1 ] && exit 0
                [ -n "$val" ] && [ "$val" != "__BACK__" ] && [ "$val" != "Back" ] && set_cfg_key "NFSU2_AI_SHADOW" "$val"
                ;;
            "AI Reflection")
                dialog --backtitle "NFSU2 Settings" --title "AI Car Reflection" \
                    --no-tags --ok-label "OK" --cancel-label "Exit" \
                    --default-item "${CURRENT_AI_REFLECT:-0}" \
                    --menu "\nToggle reflection for AI cars (player stays full):" \
                    13 54 4 \
                    "0"   "Off (Faster)" \
                    "low" "Low" \
                    "1"   "On" \
                    "__BACK__" "Back" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                rc=$?; val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n'); rm -f "$CHOICE_TMP"
                [ $rc -eq 1 ] && exit 0
                [ -n "$val" ] && [ "$val" != "__BACK__" ] && [ "$val" != "Back" ] && set_cfg_key "NFSU2_AI_REFLECT" "$val"
                ;;
        esac
    done
}


menu_particles() {
    local LAST="Preset"
    while true; do
        gfx_scan_status
        local p_dens="${CURRENT_PART_DENSITY:-preset}"
        local p_max="${CURRENT_PART_MAX:-preset}"
        local p_quads="${CURRENT_PART_QUADS:-preset}"
        local p_batch="Pass (0)"
        case "$CURRENT_PART_BATCH" in
            1) p_batch="Adj Coalesce (1)" ;;
            2) p_batch="Sort+Merge (2)" ;;
        esac
        local p_scale="${CURRENT_PART_SCALE:-100}%"
        local p_style="Soft (default)"
        case "$CURRENT_PART_STYLE" in
            dense)      p_style="Dense (150%, 1.5m)" ;;
            opaque_ps1) p_style="Opaque PS1 (150%, 1.5m)" ;;
            custom)     p_style="Custom" ;;
        esac
        local p_alpha="${CURRENT_PART_ALPHA:-style}"
        [ -n "$CURRENT_PART_ALPHA" ] && p_alpha="${CURRENT_PART_ALPHA}%"
        local p_near="${CURRENT_PART_NEAR:-style}"
        [ -n "$CURRENT_PART_NEAR" ] && p_near="${CURRENT_PART_NEAR}m"
        local p_opq="${CURRENT_PART_OPAQUE:-style}"
        if [ -n "$CURRENT_PART_OPAQUE" ]; then
            if [ "$CURRENT_PART_OPAQUE" = "0" ]; then p_opq="Off"; else p_opq="On (${CURRENT_PART_OPAQUE})"; fi
        fi
        local p_ai="On"
        case "$CURRENT_PART_AI" in
            half) p_ai="Half (50%)" ;;
            off)  p_ai="Off" ;;
        esac
        local p_aidist="Off"
        [ -n "$CURRENT_PART_AI_DIST" ] && [ "$CURRENT_PART_AI_DIST" != "0" ] && p_aidist="${CURRENT_PART_AI_DIST}m"
        local p_rain="${CURRENT_PART_RAIN:-preset}"
        [ "$p_rain" = "1" ] && p_rain="On"
        [ "$p_rain" = "0" ] && p_rain="Off"
        local p_prio="${CURRENT_PART_PRIO:-preset}"
        local p_alw="${CURRENT_PART_ALWAYS:-preset}"
        [ "$p_alw" = "1" ] && p_alw="On"
        [ "$p_alw" = "0" ] && p_alw="Off"
        local p_vbo="Ring (2)"
        case "$CURRENT_VBO_STREAM" in
            1) p_vbo="Orphan+Map (1)" ;;
            0) p_vbo="Legacy SubData (0)" ;;
        esac

        local p_rain_d="${CURRENT_RAIN_DENS:-30}%"
        local p_frain="Off"
        [ "$CURRENT_FORCE_RAIN" = "1" ] && p_frain="On (always rain)"
        local p_srate="1/${CURRENT_STRETCH_RATE:-4} frames"
        [ "$CURRENT_STRETCH_RECT" = "0" ] && p_srate="Off (black risk)"
        dialog \
            --backtitle "NFSU2 Settings | Particles | $NFSU2_DIR" \
            --title "Particle System Settings" \
            --default-item "$LAST" \
            --ok-label "OK" \
            --cancel-label "Exit" \
            --menu "\nTune particle density, cap, rain & GLES VBO streaming:" \
            21 64 12 \
            "Preset"           "${PART_LABEL}" \
            "Smoke Style"      "${p_style}" \
            "Density %"        "${p_dens}" \
            "Max / Frame"      "${p_max}" \
            "Max Quads / f"    "${p_quads}" \
            "Quad Batch Mode"  "${p_batch}" \
            "Particle Scale"   "${p_scale}" \
            "Alpha / Opacity"  "${p_alpha}" \
            "Near-Cam Cull"    "${p_near}" \
            "Opaque Smoke"     "${p_opq}" \
            "Bot Particles"    "${p_ai}" \
            "Bot Part Dist"    "${p_aidist}" \
            "Rain Effect"      "${p_rain}" \
            "Rain Density %"   "${p_rain_d}" \
            "Force Rain"       "${p_frain}" \
            "Lens Drop Rate"   "${p_srate}" \
            "Max Priority"     "${p_prio}" \
            "Always-On Bypass" "${p_alw}" \
            "VBO Stream Mode"  "${p_vbo}" \
            "Reset Defaults"   "Clear overrides" \
            "Back" "" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
        local RET=$?
        [ $RET -eq 1 ] && exit 0
        local CH
        CH=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n')
        rm -f "$CHOICE_TMP"
        [ $RET -eq 1 ] && exit 0
        if [ -z "$CH" ] || [ "$CH" = "__BACK__" ] || [ "$CH" = "Back" ]; then
            break
        fi
        LAST="$CH"
        local VAL=""
        case "$CH" in
            "Preset")
                dialog --backtitle "NFSU2 Settings" --title "Particle Preset" \
                    --default-item "$CURRENT_PART_PRESET" --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nSelect particle preset:" 16 60 6 \
                    "off"    "Off (0% - fastest)" \
                    "low"    "Low (35%, max 8/f, rain off)" \
                    "medium" "Medium (60%, max 16/f, rain off)" \
                    "high"   "High (80%, max 32/f, rain on)" \
                    "full"   "Full (100%, unlimited, rain on)" \
                    "custom" "Custom (use overrides below)" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    if [ -n "$VAL" ]; then
                        set_cfg_key "NFSU2_PARTICLES_PRESET" "$VAL"
                        if [ "$VAL" != "custom" ]; then
                            del_cfg_key "NFSU2_PARTICLES_DENSITY"
                            del_cfg_key "NFSU2_PARTICLES_MAX_FRAME"
                            del_cfg_key "NFSU2_PARTICLES_MAX_QUADS"
                            del_cfg_key "NFSU2_PARTICLES_RAIN"
                del_cfg_key "NFSU2_RAIN_DENSITY"
                del_cfg_key "NFSU2_FORCE_RAIN"
                del_cfg_key "NFSU2_STRETCH_RATE"
                del_cfg_key "NFSU2_STRETCH_RECT"
                            del_cfg_key "NFSU2_PARTICLES_PRIORITY"
                            del_cfg_key "NFSU2_PARTICLES_ALWAYSON"
                        fi
                        dialog --backtitle "NFSU2 Settings" --title "Saved" \
                            --msgbox "\n  [OK] Particle Preset set to: $VAL\n\n  Press A or Enter to continue." \
                            9 52 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
                    fi
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Density %")
                dialog --backtitle "NFSU2 Settings" --title "Particle Density" \
                    --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nPercentage of emitters kept per frame:" 16 56 7 \
                    "100" "100% (Full)" "80" "80% (High)" "60" "60% (Medium)" \
                    "50" "50% (Half)" "35" "35% (Low)" "20" "20% (Minimal)" "0" "0% (None)" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    [ -n "$VAL" ] && set_cfg_key "NFSU2_PARTICLES_DENSITY" "$VAL" && set_cfg_key "NFSU2_PARTICLES_PRESET" "custom"
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Max / Frame")
                dialog --backtitle "NFSU2 Settings" --title "Max Emitters / Frame" \
                    --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nCap emitters per frame (prevents FPS spikes):" 16 56 7 \
                    "0" "Unlimited" "64" "64 / frame" "32" "32 / frame" \
                    "16" "16 / frame" "12" "12 / frame" "8" "8 / frame" "4" "4 / frame" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    [ -n "$VAL" ] && set_cfg_key "NFSU2_PARTICLES_MAX_FRAME" "$VAL" && set_cfg_key "NFSU2_PARTICLES_PRESET" "custom"
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Max Quads / f")
                dialog --backtitle "NFSU2 Settings" --title "Max Quads / Frame" \
                    --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nCap particle quad draws (sub_005C0AE0):" 15 56 6 \
                    "0" "Unlimited" "120" "120 / frame" "80" "80 (High)" \
                    "48" "48 (Medium)" "24" "24 (Low)" "12" "12 / frame" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    [ -n "$VAL" ] && set_cfg_key "NFSU2_PARTICLES_MAX_QUADS" "$VAL" && set_cfg_key "NFSU2_PARTICLES_PRESET" "custom"
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Quad Batch Mode")
                dialog --backtitle "NFSU2 Settings" --title "Quad Batch Mode" \
                    --default-item "$CURRENT_PART_BATCH" --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nCoalesce sub_005C0AE0 particle quad batches:" 13 58 3 \
                    "0" "Passthrough (default)" \
                    "1" "Adjacent Coalesce" \
                    "2" "Sort + Merge (experimental)" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    [ -n "$VAL" ] && set_cfg_key "NFSU2_PARTICLES_BATCH" "$VAL"
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Particle Scale")
                dialog --backtitle "NFSU2 Settings" --title "Particle Scale" \
                    --default-item "$CURRENT_PART_SCALE" --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nParticle quad size (% of original):" 16 56 7 \
                    "75"  "75% (Smaller)" \
                    "100" "100% (Original)" \
                    "120" "120% (Slightly bigger)" \
                    "140" "140% (Clearer)" \
                    "160" "160% (Large)" \
                    "200" "200% (Huge - more overdraw)" \
                    "250" "250% (Max)" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    [ -n "$VAL" ] && set_cfg_key "NFSU2_PARTICLES_SCALE" "$VAL"
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Smoke Style")
                dialog --backtitle "NFSU2 Settings" --title "Smoke / Overdraw Style" \
                    --default-item "$CURRENT_PART_STYLE" --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nDoes not override Max Quads (mix freely):" 15 62 4 \
                    "soft"       "Soft (alpha 100%, near 0m, blend)" \
                    "dense"      "Dense (alpha 150%, near 1.5m, blend)" \
                    "opaque_ps1" "Opaque PS1 (alpha 150%, 1.5m, ref 40)" \
                    "custom"     "Custom (use overrides below)" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    if [ -n "$VAL" ]; then
                        set_cfg_key "NFSU2_PARTICLES_STYLE" "$VAL"
                        if [ "$VAL" != "custom" ]; then
                            del_cfg_key "NFSU2_PARTICLES_ALPHA"
                            del_cfg_key "NFSU2_PARTICLES_NEAR_CULL"
                            del_cfg_key "NFSU2_PARTICLES_OPAQUE"
                        fi
                    fi
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Alpha / Opacity")
                dialog --backtitle "NFSU2 Settings" --title "Particle Alpha Boost" \
                    --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nAlpha multiplier (pair with lower Max Quads):" 16 58 6 \
                    "100" "100% (Original)" \
                    "125" "125% (Slightly thicker)" \
                    "150" "150% (Thick)" \
                    "180" "180% (Very thick)" \
                    "220" "220% (Dense)" \
                    "300" "300% (Max solid alpha)" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    [ -n "$VAL" ] && set_cfg_key "NFSU2_PARTICLES_ALPHA" "$VAL" && set_cfg_key "NFSU2_PARTICLES_STYLE" "custom"
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Near-Cam Cull")
                dialog --backtitle "NFSU2 Settings" --title "Near-Camera Cull" \
                    --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nDrop huge smoke quads closer than distance:" 15 58 5 \
                    "0"   "Off (default)" \
                    "1.5" "1.5 m (lens only, keeps launch smoke)" \
                    "2.5" "2.5 m (balanced)" \
                    "3.5" "3.5 m (aggressive)" \
                    "5.0" "5.0 m (max)" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    [ -n "$VAL" ] && set_cfg_key "NFSU2_PARTICLES_NEAR_CULL" "$VAL" && set_cfg_key "NFSU2_PARTICLES_STYLE" "custom"
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Opaque Smoke")
                dialog --backtitle "NFSU2 Settings" --title "Opaque Smoke (Alpha Test)" \
                    --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nReplace smoke alpha-blend with Z-write cutout:" 15 60 5 \
                    "0"   "Off (soft blended smoke)" \
                    "25"  "On - Very full (ref 25)" \
                    "40"  "On - Balanced PS1 (ref 40)" \
                    "60"  "On - Crisp cutout (ref 60)" \
                    "90"  "On - Sparse cutout (ref 90)" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    [ -n "$VAL" ] && set_cfg_key "NFSU2_PARTICLES_OPAQUE" "$VAL" && set_cfg_key "NFSU2_PARTICLES_STYLE" "custom"
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Bot Particles")
                dialog --backtitle "NFSU2 Settings" --title "Bot / AI Particles" \
                    --default-item "$CURRENT_PART_AI" --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nThrottle non-player emitters (keeps player car 100%):" 13 60 3 \
                    "on"   "On (all bot particles)" \
                    "half" "Half (50% bot particles)" \
                    "off"  "Off (player car only)" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    [ -n "$VAL" ] && set_cfg_key "NFSU2_PARTICLES_AI" "$VAL"
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Bot Part Dist")
                dialog --backtitle "NFSU2 Settings" --title "Bot Particle Cull Distance" \
                    --default-item "$CURRENT_PART_AI_DIST" --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nDrop bot/distant emitters beyond distance:" 16 58 6 \
                    "0"  "Off (unlimited)" \
                    "15" "15 m (very aggressive)" \
                    "20" "20 m (recommended)" \
                    "30" "30 m (balanced)" \
                    "45" "45 m (far only)" \
                    "60" "60 m (very far)" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    [ -n "$VAL" ] && set_cfg_key "NFSU2_PARTICLES_AI_DIST" "$VAL"
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Rain Effect")
                dialog --backtitle "NFSU2 Settings" --title "Rain Effect" \
                    --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nToggle rain particle pass (sub_0061EEA0):" 12 52 2 \
                    "1" "On" "0" "Off" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    [ -n "$VAL" ] && set_cfg_key "NFSU2_PARTICLES_RAIN" "$VAL" && set_cfg_key "NFSU2_PARTICLES_PRESET" "custom"
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Rain Density %")
                dialog --backtitle "NFSU2 Settings" --title "Rain Density" \
                    --default-item "${CURRENT_RAIN_DENS:-30}" --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nActive rain drops (% of 400):" 16 56 7 \
                    "100" "100% (400 drops - PC default)" \
                    "75"  "75%  (300 drops)" \
                    "50"  "50%  (200 drops)" \
                    "40"  "40%  (160 drops)" \
                    "30"  "30%  (120 drops - R36H 30 FPS)" \
                    "20"  "20%  (80 drops - lightest)" \
                    "0"   "0%   (Off)" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    [ -n "$VAL" ] && set_cfg_key "NFSU2_RAIN_DENSITY" "$VAL"
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Force Rain")
                dialog --backtitle "NFSU2 Settings" --title "Force Rain" \
                    --default-item "${CURRENT_FORCE_RAIN:-0}" --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nForce rain on regardless of weather:" 12 56 2 \
                    "0" "Off (normal weather)" \
                    "1" "On  (always rain)" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    [ -n "$VAL" ] && set_cfg_key "NFSU2_FORCE_RAIN" "$VAL"
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Lens Drop Rate")
                dialog --backtitle "NFSU2 Settings" --title "Lens Drop Refraction Rate" \
                    --default-item "${CURRENT_STRETCH_RATE:-4}" --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nScreen copy refresh rate for glass drops:" 15 58 5 \
                    "1" "Every frame (heaviest)" \
                    "2" "Every 2nd frame (15 Hz)" \
                    "3" "Every 3rd frame (10 Hz)" \
                    "4" "Every 4th frame (recommended)" \
                    "6" "Every 6th frame (lightest)" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    [ -n "$VAL" ] && set_cfg_key "NFSU2_STRETCH_RECT" "1" && set_cfg_key "NFSU2_STRETCH_RATE" "$VAL"
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Max Priority")
                dialog --backtitle "NFSU2 Settings" --title "Max Emitter Priority" \
                    --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nAllow emitters up to priority level (0..3):" 14 56 4 \
                    "3" "3 - All layers" "2" "2 - Skip level 3" \
                    "1" "1 - High only" "0" "0 - Critical only" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    [ -n "$VAL" ] && set_cfg_key "NFSU2_PARTICLES_PRIORITY" "$VAL" && set_cfg_key "NFSU2_PARTICLES_PRESET" "custom"
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Always-On Bypass")
                dialog --backtitle "NFSU2 Settings" --title "Always-On Bypass" \
                    --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nAllow critical emitters to bypass thinning:" 12 56 2 \
                    "1" "On (default)" "0" "Off (throttle all)" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    [ -n "$VAL" ] && set_cfg_key "NFSU2_PARTICLES_ALWAYSON" "$VAL" && set_cfg_key "NFSU2_PARTICLES_PRESET" "custom"
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "VBO Stream Mode")
                dialog --backtitle "NFSU2 Settings" --title "GLES VBO Stream Mode" \
                    --default-item "$CURRENT_VBO_STREAM" --ok-label "OK" --cancel-label "Exit" \
                    --menu "\nDynamic vertex buffer upload path:" 13 58 3 \
                    "2" "Ring Buffer (fastest, recommended)" \
                    "1" "Orphan + MapBufferRange" \
                    "0" "Legacy glBufferSubData" \
                    "Back" "" \
                    2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
                _prc=$?; VAL=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n'); rm -f "$CHOICE_TMP"
                [ $_prc -eq 1 ] && exit 0
                if [ -n "$VAL" ] && [ "$VAL" != "__BACK__" ] && [ "$VAL" != "Back" ]; then
                    [ -n "$VAL" ] && set_cfg_key "NFSU2_VBO_STREAM" "$VAL"
                fi
                rm -f "$CHOICE_TMP"
                ;;
            "Reset Defaults")
                del_cfg_key "NFSU2_PARTICLES_PRESET"
                del_cfg_key "NFSU2_PARTICLES_DENSITY"
                del_cfg_key "NFSU2_PARTICLES_MAX_FRAME"
                del_cfg_key "NFSU2_PARTICLES_MAX_QUADS"
                del_cfg_key "NFSU2_PARTICLES_BATCH"
                del_cfg_key "NFSU2_PARTICLES_SCALE"
                del_cfg_key "NFSU2_PARTICLES_STYLE"
                del_cfg_key "NFSU2_PARTICLES_ALPHA"
                del_cfg_key "NFSU2_PARTICLES_NEAR_CULL"
                del_cfg_key "NFSU2_PARTICLES_OPAQUE"
                del_cfg_key "NFSU2_PARTICLES_AI"
                del_cfg_key "NFSU2_PARTICLES_AI_DIST"
                del_cfg_key "NFSU2_PARTICLES_RAIN"
                del_cfg_key "NFSU2_RAIN_DENSITY"
                del_cfg_key "NFSU2_FORCE_RAIN"
                del_cfg_key "NFSU2_STRETCH_RATE"
                del_cfg_key "NFSU2_STRETCH_RECT"
                del_cfg_key "NFSU2_PARTICLES_PRIORITY"
                del_cfg_key "NFSU2_PARTICLES_ALWAYSON"
                del_cfg_key "NFSU2_VBO_STREAM"
                dialog --backtitle "NFSU2 Settings" --title "Reset" \
                    --msgbox "\n  [OK] Particle overrides cleared.\n\n  Press A or Enter to continue." \
                    9 50 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
                ;;
        esac
    done
}

menu_graphic() {
    local LAST_CHOICE="Graphics Profile"
    while true; do
        gfx_scan_status

        dialog \
            --backtitle "NFSU2 Settings | Graphic | $NFSU2_DIR" \
            --title "Graphic Settings" \
            --default-item "$LAST_CHOICE" \
            --ok-label "OK" \
            --cancel-label "Exit" \
            --menu "\nRuntime-only settings (in-game Display options save automatically):" \
            21 62 12 \
            "Graphics Profile"   "${GFX_LABEL}" \
            "Resolution"         "${SCALE_LABEL}" \
            "FPS Limit"          "${CURRENT_FPS} FPS" \
            "Draw Distance"      "${VIS_LABEL}" \
            "Building LOD"       "${BLDG_LOD_LABEL}" \
            "Texture Size"       "${TEX_SIZE_LABEL}" \
            "Cartoon Style"      "${TOON_LABEL}" \
            "Car Reflect Rate"   "${REFL_LABEL}" \
            "Player Car Detail"  "${PLR_DETAIL_LABEL}" \
            "AI Racer Detail"    "${AI_DETAIL_LABEL}" \
            "Traffic Car Detail" "${TRAF_DETAIL_LABEL}" \
            "Particle System"    "${PART_LABEL}" \
            "Back" "" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

        local RET=$?
        local CHOICE
        CHOICE=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n')
        rm -f "$CHOICE_TMP"

        [ $RET -eq 1 ] && exit 0
        [ $RET -eq 1 ] && exit 0
        if [ -z "$CHOICE" ] || [ "$CHOICE" = "__BACK__" ] || [ "$CHOICE" = "Back" ]; then
            break
        fi

        LAST_CHOICE="$CHOICE"

        case "$CHOICE" in
            "Graphics Profile")   do_select_graphics ;;
            "Resolution")         do_select_resolution ;;
            "FPS Limit")          do_select_fps ;;
            "Draw Distance")      do_select_draw_distance ;;
            "Building LOD")       do_select_building_lod ;;
            "Texture Size")       do_select_texture_size ;;
            "Cartoon Style")      menu_cartoon_style ;;
            "Car Reflect Rate")   do_select_half_reflect ;;
            "Player Car Detail")  do_select_car_detail "player" ;;
            "AI Racer Detail")    menu_ai_detail ;;
            "Traffic Car Detail") do_select_car_detail "traffic" ;;
            "Particle System")    menu_particles ;;
        esac
    done
}


# ==============================================================================
# MODULE 2: CONTROLS
# ==============================================================================

# ------------------------------------------------------------------------------
# Configuration State Management
# ------------------------------------------------------------------------------
CFG_PRESET="PS2_Classic"
CFG_THROTTLE="B"
CFG_BRAKE="Y"
CFG_EBRAKE="A"
CFG_NITROUS="R1"
CFG_SHIFT_UP="R2"
CFG_SHIFT_DOWN="L2"
CFG_LOOK_BACK="L1"
CFG_CAMERA="X"
CFG_RESET_CAR="Select"

load_config() {
    if [ -f "$CONTROLS_CFG" ]; then
        while IFS='=' read -r key val || [ -n "$key" ]; do
            key=$(echo "$key" | tr -d ' \r\n' | tr '[:lower:]' '[:upper:]')
            val=$(echo "$val" | cut -d'#' -f1 | tr -d ' \r\n')
            [ -z "$key" ] || [ "${key:0:1}" = "#" ] && continue

            case "$key" in
                PRESET)     CFG_PRESET="$val" ;;
                THROTTLE)   CFG_THROTTLE="$val" ;;
                BRAKE)      CFG_BRAKE="$val" ;;
                EBRAKE)     CFG_EBRAKE="$val" ;;
                NITROUS)    CFG_NITROUS="$val" ;;
                SHIFT_UP)   CFG_SHIFT_UP="$val" ;;
                SHIFT_DOWN) CFG_SHIFT_DOWN="$val" ;;
                LOOK_BACK)  CFG_LOOK_BACK="$val" ;;
                CAMERA)     CFG_CAMERA="$val" ;;
                RESET_CAR)  CFG_RESET_CAR="$val" ;;
            esac
        done < "$CONTROLS_CFG"
    else
        if [ -f "$NFSU2_CFG" ] && grep -q 'SDL_GAMECONTROLLERCONFIG' "$NFSU2_CFG"; then
            CFG_PRESET="Custom"
        else
            CFG_PRESET="Default"
        fi
    fi
}

name_to_btn() {
    case "$1" in
        B) echo "b0" ;;
        A) echo "b1" ;;
        Y) echo "b3" ;;
        X) echo "b2" ;;
        L1) echo "b4" ;;
        R1) echo "b5" ;;
        L2) echo "b6" ;;
        R2) echo "b7" ;;
        Select) echo "b12" ;;
        Start) echo "b13" ;;
        *) echo "" ;;
    esac
}

save_config() {
    # 1. Save state to controls.cfg
    cat > "$CONTROLS_CFG" << EOF
# Need for Speed: Underground 2 - Gamepad Configuration
# Generated by NFSU2 Settings | Controls Manager
PRESET=$CFG_PRESET
THROTTLE=$CFG_THROTTLE
BRAKE=$CFG_BRAKE
EBRAKE=$CFG_EBRAKE
NITROUS=$CFG_NITROUS
SHIFT_UP=$CFG_SHIFT_UP
SHIFT_DOWN=$CFG_SHIFT_DOWN
LOOK_BACK=$CFG_LOOK_BACK
CAMERA=$CFG_CAMERA
RESET_CAR=$CFG_RESET_CAR
EOF

    # 2. Translate logical game actions to physical buttons on GO-Super Gamepad
    local b_thr=$(name_to_btn "$CFG_THROTTLE")
    local b_brk=$(name_to_btn "$CFG_BRAKE")
    local b_ebrk=$(name_to_btn "$CFG_EBRAKE")
    local b_cam=$(name_to_btn "$CFG_CAMERA")
    local b_nit=$(name_to_btn "$CFG_NITROUS")
    local b_look=$(name_to_btn "$CFG_LOOK_BACK")
    local b_shup=$(name_to_btn "$CFG_SHIFT_UP")
    local b_shdn=$(name_to_btn "$CFG_SHIFT_DOWN")

    [ -z "$b_thr" ] && b_thr="b0"
    [ -z "$b_ebrk" ] && b_ebrk="b1"
    [ -z "$b_brk" ] && b_brk="b3"
    [ -z "$b_cam" ] && b_cam="b2"
    [ -z "$b_look" ] && b_look="b4"
    [ -z "$b_nit" ] && b_nit="b5"
    [ -z "$b_shdn" ] && b_shdn="b6"
    [ -z "$b_shup" ] && b_shup="b7"

    # Assemble SDL_GAMECONTROLLERCONFIG for R36H / R36S
    local map_str="1900bb3e4b4800000011000000010000,GO-Super Gamepad,a:${b_thr},b:${b_ebrk},x:${b_brk},y:${b_cam},leftshoulder:${b_look},rightshoulder:${b_nit},lefttrigger:${b_shdn},righttrigger:${b_shup},back:b12,dpdown:b9,dpleft:b10,dpright:b11,dpup:b8,guide:b16,leftstick:b14,leftx:a0,lefty:a1,rightstick:b15,rightx:a2,righty:a3,start:b13,platform:Linux,"

    # 3. Update nfsu2.cfg so the recompiled engine applies it on launch
    if [ -f "$NFSU2_CFG" ]; then
        sed -i '/SDL_GAMECONTROLLERCONFIG/d' "$NFSU2_CFG" 2>/dev/null || true
        echo "export SDL_GAMECONTROLLERCONFIG=\"$map_str\"" >> "$NFSU2_CFG"
    fi
    sync
}

apply_preset() {
    local preset="$1"
    CFG_PRESET="$preset"
    case "$preset" in
        PS2_Classic)
            CFG_THROTTLE="B"
            CFG_BRAKE="Y"
            CFG_EBRAKE="A"
            CFG_NITROUS="R1"
            CFG_SHIFT_UP="R2"
            CFG_SHIFT_DOWN="L2"
            CFG_LOOK_BACK="L1"
            CFG_CAMERA="X"
            CFG_RESET_CAR="Select"
            ;;
        Modern_Triggers)
            CFG_THROTTLE="R2"
            CFG_BRAKE="L2"
            CFG_EBRAKE="A"
            CFG_NITROUS="R1"
            CFG_SHIFT_UP="B"
            CFG_SHIFT_DOWN="Y"
            CFG_LOOK_BACK="L1"
            CFG_CAMERA="X"
            CFG_RESET_CAR="Select"
            ;;
    esac
    save_config
}

# ------------------------------------------------------------------------------
# Button Picker Dialog Helper
# ------------------------------------------------------------------------------
BUTTON_LIST=(
    "B"      "Bottom"
    "A"      "Right"
    "Y"      "Left"
    "X"      "Top"
    "R1"     "Right Shoulder"
    "L1"     "Left Shoulder"
    "R2"     "Right Trigger"
    "L2"     "Left Trigger"
    "Start"  "Start Button"
    "Select" "Select Button"
)

pick_button() {
    local title="$1"
    local current_val="$2"

    dialog \
        --backtitle "NFSU2 Settings | Controls | Setting: $title" \
        --title "Select Button for $title" \
        --ok-label "OK" \
        --cancel-label "Exit" \
        --default-item "$current_val" \
        --menu "\nChoose button for $title:\n(Current: $current_val)" \
        17 56 11 \
        "${BUTTON_LIST[@]}" \
        "Back" "" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local ret=$?
    local chosen=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"

    if [ $ret -eq 1 ]; then
        echo "$current_val"
        return 2
    fi
    if [ -n "$chosen" ] && [ "$chosen" != "__BACK__" ] && [ "$chosen" != "Back" ]; then
        echo "$chosen"
        return 0
    fi
    echo "$current_val"
    return 1
}

set_driving_button() {
    local action="$1"
    local title="$2"
    local current_val="$3"

    local new_val
    new_val=$(pick_button "$title" "$current_val")
    local _pb_rc=$?
    [ $_pb_rc -eq 2 ] && exit 0
    if [ $_pb_rc -ne 0 ] || [ "$new_val" = "$current_val" ] || [ -z "$new_val" ]; then
        return
    fi

    # Swap with any other driving action that currently uses new_val
    [ "$action" != "THROTTLE" ]   && [ "$CFG_THROTTLE" = "$new_val" ]   && CFG_THROTTLE="$current_val"
    [ "$action" != "BRAKE" ]      && [ "$CFG_BRAKE" = "$new_val" ]      && CFG_BRAKE="$current_val"
    [ "$action" != "EBRAKE" ]     && [ "$CFG_EBRAKE" = "$new_val" ]     && CFG_EBRAKE="$current_val"
    [ "$action" != "NITROUS" ]    && [ "$CFG_NITROUS" = "$new_val" ]    && CFG_NITROUS="$current_val"
    [ "$action" != "SHIFT_UP" ]   && [ "$CFG_SHIFT_UP" = "$new_val" ]   && CFG_SHIFT_UP="$current_val"
    [ "$action" != "SHIFT_DOWN" ] && [ "$CFG_SHIFT_DOWN" = "$new_val" ] && CFG_SHIFT_DOWN="$current_val"
    [ "$action" != "LOOK_BACK" ]  && [ "$CFG_LOOK_BACK" = "$new_val" ]  && CFG_LOOK_BACK="$current_val"
    [ "$action" != "CAMERA" ]     && [ "$CFG_CAMERA" = "$new_val" ]     && CFG_CAMERA="$current_val"
    [ "$action" != "RESET_CAR" ]  && [ "$CFG_RESET_CAR" = "$new_val" ]  && CFG_RESET_CAR="$current_val"

    case "$action" in
        THROTTLE)   CFG_THROTTLE="$new_val" ;;
        BRAKE)      CFG_BRAKE="$new_val" ;;
        EBRAKE)     CFG_EBRAKE="$new_val" ;;
        NITROUS)    CFG_NITROUS="$new_val" ;;
        SHIFT_UP)   CFG_SHIFT_UP="$new_val" ;;
        SHIFT_DOWN) CFG_SHIFT_DOWN="$new_val" ;;
        LOOK_BACK)  CFG_LOOK_BACK="$new_val" ;;
        CAMERA)     CFG_CAMERA="$new_val" ;;
        RESET_CAR)  CFG_RESET_CAR="$new_val" ;;
    esac

    CFG_PRESET="Custom"
    save_config
}

menu_customize_driving() {
    while true; do
        dialog \
            --backtitle "NFSU2 Settings | Controls | Custom" \
            --title "Customize Controls" \
            --ok-label "OK" \
            --cancel-label "Exit" \
            --menu "\nSelect a driving function to reassign:\n" \
            19 64 10 \
            "1" "Throttle / Accelerate     [$CFG_THROTTLE]" \
            "2" "Brake / Reverse           [$CFG_BRAKE]" \
            "3" "E-Brake / Handbrake       [$CFG_EBRAKE]" \
            "4" "Nitrous Boost             [$CFG_NITROUS]" \
            "5" "Shift Up (Manual)         [$CFG_SHIFT_UP]" \
            "6" "Shift Down (Manual)       [$CFG_SHIFT_DOWN]" \
            "7" "Look Back                 [$CFG_LOOK_BACK]" \
            "8" "Change Camera             [$CFG_CAMERA]" \
            "9" "Reset Car                 [$CFG_RESET_CAR]" \
            "Back" "" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

        local ret=$?
        local sel=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
        rm -f "$CHOICE_TMP"

        [ $ret -eq 1 ] && exit 0
        [ $ret -eq 1 ] && exit 0
        if [ -z "$sel" ] || [ "$sel" = "__BACK__" ] || [ "$sel" = "Back" ]; then
            break
        fi

        case "$sel" in
            1) set_driving_button "THROTTLE"   "Throttle"      "$CFG_THROTTLE" ;;
            2) set_driving_button "BRAKE"      "Brake"         "$CFG_BRAKE" ;;
            3) set_driving_button "EBRAKE"     "E-Brake"       "$CFG_EBRAKE" ;;
            4) set_driving_button "NITROUS"    "Nitrous"       "$CFG_NITROUS" ;;
            5) set_driving_button "SHIFT_UP"   "Shift Up"      "$CFG_SHIFT_UP" ;;
            6) set_driving_button "SHIFT_DOWN" "Shift Down"    "$CFG_SHIFT_DOWN" ;;
            7) set_driving_button "LOOK_BACK"  "Look Back"     "$CFG_LOOK_BACK" ;;
            8) set_driving_button "CAMERA"     "Change Camera" "$CFG_CAMERA" ;;
            9) set_driving_button "RESET_CAR"  "Reset Car"     "$CFG_RESET_CAR" ;;
        esac
    done
}

# ------------------------------------------------------------------------------
# Save Profile Scanner & Reset Helpers (3-Tier NFSU2 CRC32)
# ------------------------------------------------------------------------------
PROFILES=()
PROFILE_PATHS=()
PROFILE_STATES=()

scan_save_profiles() {
    PROFILES=()
    PROFILE_PATHS=()
    PROFILE_STATES=()

    if [ -d "$SAVE_ROOT" ]; then
        while IFS= read -r -d '' pdir; do
            pname="$(basename "$pdir")"
            pfile="$pdir/$pname"
            if [ -f "$pfile" ]; then
                fsize=$(stat -c%s "$pfile" 2>/dev/null || wc -c < "$pfile" | tr -d ' ')
                if [ "$fsize" -eq 54966 ]; then
                    # Check controller block [0xD278:0xD6B6]
                    state=$(python3 -c '
import sys
with open(sys.argv[1], "rb") as f:
    f.seek(0xD278)
    blk = f.read(0x43E)
print("Default" if all(b == 0 for b in blk) else "Custom/Saved")
' "$pfile" 2>/dev/null || echo "Unknown")
                    PROFILES+=("$pname")
                    PROFILE_PATHS+=("$pfile")
                    PROFILE_STATES+=("$state")
                fi
            fi
        done < <(find "$SAVE_ROOT" -mindepth 1 -maxdepth 1 -type d -print0 2>/dev/null | sort -z)
    fi
}

reset_single_profile_file() {
    local target_file="$1"
    local prof_name="$2"
    local timestamp
    timestamp="$(date +%Y%m%d_%H%M%S)"
    local bak_file="$BACKUP_CTRL_DIR/${prof_name}_${timestamp}.bak"

    # Backup current save with timestamp before patching
    cp -f "$target_file" "$bak_file" 2>/dev/null || return 1

    python3 - "$target_file" << 'PYEOF'
import sys
import struct

POLY = 0x04c11db7
TABLE = []
for i in range(256):
    c = (i << 24) & 0xffffffff
    for _ in range(8):
        c = ((c << 1) ^ POLY) & 0xffffffff if (c & 0x80000000) else (c << 1) & 0xffffffff
    TABLE.append(c)

def nfsu2_crc(data: bytes, start: int = 0, end: int = None) -> int:
    if end is None:
        end = len(data)
    if end - start < 4:
        return 0
    first = ((data[start] << 24) | (data[start + 1] << 16) | (data[start + 2] << 8) | data[start + 3]) & 0xffffffff
    r = (~first) & 0xffffffff
    for i in range(start + 4, end):
        r = (((r << 8) | data[i]) ^ TABLE[(r >> 24) & 0xff]) & 0xffffffff
    return (~r) & 0xffffffff

path = sys.argv[1]
with open(path, "rb") as f:
    raw = bytearray(f.read())

if len(raw) != 0xD6B6 or raw[0:4] != b"20CM":
    sys.exit(1)

# Zero out the 6 runtime controller binding records at 0xD278..0xD6B6 (0x43E bytes)
raw[0xD278:0xD6B6] = b"\x00" * (0xD6B6 - 0xD278)

# Recalculate Block A, Block B, and Header CRCs
crc_a = nfsu2_crc(raw, 0x1C, 0x24)
crc_b = nfsu2_crc(raw, 0x24, 0xD6B6)
struct.pack_into("<I", raw, 0x10, crc_a)
struct.pack_into("<I", raw, 0x14, crc_b)

crc_hdr = nfsu2_crc(raw, 0x00, 0x18)
struct.pack_into("<I", raw, 0x18, crc_hdr)

with open(path, "wb") as f:
    f.write(raw)
PYEOF
    return $?
}

menu_reset_config() {
    dialog --backtitle "NFSU2 Settings | Controls | Reset Config" --title "Reset Config to Defaults" \
        --yesno "\nReset all launcher gamepad configs back to default?\n\nThis removes controls.cfg and SDL_GAMECONTROLLERCONFIG from nfsu2.cfg.\n\nProceed with reset?" \
        11 58 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
    if [ $? -eq 0 ]; then
        CFG_PRESET="Default"
        rm -f "$CONTROLS_CFG" 2>/dev/null || true
        if [ -f "$NFSU2_CFG" ]; then
            sed -i '/SDL_GAMECONTROLLERCONFIG/d' "$NFSU2_CFG" 2>/dev/null || true
        fi
        sync
        dialog --backtitle "NFSU2 Settings | Controls | Reset Config" --title "Reset Complete" \
            --msgbox "\n  [OK] Custom button mappings removed!\n\n  Game config restored to pure default.\n\n  Press A or Enter to continue." \
            10 54 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
        return 0
    fi
    return 1
}

menu_reset_save() {
    scan_save_profiles
    local count="${#PROFILES[@]}"

    if [ "$count" -eq 0 ]; then
        dialog --backtitle "NFSU2 Settings | Controls | Reset Save" --title "No Profiles Found" \
            --msgbox "\n  [!] No NFSU2 save profiles found in:\n\n  $SAVE_ROOT\n\n  Press A or Enter to return." \
            10 60 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
        return 1
    fi

    local menu_items=()
    menu_items+=("ALL" "All Profiles ($count found)")
    local idx=0
    while [ "$idx" -lt "$count" ]; do
        local num=$((idx + 1))
        menu_items+=("$num" "Profile: ${PROFILES[$idx]}  [${PROFILE_STATES[$idx]}]")
        idx=$((idx + 1))
    done

    dialog \
        --backtitle "NFSU2 Settings | Controls | Reset Save" \
        --title "Reset Save Controls" \
        --ok-label "OK" \
        --cancel-label "Exit" \
        --menu "\nSelect a profile to reset in-game controls to default\n(Career progress, cars & cash are 100% preserved):" \
        17 62 7 \
        "${menu_items[@]}" \
        "Back" "" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"
    local ret=$?
    local sel=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"

    [ $ret -eq 1 ] && exit 0
    if [ -z "$sel" ] || [ "$sel" = "__BACK__" ] || [ "$sel" = "Back" ]; then
        return 1
    fi

    local fixed_list=""
    local fixed_count=0

    if [ "$sel" = "ALL" ]; then
        local i=0
        while [ "$i" -lt "$count" ]; do
            if reset_single_profile_file "${PROFILE_PATHS[$i]}" "${PROFILES[$i]}"; then
                fixed_list="${fixed_list} ${PROFILES[$i]}"
                fixed_count=$((fixed_count + 1))
            fi
            i=$((i + 1))
        done
    else
        local target_idx=$((sel - 1))
        if [ "$target_idx" -ge 0 ] && [ "$target_idx" -lt "$count" ]; then
            if reset_single_profile_file "${PROFILE_PATHS[$target_idx]}" "${PROFILES[$target_idx]}"; then
                fixed_list="${PROFILES[$target_idx]}"
                fixed_count=1
            fi
        fi
    fi

    sync

    if [ "$fixed_count" -gt 0 ]; then
        dialog --backtitle "NFSU2 Settings | Controls | Reset Save" --title "Reset Complete" \
            --msgbox "\n  [OK] Save Controls Reset to Factory Default!\n\n  * Profile(s) :$fixed_list\n  * Career/Cash: 100% Preserved & Checksum Verified\n  * Backup     : Saved in .backup_controls/\n\n  Press A or Enter to continue." \
            12 60 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
        return 0
    else
        dialog --backtitle "NFSU2 Settings | Controls | Reset Save" --title "Error" \
            --msgbox "\n  [!] Failed to reset profile save file.\n\n  Press A or Enter to continue." \
            9 56 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
        return 1
    fi
}

menu_reset() {
    while true; do
        dialog \
            --backtitle "NFSU2 Settings | Controls | Reset" \
            --title "Reset Controls" \
            --ok-label "OK" \
            --cancel-label "Exit" \
            --menu "\nSelect what you want to reset to default:\n" \
            13 58 3 \
            "1" "Config  (controls.cfg & nfsu2.cfg)" \
            "2" "Save    (In-game save bindings + backup)" \
            "Back" "" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

        local ret=$?
        local sel=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
        rm -f "$CHOICE_TMP"

        [ $ret -eq 1 ] && exit 0
        [ $ret -eq 1 ] && exit 0
        if [ -z "$sel" ] || [ "$sel" = "__BACK__" ] || [ "$sel" = "Back" ]; then
            break
        fi

        case "$sel" in
            1) menu_reset_config && break ;;
            2) menu_reset_save && break ;;
        esac
    done
}


menu_controls() {
    mkdir -p "$BACKUP_CTRL_DIR"
    load_config
    local LAST_CHOICE="1"
    while true; do
        dialog \
            --backtitle "NFSU2 Settings | Controls | $NFSU2_DIR" \
            --title "Controls" \
            --default-item "$LAST_CHOICE" \
            --ok-label "OK" \
            --cancel-label "Exit" \
            --menu "\nActive Preset: $CFG_PRESET" \
            13 54 5 \
            "1" "PS2 Classic" \
            "2" "Modern Trigger" \
            "3" "Custom" \
            "4" "Reset" \
            "Back" "" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

        local RET=$?
        local CHOICE
        CHOICE=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
        rm -f "$CHOICE_TMP"

        [ $RET -eq 1 ] && exit 0
        [ $RET -eq 1 ] && exit 0
        if [ -z "$CHOICE" ] || [ "$CHOICE" = "__BACK__" ] || [ "$CHOICE" = "Back" ]; then
            break
        fi

        LAST_CHOICE="$CHOICE"

        case "$CHOICE" in
            1)
                apply_preset "PS2_Classic"
                dialog --backtitle "NFSU2 Settings | Controls" --title "Preset Applied" \
                    --msgbox "\n  [OK] Preset 'PS2 Classic' applied successfully!\n\n  * Throttle: B (Bottom)  * Brake: Y (Left)\n  * E-Brake:  A (Right)   * Camera: X (Top)\n\n  Press A or Enter to continue." \
                    11 58 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
                ;;
            2)
                apply_preset "Modern_Triggers"
                dialog --backtitle "NFSU2 Settings | Controls" --title "Preset Applied" \
                    --msgbox "\n  [OK] Preset 'Modern Trigger' applied successfully!\n\n  * Throttle: R2 Trigger  * Brake: L2 Trigger\n  * E-Brake:  A (Right)   * Nitro: R1 Shoulder\n\n  Press A or Enter to continue." \
                    11 58 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
                ;;
            3)
                menu_customize_driving
                ;;
            4)
                menu_reset
                ;;
        esac
    done
}


# ==============================================================================
# MODULE 3 & 4: LANGUAGE & OTHER
# ==============================================================================

INTRO_FILES=("ealogo.vp6" "THX_logo.vp6" "FMVOpening.vp6" "PSA.vp6")

thai_scan_status() {
    # Check Thai Patch Status via marker flag
    THAI_INSTALLED=0
    if [ -f "$NFSU2_DIR/.nfsu2_thai" ]; then
        THAI_INSTALLED=1
    fi

    # Check if Thai assets are bundled/available for installation
    HAS_THAI_ASSETS=0
    if [ -n "$THAI_ASSETS_DIR" ] && [ -f "$THAI_ASSETS_DIR/LANGUAGES/Thailand.bin" ] && [ -f "$THAI_ASSETS_DIR/LANGUAGES/LanguageTextures.bin" ]; then
        HAS_THAI_ASSETS=1
    fi

    # Check if Thailand.bin is present in game gamedata/LANGUAGES
    HAS_THAI_INSTALLED=0
    if [ "$THAI_INSTALLED" -eq 1 ] || [ -f "$GAMEDATA/LANGUAGES/Thailand.bin" ] || [ -f "$GAMEDATA/languages/thailand.bin" ]; then
        HAS_THAI_INSTALLED=1
    fi

    # Active Language
    CURRENT_LANG="$(read_cfg_key "NFSU2_LANG")"
    [ -z "$CURRENT_LANG" ] && CURRENT_LANG="English"

    # Subtitles Status
    CURRENT_SUB="$(read_cfg_key "NFSU2_SUBTITLES")"
    case "$CURRENT_SUB" in
        1) SUB_LABEL="On" ;;
        0) SUB_LABEL="Off" ;;
        *) SUB_LABEL="Auto" ;;
    esac

    # Attract Mode Status
    CURRENT_ATTRACT="$(read_cfg_key "NFSU2_ATTRACT_MODE")"
    case "$CURRENT_ATTRACT" in
        0) ATTRACT_LABEL="Off" ;;
        1) ATTRACT_LABEL="On" ;;
        *) CURRENT_ATTRACT="auto"; ATTRACT_LABEL="Auto" ;;
    esac

    # Check Fast Boot / Intro Status via NFSU2_SKIP_INTRO in nfsu2.cfg
    CURRENT_SKIP_INTRO="$(read_cfg_key "NFSU2_SKIP_INTRO")"
    case "$CURRENT_SKIP_INTRO" in
        1)
            INTRO_STATUS="Skipped"
            FAST_BOOT_ACTIVE=1
            ;;
        *)
            CURRENT_SKIP_INTRO="0"
            INTRO_STATUS="Normal"
            FAST_BOOT_ACTIVE=0
            ;;
    esac
}

# ------------------------------------------------------------------------------
# 6. Action Implementations
# ------------------------------------------------------------------------------

# Shared Yes/No menu helper using <Select> and <Exit> buttons.
# Returns: 0 = yes, 1 = no, 2 = Exit/Cancel/ESC
ask_yesno_menu() {
    local title="$1" prompt="$2" h="$3" w="$4" def="$5" yes_lbl="$6" no_lbl="$7"
    local tmp="/tmp/nfsu2_thai_yn_$$"
    local ret choice
    if [ "$def" = "no" ]; then
        dialog --backtitle "NFSU2 Settings" --title "$title" \
            --ok-label "OK" --cancel-label "Exit" --default-item "no" \
            --menu "$prompt" "$h" "$w" 2 \
            "no" "$no_lbl" \
            "yes" "$yes_lbl" \
            2> "$tmp" < "$DIALOG_IN" > "$DIALOG_OUT"
    else
        dialog --backtitle "NFSU2 Settings" --title "$title" \
            --ok-label "OK" --cancel-label "Exit" --default-item "yes" \
            --menu "$prompt" "$h" "$w" 2 \
            "yes" "$yes_lbl" \
            "no" "$no_lbl" \
            2> "$tmp" < "$DIALOG_IN" > "$DIALOG_OUT"
    fi
    ret=$?
    choice=$(cat "$tmp" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$tmp"
    [ $ret -ne 0 ] && return 2
    [ "$choice" = "yes" ] && return 0
    [ "$choice" = "no" ] && return 1
    return 2
}

do_install_thai() {
    IS_REINSTALL="${1:-0}"
    ENABLE_FASTBOOT=0
    ENABLE_ATTRACT_PATCH=0

    if [ "$IS_REINSTALL" -eq 1 ]; then
        ask_yesno_menu "Confirm Re-install" \
            "\nRe-install NFSU2 Thai Edition?\n\nThis will re-apply:\n  * Thailand.bin & HD Thai font textures\n  * Patched SPEED2.EXE (Thai font streaming)\n  * ARM64 Subtitles, Video NEON & Joypad GPS patches\n  * Language setting set to Thai\n\nExisting .backup_thai/ and Intro Movies state preserved." \
            19 66 "yes" \
            "Yes - Proceed with Re-install" \
            "No  - Back to menu"
        [ $? -ne 0 ] && return

        GAUGE_TITLE="Re-installing Thai Edition"
        SUCCESS_TITLE="Re-install Successful"
        SUCCESS_HEADER="[OK] Thai Localization Re-installed Successfully!"
        FASTBOOT_DESC="Preserved ($INTRO_STATUS)"
    else
        ask_yesno_menu "Fast Boot Option" \
            "\nWould you like to enable Fast Boot (Skip Intro Movies)?" \
            11 62 "yes" \
            "Yes - Direct boot to Title Screen" \
            "No  - Keep original intro movies"
        RC_FASTBOOT=$?

        if [ "$RC_FASTBOOT" -ne 0 ] && [ "$RC_FASTBOOT" -ne 1 ]; then
            return
        fi
        [ "$RC_FASTBOOT" -eq 0 ] && ENABLE_FASTBOOT=1

        if [ "$ENABLE_FASTBOOT" -eq 1 ]; then
            ask_yesno_menu "Attract Mode Option" \
                "\nAlso patch Title Attract Mode?" \
                11 62 "no" \
                "Yes - Keep Title music playing past 30s" \
                "No  - Default (Original behavior)"
            RC_ATTRACT=$?

            if [ "$RC_ATTRACT" -ne 0 ] && [ "$RC_ATTRACT" -ne 1 ]; then
                return
            fi
            [ "$RC_ATTRACT" -eq 0 ] && ENABLE_ATTRACT_PATCH=1
        fi

        GAUGE_TITLE="Installing Thai Edition"
        SUCCESS_TITLE="Install Successful"
        SUCCESS_HEADER="[OK] Thai Localization Installed Successfully!"
        if [ "$ENABLE_FASTBOOT" -eq 1 ]; then
            if [ "$ENABLE_ATTRACT_PATCH" -eq 1 ]; then
                FASTBOOT_DESC="Enabled (Attract Mode patched)"
            else
                FASTBOOT_DESC="Enabled (Attract Mode default)"
            fi
        else
            FASTBOOT_DESC="Disabled (Keep intro movies)"
        fi
    fi

    # Validate required US car models (CIVIC & RSX) before modifying any game files
    CARS_DIR=""
    for cand_cars in "$GAMEDATA/CARS" "$GAMEDATA/cars"; do
        if [ -d "$cand_cars" ]; then
            CARS_DIR="$cand_cars"
            break
        fi
    done
    HAS_CIVIC=0
    HAS_RSX=0
    if [ -n "$CARS_DIR" ]; then
        ([ -d "$CARS_DIR/CIVIC" ] || [ -d "$CARS_DIR/civic" ]) && HAS_CIVIC=1
        ([ -d "$CARS_DIR/RSX" ] || [ -d "$CARS_DIR/rsx" ]) && HAS_RSX=1
    fi
    if [ "$HAS_CIVIC" -eq 0 ] || [ "$HAS_RSX" -eq 0 ]; then
        dialog --backtitle "NFSU2 Settings" --title "Unsupported Game Region" \
            --msgbox "\n  [!] Missing required car models: CARS/CIVIC and/or CARS/RSX\n\n  Thai SPEED2.EXE (US v1.0) requires CIVIC & RSX in gamedata/CARS/.\n  Please use the US PC game data or install nfsu2_cars_us.zip first.\n\n  Aborted without modifying game files.\n\n  Press A or Enter to return." \
            13 68 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
        return
    fi

    (
        echo "10" ; echo "XXX" ; echo "Backing up original game files..." ; echo "XXX"
        mkdir -p "$BACKUP_DIR"
        EXE="$GAMEDATA/SPEED2.EXE"
        [ ! -f "$EXE" ] && [ -f "$GAMEDATA/speed2.exe" ] && EXE="$GAMEDATA/speed2.exe"
        if [ -f "$EXE" ] && [ ! -f "$BACKUP_DIR/SPEED2.EXE" ]; then
            cp -f "$EXE" "$BACKUP_DIR/SPEED2.EXE"
        fi
        if [ -f "$CFG_FILE" ] && [ ! -f "$BACKUP_DIR/nfsu2.cfg" ]; then
            cp -f "$CFG_FILE" "$BACKUP_DIR/nfsu2.cfg"
        fi
        for bin_name in "nfsu2.aarch64.v10" "nfsu2.aarch64.v12" "nfsu2.aarch64"; do
            if [ -f "$NFSU2_DIR/$bin_name" ] && [ ! -f "$BACKUP_DIR/$bin_name" ]; then
                cp -f "$NFSU2_DIR/$bin_name" "$BACKUP_DIR/$bin_name"
            fi
        done
        if [ -f "$GAMEDATA/LANGUAGES/LanguageTextures.bin" ] && [ ! -f "$BACKUP_DIR/LanguageTextures.bin" ]; then
            cp -f "$GAMEDATA/LANGUAGES/LanguageTextures.bin" "$BACKUP_DIR/LanguageTextures.bin"
        fi
        sleep 0.4

        echo "30" ; echo "XXX" ; echo "Installing Thailand.bin and Thai font textures..." ; echo "XXX"
        mkdir -p "$GAMEDATA/LANGUAGES"
        if [ -n "$THAI_ASSETS_DIR" ]; then
            if [ -f "$THAI_ASSETS_DIR/LANGUAGES/Thailand.bin" ]; then
                cp -f "$THAI_ASSETS_DIR/LANGUAGES/Thailand.bin" "$GAMEDATA/LANGUAGES/Thailand.bin"
                cp -f "$THAI_ASSETS_DIR/LANGUAGES/Thailand.bin" "$GAMEDATA/LANGUAGES/thailand.bin" 2>/dev/null || true
            fi
            if [ -f "$THAI_ASSETS_DIR/LANGUAGES/LanguageTextures.bin" ]; then
                cp -f "$THAI_ASSETS_DIR/LANGUAGES/LanguageTextures.bin" "$GAMEDATA/LANGUAGES/LanguageTextures.bin"
            fi
        fi
        sleep 0.4

        echo "55" ; echo "XXX" ; echo "Patching SPEED2.EXE for Thai font streaming..." ; echo "XXX"
        PREPATCHED_EXE=""
        if [ -n "$THAI_ASSETS_DIR" ] && [ -f "$THAI_ASSETS_DIR/SPEED2.EXE" ]; then
            fsize=$(stat -c%s "$THAI_ASSETS_DIR/SPEED2.EXE" 2>/dev/null || wc -c < "$THAI_ASSETS_DIR/SPEED2.EXE" | tr -d ' ')
            if [ "$fsize" -eq 4788224 ]; then
                PREPATCHED_EXE="$THAI_ASSETS_DIR/SPEED2.EXE"
            fi
        fi

        if [ -n "$PREPATCHED_EXE" ]; then
            cp -f "$PREPATCHED_EXE" "$GAMEDATA/SPEED2.EXE"
            cp -f "$PREPATCHED_EXE" "$GAMEDATA/speed2.exe" 2>/dev/null || true
        elif [ -f "$EXE" ]; then
            python3 -c '
import sys
target = sys.argv[1]
patches = [
    (0x10CEF0, b"\xb0\x01\xc3\x90\x90\x90\x90\x90"),
    (0x153703, b"\xeb\x12" + b"\x90" * 18),
    (0x1B7677, b"\x75\x51"),
    (0x39A6E8, b"LANGUAGES\\THAILAND.BIN"),
    (0x39A700, b"THAILAND"),
    (0x3F6F40, b"\x9d\x61\x15\x48"),
    (0x3F6F48, b"\xff\x23\x38\xa7"),
    (0x3F70C0, b"\x0b\x00\x00\x00"),
    (0x3F7108, b"\x0b\x00\x00\x00"),
    (0x3FCA00, b"\x0b\x00\x00\x00"),
]
with open(target, "r+b") as f:
    for off, val in patches:
        f.seek(off); f.write(val)
' "$EXE" 2>/dev/null || true
            cp -f "$EXE" "$GAMEDATA/SPEED2.EXE"
            cp -f "$EXE" "$GAMEDATA/speed2.exe" 2>/dev/null || true
        fi
        sleep 0.4

        echo "75" ; echo "XXX" ; echo "Patching ARM64 binary (Subtitles, Video NEON & GPS)..." ; echo "XXX"
        for bin_file in "$NFSU2_DIR/nfsu2.aarch64.v10" "$NFSU2_DIR/nfsu2.aarch64.v12" "$NFSU2_DIR/nfsu2.aarch64"; do
            [ -f "$bin_file" ] || continue
            python3 - "$bin_file" << 'PYEOF' 2>/dev/null || true
import re, struct, sys

path = sys.argv[1]
with open(path, "rb") as f:
    raw = bytearray(f.read())

modified = False

# 1. Subtitle patches (v10: 87,349,296 bytes)
if len(raw) == 87349296:
    sub_patches = [
        (0x1FD660, b"\x41\xd0\x3b\xd5\x20\xa0\x40\x39\x00\x00\x00\x32\x20\xa0\x00\x39\x20\x38\x40\xb9\x00\x10\x00\x11\x20\x38\x00\xb9\xc0\x03\x5f\xd6"),
        (0x3B62EF0, b"\x58\x00\x00\x14"),
    ]
    for off, val in sub_patches:
        if raw[off : off + len(val)] != val:
            raw[off : off + len(val)] = val
            modified = True

# 2. Video Render Performance patches (NEON + Async Lock + Persistent Upload)
def p32(words):
    return struct.pack(f"<{len(words)}I", *words)

syms = {}
if len(raw) >= 64 and raw[:4] == b"\x7fELF" and raw[4] == 2:
    try:
        e_shoff = struct.unpack("<Q", raw[40:48])[0]
        e_shentsize, e_shnum, e_shstrndx = struct.unpack("<HHH", raw[58:64])
        secs = []
        for i in range(e_shnum):
            o = e_shoff + i * e_shentsize
            h = struct.unpack("<IIQQQQIIQQ", raw[o : o + 64])
            secs.append((h[0], h[1], h[4], h[5], h[6], h[9]))
        shstr = raw[secs[e_shstrndx][2] : secs[e_shstrndx][2] + secs[e_shstrndx][3]]
        sym_s = str_s = None
        for n_i, typ, off, sz, lnk, esz in secs:
            nm = shstr[n_i : shstr.find(b"\x00", n_i)].decode("ascii", "ignore")
            if typ == 2 and nm == ".symtab":
                sym_s, str_s = (off, sz, esz or 24), secs[lnk]
                break
        if sym_s and str_s:
            sdata = raw[sym_s[0] : sym_s[0] + sym_s[1]]
            tdata = raw[str_s[2] : str_s[2] + str_s[3]]
            for i in range(0, len(sdata), sym_s[2]):
                st_n, _, _, _, st_v, _ = struct.unpack("<IBBHQQ", sdata[i : i + 24])
                if st_n:
                    nm = tdata[st_n : tdata.find(b"\x00", st_n)].decode("ascii", "ignore")
                    syms[nm] = st_v
    except Exception:
        pass

def sym_off(name, delta=0, fb=None):
    va = syms[name] + delta if name in syms else fb
    if va is not None and 0x400000 <= va < len(raw) + 0x400000:
        return va - 0x400000
    return None

p5a_off = next((sym_off(s) for s in ("sub_006FFAA7", "sub_006FFD4A") if s in syms), None)
if p5a_off is None:
    if len(raw) == 87349296: p5a_off = 0x47C0440 - 0x400000
    elif len(raw) == 88589712: p5a_off = 0x48C6C40 - 0x400000

p5b_off = next((sym_off(s) for s in ("sub_0070CCE8", "sub_0070CF98") if s in syms), None)
if p5b_off is None:
    if len(raw) == 87349296: p5b_off = 0x4D16B90 - 0x400000
    elif len(raw) == 88589712: p5b_off = 0x4959D00 - 0x400000

p5a_orig_v10 = p32([
    0xA9B87BFD, 0xD53BD041, 0x910003FD, 0xA90153F3, 0x91400034, 0x9100A294, 0xA9025BF5, 0x5285478B,
    0x72A0020B, 0xA90363F7, 0xD2C00218, 0xA9046BF9, 0x52856797, 0x72A00217, 0xA90573FB, 0xF001957A,
    0x9112235A, 0xF9003FE1, 0xB9401281, 0xB9400E88, 0x51001027, 0x51002024, 0x51003022, 0x29428E85,
    0x51004029, 0xB9401E86, 0x7940928C, 0x2948368E, 0xB8274B08, 0xB8244B05, 0xB8224B03, 0x11001025,
    0x11003023, 0x11004022, 0x11002024, 0x11005021, 0xB8294B06, 0x9001959C, 0x913BE39C, 0xB8634B07,
    0xB8624B08, 0x5285279B, 0x72A0021B,
])
p5a_orig_v12 = p32([
    0xA9B87BFD, 0xD53BD041, 0x910003FD, 0xA90153F3, 0x91400034, 0x9100A294, 0xA9025BF5, 0x5285478B,
    0x72A0020B, 0xA90363F7, 0xD2C00218, 0xA9046BF9, 0x52856797, 0x72A00217, 0xA90573FB, 0x900196DA,
    0x9112635A, 0xF9003FE1, 0xB9401281, 0xB9400E88, 0x51001027, 0x51002024, 0x51003022, 0x29428E85,
    0x51004029, 0xB9401E86, 0x7940928C, 0x2948368E, 0xB8274B08, 0xB8244B05, 0xB8224B03, 0x11001025,
    0x11003023, 0x11004022, 0x11002024, 0x11005021, 0xB8294B06, 0xB00196DC, 0x913C239C, 0xB8634B07,
    0xB8624B08, 0x5285279B, 0x72A0021B,
])
p5a_prev = p32([
    0xD53BD041, 0xB9403822, 0x11001040, 0xB9003820, 0xB900283F, 0xD2C00208, 0x8B224102, 0x29409043,
    0x29419845, 0xB9401447, 0x6B0600EB, 0x540003E9, 0x53037D6B, 0x0B0B0469, 0x0B0B008A, 0x2905A829,
    0x8B234103, 0x8B244104, 0x8B254105, 0x8B264106, 0xD2893C0C, 0xF2A0102C, 0x8B0C010C, 0x9120018D,
    0x912001AE, 0x3840148F, 0x384014B0, 0xFC6F59A2, 0xFC7059C3, 0x4E630C42, 0x3940006F, 0x39400470,
    0x91000863, 0xFC6F5980, 0xFC705981, 0x4E620C00, 0x4E620C21, 0x6E081C20, 0x2E212800, 0xFC0084C0,
    0x7100056B, 0x54FFFE01, 0xD65F03C0,
])
p5a_new = p32([
    0xD53BD041, 0xB9403822, 0x11001040, 0xB9003820, 0xB900283F, 0xD2C00208, 0x8B224102, 0x29409043,
    0x29419845, 0xB9401447, 0x6B0600EB, 0x540003E9, 0x53037D6B, 0x0B0B0469, 0x0B0B008A, 0x2905A829,
    0x8B234103, 0x8B244104, 0x8B254105, 0x8B264106, 0xD2893C0C, 0xF2A0102C, 0x8B0C010C, 0x9120018D,
    0x912001AE, 0x3840148F, 0x384014B0, 0xFC6F59A2, 0xFC7059C3, 0x4E630C42, 0x3940006F, 0x39400470,
    0x91000863, 0xFC6F5980, 0xFC705981, 0x4E620C00, 0x4E620C21, 0x6E180420, 0x2E212800, 0xFC0084C0,
    0x7100056B, 0x54FFFE01, 0xD65F03C0,
])

video_sites = [
    (sym_off("_ZN2rt16textureLockAsyncEjPKjPjS2_", 0x3E0, 0x49B860), [p32([0x366FEDF9])], p32([0xD503201F])),
    (sym_off("_ZN2rt4execERKNS_3CmdE", 0x4D0, 0x4A3640), [p32([0x52800004])], p32([0x52840004])),
    (sym_off("_ZN2rt4execERKNS_3CmdE", 0x58C, 0x4A36FC), [p32([0x52800004])], p32([0x52840004])),
    (sym_off("_ZN9d3d9_gles21IDirect3DSurface9GLES10UnlockRectEv", 0x310, 0x4CE8D0),
     [p32([0xF9403260, 0xF9400AA1, 0xF900327F, 0xA900FEBF, 0xB4000060, 0xCB000021])],
     p32([0x39410E60, 0x350000C0, 0xF9403260, 0xF900327F, 0xA900FEBF, 0xB4000040])),
    (sym_off("_ZN9d3d9_gles17convertRowToRGBA8E10_D3DFORMATPKhPhj", 0x2BC, 0x4C869C),
     [p32([0x34FFEFC3, 0x8B234823, 0xD503201F, 0x39400820, 0x39000080, 0x91001021, 0x385FD020, 0x39000480,
           0x91001084, 0x385FC020, 0x381FE080, 0x385FF020, 0x381FF080, 0xEB01007F, 0x54FFFEA1, 0xD65F03C0]),
      p32([0x71004063, 0x540000E3, 0x4CDF0420, 0x4EA01C04, 0x4EA21C40, 0x4EA41C82, 0x4C9F0480, 0x17FFFFF9,
           0x31004063, 0x54FFEEA0, 0xB8404425, 0x5AC008A6, 0x138660A5, 0xB8004485, 0x71000463, 0x17FFFFFA])],
     p32([0x71004063, 0x540000E3, 0x4CDF0020, 0x4EA01C04, 0x4EA21C40, 0x4EA41C82, 0x4C9F0080, 0x17FFFFF9,
          0x31004063, 0x54FFEEA0, 0xB8404425, 0x5AC008A6, 0x138660A5, 0xB8004485, 0x71000463, 0x17FFFFFA])),
    (p5a_off, [p5a_orig_v10, p5a_orig_v12, p5a_prev], p5a_new),
    (p5b_off,
     [p32([0xA9B87BFD, 0x52BBD5A6, 0x910003FD, 0xA90153F3, 0xD53BD054, 0x91400293, 0x9100A273,
           0xA9025BF5, 0xD28000C5, 0xA90363F7, 0xD2C00217, 0xA9046BF9, 0xD2800024])],
     p32([0xD53BD041, 0xB9403822, 0x11001040, 0xB9003820, 0xB900283F, 0xD2C00208, 0x8B224102,
          0x29409043, 0xB9400C45, 0xB823491F, 0xB824491F, 0xB825491F, 0xD65F03C0])),
]

for f_off, orig_list, new_b in video_sites:
    if f_off is not None and f_off + len(new_b) <= len(raw):
        cur = bytes(raw[f_off : f_off + len(new_b)])
        if cur != new_b and any(cur == ob for ob in orig_list):
            raw[f_off : f_off + len(new_b)] = new_b
            modified = True

# 3. Joypad GPS & Space patches (Menu Mode: Button X -> DIK_C, Button Y -> DIK_SPACE)
for orig_b, patch_b, expected_cnt in [
    (bytes.fromhex("e0 87 0a 39"), bytes.fromhex("e0 5b 0a 39"), 1),
    (bytes.fromhex("e1 87 0a 39"), bytes.fromhex("e1 5b 0a 39"), 1),
    (bytes.fromhex("42 a8 40 39 e2 07 01 39"), bytes.fromhex("42 a8 40 39 e2 db 00 39"), 2),
]:
    if raw.count(orig_b) == expected_cnt:
        raw = bytearray(raw.replace(orig_b, patch_b))
        modified = True

re_y = re.compile(b"(\x43\xac\x40\x39.{4})\xe3\x27\x00\x39", re.DOTALL)
y_matches = list(re_y.finditer(raw))
if len(y_matches) == 1:
    m = y_matches[0]
    raw[m.end() - 4 : m.end()] = bytes.fromhex("e3 07 01 39")
    modified = True

if modified:
    with open(path, "wb") as f:
        f.write(raw)
PYEOF
        done

        # Configure nfsu2.cfg
        if [ -f "$CFG_FILE" ]; then
            if grep -q "^NFSU2_LANG=" "$CFG_FILE"; then
                sed -i 's/^NFSU2_LANG=.*/NFSU2_LANG=Thai/' "$CFG_FILE" 2>/dev/null || true
            else
                echo "NFSU2_LANG=Thai" >> "$CFG_FILE"
            fi
        else
            cat << 'EOF' > "$CFG_FILE"
NFSU2_GRAPHICS=performance
NFSU2_FPS=30
NFSU2_LANG=Thai
NFSU2_DRAW_DIST=200
NFSU2_REGISTRY_EXTRA=""
EOF
        fi

        # Apply Fast Boot & optional Attract Mode patch if requested
        if [ "$ENABLE_FASTBOOT" -eq 1 ]; then
            echo "90" ; echo "XXX" ; echo "Enabling Fast Boot (Skipping intro movies)..." ; echo "XXX"
            for f in "${INTRO_FILES[@]}"; do
                target_f="$MOVIES_DIR/$f"
                backup_f="$MOVIES_DIR/_$f"
                if [ -f "$target_f" ]; then
                    file_sz=$(stat -c%s "$target_f" 2>/dev/null || wc -c < "$target_f" | tr -d ' ')
                    if [ "$file_sz" -le 2500 ]; then
                        rm -f "$target_f"
                    else
                        if [ ! -f "$backup_f" ]; then
                            mv -f "$target_f" "$backup_f"
                        else
                            rm -f "$target_f"
                        fi
                    fi
                fi
            done
            if [ "$ENABLE_ATTRACT_PATCH" -eq 1 ]; then
                apply_attract_patch 1
            fi
            sleep 0.3
        fi

        touch "$NFSU2_DIR/.nfsu2_thai"
        sync
        echo "100" ; echo "XXX" ; echo "Installation completed successfully!" ; echo "XXX"
        sleep 0.5
    ) | dialog --backtitle "NFSU2 Settings" --title "$GAUGE_TITLE" \
        --gauge "\nApplying Thai translation, HD fonts & subtitles..." 8 54 0 \
        > "$DIALOG_OUT" 2>/dev/null

    dialog --backtitle "NFSU2 Settings" --title "$SUCCESS_TITLE" \
        --msgbox "\n  $SUCCESS_HEADER\n\n  * Engine    : Subtitles, Video NEON & GPS\n  * Language  : Thai (Subtitles active)\n  * Fast Boot : $FASTBOOT_DESC\n\n  Press A or Enter to exit." \
        12 58 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null

    exit 0
}

do_uninstall_thai() {
    ask_yesno_menu "Confirm Uninstallation" \
        "\nAre you sure you want to restore original game files?\n\n* Restores original SPEED2.EXE and binaries from backup\n* Resets in-game language to English\n* Preserves player saves safely" \
        15 62 "no" \
        "Yes - Uninstall and restore original files" \
        "No  - Back to menu"

    if [ $? -ne 0 ]; then
        return
    fi

    (
        echo "15" ; echo "XXX" ; echo "Checking backup files in .backup_thai/..." ; echo "XXX" ; sleep 0.3
        EXE_RESTORED=0
        if [ -d "$BACKUP_DIR" ]; then
            if [ -f "$BACKUP_DIR/SPEED2.EXE" ]; then
                cp -f "$BACKUP_DIR/SPEED2.EXE" "$GAMEDATA/SPEED2.EXE"
                cp -f "$BACKUP_DIR/SPEED2.EXE" "$GAMEDATA/speed2.exe" 2>/dev/null || true
                EXE_RESTORED=1
            fi
            echo "40" ; echo "XXX" ; echo "Restoring original ARM64 engine binaries..." ; echo "XXX" ; sleep 0.3
            for bin_name in "nfsu2.aarch64.v10" "nfsu2.aarch64.v12" "nfsu2.aarch64"; do
                if [ -f "$BACKUP_DIR/$bin_name" ]; then
                    cp -f "$BACKUP_DIR/$bin_name" "$NFSU2_DIR/$bin_name"
                fi
            done
            if [ -f "$BACKUP_DIR/LanguageTextures.bin" ]; then
                cp -f "$BACKUP_DIR/LanguageTextures.bin" "$GAMEDATA/LANGUAGES/LanguageTextures.bin"
            fi
            if [ -f "$BACKUP_DIR/nfsu2.cfg" ]; then
                cp -f "$BACKUP_DIR/nfsu2.cfg" "$CFG_FILE"
            fi
        fi

        # If backup was missing, restore SPEED2.EXE via exact in-place unpatch
        if [ "$EXE_RESTORED" -eq 0 ]; then
            echo "50" ; echo "XXX" ; echo "Unpatching SPEED2.EXE in-place..." ; echo "XXX" ; sleep 0.3
            for exe_target in "$GAMEDATA/SPEED2.EXE" "$GAMEDATA/speed2.exe"; do
                if [ -f "$exe_target" ] && [ "$(stat -c%s "$exe_target" 2>/dev/null || wc -c < "$exe_target" | tr -d ' ')" -eq 4788224 ]; then
                    python3 -c '
import sys
target = sys.argv[1]
unpatches = [
    (0x10CEF0, b"\xe8\xcb\x37\x06\x00\x83\xf8\x05"),
    (0x153703, b"\xe8\xb8\xcf\x01\x00\x83\xf8\x04\x74\x0a\xe8\xae\xcf\x01\x00\x83\xf8\x0c\x75\x0e"),
    (0x1B7678, b"K"),
    (0x39A6F2, b"JAPANESE"),
    (0x39A700, b"JAPANESE"),
    (0x3F6F40, b"\x5f\x2f\x19\x15"),
    (0x3F6F48, b"\xc1\xf1\x3b\x74"),
    (0x3F70C0, b"\x0a\x00\x00\x00"),
    (0x3F7108, b"\x0a\x00\x00\x00"),
    (0x3FCA00, b"\xff\xff\xff\xff"),
]
with open(target, "r+b") as f:
    for off, val in unpatches:
        f.seek(off); f.write(val)
' "$exe_target" 2>/dev/null || true
                fi
            done
        fi

        echo "70" ; echo "XXX" ; echo "Removing Thailand.bin localization file..." ; echo "XXX" ; sleep 0.3
        rm -f "$GAMEDATA/LANGUAGES/Thailand.bin" "$GAMEDATA/LANGUAGES/thailand.bin" 2>/dev/null || true
        rm -f "$NFSU2_DIR/.nfsu2_thai" 2>/dev/null || true

        echo "80" ; echo "XXX" ; echo "Restoring intro movies if skipped..." ; echo "XXX"
        for f in "${INTRO_FILES[@]}"; do
            target_f="$MOVIES_DIR/$f"
            backup_f="$MOVIES_DIR/_$f"
            if [ -f "$backup_f" ]; then
                rm -f "$target_f" 2>/dev/null || true
                mv -f "$backup_f" "$target_f"
            fi
        done

        echo "90" ; echo "XXX" ; echo "Resetting language to English..." ; echo "XXX"
        if [ -f "$CFG_FILE" ]; then
            sed -i 's/^NFSU2_LANG=.*/NFSU2_LANG=English/' "$CFG_FILE" 2>/dev/null || true
        fi
        sync
        echo "100" ; echo "XXX" ; echo "Uninstallation completed!" ; echo "XXX" ; sleep 0.4
    ) | dialog --backtitle "NFSU2 Settings" --title "Restoring Original Game" \
        --gauge "\nRestoring untouched files from backup..." 8 54 0 \
        > "$DIALOG_OUT" 2>/dev/null

    dialog --backtitle "NFSU2 Settings" --title "Restore Complete" \
        --msgbox "\n  [OK] Original Game Files Restored Successfully!\n\n  * SPEED2.EXE and binaries restored from backup\n  * In-game language reset to English\n  * Player save games are 100% safe\n\n  Press A or Enter to exit." \
        12 58 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null

    exit 0
}

do_toggle_language() {
    target_l="$1"
    if [ -f "$CFG_FILE" ]; then
        if grep -q "^NFSU2_LANG=" "$CFG_FILE"; then
            sed -i "s/^NFSU2_LANG=.*/NFSU2_LANG=$target_l/" "$CFG_FILE" 2>/dev/null || true
        else
            echo "NFSU2_LANG=$target_l" >> "$CFG_FILE"
        fi
    else
        cat << EOF > "$CFG_FILE"
NFSU2_GRAPHICS=performance
NFSU2_FPS=30
NFSU2_LANG=$target_l
NFSU2_DRAW_DIST=200
NFSU2_REGISTRY_EXTRA=""
EOF
    fi
    sync

    if [ "$target_l" = "Thai" ]; then
        msg="\n  [OK] Language switched to: THAI\n\n  * Subtitles and game text will display in Thai.\n\n  Press A or Enter to continue."
    else
        msg="\n  [OK] Language switched to: ENGLISH\n\n  * Game text will display in original English.\n\n  Press A or Enter to continue."
    fi

    dialog --backtitle "NFSU2 Settings" --title "Language Switched" \
        --msgbox "$msg" 10 56 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
}

is_attract_patched() {
    python3 - "$NFSU2_DIR" << 'PYEOF' 2>/dev/null
import os, struct, sys

nfsu2_dir = sys.argv[1]
prefix = bytes.fromhex("a51c0853bf000a6a")
suffix = bytes.fromhex("0a200051c31000110102c0d20430005100400051234863b87402409194a20091904e9d52100fa07230482ab8")
patch_pat = prefix + struct.pack("<I", 0x14000059) + suffix
known_offs = (0x3C6E768, 0x3D57958)

for name in ("nfsu2.aarch64", "nfsu2.aarch64.v10", "nfsu2.aarch64.v12"):
    p = os.path.join(nfsu2_dir, name)
    if not os.path.isfile(p):
        continue
    with open(p, "rb") as f:
        for off in known_offs:
            f.seek(off)
            if f.read(len(patch_pat)) == patch_pat:
                sys.exit(0)
        f.seek(0)
        if patch_pat in f.read():
            sys.exit(0)
sys.exit(1)
PYEOF
}

# Patch (1) or revert (0) Title Screen Attract Mode branch in nfsu2.aarch64* (<0.1s via seek)
apply_attract_patch() {
    local enable="$1"
    python3 - "$NFSU2_DIR" "$enable" << 'PYEOF' 2>/dev/null || true
import os, struct, sys

nfsu2_dir, enable = sys.argv[1], sys.argv[2] == "1"
prefix = bytes.fromhex("a51c0853bf000a6a")
suffix = bytes.fromhex("0a200051c31000110102c0d20430005100400051234863b87402409194a20091904e9d52100fa07230482ab8")
orig_b = struct.pack("<I", 0x54000B21)   # b.ne +0x164
patch_b = struct.pack("<I", 0x14000059)  # b    +0x164
orig_pat = prefix + orig_b + suffix
patch_pat = prefix + patch_b + suffix
want_b = patch_b if enable else orig_b
known_offs = (0x3C6E768, 0x3D57958)

for name in ("nfsu2.aarch64", "nfsu2.aarch64.v10", "nfsu2.aarch64.v12"):
    p = os.path.join(nfsu2_dir, name)
    if not os.path.isfile(p):
        continue
    with open(p, "r+b") as f:
        branch_off = -1
        for off in known_offs:
            f.seek(off)
            chunk = f.read(len(orig_pat))
            if chunk in (orig_pat, patch_pat):
                branch_off = off + len(prefix)
                break
        if branch_off < 0:
            f.seek(0)
            data = f.read()
            idx = data.find(orig_pat)
            if idx < 0:
                idx = data.find(patch_pat)
            if idx >= 0:
                branch_off = idx + len(prefix)
        if branch_off >= 0:
            f.seek(branch_off)
            if f.read(4) != want_b:
                f.seek(branch_off)
                f.write(want_b)
PYEOF
}

do_skip_intro() {
    PATCH_ATTRACT=0
    ask_yesno_menu "Attract Mode Option" \
        "\nAlso patch Title Attract Mode when skipping intro?" \
        11 62 "no" \
        "Yes - Keep Title music playing past 30s" \
        "No  - Default (Original behavior)"
    RC_ATTRACT=$?

    if [ "$RC_ATTRACT" -ne 0 ] && [ "$RC_ATTRACT" -ne 1 ]; then
        return
    fi
    [ "$RC_ATTRACT" -eq 0 ] && PATCH_ATTRACT=1

    for f in "${INTRO_FILES[@]}"; do
        target_f="$MOVIES_DIR/$f"
        backup_f="$MOVIES_DIR/_$f"
        if [ -f "$target_f" ]; then
            file_sz=$(stat -c%s "$target_f" 2>/dev/null || wc -c < "$target_f" | tr -d ' ')
            if [ "$file_sz" -le 2500 ]; then
                rm -f "$target_f"
            else
                if [ ! -f "$backup_f" ]; then
                    mv -f "$target_f" "$backup_f"
                else
                    rm -f "$target_f"
                fi
            fi
        fi
    done
    if [ "$PATCH_ATTRACT" -eq 1 ]; then
        apply_attract_patch 1
        ATTRACT_MSG="Title Attract Mode disabled (music plays without reset)"
    else
        ATTRACT_MSG="Title Attract Mode left unchanged (default)"
    fi
    sync

    dialog --backtitle "NFSU2 Settings" --title "Fast Boot Enabled" \
        --msgbox "\n  [OK] Fast Boot ENABLED - Instant Title Screen!\n\n  * Intro movies bypassed directly without video playback\n  * $ATTRACT_MSG\n  * Game launches straight to Start Screen in ~1s\n\n  Press A or Enter to continue." \
        12 66 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
}

do_restore_intro() {
    REVERT_ATTRACT=0
    if is_attract_patched; then
        ask_yesno_menu "Attract Mode Option" \
            "\nTitle Attract Mode patch is currently active.\nRevert Attract Mode back to original behavior?" \
            12 62 "no" \
            "Yes - Revert Attract Mode to original" \
            "No  - Default (Keep current binary)"
        RC_ATTRACT=$?

        if [ "$RC_ATTRACT" -ne 0 ] && [ "$RC_ATTRACT" -ne 1 ]; then
            return
        fi
        [ "$RC_ATTRACT" -eq 0 ] && REVERT_ATTRACT=1
    fi

    rc=0
    for f in "${INTRO_FILES[@]}"; do
        target_f="$MOVIES_DIR/$f"
        backup_f="$MOVIES_DIR/_$f"
        if [ -f "$backup_f" ]; then
            rm -f "$target_f" 2>/dev/null || true
            mv -f "$backup_f" "$target_f"
            rc=$((rc + 1))
        fi
    done
    if [ $rc -gt 0 ] && [ "$REVERT_ATTRACT" -eq 1 ]; then
        apply_attract_patch 0
        ATTRACT_MSG="Title Attract Mode reverted to original behavior"
    elif [ $rc -gt 0 ]; then
        ATTRACT_MSG="Title Attract Mode left unchanged"
    fi
    sync

    if [ $rc -gt 0 ]; then
        dialog --backtitle "NFSU2 Settings" --title "Intro Movies Restored" \
            --msgbox "\n  [OK] Intro Movies RESTORED Successfully!\n\n  * EA/THX logos, Opening FMV, and PSA will play normally\n  * $ATTRACT_MSG\n\n  Press A or Enter to continue." \
            11 66 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
    else
        dialog --backtitle "NFSU2 Settings" --title "Notice" \
            --msgbox "\n  [i] No video backup files found to restore.\n\n  Fast Boot remains permanently active.\n\n  Press A or Enter to continue." \
            10 60 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
    fi
}


do_select_language() {
    thai_scan_status
    local -a items=(
        "English" "English"
        "Spanish" "Spanish"
        "French"  "French"
        "German"  "German"
        "Italian" "Italian"
    )
    local count=5
    if [ "$HAS_THAI_ASSETS" -eq 1 ] || [ "$HAS_THAI_INSTALLED" -eq 1 ]; then
        items+=("Thai" "Thai")
        count=6
    fi

    dialog \
        --backtitle "NFSU2 Settings | Language" \
        --title "Select Language" \
        --no-tags \
        --default-item "$CURRENT_LANG" \
        --ok-label "OK" \
        --cancel-label "Exit" \
        --menu "\nCurrent: ${CURRENT_LANG}\nChoose in-game language:" \
        $((count + 9)) 52 "$count" \
        "${items[@]}" \
        "__BACK__" "Back" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local rc=$?
    local val
    val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"
    [ $rc -eq 1 ] && exit 0
    ( [ -z "$val" ] || [ "$val" = "__BACK__" ] || [ "$val" = "Back" ] ) && return

    set_cfg_key "NFSU2_LANG" "$val"
    dialog --backtitle "NFSU2 Settings | Language" --title "Language Updated" \
        --msgbox "\n  [OK] Language set to: ${val}\n\n  Press A or Enter to continue." \
        9 50 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
}

do_toggle_subtitles() {
    thai_scan_status
    local cur="$CURRENT_SUB"
    [ -z "$cur" ] && cur="auto"

    dialog \
        --backtitle "NFSU2 Settings | Language" \
        --title "Subtitles" \
        --no-tags \
        --default-item "$cur" \
        --ok-label "OK" \
        --cancel-label "Exit" \
        --menu "\nCurrent: ${SUB_LABEL}\nSubtitle mode (v10 runtime):" \
        14 52 4 \
        "1"    "On (all languages)" \
        "0"    "Off" \
        "auto" "Auto (on for Thai)" \
        "__BACK__" "Back" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local rc=$?
    local val
    val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"
    [ $rc -eq 1 ] && exit 0
    ( [ -z "$val" ] || [ "$val" = "__BACK__" ] || [ "$val" = "Back" ] ) && return

    if [ "$val" = "auto" ]; then
        del_cfg_key "NFSU2_SUBTITLES"
        val="Auto"
    else
        set_cfg_key "NFSU2_SUBTITLES" "$val"
        [ "$val" = "1" ] && val="On" || val="Off"
    fi

    dialog --backtitle "NFSU2 Settings | Language" --title "Subtitles Updated" \
        --msgbox "\n  [OK] Subtitles set to: ${val}\n\n  Press A or Enter to continue." \
        9 50 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
}

menu_language() {
    local LAST_CHOICE="Game Language"
    while true; do
        thai_scan_status

        local -a display=(
            "Game Language" "$CURRENT_LANG"
            "Subtitles"     "$SUB_LABEL"
        )
        local count=2

        if [ "$HAS_THAI_ASSETS" -eq 1 ] && [ "$THAI_INSTALLED" -eq 0 ]; then
            display+=("Install NFSU2 Thai" "Ready")
            count=$((count + 1))
        elif [ "$HAS_THAI_INSTALLED" -eq 1 ]; then
            if [ "$HAS_THAI_ASSETS" -eq 1 ]; then
                display+=("Re-install NFSU2 Thai" "Installed")
                count=$((count + 1))
            fi
            if [ "$THAI_INSTALLED" -eq 1 ]; then
                display+=("Uninstall NFSU2 Thai" "Remove")
                count=$((count + 1))
            fi
        fi

        dialog \
            --backtitle "NFSU2 Settings | Language | $NFSU2_DIR" \
            --title "Language" \
            --default-item "$LAST_CHOICE" \
            --ok-label "OK" \
            --cancel-label "Exit" \
            --menu "\nChoose language option:" \
            $((count + 9)) 58 "$count" \
            "${display[@]}" \
            "Back" "" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

        local RET=$?
        local CHOICE
        CHOICE=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n')
        rm -f "$CHOICE_TMP"

        [ $RET -eq 1 ] && exit 0
        [ $RET -eq 1 ] && exit 0
        if [ -z "$CHOICE" ] || [ "$CHOICE" = "__BACK__" ] || [ "$CHOICE" = "Back" ]; then
            break
        fi

        LAST_CHOICE="$CHOICE"

        case "$CHOICE" in
            "Game Language")         do_select_language ;;
            "Subtitles")             do_toggle_subtitles ;;
            "Install NFSU2 Thai")    do_install_thai 0 ;;
            "Re-install NFSU2 Thai") do_install_thai 1 ;;
            "Uninstall NFSU2 Thai")  do_uninstall_thai ;;
        esac
    done
}

do_select_intro_movies() {
    thai_scan_status
    dialog \
        --backtitle "NFSU2 Settings | Other" \
        --title "Intro Movies" \
        --no-tags \
        --default-item "$CURRENT_SKIP_INTRO" \
        --ok-label "OK" \
        --cancel-label "Exit" \
        --menu "\nCurrent: ${INTRO_STATUS}\nSkip intro videos (EA/THX/Opening/PSA):" \
        13 58 3 \
        "1" "Skip (Fast Boot)" \
        "0" "Normal (Play intro movies)" \
        "__BACK__" "Back" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local rc=$?
    local val
    val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"
    [ $rc -eq 1 ] && exit 0
    ( [ -z "$val" ] || [ "$val" = "__BACK__" ] || [ "$val" = "Back" ] ) && return

    set_cfg_key "NFSU2_SKIP_INTRO" "$val"
    local label="Normal"
    [ "$val" = "1" ] && label="Skipped"
    dialog --backtitle "NFSU2 Settings | Other" --title "Intro Movies Updated" \
        --msgbox "\n  [OK] Intro Movies set to: ${label}\n  (NFSU2_SKIP_INTRO=${val})\n\n  Press A or Enter to continue." \
        10 52 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
}

do_select_attract_mode() {
    thai_scan_status
    dialog \
        --backtitle "NFSU2 Settings | Other" \
        --title "Title Attract Mode" \
        --no-tags \
        --default-item "$CURRENT_ATTRACT" \
        --ok-label "OK" \
        --cancel-label "Exit" \
        --menu "\nCurrent: ${ATTRACT_LABEL}\n30s Title Screen attract mode:" \
        14 56 4 \
        "auto" "Auto (off when intro skipped)" \
        "0"    "Always Off" \
        "1"    "Always On" \
        "__BACK__" "Back" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    local rc=$?
    local val
    val=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d ' "\r\n')
    rm -f "$CHOICE_TMP"
    [ $rc -eq 1 ] && exit 0
    ( [ -z "$val" ] || [ "$val" = "__BACK__" ] || [ "$val" = "Back" ] ) && return

    set_cfg_key "NFSU2_ATTRACT_MODE" "$val"
    dialog --backtitle "NFSU2 Settings | Other" --title "Attract Mode Updated" \
        --msgbox "\n  [OK] Attract Mode set to: ${val}\n\n  Press A or Enter to continue." \
        9 52 < "$DIALOG_IN" > "$DIALOG_OUT" 2>/dev/null
}

menu_other() {
    local LAST_CHOICE="Intro Movies"
    while true; do
        thai_scan_status

        dialog \
            --backtitle "NFSU2 Settings | Other | $NFSU2_DIR" \
            --title "Other Settings" \
            --default-item "$LAST_CHOICE" \
            --ok-label "OK" \
            --cancel-label "Exit" \
            --menu "\nChoose an option:" \
            13 58 3 \
            "Intro Movies"       "$INTRO_STATUS" \
            "Title Attract Mode" "$ATTRACT_LABEL" \
            "Back" "" \
            2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

        local RET=$?
        local CHOICE
        CHOICE=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n')
        rm -f "$CHOICE_TMP"

        [ $RET -eq 1 ] && exit 0
        [ $RET -eq 1 ] && exit 0
        if [ -z "$CHOICE" ] || [ "$CHOICE" = "__BACK__" ] || [ "$CHOICE" = "Back" ]; then
            break
        fi

        LAST_CHOICE="$CHOICE"

        case "$CHOICE" in
            "Intro Movies")
                do_select_intro_movies
                ;;
            "Title Attract Mode")
                do_select_attract_mode
                ;;
        esac
    done
}


# ------------------------------------------------------------------------------
# Main Interactive Loop (Graphic -> Controls -> Language -> Other)
# ------------------------------------------------------------------------------
LAST_MAIN="Graphic"

while true; do
    gfx_scan_status
    load_config
    thai_scan_status

    SUMMARY_GFX="${GFX_LABEL} | ${CURRENT_FPS} FPS"
    SUMMARY_CTRL="${CFG_PRESET}"
    SUMMARY_LANG="${CURRENT_LANG} | Sub:${SUB_LABEL}"
    SUMMARY_OTHER="Intro:${INTRO_STATUS} | Attract:${ATTRACT_LABEL}"

    dialog \
        --backtitle "NFSU2 Settings | $NFSU2_DIR" \
        --title "NFSU2 Settings v1.0" \
        --default-item "$LAST_MAIN" \
        --ok-label "OK" \
        --cancel-label "Exit" \
        --menu "\nSelect a category:" \
        15 62 5 \
        "Graphic"  "$SUMMARY_GFX" \
        "Controls" "$SUMMARY_CTRL" \
        "Language" "$SUMMARY_LANG" \
        "Other"    "$SUMMARY_OTHER" \
        "Exit"     "" \
        2> "$CHOICE_TMP" < "$DIALOG_IN" > "$DIALOG_OUT"

    RET=$?
    CHOICE=$(cat "$CHOICE_TMP" 2>/dev/null | tr -d '"\r\n')
    rm -f "$CHOICE_TMP"

    [ $RET -ne 0 ] && exit 0
    if [ -z "$CHOICE" ] || [ "$CHOICE" = "__BACK__" ] || [ "$CHOICE" = "Back" ]; then
        break
    fi

    LAST_MAIN="$CHOICE"

    case "$CHOICE" in
        "Exit")     exit 0 ;;
        "Graphic")  menu_graphic ;;
        "Controls") menu_controls ;;
        "Language") menu_language ;;
        "Other")    menu_other ;;
    esac
done

exit 0
