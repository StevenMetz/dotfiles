PROMPT="%(?:%{$fg_bold[blue]%}⌲:%{$fg_bold[red]%}⌲ ) %{$fg[grey]%}%c%{$reset_color%}"
PROMPT+=' $(git_prompt_info)'

ZSH_THEME_GIT_PROMPT_PREFIX="%{$fg_bold[blue]%}git:(%{$fg[red]%}"
ZSH_THEME_GIT_PROMPT_SUFFIX="%{$reset_color%} "
ZSH_THEME_GIT_PROMPT_DIRTY="%{$fg[blue]%}) %{$fg[yellow]%}ℳ"
ZSH_THEME_GIT_PROMPT_CLEAN="%{$fg[blue]%})"
