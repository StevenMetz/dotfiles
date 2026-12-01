#!/bin/bash
# One-command macOS dev setup. Safe to re-run. Works with the stock bash 3.2.
#   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/StevenMetz/dotfiles/main/install.sh)"
set -uo pipefail

REPO_URL="${DOTFILES_REPO:-https://github.com/StevenMetz/dotfiles.git}"
DRY_RUN=0
APPS=1
PERSONAL=1
FAILURES=""
BACKUP_DIR="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"

usage() {
  cat <<'USAGE'
Usage: install.sh [--dry-run] [--minimal] [--no-personal]
  --dry-run      print what would happen; change nothing
  --minimal      command-line tools and shell only (no apps or editors)
  --no-personal  skip personal apps (e.g. on a work machine)
USAGE
}

step() { printf '\n\033[1;34m==> %s\033[0m\n' "$*"; }
info() { printf '    %s\n' "$*"; }
warn() { printf '\033[1;33m    warning: %s\033[0m\n' "$*" >&2; }
die()  { printf '\033[1;31merror: %s\033[0m\n' "$*" >&2; exit 1; }

# Record a non-fatal failure for the summary.
fail() { warn "$*"; FAILURES="$FAILURES  - $*"$'\n'; }

# Run a command, or only print it in dry-run mode.
run() {
  if [ "$DRY_RUN" = 1 ]; then info "would run: $*"; else "$@"; fi
}

can_prompt() {
  [ "$DRY_RUN" = 0 ] && [ -z "${CI:-}" ] && [ -z "${DOTFILES_NONINTERACTIVE:-}" ] &&
    { : </dev/tty; } 2>/dev/null
}

# ask <prompt>: the answer is left in REPLY.
ask() {
  printf '    %s: ' "$1" >/dev/tty
  IFS= read -r REPLY </dev/tty || REPLY=""
}

backup() {
  local path="$1" dest
  dest="$BACKUP_DIR/${path#"$HOME"/}"
  if [ "$DRY_RUN" = 1 ]; then info "would back up: $path"; return 0; fi
  mkdir -p "$(dirname "$dest")" && mv "$path" "$dest" && info "backed up $path -> $dest"
}

# link <path in repo> <destination>
link() {
  local src="$DOTFILES_DIR/$1" dest="$2"
  if [ -L "$dest" ] && [ "$(readlink "$dest")" = "$src" ]; then return 0; fi
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    backup "$dest" || { fail "could not back up $dest; left as is"; return 0; }
  fi
  if [ "$DRY_RUN" = 1 ]; then info "would link: $dest -> $src"; return 0; fi
  if mkdir -p "$(dirname "$dest")" && ln -s "$src" "$dest"; then
    info "linked $dest"
  else
    fail "could not link $dest"
  fi
}

load_brew() {
  local b
  for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do
    if [ -x "$b" ]; then eval "$("$b" shellenv)"; return 0; fi
  done
  return 1
}

install_homebrew() {
  step "Homebrew"
  if load_brew; then info "already installed"; return 0; fi
  if [ "$DRY_RUN" = 1 ]; then
    info "would install Homebrew and the Xcode Command Line Tools"; return 0
  fi
  info "Your Mac password is needed to install Homebrew."
  sudo -v || die "administrator access is required to install Homebrew"
  local script
  script="$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)" ||
    die "could not download Homebrew"
  NONINTERACTIVE=1 /bin/bash -c "$script" || die "Homebrew install failed"
  load_brew || die "Homebrew was installed but brew was not found"
}

# Use the clone this script lives in; when piped from curl, use the default path.
locate_repo() {
  local self="${BASH_SOURCE[0]:-}" dir
  if [ -n "$self" ] && [ -f "$self" ]; then
    dir="$(cd "$(dirname "$self")" && pwd -P)"
    if [ -f "$dir/Brewfile" ]; then DOTFILES_DIR="$dir"; return 0; fi
  fi
  DOTFILES_DIR="${DOTFILES_DIR:-$HOME/Developers/dotfiles}"
}

