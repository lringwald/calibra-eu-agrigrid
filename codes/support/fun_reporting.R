##### SUPPORT: Shared reporting, results registry, suite verification, and plotting house style
##### Implements reporting-publication.md Principles 1-3 (Document Tiers, Results Registry,
##### prose assertions, post-prune Parquet suite checks, and unified figure themes/palettes).

#' Format numeric values consistently for display only (never before derived math)
fmt_num <- function(x, d = 0L) {
  formatC(x, format = "f", digits = as.integer(d), big.mark = ",")
}

#' Format percentage ratio 100 * a / b
fmt_pct <- function(a, b) {
  ifelse(b > 0, 100 * a / b, NA_real_)
}

#' Format scientific notation consistently
fmt_sci <- function(x, d = 2L) {
  formatC(x, format = "e", digits = as.integer(d))
}

#' Format Document Tier banner (reporting-publication.md Document Tiers)
format_tier_banner <- function(
    tier = Sys.getenv("REPORT_TIER", "working_draft"),
    suite_id = "",
    bundle_name = "",
    git_commit = NA_character_,
    unchecked_sections = NULL
) {
  tier_norm <- tolower(trimws(as.character(tier)[1L]))
  if (!nzchar(tier_norm)) tier_norm <- "working_draft"
  allowed <- c(
    exploratory     = "Exploratory",
    working_draft   = "Working Draft",
    leaves_the_team = "Leaves the Team"
  )
  if (!tier_norm %in% names(allowed)) {
    stop(sprintf("[ReportTier] Unknown tier '%s'; allowed: %s.",
                 tier_norm, paste(names(allowed), collapse = ", ")), call. = FALSE)
  }
  c_str <- if (!is.null(git_commit) && !is.na(git_commit) && nzchar(as.character(git_commit)[1L])) {
    substr(as.character(git_commit)[1L], 1L, 7L)
  } else {
    "unknown"
  }
  un_str <- if (!is.null(unchecked_sections) && length(unchecked_sections) > 0L) {
    sprintf(" | Unchecked: %s", paste(unchecked_sections, collapse = ", "))
  } else {
    ""
  }
  sprintf(
    "> **Document Tier: %s** — Suite `%s` | Commit `%s` | Built `%s` | Bundle `%s`%s.",
    allowed[[tier_norm]], as.character(suite_id)[1L], c_str,
    format(Sys.Date()), as.character(bundle_name)[1L], un_str
  )
}

#' Initialize an empty Results Registry (reporting-publication.md Principle 1 item 2)
new_results_registry <- function() {
  data.table::as.data.table(list(
    key           = character(),
    value         = numeric(),
    value_chr     = character(),
    formatted     = character(),
    unit          = character(),
    digits        = integer(),
    source_object = character(),
    suite_id      = character(),
    variant_id    = character(),
    note          = character()
  ))
}

#' Append a single named entry to a Results Registry, enforcing unique (key, variant_id)
reg_add <- function(
    reg,
    key,
    value,
    unit = "",
    digits = 2L,
    source_object = "",
    suite_id = "",
    variant_id = "main",
    note = ""
) {
  if (!data.table::is.data.table(reg)) reg <- data.table::as.data.table(reg)
  key_s <- as.character(key)[1L]
  var_s <- as.character(variant_id)[1L]
  if (nrow(reg) > 0L && any(reg$key == key_s & reg$variant_id == var_s)) {
    stop(sprintf("[ResultsRegistry] Duplicate registry key '%s' for variant '%s'.", key_s, var_s), call. = FALSE)
  }
  is_num <- is.numeric(value) || is.integer(value)
  val_num <- if (is_num) as.numeric(value)[1L] else NA_real_
  val_chr <- as.character(value)[1L]
  d_int <- as.integer(digits)[1L]
  fmt_val <- if (is_num && is.finite(val_num)) fmt_num(val_num, d_int) else if (is.na(val_chr)) "NA" else val_chr
  row_dt <- data.table::as.data.table(list(
    key           = key_s,
    value         = val_num,
    value_chr     = val_chr,
    formatted     = fmt_val,
    unit          = as.character(unit)[1L],
    digits        = d_int,
    source_object = as.character(source_object)[1L],
    suite_id      = as.character(suite_id)[1L],
    variant_id    = var_s,
    note          = as.character(note)[1L]
  ))
  data.table::rbindlist(list(reg, row_dt), use.names = TRUE)
}

#' Persist Results Registry atomically to CSV
write_results_registry <- function(reg, path) {
  write_csv_atomic(reg, path)
}

