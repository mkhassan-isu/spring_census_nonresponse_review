library(shiny)
library(bslib)
library(DT)
library(magrittr)

here::i_am("app.R")
source(file.path("R", "data.R"), local = TRUE)

flag_choices <- c("All" = "all", "TRUE" = "true", "FALSE" = "false", "Unknown" = "unknown")

flag_input <- function(id, label) {
  selectInput(id, label, choices = flag_choices, selected = "all", width = "100%")
}

metric <- function(label, value, detail) {
  div(
    class = "metric",
    div(class = "metric-label", label),
    div(class = "metric-value", format(value, big.mark = ",", scientific = FALSE, trim = TRUE)),
    div(class = "metric-detail", detail)
  )
}

review_table <- function(data, flags, labels) {
  data <- display_flags(data, flags)
  DT::datatable(
    data, rownames = FALSE, colnames = labels, escape = TRUE,
    selection = "none", class = "compact stripe hover",
    options = list(
      dom = "tip", pageLength = 25, scrollX = TRUE,
      order = list(list(0, "asc")),
      language = list(
        emptyTable = "No records match these filters.",
        info = "Showing _START_–_END_ of _TOTAL_ records",
        infoEmpty = "0 records"
      ),
      columnDefs = list(
        list(targets = 0, className = "student-id"),
        list(
          targets = match(flags, names(data)) - 1L,
          className = "flag-cell",
          render = DT::JS("function(data, type) {
            if (type !== 'display') return data;
            if (data === 'TRUE') return '<span class=\"flag flag-true\">TRUE</span>';
            if (data === 'FALSE') return '<span class=\"flag flag-false\">FALSE</span>';
            return '<span class=\"flag flag-unknown\">Unknown</span>';
          }")
        )
      )
    )
  )
}

ui <- page_sidebar(
  title = div(
    class = "brand",
    span(class = "brand-name", "UTAH TECH"),
    span(class = "brand-divider"),
    span(class = "brand-office", "Institutional Effectiveness")
  ),
  window_title = "Spring 2027 Census Clean-Up",
  theme = bs_theme(
    version = 5, bg = "#f5f6f8", fg = "#192b3c", primary = "#a52135",
    base_font = c("Source Sans 3", "Arial", "sans-serif"),
    border_radius = "0.5rem"
  ),
  fillable = FALSE,
  sidebar = sidebar(
    width = 290, title = "Review settings", open = "desktop",
    div(
      class = "sidebar-section",
      tags$h3("Student list"),
      textAreaInput(
        "student_ids", "Limit both tabs to these student IDs",
        placeholder = "Paste IDs, one per line or separated by commas", rows = 5
      ),
      tags$p(class = "help-copy", "Leave blank to show all returned students."),
      uiOutput("population_status"),
      actionButton("clear_population", "Clear list", class = "btn-sm btn-outline-secondary")
    ),
    div(
      class = "sidebar-section",
      tags$h3("Data refresh"),
      tags$p(
        class = "help-copy",
        "Current-term records load from Edify when you open the app. Refresh to retrieve the latest results."
      ),
      actionButton("refresh_data", "Refresh data", icon = icon("rotate"), class = "btn-primary w-100"),
      uiOutput("load_status"),
      uiOutput("load_error")
    )
  ),
  tags$head(tags$link(rel = "stylesheet", type = "text/css", href = "styles.css")),
  div(
    class = "page-heading",
    tags$h1("Spring 2027 Census Clean-Up"),
    tags$p("Review course activity, student accounts, and housing for census follow-up.")
  ),
  uiOutput("source_notice"),
  navset_tab(
    id = "review_tab",
    nav_panel(
      "Canvas activity", value = "canvas",
      div(
        class = "tab-intro",
        tags$p("One record per student and Canvas course, using the supplied query."),
        tags$p(
          class = "help-copy",
          "Course activity means at least one student has recorded work. ",
          "Student work includes qualifying submissions and ungraded discussion posts."
        )
      ),
      card(
        class = "filter-card",
        div(
          class = "filter-grid canvas-filters",
          textInput("canvas_search", "Student ID or section", placeholder = "Search records"),
          selectInput("canvas_term", "Term", choices = c("All returned terms" = "all")),
          flag_input("course_activity", "Course has recorded activity"),
          flag_input("student_work", "Student has submitted work")
        ),
        div(class = "filter-footer", actionButton("reset_canvas", "Reset tab filters", class = "btn-sm btn-link"))
      ),
      uiOutput("canvas_metrics"),
      card(
        class = "table-card",
        card_header(
          div(
            class = "table-heading",
            tags$h2("Course engagement"),
            downloadButton("download_canvas", "Download filtered CSV", class = "btn-sm btn-outline-primary")
          )
        ),
        DTOutput("canvas_table")
      ),
      tags$details(
        class = "definitions",
        tags$summary("How to interpret Canvas activity"),
        tags$ul(
          tags$li("Course has recorded activity is the query's course_uses_canvas flag. TRUE means at least one enrolled student has qualifying work in that course."),
          tags$li("Student has submitted work is the has_submitted_work flag. The query checks published assignments with a submission timestamp and a submitted, pending_review, or graded state, plus nondeleted ungraded discussion entries with a creation timestamp."),
          tags$li("Quizzes and graded discussions are represented through qualifying submission records. Login dates, module views, and quiz attempts without a qualifying submission are outside this query's output."),
          tags$li("FALSE means no qualifying work was found by this query. Course delivery and instructor use of Canvas should inform the review."),
          tags$li("The activity query includes active and completed student enrollments and does not restrict activity timestamps to a census window. Section IDs are extracted from course names.")
        )
      )
    ),
    nav_panel(
      "Student accounts & housing", value = "accounts",
      div(
        class = "tab-intro",
        tags$p("Account indicators and the housing status returned by the supplied query."),
        tags$p(
          class = "help-copy",
          "Housing record means a housing status was found. Read the status to assess check-in. ",
          "Account indicators represent positive net amounts within the query's selected categories."
        )
      ),
      card(
        class = "filter-card",
        div(
          class = "filter-grid account-filters",
          textInput("account_search", "Student ID", placeholder = "Search student ID"),
          flag_input("account_has_charges", "Has charges"),
          flag_input("account_student_payment", "Student payment"),
          flag_input("account_has_fin_aid", "Aid / exemption / contract"),
          flag_input("account_has_balance", "Positive balance"),
          flag_input("account_housing_charges", "Housing charges"),
          flag_input("account_in_housing", "Housing record"),
          selectInput("housing_status", "Housing status", choices = c("All statuses" = "all"))
        ),
        div(class = "filter-footer", actionButton("reset_accounts", "Reset tab filters", class = "btn-sm btn-link"))
      ),
      uiOutput("account_metrics"),
      card(
        class = "table-card",
        card_header(
          div(
            class = "table-heading",
            tags$h2("Student accounts & housing"),
            downloadButton("download_accounts", "Download filtered CSV", class = "btn-sm btn-outline-primary")
          )
        ),
        DTOutput("account_table")
      ),
      tags$details(
        class = "definitions",
        tags$summary("How to interpret account and housing indicators"),
        tags$ul(
          tags$li("Has charges excludes HOU and RFD charge categories. Housing charges uses the HOU charge category. Both flags require a positive net amount."),
          tags$li("Student payment requires the supplied ACH/CSH categories and detail-code list to have a positive net amount. Reversals can change this flag."),
          tags$li("Aid / exemption / contract is the has_fin_aid field. It includes payment entries with F-prefixed, EXM, or CNT categories. Scholarships are grouped into this flag according to the supplied coding."),
          tags$li("Positive balance indicates a summed current-term balance greater than zero. The query returns a flag rather than the balance amount."),
          tags$li("Housing record is the in_housing field. TRUE means a nonmissing housing status was joined. The source value 'false' is displayed as 'No housing record' in the status column."),
          tags$li("The query starts from student account transactions. Students without matching current-term transactions may be absent. A missing record requires follow-up."),
          tags$li("The latest housing row is ranked per student across current terms. Confirm the current-term setup when reviewing multiple terms. All source rows are retained, including multiple housing-status rows for a student.")
        )
      )
    )
  )
)

