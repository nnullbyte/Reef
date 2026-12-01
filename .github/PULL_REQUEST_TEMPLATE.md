## What this changes

<!-- What and why. Link the issue it fixes, if any. -->

## How it looks

<!-- Screenshots or a short recording for anything visible. -->

## Checklist

- [ ] The shell starts and runs with this change (`qs -p ./reef`).
- [ ] No hardcoded colors, sizes, radii or spacing: values come from `theme/` (add new ones to `design/tokens.json` and run `reef/scripts/gen-tokens.py`).
- [ ] Animations go through `Motion`, are interruptible and respect Reduce motion and the speed setting.
- [ ] New features have a setting in `Config` (per monitor where it makes sense).
- [ ] Controls are reachable by keyboard and icon-only buttons are labelled.
- [ ] Docs in `docs/` (and `docs/site/` for anything users see) still match the code.
