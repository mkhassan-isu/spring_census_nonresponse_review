WITH term_sql AS (
    SELECT term_id,
           term_start_date,
           term_end_date
    FROM export.term
    WHERE term_end_date::DATE >= CURRENT_DATE
      AND term_id <> '999999'
    ORDER BY term_end_date
    LIMIT 1
),

    current_terms AS (
    SELECT t.id   AS enrollment_term_id,
           t.name AS term_desc
    FROM canvas_data_2.enrollment_terms t
             JOIN export.term et ON et.term_desc = t.name
    WHERE et.term_id = (SELECT term_id FROM term_sql)
),

     current_courses AS MATERIALIZED (
         SELECT c.id             AS canvas_course_id,
                c.name           AS course_name,
                c.course_code,
                c.workflow_state AS course_state,
                ct.term_desc
         FROM canvas_data_2.courses c
                  JOIN current_terms ct ON ct.enrollment_term_id = c.enrollment_term_id
         WHERE c.workflow_state <> 'deleted'
     ),

     student_courses AS MATERIALIZED (
         -- One row per student per Canvas course
         SELECT DISTINCT
             e.user_id,
             cc.canvas_course_id,
             cc.course_name,
             cc.course_code,
             cc.course_state,
             cc.term_desc
         FROM canvas_data_2.enrollments e
                  JOIN current_courses cc ON cc.canvas_course_id = e.course_id
         WHERE e.type = 'StudentEnrollment'
           AND e.workflow_state IN ('active', 'completed')
     ),

     student_ids AS MATERIALIZED (
         SELECT DISTINCT ON (p.user_id)
             p.user_id     AS lms_canvas_id,
             p.sis_user_id,
             sp.spriden_id AS student_id
         FROM canvas_data_2.pseudonyms p
                  JOIN (SELECT DISTINCT user_id FROM student_courses) u
                       ON u.user_id = p.user_id
                  LEFT JOIN banner.gobsrid g
                            ON g.gobsrid_sourced_id = p.sis_user_id
                  LEFT JOIN banner.spriden sp
                            ON sp.spriden_pidm = g.gobsrid_pidm
                                AND NULLIF(sp.spriden_change_ind, '') IS NULL
         WHERE NULLIF(p.sis_user_id, '') IS NOT NULL
           AND p.workflow_state <> 'deleted'
         ORDER BY p.user_id, p.id
     ),

     submission_activity AS (
         -- Assignments, quizzes, graded discussions
         SELECT s.user_id,
                a.context_id        AS canvas_course_id,
                COUNT(*)            AS activity_count,
                MIN(s.submitted_at) AS first_activity_at,
                MAX(s.submitted_at) AS last_activity_at
         FROM canvas_data_2.assignments a
                  JOIN current_courses cc ON cc.canvas_course_id = a.context_id
                  JOIN canvas_data_2.submissions s ON s.assignment_id = a.id
         WHERE a.context_type = 'Course'
           AND a.workflow_state = 'published'
           AND s.workflow_state IN ('submitted', 'pending_review', 'graded')
           AND s.submitted_at IS NOT NULL
         GROUP BY s.user_id, a.context_id
     ),

     discussion_activity AS (
         -- Ungraded discussion posts only (graded ones are counted above)
         SELECT de.user_id,
                dt.context_id                             AS canvas_course_id,
                COUNT(NULLIF(de.created_at, ''))          AS activity_count,
                MIN(NULLIF(de.created_at, '')::timestamp) AS first_activity_at,
                MAX(NULLIF(de.created_at, '')::timestamp) AS last_activity_at
         FROM canvas_data_2.discussion_topics dt
                  JOIN current_courses cc ON cc.canvas_course_id = dt.context_id
                  JOIN canvas_data_2.discussion_entries de ON de.discussion_topic_id = dt.id
         WHERE dt.context_type = 'Course'
           AND dt.assignment_id IS NULL
           AND de.workflow_state <> 'deleted'
         GROUP BY de.user_id, dt.context_id
     ),

     work_activity AS (
         SELECT * FROM submission_activity
         UNION ALL
         SELECT * FROM discussion_activity
     ),

     student_course_activity AS MATERIALIZED (
         SELECT sc.user_id,
                sc.canvas_course_id,
                COALESCE(SUM(w.activity_count), 0) AS activity_count,
                MIN(w.first_activity_at)           AS first_activity_at,
                MAX(w.last_activity_at)            AS last_activity_at
         FROM student_courses sc
                  LEFT JOIN work_activity w
                            ON w.user_id = sc.user_id
                                AND w.canvas_course_id = sc.canvas_course_id
         GROUP BY sc.user_id, sc.canvas_course_id
     ),

     course_context AS (
         SELECT canvas_course_id,
                COUNT(*)                                    AS course_student_count,
                COUNT(*) FILTER (WHERE activity_count > 0) AS course_students_with_activity
         FROM student_course_activity
         GROUP BY canvas_course_id
     )

SELECT si.student_id,
       substring(sc.course_name FROM '^[A-Z]+-[0-9]+[A-Z]*-[0-9A-Z]+') AS section_id,
       sc.term_desc,
       (cc.course_students_with_activity > 0)                          AS course_uses_canvas,
       (sca.activity_count > 0)                                        AS has_submitted_work
FROM student_courses sc
         JOIN student_ids si ON si.lms_canvas_id = sc.user_id
         JOIN student_course_activity sca
              ON sca.user_id = sc.user_id
                  AND sca.canvas_course_id = sc.canvas_course_id
         JOIN course_context cc ON cc.canvas_course_id = sc.canvas_course_id
ORDER BY si.student_id, sc.course_name;