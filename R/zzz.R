# Internal package environment holding lazily-imported Python module handles.
.doclingr <- new.env(parent = emptyenv())

.onLoad <- function(libname, pkgname) {
  # Configure the active Python environment for this package (no-op if none).
  reticulate::configure_environment(pkgname)
}

#' Import (and cache) a Python module, asserting the Docling backend exists
#'
#' All Python access in the package flows through this helper so that a missing
#' backend surfaces a single actionable error pointing at [install_docling()].
#'
#' @param full Fully-qualified module name, e.g. `"docling.document_converter"`
#'   or `"docling_core.transforms.chunker.tokenizer.huggingface"`.
#' @return The imported Python module (cached after first import).
#' @noRd
py_import <- function(full) {
  cached <- .doclingr[[full]]
  if (!is.null(cached)) {
    return(cached)
  }

  if (!reticulate::py_module_available("docling")) {
    cli::cli_abort(
      c(
        "The {.pkg docling} Python package is not available.",
        "i" = "Install it once with {.run doclingr::install_docling()}.",
        "i" = "Then restart your R session."
      ),
      class = "doclingr_no_docling"
    )
  }

  mod <- reticulate::import(full, delay_load = FALSE)
  assign(full, mod, envir = .doclingr)
  mod
}

#' Access a Docling Python submodule
#'
#' Thin wrapper over `py_import()` for the `docling.*` namespace.
#'
#' @param module Name of the submodule, e.g. `"document_converter"`, or `NULL`
#'   for the top-level `docling` package.
#' @return The imported Python module.
#' @noRd
py_docling <- function(module = NULL) {
  full <- if (is.null(module)) "docling" else paste0("docling.", module)
  py_import(full)
}

# Python-side helpers, defined once per session in a private namespace.
#
# * `call_method` invokes `obj.method(...)` entirely in Python.
# * `r_safe` replaces integers outside the 32-bit range with floats, recursing
#   through dicts, lists and tuples. 'reticulate' maps Python `int` to R
#   integer: larger values (e.g. the unsigned 64-bit `origin.binary_hash` of a
#   `DoclingDocument`) are silently truncated and, on Windows, leave a pending
#   `OverflowError` that makes the *next* Python call fail.
py_helpers <- function() {
  helpers <- .doclingr[[".helpers"]]
  if (is.null(helpers)) {
    made <- reticulate::py_run_string(paste(
      "def _doclingr_make_helpers():",
      "    def call_method(_obj, _method, *args, **kwargs):",
      "        return getattr(_obj, _method)(*args, **kwargs)",
      "",
      "    def r_safe(x):",
      "        if isinstance(x, bool):",
      "            return x",
      "        if isinstance(x, int):",
      "            return x if -2147483647 <= x <= 2147483647 else float(x)",
      "        if isinstance(x, dict):",
      "            return {k: r_safe(v) for k, v in x.items()}",
      "        if isinstance(x, (list, tuple)):",
      "            return type(x)(r_safe(v) for v in x)",
      "        return x",
      "",
      "    def call_method_safe(_obj, _method, *args, **kwargs):",
      "        return r_safe(getattr(_obj, _method)(*args, **kwargs))",
      "",
      "    return call_method, call_method_safe",
      "",
      "_doclingr_helpers = _doclingr_make_helpers()",
      sep = "\n"
    ), local = TRUE, convert = FALSE)
    fns <- made[["_doclingr_helpers"]]
    helpers <- list(
      call_method = reticulate::py_to_r(fns[[0L]]),
      call_method_safe = reticulate::py_to_r(fns[[1L]])
    )
    assign(".helpers", helpers, envir = .doclingr)
  }
  helpers
}

#' Call a method on a Python object without materialising it in R
#'
#' `obj$method(...)` makes 'reticulate' wrap the bound method as an R function,
#' which inspects its Python signature. On Windows that inspection overflows
#' for methods whose defaults are `sys.maxsize` (C `long` is 32-bit there), as
#' in `DocumentConverter.convert()` and `DoclingDocument.export_to_markdown()`.
#' Dispatching through a small Python-side helper keeps the method in Python.
#'
#' @param obj A Python object.
#' @param method Name of the method to call.
#' @param ... Arguments passed on to the method.
#' @param .safe_ints If `TRUE`, integers outside the 32-bit range in the result
#'   are converted to floats before the result crosses into R.
#' @return The method's result, converted to R when possible.
#' @noRd
py_call_method <- function(obj, method, ..., .safe_ints = FALSE) {
  helpers <- py_helpers()
  caller <- if (.safe_ints) helpers$call_method_safe else helpers$call_method
  caller(obj, method, ...)
}
