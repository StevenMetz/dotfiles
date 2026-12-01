#!/bin/bash
# Claude Code status line: model | dir | context remaining | 5h usage
input=$(cat)

model=$(echo "$input" | jq -r '.model.display_name // "?"')
dir=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // ""')
dir=${dir/#$HOME/\~}

ctx_left=$(echo "$input" | jq -r '.context_window.remaining_percentage // empty')
ctx_size=$(echo "$input" | jq -r '.context_window.context_window_size // empty')

five_used=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
five_reset=$(echo "$input" | jq -r '.rate_limits.five_hour.resets_at // empty')

segs=("🤖 $model" "📁 $dir")

# Git branch, plus worktree name when in a linked worktree
raw_dir=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // "."')
if git -C "$raw_dir" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  branch=$(git -C "$raw_dir" --no-optional-locks branch --show-current 2>/dev/null)
  [ -z "$branch" ] && branch="detached@$(git -C "$raw_dir" rev-parse --short HEAD 2>/dev/null)"
  git_info="🌿 $branch"
  git_dir=$(cd "$raw_dir" && cd "$(git rev-parse --git-dir)" && pwd -P)
  common_dir=$(cd "$raw_dir" && cd "$(git rev-parse --git-common-dir)" && pwd -P)
  if [ "$git_dir" != "$common_dir" ]; then
    git_info="$git_info (🌳 worktree: $(basename "$(git -C "$raw_dir" rev-parse --show-toplevel)"))"
  fi
  segs+=("$git_info")
fi

if [ -n "$ctx_left" ]; then
  ctx="🧠 ${ctx_left%.*}% ctx left"
  [ -n "$ctx_size" ] && ctx="$ctx of $((ctx_size / 1000))k"
  segs+=("$ctx")
fi

if [ -n "$five_used" ]; then
  usage="⏱ 5h: ${five_used%.*}% used"
  if [ -n "$five_reset" ]; then
    usage="$usage (resets $(date -r "${five_reset%.*}" +%H:%M 2>/dev/null))"
  fi
  segs+=("$usage")
fi

# Terminal width: override with STATUSLINE_WIDTH, else ask the tty, else 80
width=$STATUSLINE_WIDTH
[ -z "$width" ] && width=$( (stty size </dev/tty) 2>/dev/null | awk '{print $2}')
[ -z "$width" ] || [ "$width" -le 0 ] 2>/dev/null && width=$(tput cols 2>/dev/null)
[ -z "$width" ] || [ "$width" -le 0 ] 2>/dev/null && width=80

# Visible width: chars plus 1 per emoji (emoji render 2 columns wide)
vis_len() {
  local chars emoji
  chars=$(printf '%s' "$1" | LC_ALL=en_US.UTF-8 wc -m | tr -d ' ')
  emoji=$(printf '%s' "$1" | perl -CS -ne 'print scalar(() = /[\x{1F300}-\x{1FAFF}\x{23F0}-\x{23FF}]/g)')
  echo $((chars + emoji))
}

# Pack segments onto lines, wrapping at " | " boundaries
line=""
for seg in "${segs[@]}"; do
  if [ -z "$line" ]; then
    line="$seg"
  elif [ $(vis_len "$line | $seg") -le "$width" ]; then
    line="$line | $seg"
  else
    echo "$line"
    line="$seg"
  fi
done
echo "$line"
