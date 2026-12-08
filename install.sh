#!/usr/bin/env bash
# ==============================================================================
# Global Window Tree - Installation Script
# https://github.com/shrobin13/omarchy-global-window-tree
# ==============================================================================

set -euo pipefail

PLUGIN_ID="io.github.shrobin13.global-window-tree"
REPO_URL="https://github.com/shrobin13/omarchy-global-window-tree.git"
CONFIG_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/omarchy"
PLUGINS_DIR="$CONFIG_DIR/plugins"
TARGET_DIR="$PLUGINS_DIR/$PLUGIN_ID"

# Colors for terminal output
BOLD="\033[1m"
GREEN="\033[32m"
BLUE="\033[34m"
YELLOW="\033[33m"
RED="\033[31m"
RESET="\033[0m"

log_info()    { echo -e "${BLUE}${BOLD}[INFO]${RESET} $*"; }
log_success() { echo -e "${GREEN}${BOLD}[SUCCESS]${RESET} $*"; }
log_warn()    { echo -e "${YELLOW}${BOLD}[WARN]${RESET} $*"; }
log_error()   { echo -e "${RED}${BOLD}[ERROR]${RESET} $*" >&2; }

show_help() {
  cat <<EOF
Usage: ./install.sh [OPTIONS]

Install Global Window Tree overlay plugin for Omarchy & Hyprland.

Options:
  -l, --link       Install as a symbolic link (recommended for development)
  -e, --enable     Enable the plugin immediately after installation (default: yes)
  --no-enable      Do not enable the plugin automatically
  -y, --yes        Non-interactive mode (assume yes to prompts)
  -h, --help       Show this help message and exit

Examples:
  ./install.sh             # Standard install (copies plugin files)
  ./install.sh --link      # Dev install (symlinks current directory)
  ./install.sh --yes       # Non-interactive standard install
EOF
}

USE_SYMLINK=false
ENABLE_PLUGIN=true
ASSUME_YES=false

while (( $# > 0 )); do
  case "$1" in
    -l|--link|--symlink)
      USE_SYMLINK=true
      shift
      ;;
    -e|--enable)
      ENABLE_PLUGIN=true
      shift
      ;;
    --no-enable)
      ENABLE_PLUGIN=false
      shift
      ;;
    -y|--yes)
      ASSUME_YES=true
      shift
      ;;
    -h|--help)
      show_help
      exit 0
      ;;
    *)
      log_error "Unknown option: $1"
      show_help
      exit 1
      ;;
  esac
done

# Determine if we are running inside the repository directory (resolve physical path)
SCRIPT_DIR=""
if [[ -n "${BASH_SOURCE[0]:-}" && -f "${BASH_SOURCE[0]}" ]]; then
  SCRIPT_DIR="$(cd -P -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
fi

IS_LOCAL_SOURCE=false
if [[ -n "$SCRIPT_DIR" && -f "$SCRIPT_DIR/manifest.json" && -f "$SCRIPT_DIR/GlobalWindowTree.qml" ]]; then
  IS_LOCAL_SOURCE=true
fi

echo -e "${BOLD}Installing Global Window Tree (${PLUGIN_ID})...${RESET}\n"

# Verify dependencies
if ! command -v hyprctl &>/dev/null; then
  log_warn "'hyprctl' was not found in PATH. Make sure you are running Hyprland."
fi

mkdir -p "$PLUGINS_DIR"

# Guard against source and destination resolving to the same checkout
TARGET_REAL=""
if [[ -e "$TARGET_DIR" ]]; then
  TARGET_REAL="$(cd -P -- "$TARGET_DIR" 2>/dev/null && pwd || true)"
fi

SAME_CHECKOUT=false
if [[ "$IS_LOCAL_SOURCE" == true && -n "$TARGET_REAL" && "$SCRIPT_DIR" == "$TARGET_REAL" ]]; then
  if [[ -L "$TARGET_DIR" && "$USE_SYMLINK" == true ]]; then
    SAME_CHECKOUT=true
  else
    log_error "Source ($SCRIPT_DIR) and destination ($TARGET_DIR) resolve to the same checkout; refusing to overwrite."
    exit 1
  fi
fi

validate_plugin_dir() {
  local dir="$1"
  if command -v omarchy-plugin-validate &>/dev/null; then
    log_info "Validating plugin manifest..."
    if omarchy-plugin-validate "$dir"; then
      log_success "Manifest validated successfully."
    else
      log_error "Plugin validation failed."
      return 1
    fi
  elif command -v omarchy &>/dev/null; then
    log_info "Validating plugin manifest..."
    if omarchy plugin validate "$dir"; then
      log_success "Manifest validated successfully."
    else
      log_error "Plugin validation failed."
      return 1
    fi
  fi
}

