WITH term_sql AS (
    SELECT stvterm_code,
           stvterm_start_date,
           stvterm_end_date
    FROM banner.stvterm
    WHERE stvterm_end_date = (
        SELECT MIN(stvterm_end_date)
        FROM banner.stvterm
        WHERE stvterm_end_date::DATE >= CURRENT_DATE
          AND stvterm_code <> '999999'
    )
      AND stvterm_code <> '999999'
),
    housing_status AS (
    SELECT h.*,
           ROW_NUMBER() OVER (
               PARTITION BY student_id
               ORDER BY housing_status_date DESC
               ) AS rn
    FROM quad.student_term_housing h
    WHERE h.term_id = (SELECT stvterm_code FROM term_sql)
)
SELECT b.spriden_id AS student_id,
       SUM(CASE WHEN c.tbbdetc_type_ind = 'C'
           AND COALESCE(c.tbbdetc_dcat_code, '') NOT IN ('HOU', 'RFD')
                    THEN a.tbraccd_amount::NUMERIC
                ELSE 0 END) > 0 AS has_charges,
       SUM(CASE WHEN c.tbbdetc_type_ind = 'C'
           AND c.tbbdetc_dcat_code = 'HOU'
                    THEN a.tbraccd_amount::NUMERIC
                ELSE 0 END) > 0 AS housing_charges,
       SUM(CASE WHEN c.tbbdetc_dcat_code IN ('ACH', 'CSH')
           AND a.tbraccd_detail_code IN ('5951','5955','ACH','AIP','IIP','CASH',
                                         'CHCK','FDIX','HCAS','HCHK','PACH','TCC','TCHK')
                    THEN a.tbraccd_amount::NUMERIC
                ELSE 0 END) > 0 AS student_payment,
       SUM(CASE WHEN c.tbbdetc_type_ind = 'P'
           AND (c.tbbdetc_dcat_code LIKE 'F%'
               OR c.tbbdetc_dcat_code IN ('EXM', 'CNT'))
                    THEN a.tbraccd_amount::NUMERIC
                ELSE 0 END) > 0 AS has_fin_aid,
       COALESCE(SUM(a.tbraccd_balance::NUMERIC), 0) > 0 AS has_balance,
       BOOL_OR(d.housing_status_desc IS NOT NULL) AS in_housing,
       COALESCE(d.housing_status_desc, 'false') AS housing_status
FROM banner.tbraccd a
         LEFT JOIN banner.spriden b
                   ON a.tbraccd_pidm = b.spriden_pidm
                       AND NULLIF(b.spriden_change_ind, '') IS NULL
                       AND b.spriden_entity_ind = 'P'
         LEFT JOIN banner.tbbdetc c
                   ON a.tbraccd_detail_code = c.tbbdetc_detail_code
         LEFT JOIN housing_status d
                   ON b.spriden_id = d.student_id
                       AND a.tbraccd_term_code = d.term_id
                       AND d.rn = 1
WHERE a.tbraccd_term_code = (SELECT stvterm_code FROM term_sql)
GROUP BY b.spriden_id, d.housing_status_desc
ORDER BY student_id;