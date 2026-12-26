<p align="center">
  <img src="assets/icon/easynote.png" width="96" alt="easynote logo">
</p>

<h1 align="center">easynote</h1>

<p align="center">
  Plain notes on Linux and Android, stored as Markdown in a GitHub repository of your own.
</p>

<p align="center">
  <a href="https://github.com/corentinravoux/easynote/releases/latest/download/easynote.apk"><b>Android APK</b></a>
  &nbsp;|&nbsp;
  <a href="https://github.com/corentinravoux/easynote/releases/latest/download/easynote-linux-x64.tar.gz"><b>Linux x64</b></a>
  &nbsp;|&nbsp;
  <a href="https://github.com/corentinravoux/easynote/releases">All releases</a>
</p>

![The note grid on the desktop](docs/screenshots/computer-notes.png)

A note is a title, bullets and checkboxes, nothing else. Notes live in
nested folders. Each device keeps a full copy and syncs only when the app
opens and when you close a note, plus every half hour while it stays open.
There is no server to run.

- **Desktop:** a folder tree, a grid of note cards, and search across all
  notes, with or without accents.
- **Android (phone, e-ink tablet):** the same app, plus a home-screen widget
  listing your recent notes.
- **Today:** a dated to-do list becomes a board, with numbered priorities, the
  reasons behind them, and what can wait.
- **Projects:** a note becomes a map of what is under way, one row per project
  with its state and next step.
- **Handwritten notebooks:** an Onyx Boox tablet sends the notebooks of its own
  Notes app, to be read on every device. No export and no Onyx account.
- **Your data:** plain `.md` files in a private repository. They are
  readable on github.com, every change is a commit, and you can leave
  easynote at any time.

<p align="center">
  <img src="docs/screenshots/phone.png" width="720" alt="Phone: the Today board in the dark, a note open for editing, and the notebooks on an e-ink tablet">
</p>

## Set up

1. On github.com, create a **private** repository for your notes and give it
   a README, since the app needs at least one commit.
