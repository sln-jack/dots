# Start Xorg
if status is-interactive; and type -q xinit; and test (tty) = /dev/tty1
    exec xinit $XINITRC -- /usr/bin/Xorg :0 vt1 -keeptty
end

# Use forwarded SSH agent or local SSH agent, otherwise none.
set -l ssh_fwd_sock ~/.ssh/agent.sock
set -l ssh_agent_sock $XDG_RUNTIME_DIR/ssh-agent.socket
if set -q SSH_CONNECTION; and set -q SSH_AUTH_SOCK; and test "$SSH_AUTH_SOCK" != $ssh_fwd_sock
    ln -sfn $SSH_AUTH_SOCK $ssh_fwd_sock
    set -gx SSH_AUTH_SOCK $ssh_fwd_sock
else if not set -q SSH_AUTH_SOCK; and test -S $ssh_agent_sock
    set -gx SSH_AUTH_SOCK $ssh_agent_sock
end
