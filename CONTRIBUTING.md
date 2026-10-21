# Contributing

Thank you for looking. The most useful things right now, in order:

1. **Try it on your Mac and say what happened.** Models, external trackpads, macOS versions and second displays all matter. Use the *Trackpad report* issue form. It asks for the few lines Swaypad writes to `~/Library/Logs/Swaypad.log`, which never contain what you type.
2. **Fix or add a profile.** Every shortcut needs a source: the app maker's documentation or the app's own menu. Add it to [docs/research/shortcuts.md](docs/research/shortcuts.md).
3. **Fix a bug.** For anything larger, open an issue first so we agree on the approach.

## Set up

You need macOS 14 or later and Xcode 26 or its command line tools. There are no dependencies to install.

```sh
cd app
swift test --scratch-path ~/Library/Caches/Swaypad-build/spm-tests
./bundle.sh                       # makes Swaypad.app and prints where it is
node ../scripts/check-links.mjs   # checks every link and image in the docs and the site
```

Build output stays outside the repository, because `codesign` fails on the `._` files that exFAT drives create.

## Rules the project keeps

- **Public API only.** No private multitouch framework, even as an optional extra.
- **No gesture approves an agent's request.** Swaypad can show a request and open its session. The answer is given there.
- **Status is reported, never guessed.** A quiet session is not a finished one.
- **Nothing typed and nothing on screen is recorded.** Logs say why a gesture failed and nothing more.
- **Say what was tested.** If a real finger or a real session has not proved it, the docs say so.
- Disruptive actions use `confirm`, which waits for a deliberate click.

## Pull requests

Keep them small. Run the tests and the link check. If you change anything in `site/js`, run `node scripts/site/build.mjs` and commit the two files it writes to `site/app`. If you change a gesture, say whether you tried it by hand and on which Mac. If you change built-in profiles, run `./bundle.sh`, which refreshes `site/data/profiles.json` for the website.