confirm_overwrite() {
  if [[ -L "$TARGET_DIR" || -d "$TARGET_DIR" ]]; then
    if [[ "$ASSUME_YES" == false && -t 0 ]]; then
      read -rp "An existing installation was found at $TARGET_DIR. Overwrite? [Y/n] " response
      if [[ "$response" =~ ^[Nn] ]]; then
        log_info "Installation cancelled by user."
        exit 0
      fi
    fi
  fi
}

if [[ "$SAME_CHECKOUT" == true ]]; then
  validate_plugin_dir "$SCRIPT_DIR"
  log_info "Already symlinked at $TARGET_DIR."
elif [[ "$IS_LOCAL_SOURCE" == true && "$USE_SYMLINK" == true ]]; then
  validate_plugin_dir "$SCRIPT_DIR"
  confirm_overwrite
  if [[ -L "$TARGET_DIR" || -d "$TARGET_DIR" ]]; then
    log_info "Removing existing installation at $TARGET_DIR..."
    rm -rf "$TARGET_DIR"
  fi
  log_info "Creating symbolic link: $SCRIPT_DIR -> $TARGET_DIR"
  ln -sfn "$SCRIPT_DIR" "$TARGET_DIR"
else
  STAGE_ROOT="$(mktemp -d "$PLUGINS_DIR/.staging.${PLUGIN_ID}.XXXXXX")"
  trap 'rm -rf "$STAGE_ROOT"' EXIT
  STAGED_DIR="$STAGE_ROOT/plugin"

  if [[ "$IS_LOCAL_SOURCE" == true ]]; then
    log_info "Staging files from local source ($SCRIPT_DIR)..."
    mkdir -p "$STAGED_DIR"
    cp -r \
      "$SCRIPT_DIR/manifest.json" \
      "$SCRIPT_DIR/GlobalWindowTree.qml" \
      "$SCRIPT_DIR/Model.js" \
      "$SCRIPT_DIR/Tree.js" \
      "$SCRIPT_DIR/components" \
      "$SCRIPT_DIR/assets" \
      "$STAGED_DIR/"

    # Copy optional directories if present
    [[ -d "$SCRIPT_DIR/hyprland" ]] && cp -r "$SCRIPT_DIR/hyprland" "$STAGED_DIR/" || true
    [[ -f "$SCRIPT_DIR/README.md" ]] && cp "$SCRIPT_DIR/README.md" "$STAGED_DIR/" || true
    [[ -f "$SCRIPT_DIR/LICENSE" ]] && cp "$SCRIPT_DIR/LICENSE" "$STAGED_DIR/" || true
  else
    log_info "Cloning plugin from $REPO_URL..."
    if ! command -v git &>/dev/null; then
      log_error "git is required to clone the repository."
      exit 1
    fi
    git clone --depth=1 "$REPO_URL" "$STAGED_DIR"
  fi

  validate_plugin_dir "$STAGED_DIR"
  confirm_overwrite

  if [[ -L "$TARGET_DIR" || -d "$TARGET_DIR" ]]; then
    log_info "Removing existing installation at $TARGET_DIR..."
    rm -rf "$TARGET_DIR"
  fi
  mv "$STAGED_DIR" "$TARGET_DIR"
fi

# Rescan plugins in omarchy-shell
if command -v omarchy-shell &>/dev/null; then
  log_info "Notifying omarchy-shell to rescan plugins..."
  omarchy-shell shell rescanPlugins 2>/dev/null || true
fi

# Enable plugin if requested
if [[ "$ENABLE_PLUGIN" == true ]]; then
  log_info "Enabling plugin in Omarchy..."
  if command -v omarchy-plugin-enable &>/dev/null; then
    omarchy-plugin-enable "$PLUGIN_ID" 2>/dev/null || true
  elif command -v omarchy-shell &>/dev/null; then
    omarchy-shell shell setPluginEnabled "$PLUGIN_ID" true 2>/dev/null || true
  elif command -v omarchy &>/dev/null; then
    omarchy plugin enable "$PLUGIN_ID" 2>/dev/null || true
  fi
fi

echo ""
log_success "Global Window Tree has been installed successfully to:"
echo -e "  ${BOLD}$TARGET_DIR${RESET}\n"

echo -e "${BOLD}Next Steps:${RESET}"
echo -e "1. Test toggle the overlay right now:"
echo -e "   ${GREEN}omarchy-shell -q shell toggle $PLUGIN_ID${RESET}"
echo ""
echo -e "2. Bind a key in ${BOLD}~/.config/hypr/bindings.lua${RESET}:"
echo -e "   ${BLUE}o.bind(\"SUPER + SHIFT + V\", \"Global Window Tree\","
echo -e "     \"omarchy-shell -q shell toggle $PLUGIN_ID\")${RESET}"
echo ""
echo -e "3. Reload Hyprland to apply keybinding:"
echo -e "   ${GREEN}hyprctl reload${RESET}"
echo ""
