# Fix defaults
set -U fish_greeting ""
bind --erase --preset alt-e
# Vars
set -x TERM xterm-256color
set -x VISUAL nvim

# Sync vars added to activate
if status is-interactive; and set -q DOTS
    function __dots_sync --on-event fish_prompt
        set -l stamp (path mtime $DOTS/activate)
        test "$stamp" = "$DOTS_STAMP"; and return
        set -gx DOTS_STAMP $stamp
        set -l fresh ($DOTS/activate env -0 | string split0)
        for saved in (string replace -rf '(?s)^(\w+_NODOTS)=.*' '$1' -- $fresh)
            set -l names (string replace -r '_NODOTS$' '' -- $saved)
            set -q $saved; or set -p names $saved
            for name in $names
                set -gx $name (string replace -rf "^$name=" '' -- $fresh)
            end
        end
    end
    __dots_sync
end

# Hooks
starship init fish | .
direnv hook fish | .
zoxide init fish | .

alias ls="eza --group-directories-first -s=Name"
alias ll="ls -lh"
alias lla="ls -lah"
alias llt="ls -lah --sort time"
alias lt="ls -lTh"

abbr -a e nvim
abbr -a y yazi

abbr -a rsync rsync -Pavzr

abbr -a cc cargo check
abbr -a cb cargo build
abbr -a cbr cargo build -r
abbr -a cr cargo run --
abbr -a crb cargo run --bin 
abbr -a crr cargo run -r --
abbr -a crrb cargo run -r --bin

abbr -a g git
abbr -a gs git status
abbr -a gsu git submodule update --init --force
abbr -a gc git switch
abbr -a gcc git switch -c
abbr -a gcd git branch -D
abbr -a gba git branch -a
abbr -a gd git diff
abbr -a gds git diff --staged
abbr -a gdc git show --ext-diff
abbr -a ga git add
abbr -a gr git reset --hard
abbr -a gr1 git reset --hard HEAD~1
abbr -a grs git reset --soft HEAD~1
abbr -a gf git pull
abbr -a gff git fetch
abbr -a gp git push
abbr -a gl git log
abbr -a gl1 git log -n1
abbr -a gl2 git log -n2
abbr -a gl3 git log -n3
abbr -a gcm git commit -m
abbr -a gcf git commit --fixup
abbr -a gca git commit --amend --no-edit
abbr -a gcA git commit --amend
abbr -a gb git rebase
abbr -a gbi git rebase -i
abbr -a gbi2 git rebase -i HEAD^^
abbr -a gbi3 git rebase -i HEAD^^^
abbr -a gbi4 git rebase -i HEAD^^^^
abbr -a gbi5 git rebase -i HEAD^^^^^
abbr -a gbc git rebase --continue
abbr -a gu git restore --staged
abbr -a gU git restore
abbr -a gy git stash
abbr -a gyu git stash -u
abbr -a gyp git stash pop
abbr -a gya git stash apply
abbr -a gyr git reset --merge
abbr -a gyl git stash list
abbr -a gys git stash show -p
abbr -a gwa git worktree add
abbr -a gwl git worktree list
abbr -a gwd git worktree remove

# Reload config
function reload
    ~/.dots/bootstrap.sh
    for config in ~/.config/fish/**/*.fish
        . $config
    end
end

# Open vim
function v
    set args '.'
    if test (count $argv) -gt 0
        set args $argv
    end
    setsid neovide --no-vsync $args >/dev/null 2>&1 &
end

# Navi hooks
function nvim
    if set -q NAVI_SOCK; and not set -q NVIM
        navi nvim $argv
    else
        command nvim $argv
    end
end
function pi
    if set -q NAVI_SOCK; and not set -q PI
        navi pi $argv
    else
        command pi $argv
    end
end

# Make script
function mksh
    set file $argv[1]
    echo "#!/usr/bin/env bash" >> $file
    echo "set -euo pipefail" >> $file
    echo "" >> $file
    echo "" >> $file
    chmod +x $file
    nvim -c "normal! G" -c "startinsert" $file
end

# Find process
set ps_cols "pid,user,start,command"
function pg
    ps x -o $ps_cols | head -n1
    ps x -o $ps_cols | rg -v "rg $argv" | rg $argv
end
# Kill process
function pk
    ps x | rg -v "rg $argv" | rg $argv | awk '{print $1}' | xargs kill
end

function utc
    TZ=UTC date +"%Y%m%d-%H:%M:%S.%6N"
end

function kill_arg -a direction
    set -l word '[^\s=\'"]*[\s=\'"]*'
    set -l left "$(commandline -c)"
    set -l right "$(string sub -s (math (string length -- $left) + 1) -- "$(commandline)")"
    if test $direction = backward
        set left "$(string replace -r "$word\$" '' -- $left)"
    else
        set right "$(string replace -r "^$word" '' -- $right)"
    end
    commandline -r -- $left$right
    commandline -C (string length -- $left)
end

function fish_user_key_bindings
    # Shift-{Tab,Enter}: accept autosuggestion {,and run}
    bind shift-tab   'commandline -f accept-autosuggestion'
    bind shift-enter 'commandline -f accept-autosuggestion execute'

    # Ctrl-Backspace/Del: delete word, splitting on whitespace, equals, quotes
    bind ctrl-delete    'kill_arg forward'
    bind ctrl-backspace 'kill_arg backward'

    # Colon: expand abbrs like space
    bind ':' 'commandline -f expand-abbr; commandline -i :'
end

