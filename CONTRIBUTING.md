# Contributing to Reef

Thanks for wanting to help. Reef has a finished design, and the code builds it faithfully, so the most useful contributions are bug fixes, things that don't yet match the design, and ideas that fit it.

## Before you start

- **Bugs**: open an issue with the bug template. `reef doctor` output and versions make bugs much faster to fix.
- **Features and design changes**: open an issue first, so we can agree on how it fits before you write code.
- **Questions**: use [Discussions](https://github.com/ccorchooo/Reef/discussions).

## Read these first

1. [README.md](README.md) for the vocabulary: Island, Pearl, cays, Tide panels, Shelf, Coral.
2. [docs/DESIGN.md](docs/DESIGN.md), [docs/MOTION.md](docs/MOTION.md) and [docs/SURFACES.md](docs/SURFACES.md): the spec.
3. [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md): how the code is laid out.
4. The mockup for whatever you're touching, in [`design/mockups/`](design/mockups/README.md). The `html/` versions have exact sizes and colors.

## Running Reef from a checkout

```bash
git clone https://github.com/ccorchooo/Reef && cd Reef
./install.sh --link      # point your config at this checkout; edits apply live
```

Or run it without installing: `qs kill -c reef; qs -p ./reef`. Point the CLI at it with `REEF_SHELL=$PWD/reef reef …`. The dev window (`qs -p ./reef ipc call reef dev`) shows every color role, type style, icon, shape and spring.

## The rules

- **No hardcoded design values.** Colors, radii, spacing, sizes and type come from the `theme/` singletons. They're generated from `design/tokens.json`: add what you need there and run `python3 reef/scripts/gen-tokens.py`.
- **All motion goes through `Motion`.** Spatial springs for position, size and shape; effects springs for opacity and color. Every animation is interruptible and respects Reduce motion and the speed setting.
- **Global surface rules** (SURFACES.md): rounded screen corners; Tide panels are full height with concave fillets and put sections on cards, never dividers; the Island is black and never frosted; menus have no how-to text.
- **Every feature gets a setting** in `Config`, per monitor where it makes sense.
- **Services and UI stay apart.** System state lives in `reef/services/` singletons; UI only binds to them.
- **Check Quickshell APIs** against the installed version (0.3.2+). If a module is missing, use `Process` with standard CLI tools.
- **Accessibility:** text contrast at least 4.5:1, every control reachable by keyboard, icon-only buttons labelled.
- **No new dependencies** without asking in an issue first.
- **Every string through `I18n`.** Text people read is `I18n.tr("Remove %1", name)` (never glued with `+` or a template), counts are `I18n.trn(...)`, dates `I18n.date(...)`. Run `i18n.py extract` and give new strings their Spanish (or ask in the pull request).
- **Keep the docs true.** If your change alters behavior, update `docs/` (the spec) and `docs/site/` (the user guide) in the same pull request.

## Checks

CI runs these on every pull request; run them before you push:

```bash
python3 reef/scripts/gen-tokens.py && git diff --exit-code   # generated tokens are current
python3 reef/scripts/check-contrast.py                       # text contrast
python3 -m unittest discover -s coral/tests -t coral          # Coral
lua hypr/check-binds.lua ~/.config/hypr                       # no two keybinds share a key
python3 reef/scripts/i18n.py extract && python3 reef/scripts/i18n.py check   # strings wrapped and translated
bash -n bin/reef bin/tui.sh                                   # the CLI parses
```

And run the shell: it should start without errors in `qs -p ./reef`.

## Pull requests

- One change per pull request, with a screenshot or short recording for anything visible.
- Write commit messages in the past tense, like the existing history ("Added…", "Fixed…").
- By contributing you agree that your work is released under the [GPL-3.0-or-later](LICENSE).
