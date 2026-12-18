# StorageBar

Native macOS menu bar app that shows free disk space and what is using the rest: Claude
worktrees, project build folders, simulator runtimes, dev databases, Claude's own data,
caches and other app data. Each row can be revealed in Finder, and the ones with a safe
way to shrink have a cleanup button. Swift 6, SwiftUI, macOS 26 and later.

## Layout

- `project.yml` is the source of truth for the Xcode project. Run `xcodegen generate`
  after changing it. `StorageBar.xcodeproj` is generated and ignored by git.
- `StorageBar/App` holds lifecycle and observable state: `StorageBarApp` (the
  `MenuBarExtra` scene and launch arguments), `StorageModel` (free space, the last scan,
  the running cleanup, the two timers), `LoginItem`, and `Snapshot` (draws the panel to
  PNG files for `--snapshot`).
- `StorageBar/Scan` reads the disk. A `Probe` measures one suspect and returns a
  `Suspect` with `Item`s and the `CleanupAction`s it offers. `Probes/` has one probe per
  suspect. `DirectorySizer` adds up allocated sizes, `ProcessRunner` runs git, simctl and
  psql, `Locators` finds worktrees, build folders and the Postgres tools.
- `StorageBar/Derive` is pure shaping and rules, unit tested: size and age text,
  `BuildFolders` and `RemovalPolicy` (what counts as rebuildable and what may be deleted),
  `GitStatus`, `ClaudeSessions` and `WorktreeRules`, `SimulatorCatalog`, `Databases`,
  `PanelLayout`.
- `StorageBar/Clean` is the only code that deletes. `Cleaner` carries out a confirmed
  `CleanupAction` step by step and checks each step against the disk again first.
- `StorageBar/UI` is SwiftUI markup only.
- `StorageBarTests` uses Swift Testing. Pure derivation code and the cleaner get tests;
  UI is verified by running the app.

## Commands

Generate the project, then build:

    xcodegen generate
    xcodebuild -project StorageBar.xcodeproj -scheme StorageBar -configuration Debug -derivedDataPath build/DerivedData build

Test:

    xcodebuild -project StorageBar.xcodeproj -scheme StorageBar -configuration Debug -derivedDataPath build/DerivedData test

Scan once and print what the panel would show, including which cleanups are offered or
blocked, then quit. Nothing is deleted:

    build/DerivedData/Build/Products/Debug/StorageBar.app/Contents/MacOS/StorageBar --report

Scan once and save pictures of the panel (closed, a suspect open, a cleanup waiting for
confirmation, a blocked cleanup) and of the menu bar item at each warning level. Use
this to look at a UI change before clicking through the real panel:

    build/DerivedData/Build/Products/Debug/StorageBar.app/Contents/MacOS/StorageBar --snapshot "$PWD/build/snapshots"

Run the menu bar app:

    open build/DerivedData/Build/Products/Debug/StorageBar.app

Build a Release copy, install it in `/Applications` and start it. It quits the running
copy first and only replaces an app whose bundle identifier is `app.storagebar`:

    ./scripts/install.sh

Project folders to scan default to `~/projects`. Change them with:

    defaults write app.storagebar projectRoots -array ~/projects ~/work

## Rules

- Probes never delete and never change anything. All removal goes through `Cleaner`.
- A cleanup step says what to remove, not how: `CleanupStep` has no case that carries a
  shell command. Adding a kind of cleanup means adding a case and teaching `Cleaner` it.
- Worktrees, simulator runtimes and databases are removed by their own tool
  (`git worktree remove` without `--force`, `simctl runtime delete`, `dropdb`), so the
  tool's refusal protects uncommitted work and things in use. Do not pass force flags.
- Folders are deleted directly only when `RemovalPolicy` allows them: a build folder
  inside the home folder with its marker file beside it (`_build` beside `mix.exs`), or
  an Xcode-managed folder or direct child of `~/Library/Caches`.
- Claude's own data folder is shown and never cleaned from here. The Claude app owns it
  (Settings › System › Storage).
- Simulator runtime sizes come from `simctl runtime list -j`. A runtime is a mounted
  disk image, and walking the mount reports about twice what the image takes on disk.
- Sizes are decimal (GB = 1000³), like Finder. `df -h` prints binary units, so its
  numbers look about 7% smaller.
- Keep LiveView-style separation: lifecycle and events in `App`, markup in `UI`, pure
  shaping in `Derive` with tests.
- Signing uses the Apple Development identity of team 7U3LKBFR62 so that privacy
  grants (Full Disk Access) survive rebuilds. App Sandbox is off: the app has to read
  folders across the home folder and run git, simctl and psql.
- Do not commit, push or merge unless asked.
