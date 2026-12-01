# Reef for fish: the starship prompt and a fastfetch greeting in each new terminal
# window. Installed by `reef install` to ~/.config/fish/conf.d/reef.fish.
# Turn the greeting off with `set -Ux REEF_GREETING 0`.
status is-interactive; or return

command -q starship; and starship init fish | source

# The greeting is fish's own fish_greeting, so there's only ever one: a config that defines
# its own later (CachyOS's runs fastfetch) replaces this one instead of adding a second.
function fish_greeting
    command -q fastfetch; or return
    set -q REEF_GREETED; and return
    test "$REEF_GREETING" != 0; or return
    # Once per window: not in shells started from this one, nor in editors' terminals.
    if test "$TERM" = xterm-kitty; or test "$TERM_PROGRAM" = ghostty
        set -gx REEF_GREETED 1
        fastfetch
    end
end