#' Assert a prose/result-dependent claim at report build time (Principle 1 item 3)
assert_prose <- function(cond, claim, suite_id = NA_character_) {
  if (!isTRUE(cond)) {
    stop(sprintf(
      "[ReportAssert] Prose claim failed%s: %s",
      if (!is.na(suite_id) && nzchar(suite_id)) sprintf(" (suite=%s)", suite_id) else "",
      as.character(claim)[1L]
    ), call. = FALSE)
  }
  invisible(TRUE)
}

#' Verify a Parquet artifact and its companion .json sidecar belong to the declared suite
verify_parquet_suite <- function(
    pq_path,
    expected_run_id,
    expected_domain = NULL,
    require_sidecar = FALSE
) {
  if (!file.exists(pq_path)) {
    stop(sprintf("[SuiteVerify] Missing Parquet artifact: %s", pq_path), call. = FALSE)
  }
  check_file_hydrated(pq_path, check_magic = TRUE)
  sc_path <- paste0(pq_path, ".json")
  if (!file.exists(sc_path)) {
    if (isTRUE(require_sidecar)) {
      stop(sprintf("[SuiteVerify] Missing required sidecar JSON for %s", pq_path), call. = FALSE)
    }
    return(invisible(pq_path))
  }
  if (!requireNamespace("jsonlite", quietly = TRUE)) {
    stop("[SuiteVerify] Package 'jsonlite' is required to verify Parquet sidecars.", call. = FALSE)
  }
  sc <- jsonlite::read_json(sc_path)
  sc_run <- if (!is.null(sc$lineage$run_id)) {
    as.character(sc$lineage$run_id)[1L]
  } else if (!is.null(sc$identity$run_id)) {
    as.character(sc$identity$run_id)[1L]
  } else if (!is.null(sc$identity$version)) {
    as.character(sc$identity$version)[1L]
  } else {
    NA_character_
  }
  if (!identical(sc_run, as.character(expected_run_id)[1L])) {
    stop(sprintf("[SuiteVerify] Suite mismatch in %s: expected run_id='%s', got '%s'.",
                 basename(pq_path), as.character(expected_run_id)[1L], sc_run), call. = FALSE)
  }
  if (!is.null(expected_domain) && !is.null(sc$identity$domain)) {
    sc_dom <- as.character(sc$identity$domain)[1L]
    if (!identical(sc_dom, as.character(expected_domain)[1L])) {
      stop(sprintf("[SuiteVerify] Domain mismatch in %s: expected '%s', got '%s'.",
                   basename(pq_path), as.character(expected_domain)[1L], sc_dom), call. = FALSE)
    }
  }
  invisible(pq_path)
}

#' Shared colour-blind-safe Okabe-Ito & diverging palettes (reporting-publication.md Principle 3)
IBIOM_PALETTE <- list(
  cat       = c("#0072B2", "#D55E00", "#009E73", "#E69F00", "#CC79A7", "#56B4E9", "#F0E442", "#333333"),
  primary   = "#0072B2",
  secondary = "#009E73",
  accent    = "#D55E00",
  div_low   = "#2166ac",
  div_mid   = "white",
  div_high  = "#b2182b",
  ocean     = "#dfe9f2",
  land_bg   = "grey93",
  border    = "grey45"
)

#' Shared statistical plot theme
theme_ibiom <- function(base_size = 10) {
  ggplot2::theme_bw(base_size = base_size) +
    ggplot2::theme(
      plot.title       = ggplot2::element_text(face = "bold"),
      strip.background = ggplot2::element_rect(fill = "#f0f3f7", colour = "grey70"),
      panel.grid.minor = ggplot2::element_blank(),
      legend.position  = "bottom"
    )
}

#' Shared spatial map theme
theme_ibiom_map <- function(base_size = 10) {
  ggplot2::theme_void(base_size = base_size) +
    ggplot2::theme(
      plot.title       = ggplot2::element_text(face = "bold", hjust = 0.02),
      legend.position  = "right",
      panel.background = ggplot2::element_rect(fill = IBIOM_PALETTE$ocean, colour = NA)
    )
}

#' Shared diverging fill scale
scale_fill_ibiom_div <- function(name = NULL, limits = NULL, midpoint = 0, ...) {
  ggplot2::scale_fill_gradient2(
    low      = IBIOM_PALETTE$div_low,
    mid      = IBIOM_PALETTE$div_mid,
    high     = IBIOM_PALETTE$div_high,
    midpoint = midpoint,
    limits   = limits,
    name     = name,
    ...
  )
}
