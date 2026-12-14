# doclingr 0.1.2

Bug-fix update (0.1.1 was accepted 2026-10-28).

Fixes a Windows-only failure of `docling_convert()` and the text exporters
(user report, GitHub issue #4): 'reticulate' overflowed while inspecting
Python method signatures whose defaults are `sys.maxsize`. The affected
methods are now called through a small Python-side helper. Also confirms
compatibility with Docling 2.159.0. No API changes.

## R CMD check results

0 errors | 0 warnings | 0 notes

## Test environments

* local macOS, R 4.6.0 (R CMD check --as-cran)
* GitHub Actions: ubuntu-latest (release, devel, oldrel-1), macOS-latest,
  windows-latest
* GitHub Actions: windows-latest with the Python backend installed (full
  test suite, no skips)

## Notes for CRAN

* This package is an interface to the Docling Python library via 'reticulate'.
  The Python backend is an optional system requirement; it is not needed to
  install or check the package.
* All examples that require the Python backend are wrapped in `\dontrun{}`,
  vignettes are not evaluated, and tests self-skip when the backend is
  unavailable, so the package checks cleanly without Python or any model
  downloads. The arrow-dependent tests skip when arrow is not installed.
* The test runner caps threading environment variables (OMP_NUM_THREADS,
  OPENBLAS_NUM_THREADS, etc.) before Python initialises, keeping the tests
  within CRAN's 2-core limit (fix retained from the 0.1.0 submission).
