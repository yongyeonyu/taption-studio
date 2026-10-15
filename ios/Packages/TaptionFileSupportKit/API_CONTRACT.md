# TaptionFileSupportKit public API contract

`TaptionFileSupportKit` is the shared filesystem utility library for app-owned
stores and export adapters. Its contract version is
`TaptionFileSupportKitVersion.current`, independent of the app version.
The current additive source contract is `01.02.00`.

## Ownership

- `TaptionFileChangeStamp` reads fresh regular-file device/inode, size and
  nanosecond modification/change times. It is a cache invalidation token, not
  a content hash, bookmark, authorization or external-provider guarantee.
- `TaptionFileIntegrity` hashes bounded chunks and checks cancellation between
  reads. It compares the opened descriptor and current path before/after the
  read; a detected replacement or mutation throws `sourceChanged` instead of
  publishing a mixed-generation proof. This does not freeze a file after return.
- `TaptionFileProof` retains the existing Codable `byteCount` and `sha256` keys.
  `TaptionFileProofMemo` is caller-scoped and checks a fresh stamp on each lookup.
  An unchanged stamp permits reuse; provider metadata limitations still apply.
- `TaptionContainedPath` rejects empty, absolute, dot, parent and NUL components
  and resolves every prefix to reject escaping symlink ancestors, including
  when the leaf does not exist. Portable syntax additionally rejects backslash,
  colon and percent. Filesystem syntax preserves those literal asset-name
  characters without decoding them. This is validation, not race-free access;
  coordinated I/O and permission lifetimes stay with the caller.
- `TaptionBoundedFileReader` enforces the limit against bytes actually read,
  reading at most one byte beyond it to detect excess. The bounded
  `TaptionJSONFileStore.read` overload inherits that limit. Existing unbounded
  JSON calls, formatting and atomic write behavior remain compatible.
- `TaptionCheckpointDigest.collection` preserves the v2 NUL-separated digest
  stream, sorted project paths, subtitle/movie order and empty `pending` value.
  Publication, checkpoint generation and schema ownership remain in the app.

Existing filesystem root location, JSON formatting and paired-output-name
planning APIs retain their behavior. The library does not import an app or UI
target, own a global cache, resolve security-scoped bookmarks, acquire provider
permissions, coordinate delivery, decide retry policy or mutate project schemas.

## Verification

Public-client tests import the module without `@testable`. Required regression
cases include unchanged-file reuse, same-size/restored-mtime rewrites, mutation
during hashing, cancellation, exact proof keys, literal legacy filenames,
symlink ancestors, limit/limit+1 reads and an independently calculated legacy
checkpoint digest. App adapter tests must also exercise actual checkpoint,
recovery and export paths. Package tests do not prove external Files/iCloud
providers, physical-device interaction or performance.