fetch_repo() {
  step "Dotfiles repo ($DOTFILES_DIR)"
  if [ ! -d "$DOTFILES_DIR/.git" ]; then
    if [ -f "$DOTFILES_DIR/Brewfile" ]; then info "not a git clone; using as is"; return 0; fi
    run git clone "$REPO_URL" "$DOTFILES_DIR" || die "could not clone $REPO_URL"
  elif [ -n "$(git -C "$DOTFILES_DIR" status --porcelain)" ]; then
    warn "local changes present; skipping update"
  elif ! git -C "$DOTFILES_DIR" rev-parse -q --verify '@{upstream}' >/dev/null 2>&1; then
    info "no upstream branch; skipping update"
  else
    run git -C "$DOTFILES_DIR" pull --ff-only || warn "could not update; using the current copy"
  fi
}

bundle() {
  step "Packages: $1"
  run brew bundle --no-upgrade --file="$DOTFILES_DIR/$1" || fail "some packages in $1 did not install"
}

clone_once() {
  if [ -d "$2" ]; then info "$(basename "$2") already present"; return 0; fi
  run git clone --depth=1 "$1" "$2" || fail "could not clone $1"
}

setup_shell() {
  step "Shell"
  local omz="$HOME/.oh-my-zsh"
  clone_once https://github.com/ohmyzsh/ohmyzsh.git "$omz"
  clone_once https://github.com/zsh-users/zsh-autosuggestions.git "$omz/custom/plugins/zsh-autosuggestions"
  link zsh/zshrc "$HOME/.zshrc"
  link zsh/zprofile "$HOME/.zprofile"
  link zsh/aliases.zsh "$omz/custom/aliases.zsh"
  link zsh/robbyrussell.zsh-theme "$omz/custom/themes/robbyrussell.zsh-theme"
  local f
  for f in gemrc railsrc inputrc prettierrc rubocop.yml default-gems; do
    link "home/$f" "$HOME/.$f"
  done
  link nvim "$HOME/.config/nvim"
}

# ~/.gitconfig stays a local file: tools write identity and private paths to it.
setup_git() {
  step "Git"
  local shared="$DOTFILES_DIR/git/gitconfig"
  if ! git config --global --get-all include.path 2>/dev/null | grep -qxF "$shared"; then
    run git config --global --add include.path "$shared" || fail "could not update ~/.gitconfig"
  fi

  local key label
  for key in user.name user.email; do
    [ -n "$(git config --global --includes "$key" 2>/dev/null)" ] && continue
    if can_prompt; then
      label="Git ${key#user.}"
      ask "$label"
      [ -n "$REPLY" ] && git config --global "$key" "$REPLY"
    else
      info "$key is not set; run: git config --global $key \"...\""
    fi
  done

  if [ -z "$(git config --global user.signingkey 2>/dev/null)" ] && can_prompt; then
    ask "SSH public key for signing commits via 1Password (Enter to skip)"
    if [ -n "$REPLY" ]; then
      git config --global user.signingkey "$REPLY"
      git config --global gpg.format ssh
      git config --global gpg.ssh.program /Applications/1Password.app/Contents/MacOS/op-ssh-sign
      git config --global commit.gpgsign true
    fi
  fi
}

setup_mise() {
  step "Languages (mise)"
  # An old ~/.tool-versions would override the global mise config.
  if [ -e "$HOME/.tool-versions" ]; then backup "$HOME/.tool-versions" || fail "could not back up ~/.tool-versions"; fi
  link mise/global.toml "$HOME/.config/mise/config.toml"
  if [ "$DRY_RUN" = 0 ] && ! command -v mise >/dev/null; then
    fail "mise is not installed; languages skipped"; return 0
  fi
  # Run from $HOME so a project's own config cannot interfere.
  ( cd "$HOME" && run mise trust -q "$HOME/.config/mise/config.toml" && run mise install --yes ) ||
    fail "some languages did not install (retry with: mise install)"
}

