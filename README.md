# Spring 2027 Census Clean-Up

A Shiny application that runs the two supplied SQL queries directly against Edify and displays their results in two review tabs. Both queries run automatically when a session opens and again when the reviewer clicks **Refresh data**.

## Run the app

Extract the ZIP, open R or RStudio, and set the working directory to `spring_census_app`. Install the packages once.

```r
install.packages(c("shiny", "bslib", "DT", "magrittr", "dplyr", "DBI", "RPostgres"))
```

Configure the Edify connection using the institution's PostgreSQL environment settings. A local configuration template is provided.

```r
file.copy(".Renviron.example", ".Renviron")
file.edit(".Renviron")
```

Enter the actual host, port, database, username, and password. Configure the SSL mode according to your institution's requirements. The app also accepts PostgreSQL settings already present in the hosting environment.

Restart R and launch the application.

```r
shiny::runApp(".")
```

Use a recent R release and bslib 0.7.0 or newer. If your existing projects provide an Edify connection helper, use that helper in `connect_edify()` in `R/data.R` to return an open DBI PostgreSQL connection.

## Query execution

`load_database()` executes `sql/canvas_courses.sql` and `sql/student_accounts.sql` within one read-only, repeatable-read transaction. Both results must load and validate before the app updates its displayed data. Each query has a three-minute statement timeout, adjustable in `R/data.R`.

The SQL uses `export.term.is_current_term = TRUE`. The Spring 2027 title does not set the query's term. Confirm the term designation before the Spring review. The Canvas tab shows the returned term names. The account query does not return a term column.

## Review workflow

1. Open the app to retrieve both query results automatically. Click **Refresh data** to run both queries again during the daily review. The load timestamp uses Mountain Time. Source-system refresh times are not supplied by these queries.
2. Paste the nonrespondents' student IDs into **Student list** to apply the same review population to both tabs. Separate IDs with newlines, spaces, commas, or semicolons. Leave the list blank to review all returned students. Counts show IDs absent from each source before tab filters.
3. On **Canvas activity**, filter by student or section, term, course activity, and student work. Each row represents a student and Canvas course. FALSE for a course row can coexist with TRUE in another course for the same student.
4. On **Student accounts & housing**, filter by account flags and housing status. **Has charges** defaults to **All**. Select **TRUE** when that restriction is appropriate.
5. Use **Download filtered CSV** to export all records matching the student list and tab filters, across every table page. Exports retain the SQL column names, logical TRUE/FALSE values, and original housing-status values. Blank boolean values display as **Unknown** and export as blank.

Each session has its own data snapshot and filters. Both new datasets must load and validate before replacing the prior snapshot. An unsuccessful refresh leaves the previous snapshot visible with its original timestamp and an error notice.

## Reading the supplied fields

| Source field | App label | Meaning in the supplied query |
| --- | --- | --- |
| `course_uses_canvas` | Course has activity | At least one included student has qualifying work in the Canvas course. |
| `has_submitted_work` | Student has submitted work | Qualifying submission records or nondeleted ungraded discussion entries with timestamps exist for that student and course. |
| `has_charges` | Has charges | Net charges excluding HOU and RFD are positive. |
| `housing_charges` | Housing charges | Net HOU charges are positive. |
| `student_payment` | Student payment | Net payments meeting both the supplied ACH/CSH category condition and detail-code list are positive. |
| `has_fin_aid` | Aid / exemption / contract | Net P-type entries in F-prefixed, EXM, or CNT categories are positive. |
| `has_balance` | Positive balance | The sum of current-term transaction balances is positive. |
| `in_housing` | Housing record | A nonmissing housing-status description was joined. |
| `housing_status` | Housing status | The returned status text. The literal `false` displays as **No housing record**. |

## Scope and source checks

Canvas login dates, module activity, separate quiz-attempt counts, separate scholarship flags, and dollar balances are outside the supplied query outputs. Quiz and graded-discussion activity is represented through qualifying assignment submission records. A FALSE work flag means the query found no qualifying records. Review the course context when interpreting it.

Housing check-in requires interpreting the institution's actual housing-status values. The app presents those values without assigning a check-in classification. A housing record alone does not establish check-in.

The account query starts from `banner.tbraccd`, so a student with no current-term account transactions can be absent. Missing students are reported against a pasted review list and are not assigned FALSE flags.

The housing query ranks the latest record per student across current terms, then joins by term and groups by housing status. Multiple current terms can produce multiple rows for a student. Tied housing-status dates have no additional tie-breaker in the supplied SQL. Records are displayed as returned. Student counts use distinct, nonmissing IDs, while account indicators count rows.

Canvas identity matching selects the first eligible pseudonym by ID. Section IDs are parsed from course names. Source rows with missing student IDs or section IDs trigger a visible notice. The activity logic has no census-date cutoff and includes active and completed Canvas enrollments.

## Deployment

Deploy the app directory and configure the connection in your institution's Shiny hosting environment. Keep `.Renviron` local and use server-side environment variables for deployment credentials. Student-data access should use the host's institutional sign-in and access settings.

The app requires network access to Edify. UI assets are served by the R packages and `www/`.

## Validation

Validated with R 4.5.3, Shiny 1.14.0, bslib 0.12.0, DT 0.34.0, and a local PostgreSQL 18.7 database. Checks cover automatic query loading, refresh, filters, downloads, and failure recovery. Test fixtures are kept outside the application package.

The institution's live Edify connection, source schema, and production data have not been verified in this environment. The bundled Source Sans 3 font is distributed with its license in `www/fonts/OFL.txt`.

## Files

- `app.R` — two-tab interface and session behavior.
- `R/data.R` — query result validation, connection, and filters.
- `sql/` — the supplied Canvas and student account queries.
- `www/styles.css` — application styling.
- `.Renviron.example` — database configuration template.