server <- function(input, output, session) {
  snapshot <- reactiveVal(NULL)
  error_message <- reactiveVal(NULL)
  ids <- reactive(parse_student_ids(input$student_ids))

  # An action button starts at zero. ignoreNULL = FALSE loads on startup too.
  observeEvent(input$refresh_data, {
    error_message(NULL)
    withProgress(message = "Loading census review data", value = 0.2, {
      result <- tryCatch(load_database(), error = function(error) {
        message("Census Clean-Up could not load Edify data: ", conditionMessage(error))
        error_message("Could not load data from Edify. Click Refresh data to retry.")
        NULL
      })
      if (!is.null(result)) snapshot(result)
    })
  }, ignoreNULL = FALSE)

  observeEvent(snapshot(), {
    data <- snapshot()
    terms <- sort(unique(stats::na.omit(data$canvas$term_desc)))
    statuses <- sort(unique(stats::na.omit(data$accounts$housing_status)))
    status_labels <- statuses
    status_labels[tolower(status_labels) == "false"] <- "No housing record"
    selected_term <- input$canvas_term
    if (is.null(selected_term) || !selected_term %in% terms) selected_term <- "all"
    selected_status <- input$housing_status
    if (is.null(selected_status) || !selected_status %in% statuses) selected_status <- "all"
    updateSelectInput(
      session, "canvas_term", choices = c("All returned terms" = "all", setNames(terms, terms)),
      selected = selected_term
    )
    updateSelectInput(
      session, "housing_status", choices = c("All statuses" = "all", setNames(statuses, status_labels)),
      selected = selected_status
    )
  })

  observeEvent(input$clear_population, updateTextAreaInput(session, "student_ids", value = ""))

  observeEvent(input$reset_canvas, {
    updateTextInput(session, "canvas_search", value = "")
    updateSelectInput(session, "canvas_term", selected = "all")
    updateSelectInput(session, "course_activity", selected = "all")
    updateSelectInput(session, "student_work", selected = "all")
  })

  observeEvent(input$reset_accounts, {
    updateTextInput(session, "account_search", value = "")
    updateSelectInput(session, "housing_status", selected = "all")
    for (field in account_flags) {
      updateSelectInput(session, paste0("account_", field), selected = "all")
    }
  })

  canvas_data <- reactive({
    req(snapshot())
    snapshot()$canvas %>%
      scope_students(ids()) %>%
      filter_canvas(input$canvas_term, input$course_activity, input$student_work, input$canvas_search)
  })

  account_data <- reactive({
    req(snapshot())
    values <- setNames(lapply(account_flags, function(field) input[[paste0("account_", field)]]), account_flags)
    snapshot()$accounts %>%
      scope_students(ids()) %>%
      filter_accounts(values, input$housing_status, input$account_search)
  })

  output$load_status <- renderUI({
    data <- snapshot()
    if (is.null(data)) return(div(class = "load-status", "No data loaded"))
    div(
      class = "load-status", tags$strong("Edify"), tags$br(),
      "Loaded ", format(data$loaded_at, "%b %d, %Y · %I:%M %p %Z", tz = "America/Denver"),
      tags$br(), tags$small("Load time reflects this app's snapshot.")
    )
  })

  output$load_error <- renderUI({
    req(error_message())
    div(
      class = "load-error", role = "alert", error_message(),
      if (!is.null(snapshot())) tags$p("The previously loaded snapshot is still displayed.")
    )
  })

  output$source_notice <- renderUI({
    data <- snapshot()
    if (is.null(data)) {
      if (!is.null(error_message())) return(NULL)
      return(div(
        class = "source-notice", role = "status",
        "Loading current-term records from Edify…"
      ))
    }
    notes <- tagList()
    missing_ids <- sum(is.na(data$canvas$student_id)) + sum(is.na(data$accounts$student_id))
    missing_sections <- sum(is.na(data$canvas$section_id))
    if (missing_ids > 0 || missing_sections > 0) {
      notes <- tagAppendChildren(notes, div(
        class = "source-notice", role = "status",
        paste(missing_ids, "source rows have no student ID and", missing_sections,
              "Canvas rows have no section ID. Review the source mappings.")
      ))
    }
    notes
  })

  output$population_status <- renderUI({
    review_ids <- ids()
    if (!length(review_ids)) return(div(class = "scope-status", "All returned students"))
    data <- snapshot()
    if (is.null(data)) return(div(class = "scope-status", length(review_ids), " IDs in review list"))
    div(
      class = "scope-status",
      tags$strong(paste(length(review_ids), "IDs in review list")), tags$br(),
      paste(sum(!review_ids %in% data$canvas$student_id), "absent from Canvas results"), tags$br(),
      paste(sum(!review_ids %in% data$accounts$student_id), "absent from account results")
    )
  })

  output$canvas_metrics <- renderUI({
    data <- canvas_data()
    div(
      class = "metrics",
      metric("Students shown", student_count(data), "Distinct student IDs in filtered results"),
      metric("Course records", nrow(data), "Student and course combinations"),
      metric("No recorded work", sum(data$has_submitted_work %in% FALSE), "Course records with student work = FALSE")
    )
  })

  output$account_metrics <- renderUI({
    data <- account_data()
    div(
      class = "metrics",
      metric("Students shown", student_count(data), "Distinct student IDs in filtered results"),
      metric("No student payment", sum(data$student_payment %in% FALSE), "Account records with student payment = FALSE"),
      metric("Positive balance", sum(data$has_balance %in% TRUE), "Account records with balance = TRUE")
    )
  })

  output$canvas_table <- renderDT({
    validate(need(!is.null(snapshot()), "Waiting for Canvas query results from Edify."))
    review_table(
      canvas_data(), canvas_flags,
      c("Student ID", "Section", "Term", "Course has activity", "Student has submitted work")
    )
  }, server = TRUE)

  output$account_table <- renderDT({
    validate(need(!is.null(snapshot()), "Waiting for student account query results from Edify."))
    data <- account_data()
    data$housing_status[tolower(data$housing_status) %in% "false"] <- "No housing record"
    review_table(
      data, account_flags,
      c("Student ID", "Has charges", "Housing charges", "Student payment",
        "Aid / exemption / contract", "Positive balance", "Housing record", "Housing status")
    )
  }, server = TRUE)

  output$download_canvas <- downloadHandler(
    filename = function() {
      paste0("census_canvas_", format(Sys.Date(), "%Y%m%d"), ".csv")
    },
    content = function(file) {
      write.csv(canvas_data(), file, row.names = FALSE, na = "", fileEncoding = "UTF-8")
    }
  )

  output$download_accounts <- downloadHandler(
    filename = function() {
      paste0("census_accounts_", format(Sys.Date(), "%Y%m%d"), ".csv")
    },
    content = function(file) {
      write.csv(account_data(), file, row.names = FALSE, na = "", fileEncoding = "UTF-8")
    }
  )
}

shinyApp(ui, server)