# install_extensions <cli> <app-bundled cli> <list>
install_extensions() {
  local cli="$1" list="$DOTFILES_DIR/$3" installed ext
  if ! command -v "$cli" >/dev/null; then cli="$2"; fi
  if [ "$DRY_RUN" = 1 ]; then info "would install extensions from $3"; return 0; fi
  if ! [ -x "$cli" ] && ! command -v "$cli" >/dev/null; then
    fail "$1 not found; extensions skipped"; return 0
  fi
  installed="$("$cli" --list-extensions 2>/dev/null </dev/null | tr '[:upper:]' '[:lower:]')"
  while IFS= read -r ext || [ -n "$ext" ]; do
    [ -z "$ext" ] && continue
    printf '%s\n' "$installed" | grep -qxF "$(printf '%s' "$ext" | tr '[:upper:]' '[:lower:]')" && continue
    "$cli" --install-extension "$ext" </dev/null >/dev/null 2>&1 || fail "$1 extension $ext"
  done <"$list"
}

setup_editors() {
  step "Editors"
  local support="$HOME/Library/Application Support" pair src dest f
  link ghostty/config "$support/com.mitchellh.ghostty/config"
  for pair in vscode:Code cursor:Cursor; do
    src="${pair%%:*}"
    dest="$support/${pair##*:}/User"
    link "$src/settings.json" "$dest/settings.json"
    link "$src/keybindings.json" "$dest/keybindings.json"
    for f in "$DOTFILES_DIR/$src/snippets"/*; do
      [ -e "$f" ] && link "$src/snippets/$(basename "$f")" "$dest/snippets/$(basename "$f")"
    done
  done
  install_extensions code "/Applications/Visual Studio Code.app/Contents/Resources/app/bin/code" vscode/extensions.txt
  install_extensions cursor "/Applications/Cursor.app/Contents/Resources/app/bin/cursor" cursor/extensions.txt
}

# Copied, not linked: Claude Code can write private project details to settings.json.
setup_claude() {
  step "Claude Code"
  local f
  for f in settings.json statusline.sh; do
    if [ -e "$HOME/.claude/$f" ]; then info "$HOME/.claude/$f exists; left as is"; continue; fi
    run mkdir -p "$HOME/.claude"
    run cp "$DOTFILES_DIR/claude/$f" "$HOME/.claude/$f" || fail "could not copy claude/$f"
  done
}

main() {
  while [ $# -gt 0 ]; do
    case "$1" in
      --dry-run) DRY_RUN=1 ;;
      --minimal) APPS=0; PERSONAL=0 ;;
      --no-personal) PERSONAL=0 ;;
      -h|--help) usage; return 0 ;;
      *) usage >&2; die "unknown option: $1" ;;
    esac
    shift
  done

  [ "$(uname -s)" = Darwin ] || die "this script only supports macOS"
  [ "$(id -u)" != 0 ] || die "do not run this with sudo"

  locate_repo
  install_homebrew
  fetch_repo
  bundle Brewfile
  [ "$APPS" = 1 ] && bundle Brewfile.dev
  [ "$PERSONAL" = 1 ] && bundle Brewfile.personal
  setup_shell
  setup_git
  setup_mise
  if [ "$APPS" = 1 ]; then
    setup_editors
    setup_claude
  fi

  step "Finished"
  if [ "$DRY_RUN" = 1 ]; then info "dry run: nothing was changed"; return 0; fi
  if [ -d "$BACKUP_DIR" ]; then info "replaced files are in $BACKUP_DIR"; fi
  cat <<'NEXT'
    Still to do by hand:
      - open a new terminal window
      - sign in to GitHub: gh auth login
      - sign in to 1Password and turn on its SSH agent (Settings > Developer)
      - sign in to Claude Code: claude
      - install Xcode from the App Store if you need iOS builds
NEXT
  if [ -n "$FAILURES" ]; then
    printf '\nSome steps failed (re-running is safe):\n%s' "$FAILURES" >&2
    return 1
  fi
}

# Kept on one line: bash has read everything by now, so a git pull cannot
# change the script mid-run and a truncated download does nothing.
main "$@"; exit $?
