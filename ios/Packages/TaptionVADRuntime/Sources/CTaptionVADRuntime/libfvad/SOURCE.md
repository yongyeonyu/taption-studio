# libfvad source pin

- Upstream: `https://github.com/dpirch/libfvad.git`
- Commit: `532ab666c20d3cfda38bca63abbb0f152706c369`
- Upstream describe: `v1.0-14-g532ab66`
- Verified: `2026-08-10`
- License boundary: `LICENSE`, `PATENTS` and `AUTHORS` in this directory

The vendored runtime payload matches that upstream commit. Upstream-only build
files (`src/CMakeLists.txt` and `src/Makefile.am`) are intentionally omitted.
`src/signal_processing/resample_fractional.c` differs only by a final blank
line, with no token or behavior change.

The SHA-256 below covers the 24 vendored upstream payload files, excluding this
pin file. It hashes a sorted list of `file-sha256  relative-path` records so it
does not depend on the checkout's absolute path.

`00e01b74b025fbbd6f63023df415cae663d0f9f6fdf478e2954fd6c739dbcf24`

Reproduce from the repository root:

```sh
vendored=ios/Packages/TaptionVADRuntime/Sources/CTaptionVADRuntime/libfvad
find "$vendored" -type f ! -name SOURCE.md ! -name .DS_Store | LC_ALL=C sort |
while IFS= read -r file; do
  rel=${file#"$vendored"/}
  digest=$(shasum -a 256 "$file" | awk '{print $1}')
  printf '%s  %s\n' "$digest" "$rel"
done | shasum -a 256
```
