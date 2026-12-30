# Switchblade extensions

Extensions for [Switchblade](https://github.com/anomalyco/switchblade).

| Extension | What it does | Needs |
| --- | --- | --- |
| [`github-repos`](github-repos) | Type a repo name to open it on GitHub. Covers every repo owned by your signed-in `gh` account. | [Node.js](https://nodejs.org) 20.11+, [GitHub CLI](https://cli.github.com) |
| [`explorer-tools`](explorer-tools) | **Open Terminal Here** opens Windows Terminal in the folder shown in File Explorer. | Windows 11, Windows Terminal |
| [`tarkov`](tarkov) | Launch **Escape from Tarkov** or **Tarkov Arena** through the Battlestate Games Launcher. | Windows, [BSG Launcher](https://www.escapefromtarkov.com) signed in |
| [`tarkov-wiki`](tarkov-wiki) | **Search Tarkov Wiki** shows live results from the [Escape from Tarkov Wiki](https://escapefromtarkov.fandom.com) and opens the page you pick. | Nothing else |

## Install

Copy the extension's folder into `~/.config/switchblade/extensions/`, keeping its name. Switchblade
loads it the next time you open the launcher.

### GitHub Repos

Sign in with `gh auth login`, then generate the command list once:

```sh
node ~/.config/switchblade/extensions/github-repos/sync.mjs
```

After that, run **Sync GitHub Repos** in Switchblade whenever your repos change.

The generated `switchblade.toml` includes the names of your private repos. It's in `.gitignore`, so
keep it out of commits if you fork this repo.

### Tarkov

The launcher has no option for starting a game directly, so this selects the game's tab and presses
Play for you. Your cursor jumps to the launcher for a moment, so leave the mouse alone while it runs.
If the game needs an update or a repair, it stops and tells you instead.

It clicks fixed positions in the launcher window (checked with launcher 15.2.0). If a redesign breaks
it, update the coordinates at the top of `launch.ps1`.

### Tarkov Wiki

This is a compiled WebAssembly plugin, and `plugin.wasm` is included, so there is nothing to build.
To change it, edit `plugin.blood` and rebuild from a
[Switchblade checkout](https://github.com/anomalyco/switchblade/blob/main/docs/PLUGINS.md):

```sh
bash scripts/build-plugin.sh path/to/tarkov-wiki
```

## License

[MIT](LICENSE)
