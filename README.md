# Switchblade extensions

Extensions for [Switchblade](https://github.com/anomalyco/switchblade).

| Extension | What it does | Needs |
| --- | --- | --- |
| [`github-repos`](github-repos) | Type a repo name to open it on GitHub. Covers every repo owned by your signed-in `gh` account. | [Node.js](https://nodejs.org) 20.11+, [GitHub CLI](https://cli.github.com) |
| [`explorer-tools`](explorer-tools) | **Open Terminal Here** opens Windows Terminal in the folder shown in File Explorer. | Windows 11, Windows Terminal |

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

## License

[MIT](LICENSE)
