# Run Two Claude Accounts at the Same Time on Mac

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

> A fork of [MelkonTech/two-claude-accounts-mac](https://github.com/MelkonTech/two-claude-accounts-mac) by [Melkon Hovhannisyan](https://melkon.tech), who wrote the original tool and a [full write-up](https://melkon.tech/blog/two-claude-accounts-mac). This fork fixes a crash at launch, keeps custom icons across updates, and adds a black icon.

`claude-clone.sh` copies Claude Desktop into a second app with its own name, Dock icon, notifications and login. Both apps run at the same time, each signed in to a different account. The original app is not modified.

## Requirements

- macOS, with [Claude Desktop](https://claude.ai/download) at `/Applications/Claude.app` (or pass `--source`)
- Two Claude accounts

The tools the script uses, including `codesign`, come with macOS.

## Quick start

```bash
git clone https://github.com/BHunter2889/two-claude-accounts-mac.git
cd two-claude-accounts-mac
./claude-clone.sh --name "Claude Work"
open "/Applications/Claude Work.app"
```

Quit the original Claude while you sign in to the new app (see [Troubleshooting](#troubleshooting)). After that, open either one from Finder, Spotlight or the Dock.

For more accounts, run the script again with a different `--name`.

## Updating a clone

Claude's updater doesn't maintain the clone. After each Claude release, quit the clone and run:

```bash
./claude-clone.sh --name "Claude Work" --update
```

This replaces the clone with a fresh copy of the source app. Your login and data live outside the app, so they stay.

- A custom icon is kept unless you pass `--icon`.
- Other options are not remembered. If you created the clone with `--data-dir`, `--source` or `--no-wrap`, pass them again.

## Icons

This repo includes a black version of the Claude icon:

```bash
./claude-clone.sh --name "Claude Work" --icon icons/Claude-Black.icns
```

To use your own, pass the path to any `.icns` file. Add `--update` to change the icon of an existing clone.

To make an `.icns` from a square PNG, ideally 1024×1024:

```bash
mkdir icon.iconset
for s in 16 32 128 256 512; do
  sips -z $s $s icon.png --out icon.iconset/icon_${s}x${s}.png
  sips -z $((s*2)) $((s*2)) icon.png --out icon.iconset/icon_${s}x${s}@2x.png
done
iconutil -c icns icon.iconset -o my-icon.icns
```

## Options

| Flag | Default | Description |
|------|---------|-------------|
| `--name NAME` | none | Name of the new app. Required to create or update a clone |
| `--icon PATH` | source app's icon | Custom `.icns` icon |
| `--data-dir PATH` | `~/Library/Application Support/<Name>` | Where the clone keeps its login and data |
| `--source PATH` | `/Applications/Claude.app` | App to copy |
| `--update` | off | Replace an existing clone with a fresh copy |
| `--no-wrap` | off | Don't embed the data directory in the app; print an `open` command that passes it instead |
| `--cli ALIAS` | none | Add a Claude Code shell alias instead of cloning the app |
| `--list` | | List clones in `/Applications` |
| `--remove NAME` | none | Delete a clone, after a confirmation prompt. Its data directory is left in place |
| `-h`, `--help` | | Show usage (see the known issue below) |

Known issues:

- `--help` fails with a `sed` error on macOS. The same text is in the comments at the top of the script.
- `--remove` doesn't recognize the current original app as protected. `--remove "Claude"` would delete it if you confirm.
- `--cli` always writes to `~/.bashrc`, which zsh, the macOS default shell, doesn't read. In zsh, add the alias yourself as shown below.

## What the script does

1. Copies the source app to `/Applications/<Name>.app`.
2. Sets `CFBundleDisplayName` and a unique `CFBundleIdentifier`, so macOS treats the copy as a separate app with its own Dock slot and notifications.
   `CFBundleName` stays as it is: Electron uses it to find `Claude Helper.app`, and changing it crashes the clone at launch. As a result, the menu bar shows "Claude" in every clone.
3. Installs the custom icon, if there is one.
4. Replaces the executable with a small wrapper that starts the original with `--user-data-dir`, so opening the app normally uses the right account.
5. Re-signs the copy ad hoc from the inside out (frameworks, helper apps, loose binaries, then the app itself) and stops with an error if the result doesn't verify.
6. Refreshes Launch Services and restarts the Dock and Finder.

## Claude Code in the terminal

Give each account its own config directory. In zsh:

```bash
echo "alias claude-work='CLAUDE_CONFIG_DIR=\$HOME/.claude-work claude'" >> ~/.zshrc
source ~/.zshrc
claude-work
```

Run `/login` the first time. Plain `claude` keeps using your existing account, and both can run at once. In bash, `./claude-clone.sh --cli claude-work` adds the same alias to `~/.bashrc`.

To see which account is active, run `/status` inside Claude Code, or `claude-work auth status`.

If `ANTHROPIC_API_KEY` is set in your shell, Claude Code may bill that key instead of your subscription. Check with:

```bash
echo "API key set? ${ANTHROPIC_API_KEY:+YES}"
```

If it prints `YES` and you want to use the subscription, run `unset ANTHROPIC_API_KEY`.

## What is and isn't separate

- **Desktop clones** each have their own login and app data. Claude Code sessions inside them still use the default `~/.claude` for settings, memory and hooks, so those are shared.
- **Terminal aliases** each have their own login, settings, history, memory and MCP servers. They share the installed `claude` program.

## Troubleshooting

**The clone crashes at launch with "Unable to find helper app".** It was made before this fork's fix. Rerun with `--update`:

```bash
./claude-clone.sh --name "Claude Work" --update
```

**Sign-in opens the wrong app.** Both apps handle `claude://` login links, and macOS may pick either. Quit the other one (`Cmd+Q`) while you sign in.

**The app won't open after you edited it.** Any change inside the bundle breaks its signature. Rerun with `--update` to rebuild and re-sign it.

**The old icon still shows.** Run `killall Dock Finder`. If that doesn't help, log out and back in.

**You want the stock icon back.** `--update` keeps the current icon, so remove the clone and create it again. Your data stays:

```bash
./claude-clone.sh --remove "Claude Work"
./claude-clone.sh --name "Claude Work"
```

## License

MIT, see [LICENSE](LICENSE). Original work by [Melkon Hovhannisyan](https://melkon.tech). This is an unofficial tool for personal use, and it does not redistribute the Claude app.
