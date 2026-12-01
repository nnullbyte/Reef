# Security

Reef handles your password on the lock and login screens (through PAM), answers polkit authentication requests, keeps your clipboard history, and can send text and audio to an AI service you configure for Coral. Security bugs in any of these matter.

## Reporting a vulnerability

Please **don't open a public issue**. Report it privately through GitHub: the repository's **Security** tab → **Report a vulnerability**. Include what's affected, how to reproduce it, and the output of `reef version`.

You'll get a reply within a week. Once it's fixed, the fix is released and the report credited (unless you'd rather not be named).

## Supported versions

Only the latest release and `main` get security fixes.

## What Reef stores

- Settings: `~/.config/reef/config.json`.
- Coral's cloud API key, if you enter one in Settings: `~/.config/reef/keys/cloud`, readable only by you (mode 600). It is never written to `config.json`.
- Coral conversations: `~/.local/share/reef/coral/chats.json`. Clipboard history is kept by cliphist (`~/.cache/cliphist`). Caches: `~/.cache/reef`.
- For the login screen: your wallpaper, picture and look are copied to `/var/lib/reef/greeter`, which every user can read, because SDDM runs as its own user. Nothing secret goes there.
