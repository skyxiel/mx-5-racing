# Which version is which

Oldest first. A higher update number is always newer. What each one added in detail: [CHANGELOG.md](../CHANGELOG.md).

| Update | Version | Name | State | Where the code is |
|---|---|---|---|---|
| 1 | 0.0.1-alpha | Before the Visual Update | Published | tag `v0.0.1-alpha` |
| 2 | 0.1.0-alpha | Visual Update | Published | tag `v0.1.0-alpha` |
| – | 0.2.0-alpha | Broken copy of update 3 | Do not publish: the road MX-5 has a wall fault (KL-096) | branch `broken` |
| 3 | 0.2.0-alpha.2 | Launcher, Flags and Controller | Kept as an old version | branch `old-versions` |
| 4 | 0.2.1-alpha | Careers, Rallies and Events | Newest | `main` |

Update 4 contains everything in update 3.

## Rules

- `main` holds the newest version. `unfinished2` holds work for the next one.
- When a new version reaches `main`, move `old-versions` forward to the version it replaces and add a row here. `broken` stays as it is.
- The version numbers themselves are never changed afterwards, because the launcher compares them to find updates.
