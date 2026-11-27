# Data loading and filtering shared by the two review tabs.
canvas_columns <- c(
  "student_id", "section_id", "term_desc", "course_uses_canvas", "has_submitted_work"
)
account_columns <- c(
  "student_id", "has_charges", "housing_charges", "student_payment",
  "has_fin_aid", "has_balance", "in_housing", "housing_status"
)
canvas_flags <- c("course_uses_canvas", "has_submitted_work")
account_flags <- c(
  "has_charges", "housing_charges", "student_payment",
  "has_fin_aid", "has_balance", "in_housing"
)

as_flag <- function(value, field) {
  text <- tolower(trimws(as.character(value)))
  unknown <- is.na(text) | text %in% c("", "na", "null", "unknown")
  valid <- text %in% c("true", "false", "t", "f", "1", "0", "yes", "no")
  if (any(!unknown & !valid)) {
    stop(paste("Invalid TRUE/FALSE value in", field), call. = FALSE)
  }
  result <- text %in% c("true", "t", "1", "yes")
  result[unknown] <- NA
  result
}

normalize_data <- function(data, columns, flags, source_name) {
  if (anyDuplicated(names(data))) {
    stop(paste(source_name, "contains duplicate column names."), call. = FALSE)
  }
  missing <- setdiff(columns, names(data))
  if (length(missing)) {
    stop(
      paste(source_name, "is missing required columns", paste(missing, collapse = ", ")),
      call. = FALSE
    )
  }
  data <- data[, columns, drop = FALSE]
  for (field in setdiff(columns, flags)) {
    data[[field]] <- trimws(as.character(data[[field]]))
    data[[field]][data[[field]] == ""] <- NA_character_
  }
  for (field in flags) {
    data[[field]] <- as_flag(data[[field]], paste(source_name, field))
  }
  data
}

prepare_snapshot <- function(canvas, accounts) {
  # Validate both tables before replacing the session's previous snapshot.
  list(
    canvas = normalize_data(canvas, canvas_columns, canvas_flags, "canvas_courses.sql"),
    accounts = normalize_data(accounts, account_columns, account_flags, "student_accounts.sql"),
    loaded_at = Sys.time()
  )
}

read_edify_query <- function(file_name) {
  tryCatch(
    # "project" resolves files in sql/ beside app.R.
    utHelpR::get_data_from_sql_file(
      file_name = file_name, dsn = "edify", context = "project"
    ),
    error = function(e) stop(file_name, ": ", conditionMessage(e), call. = FALSE)
  )
}

load_database <- function() {
  canvas <- read_edify_query("canvas_courses.sql")
  accounts <- read_edify_query("student_accounts.sql")
  prepare_snapshot(canvas, accounts)
}

parse_student_ids <- function(text) {
  if (is.null(text) || !nzchar(trimws(text))) return(character())
  ids <- unlist(strsplit(text, "[[:space:],;]+"), use.names = FALSE)
  ids <- gsub("^[\"']+|[\"']+$", "", ids)
  unique(ids[nzchar(ids)])
}

scope_students <- function(data, ids) {
  if (!length(ids)) return(data)
  data[data$student_id %in% ids, , drop = FALSE]
}

filter_flag <- function(data, field, value) {
  if (is.null(value) || identical(value, "all")) return(data)
  if (identical(value, "unknown")) {
    return(data[is.na(data[[field]]), , drop = FALSE])
  }
  expected <- identical(value, "true")
  data[!is.na(data[[field]]) & data[[field]] == expected, , drop = FALSE]
}

filter_text <- function(data, fields, text) {
  if (is.null(text) || !nzchar(trimws(text))) return(data)
  text <- tolower(trimws(text))
  matches <- lapply(fields, function(field) {
    !is.na(data[[field]]) & grepl(text, tolower(data[[field]]), fixed = TRUE)
  })
  data[Reduce(`|`, matches), , drop = FALSE]
}

filter_canvas <- function(data, term, course_activity, student_work, search) {
  if (!is.null(term) && !identical(term, "all")) {
    data <- data[!is.na(data$term_desc) & data$term_desc == term, , drop = FALSE]
  }
  data %>%
    filter_flag("course_uses_canvas", course_activity) %>%
    filter_flag("has_submitted_work", student_work) %>%
    filter_text(c("student_id", "section_id"), search)
}

filter_accounts <- function(data, flag_values, housing_status, search) {
  for (field in names(flag_values)) {
    data <- filter_flag(data, field, flag_values[[field]])
  }
  if (!is.null(housing_status) && !identical(housing_status, "all")) {
    data <- data[
      !is.na(data$housing_status) & data$housing_status == housing_status,
      , drop = FALSE
    ]
  }
  filter_text(data, "student_id", search)
}

display_flags <- function(data, fields) {
  data %>% dplyr::mutate(dplyr::across(dplyr::all_of(fields), function(value) {
    result <- as.character(value)
    result[is.na(value)] <- "Unknown"
    result
  }))
}

student_count <- function(data) {
  dplyr::n_distinct(data$student_id, na.rm = TRUE)
}
