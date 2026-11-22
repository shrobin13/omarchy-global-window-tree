#!/usr/bin/env bash
# ==============================================================================
# Global Window Tree - Removal / Uninstall Script
# https://github.com/shrobin13/omarchy-global-window-tree
# ==============================================================================

set -euo pipefail

PLUGIN_ID="io.github.shrobin13.global-window-tree"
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
Usage: ./remove.sh [OPTIONS]

Remove / uninstall Global Window Tree overlay plugin from Omarchy.

Options:
  -y, --yes        Non-interactive mode (skip confirmation prompt)
  -h, --help       Show this help message and exit

Examples:
  ./remove.sh
  ./remove.sh --yes
  curl -fsSL https://raw.githubusercontent.com/shrobin13/omarchy-global-window-tree/main/remove.sh | bash
EOF
}

ASSUME_YES=false

while (( $# > 0 )); do
  case "$1" in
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

echo -e "${BOLD}Removing Global Window Tree (${PLUGIN_ID})...${RESET}\n"

if [[ ! -e "$TARGET_DIR" && ! -L "$TARGET_DIR" ]]; then
  log_warn "Plugin directory does not exist at: $TARGET_DIR"
  log_info "Nothing to remove."
  exit 0
fi

if [[ "$ASSUME_YES" == false && -t 0 ]]; then
  read -rp "Are you sure you want to remove Global Window Tree from $TARGET_DIR? [y/N] " response
  if [[ ! "$response" =~ ^[Yy] ]]; then
    log_info "Removal cancelled."
    exit 0
  fi
fi

# Disable plugin in omarchy shell first if running
log_info "Disabling plugin in omarchy-shell..."
if command -v omarchy-shell &>/dev/null; then
  omarchy-shell shell setPluginEnabled "$PLUGIN_ID" false 2>/dev/null || true
elif command -v omarchy-plugin-disable &>/dev/null; then
  omarchy-plugin-disable "$PLUGIN_ID" 2>/dev/null || true
elif command -v omarchy &>/dev/null; then
  omarchy plugin disable "$PLUGIN_ID" 2>/dev/null || true
fi

# Remove the directory or symlink
log_info "Deleting plugin directory: $TARGET_DIR..."
rm -rf "$TARGET_DIR"

# Rescan plugins in omarchy-shell
if command -v omarchy-shell &>/dev/null; then
  log_info "Notifying omarchy-shell to rescan plugins..."
  omarchy-shell shell rescanPlugins 2>/dev/null || true
fi

echo ""
log_success "Global Window Tree has been removed successfully."
echo -e "${BOLD}Tip:${RESET} Remember to remove or comment out any keybinding in ${BOLD}~/.config/hypr/bindings.lua${RESET} if you no longer need it."
echo ""
