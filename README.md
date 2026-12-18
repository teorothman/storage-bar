# StorageBar

A macOS menu bar app for developers whose disk keeps filling up. It shows free space in
the menu bar and, when clicked, what is using the rest: Claude Code worktrees, build
folders, simulator runtimes, dev databases, caches and app data. The things that are
safe to shrink have a cleanup button.

It is built for the leftovers of working with coding agents: dozens of worktrees, each
with its own `node_modules` or `_build`, and a dev database per worktree that outlives
it.

## What it shows

The menu bar item shows free space and updates every minute. It turns orange below
15 GB and red below 5 GB.

The panel lists seven sections, largest first. A full scan runs every hour, and when
the panel is opened and the last scan is more than 10 minutes old.

| Section | What is measured | Cleanup offered |
| --- | --- | --- |
| Claude worktrees | Every `<project>/.claude/worktrees/<name>`, with its uncommitted changes, the Claude session that owns it and when it was last used | Delete build folders in one worktree, or in all worktrees idle for a week. Remove a worktree |
| Project build folders | `_build`, `deps`, `.elixir_ls`, `node_modules`, `Pods`, `.build`, `build`, `.gradle` and `DerivedData` in each project's main checkout | Delete them |
| Xcode and simulators | Simulator runtimes, derived data, device support, simulator devices, archives, the simulator system cache | Delete a runtime, derived data, device support, or simulators whose runtime is gone |
| Dev databases | Every Postgres database on localhost, and Homebrew's MySQL and Postgres data folders | Drop one database, or all databases whose worktree no longer exists |
| Claude app data | `~/Library/Application Support/Claude` and `~/.claude` | None. The Claude app manages this itself |
| Caches | Folders in `~/Library/Caches`, and tool caches such as `~/.npm` and `~/.hex` | Delete a folder in `~/Library/Caches` |
| Other app data | `~/Library/Application Support`. With Full Disk Access also app containers, Mail and Messages | None |

Whatever the sections do not account for is shown as "Everything else". Every row with
a folder can be revealed in Finder.

## How cleanup stays safe

Every cleanup asks for confirmation in the panel and says what it deletes and how much
space that frees.

- Scanning never changes anything. One type, `Cleaner`, does all the deleting, and it
  checks each step against the disk again before acting.
- Worktrees, simulator runtimes and databases are removed by their own tools:
  `git worktree remove`, `simctl runtime delete` and `dropdb`, never with a force flag.
- A worktree cannot be removed while it has uncommitted changes or an open Claude
  session. The row says which.
- A build folder is only deleted when the file that can rebuild it sits beside it:
  `_build` beside `mix.exs`, `node_modules` beside `package.json`, and so on.
- Other folders are only deleted when they are Xcode's derived data, Xcode's device
  support, or a direct child of `~/Library/Caches`.

## Install

There is no download. You build it yourself, which needs:

- macOS 26 or later
- Xcode 27, signed in with an Apple developer account
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`

Clone the repository and set `DEVELOPMENT_TEAM` in `project.yml` to your own team ID.
Then build a Release copy, install it in `/Applications` and start it:

    ./scripts/install.sh

Run the script again to update. A stable signing identity matters: macOS ties Full Disk
Access to it, so an unsigned or differently signed rebuild loses the grant.

## Setup

**Project folders.** StorageBar looks for projects in `~/projects`. To scan other
folders:

    defaults write app.storagebar projectRoots -array ~/projects ~/work

**Full Disk Access** is optional. Without it, macOS hides app containers, Mail and
Messages, and their size ends up in "Everything else". The "Other app data" section has
a button that opens the right page in System Settings.

**Postgres.** Databases are listed with `psql` from Postgres.app or Homebrew, connecting
to localhost on the default port. Postgres.app may ask once whether StorageBar is
allowed to connect.

**Launch at login** is a checkbox at the bottom of the panel.

## Command line

Both commands scan once, delete nothing and quit.

Print what the panel would show, including which cleanups are offered or blocked:

    /Applications/StorageBar.app/Contents/MacOS/StorageBar --report

Save pictures of the panel and of the menu bar item at each warning level:

    /Applications/StorageBar.app/Contents/MacOS/StorageBar --snapshot ~/Desktop/storagebar

## Good to know

- Sizes are decimal (1 GB = 1000³ bytes), like Finder. `df -h` uses binary units, so
  its numbers look about 7% smaller.
- The app is not sandboxed. It has to read folders across your home folder and run git,
  simctl and psql.
- A worktree shown as "no session" may be one the Claude app keeps ready for new
  sessions. It can be removed here, but the Claude app's own Storage settings are the
  better place to manage those.

## Development

    xcodegen generate
    xcodebuild -project StorageBar.xcodeproj -scheme StorageBar -configuration Debug -derivedDataPath build/DerivedData build
    xcodebuild -project StorageBar.xcodeproj -scheme StorageBar -configuration Debug -derivedDataPath build/DerivedData test

`project.yml` is the source of truth for the Xcode project; `StorageBar.xcodeproj` is
generated. [AGENTS.md](AGENTS.md) describes the code layout and the rules the code
follows.
