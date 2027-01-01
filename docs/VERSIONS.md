# Which version is which

Oldest first. A higher update number is always newer. What each one added in detail: [CHANGELOG.md](../CHANGELOG.md).

| Update | Version | Name | State | Where the code is |
|---|---|---|---|---|
| 1 | 0.0.1-alpha | Before the Visual Update | Published | tag `v0.0.1-alpha` |
| 2 | 0.1.0-alpha | Visual Update | Published | tag `v0.1.0-alpha` |
| – | 0.2.0-alpha | Broken copy of update 3 | Do not publish: the road MX-5 has a wall fault (KL-096) | branch `broken` |
| 3 | 0.2.0-alpha.2 | Launcher, Flags and Controller | Kept as an old version | `old-versions`, commit `c7dd2b3` |
| 4 | 0.2.1-alpha | Careers, Rallies and Events | Kept as an old version | `old-versions`, commit `37cad84` |
| 5 | 0.2.2-alpha | New Menus, Rally Seasons and Cleaner Racing | Kept as an old version | `old-versions`, commit `283af40` |
| 6 | 0.2.3-alpha | Street Racing, Garage and Drone | Do not publish: rally seasons cannot be started | `old-versions`, commit `fc99dd3` |
| 7 | 0.2.4-alpha | Seven New Cars | Kept as an old version | `old-versions`, commit `d21aa82` |
| 8 | 0.2.5-alpha | Changing Weather | Kept as an old version | `old-versions`, commit `8ca67af` |
| – | 0.2.6-alpha | Force feedback test build | Never released, part of 0.3.1 | none |
| 9 | 0.3.1-alpha | Force Feedback and Updates | Kept as an old version | `old-versions`, commit `8a22283` |
| 10 | 0.3.2-alpha | Crash Physics and Road Heat | Kept as an old version | branch `old-versions` |
| 11 | 0.3.3-alpha | Better Driving Feel, 3D Track Builder and Smarter Rivals | Newest | `main` |

Each update contains everything in the updates before it.

## Rules

- `main` holds the newest version. `unfinished2` holds work for the next one.
- When a new version reaches `main`, move `old-versions` forward to the version it replaces and add a row here. `broken` stays as it is.
- The version numbers themselves are never changed afterwards, because the launcher compares them to find updates.