2. Create a [fine-grained personal access
   token](https://github.com/settings/personal-access-tokens/new) with
   access to **only that repository** and the permission
   **Contents: read and write**.
3. Install easynote (see below). Open **Settings**, fill in owner,
   repository and token, then press **Test connection**.

Do the same on each device and give each one its own device name (`laptop`,
`phone`…). The name appears in commit messages and in the names of conflict
copies.

## Install

**Android.** Open
[easynote.apk](https://github.com/corentinravoux/easynote/releases/latest/download/easynote.apk)
on the device and install it. Android asks once to allow installs from your
browser. To add the widget, long-press the home screen, choose Widgets, then
*Recent notes*. On an e-ink tablet, turn on **E-ink mode** in Settings: it
gives black on white with no animations.

**Linux.**

```bash
curl -LO https://github.com/corentinravoux/easynote/releases/latest/download/easynote-linux-x64.tar.gz
curl -LO https://raw.githubusercontent.com/corentinravoux/easynote/main/scripts/install-linux.sh
bash install-linux.sh easynote-linux-x64.tar.gz
```

The app installs into `~/.local/share/easynote/app` with a menu entry. Run
the same commands again to update.

> [!NOTE]
> From version 1.1.1 on, releases are signed with a permanent key, and a new
> version installs over the old one. Coming from 1.0, uninstall easynote once
> first. Your notes are safe on GitHub; only the settings need re-entering.

## The Today board

![The Today board on the desktop](docs/screenshots/computer-today.png)

If the repository has a note `today.md` with a date in its first lines, the app
opens on it as a board. Tap a line to tick it, or its arrow to move it to
**Later** and back; the last row of the list adds a line. **Edit** opens the note
itself.

```markdown
# Today
- Friday 1 May 2026, list for Monday 4 May
- [ ] Answer the letter from the library
  - The books are ready; only the date is missing
## Later
- [ ] ★ Choose the photos for the album
## Waiting
- Parcel from the bookshop
```

When a reason names a page, as in `notebook p. 3`, tapping it opens the last
[dated notebook](#handwritten-notebooks) at that page.

Write it by hand, or let a script or a scheduled assistant commit a new one to
the repository each night. A list that was not renewed says when it was made.
Without such a note, nothing changes.

## The Projects board

![The Projects board on the desktop](docs/screenshots/computer-projects.png)

A note `projects.md` with a date in its first lines and at least one `## `
heading becomes a page of its own: areas, groups inside them, and one row per
project.

```markdown
# Projects
- Friday 1 May 2026
## House
### Garden
- Gate
  - waiting for the painter
  - Next: choose the colour (notebook p. 2)
  - Two quotes received
```

A line that starts with `moving`, `waiting` or `asleep` gives the state, `Next:`
the next step. Tap a row to see its other lines; **Edit** opens the note itself.

## Handwritten notebooks

For an Onyx Boox tablet. easynote reads the pen strokes of its Notes app
directly, draws each notebook as a light PDF, and sends it to GitHub. Nothing
goes through Onyx.

1. Create a second **private** repository with a README, for the notebooks only,
   and add it to the repositories of your token. Your notes then stay light to
   sync.
2. On every device, give its name in **Settings**, **Notebooks repository**.
3. On the tablet, switch on **Send notebooks** and allow access to all files.
   Settings then says how many notebooks were found.

New and changed notebooks go out when easynote opens, and about every hour in the
background. Every device lists them under **Notebooks**, in the same folders as
on the tablet, and downloads one when you open it. **Download all** (or **the others**) brings the
rest at once, to read them offline. A notebook opens where you stopped reading;
tap the page number to see all its pages.

![Handwritten notebooks on the desktop](docs/screenshots/computer-notebooks.png)

- Only the latest version is kept, and each upload replaces the history, so keep
  nothing but notebooks in that repository.
- Nothing is ever written on the tablet. A notebook deleted there stays on
  GitHub.
- Notebooks locked with a password and those in the recycle bin are not sent.
- Handwriting, highlighter, lines and rectangles are drawn. Page backgrounds
  such as grids, pictures and typed text are not.
- Onyx does not document its format, so an update of the tablet may break this.
  Tested on a Tab Ultra (Android 11).
- A notebook named after a day, such as `28_4_26` (day, month, year), is sorted
  by that day, and the last one opens from the Today board.

## How it works

The repository *is* the note tree. A folder is a directory, at any depth,
and a note is a Markdown file:

```markdown
# Lyα tomography
- void finder on the reconstructed maps
  - a sub-item, indented two spaces
- [ ] check the Wiener filter
- [x] compare with VIDE
```

- **Unknown lines are kept.** A paragraph, or a line typed on github.com,
  stays exactly as written. The app only rewrites what you edit. Hidden
  files, non-Markdown files and the top-level `README.md` are ignored.
- **When it syncs.** The app pulls when it opens (and when Android brings it
  back to the front). It pushes when you close a note, press Ctrl+S, or
  switch away on Android. While you type, text is saved to disk every
  second, so nothing waits on the network.
- **One save is one commit.** A folder move is a single commit too.
- **Conflicts never lose text.** If two devices change the same note before
  syncing, the other device's version stays at the original path and yours
  is saved next to it as `<name>.conflict-<device>-<date>.md`. The copy is
  marked in the grid; merge by hand and delete it.
- **Offline is fine.** Changes wait on disk and go out at the next sync.

**Privacy.** The token stays in the system keyring: GNOME Keyring on Linux,
the Keystore on Android. Notes and notebooks are **not encrypted**. GitHub, and anyone
with access to the repository, can read them, so keep passwords out.

## Keys

| key | in the grid | in a note |
|---|---|---|
| Ctrl+N | new note | |
| Ctrl+F | search | |
| F5 | sync now | |
| Enter | | new item (on an empty indented item: outdent) |
| Tab / Shift+Tab | | indent / outdent |
| Ctrl+Enter | | bullet ↔ checkbox |
| Backspace on an empty item | | delete it |
| Ctrl+S | | save and sync |
| Esc | | close and sync |

On the phone, the bar above the keyboard has the same actions.

<details>
<summary><b>Where things are stored</b></summary>

| what | Linux | Android |
|---|---|---|
| notes (a copy of the repository) | `~/.local/share/io.easynote.app/notes/`, or the folder set in Settings | app storage |
| settings | `~/.local/share/io.easynote.app/settings.json` | app storage |
| sync state | `~/.local/share/io.easynote.app/sync_state.json` | app storage |
| notebooks opened here | `~/.local/share/io.easynote.app/notebooks/` | app storage |
| token | GNOME Keyring | Android Keystore |

</details>

## Build from source

Requires Flutter (stable). For Linux you also need
`clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev`.

```bash
flutter test                  # unit and widget tests
flutter build linux --release
flutter build apk --release   # signed if android/key.properties exists
scripts/install-linux.sh      # install the local Linux build
```

- **Live sync test.** `flutter test test/live` runs against GitHub when
  `EASYNOTE_TEST_TOKEN` and `EASYNOTE_TEST_REPO` are set, plus
  `EASYNOTE_TEST_BRANCH` for a throwaway branch. It only touches
  `easynote-live-test/` and cleans up.
- **Screenshots.** `flutter test tool/screens --update-goldens` renders the
  main screens to `tool/screens/out/`. With `EASYNOTE_SAMPLE_PDF=<file>,<file>`,
  the first notebooks show a page.
- **Look.** Colours, sizes, fonts and the logo in `lib/look/` are generated by
  the common look of my applications: they are replaced as a whole, never edited.
- **Linux renderer.** Linux uses the Skia renderer, because Impeller's
  OpenGL backend left stale frames after resizing. Set `EASYNOTE_IMPELLER=1`
  to try Impeller.

<details>
<summary><b>Code layout</b></summary>

| path | what |
|---|---|
| `lib/format/` | note parser and serialiser, file-name slugs |
| `lib/store/` | the local copy: atomic writes, folders, moves, recent notes |
| `lib/sync/` | the sync engine and its GitHub client (Git Data API) |
| `lib/onyx/` | handwritten notebooks: reading the tablet's strokes, drawing, upload, list, download |
| `packages/onyx_notes/` | Android plugin: the list of notebooks of the Onyx Notes app |
| `lib/app/` | settings, token storage, app state |
| `lib/look/` | the look: colours, sizes, fonts, common parts, logo (generated) |
| `lib/ui/` | folder tree, card grid, Today and Projects boards, notebooks, editor, settings |
| `android/app/src/main/kotlin/` | the home-screen widget (Jetpack Glance), access to files |

</details>

<details>
<summary><b>Release signing</b></summary>

Android installs an update only if it carries the same signature as the
installed app. To sign with a permanent key, create a keystore once and
keep it, with its password, in a password manager:

```bash
keytool -genkeypair -v -keystore easynote-release.jks -keyalg RSA \
  -keysize 4096 -validity 36500 -alias easynote
```

For local builds, write `android/key.properties`, which git ignores:

```properties
storeFile=/absolute/path/to/easynote-release.jks
storePassword=…
keyAlias=easynote
keyPassword=…
```

For releases built by GitHub, add the repository secrets:
- `ANDROID_KEYSTORE_B64` (`base64 -w0 easynote-release.jks`)
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

Then push a tag `v*`.

</details>

## Not included, on purpose

- Rich text, images and attachments.
- Encryption.
- Background sync.
- Merging conflicts inside the app.
- Tags.
- A trash: deleted notes stay in the repository's history on GitHub.

## Licence

MIT. Bundled fonts: Barlow and IBM Plex Mono, both under the SIL Open Font
License (see `lib/look/fonts/`).

The reading of Onyx's stroke files follows
[BOOX Notes Sync](https://github.com/Bratet/obsidian-boox-cloud-sync) by Ahmed
Mrabet (MIT).
