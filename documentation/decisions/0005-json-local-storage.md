# 0005: Plain JSON files for local storage

Date: 2026-12-07 · Status: accepted

## Context

Fractalis needs local persistence for state restoration (current fractal, coordinates, zoom, parameters, last 20 views) and later for saved bookmarks, including arbitrary-precision big-number coordinate strings.

## Decision

Store session state and bookmarks as **plain JSON (`Codable`) files** inside the app's Application Support directory.

## Consequences

- **Easier:** Zero database schema migrations, human-readable files for debugging, natural representation of long arbitrary-precision coordinate strings, and effortless unit testing in `FractalisCore` using temporary directories.
- **Harder:** Complex relational queries or automatic iCloud CloudKit sync would require migrating to SwiftData or adding a sync layer in a future version.
- **Rejected alternatives:** SwiftData (adds model container and migration complexity not needed for small structured files); SQLite / GRDB (overkill for bookmarks and one session file).
