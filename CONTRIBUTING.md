# Contributing to TakeOff

Issues and pull requests are welcome.

- **Bugs:** say what you did, what you expected and what happened, plus your macOS version and Mac model. If the
  menu bar icon shows a warning sign, copy the text from its Problems section.
- **Ideas:** open an issue first for anything larger than a small fix, so we can agree on the approach before you
  spend time on it. TakeOff stays a launcher: file, web or command search, window switching and plugins are out of
  scope (see `docs/architecture/overview.md`).
- **Pull requests:**
  - `swift build` and `swift test` must pass.
  - Follow the structure and conventions in `CLAUDE.md` (Ports and Adapters, one type per file, no magic numbers,
    every user-visible sentence in `UserText`). Core logic gets unit tests.
  - Windows, focus, the shortcut and launching can't be unit-tested: build the app with `./Scripts/build-app.sh`
    and say in the pull request what you checked by hand.
  - Update `README.md` and the help text when you change something a user would notice.

By contributing you agree that your contribution is licensed under the MIT licence (see `LICENSE`).
