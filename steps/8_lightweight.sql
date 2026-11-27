-- Step 8: LIGHTWEIGHT
-- No cluster, no BI tool, no notebook. A 78 MB binary, a terminal and SQL.
-- Today's question: is Die Hard a Christmas movie? Let the data decide.
ATTACH 'data/marts.duckdb' AS marts (READ_ONLY);

-- SUMMARIZE profiles any table or query in one word.
SELECT column_name, column_type, min, max, approx_unique, round(avg::DOUBLE, 1) AS avg, null_percentage
FROM (SUMMARIZE SELECT year, runtime_minutes, rating, votes, christmas_score FROM marts.christmas_score);

-- The suspects: people argue about these every December. december_share is the share of
-- a whole year's Wikipedia pageviews that happen in December (8.5% would be "no effect").
SELECT title,
       printf('%.0f%%', 100 * december_share)              AS dec_share,
       bar(december_share, 0, 0.6, 24)                      AS "interest in December",
       christmas_score                                      AS score,
       verdict
FROM marts.christmas_score
WHERE suspect_group IS NOT NULL AND has_pageviews
ORDER BY december_share DESC;

-- Die Hard, month by month: a chart in the terminal with bar().
SELECT strftime(make_date(2025, m, 1), '%b')               AS month,
       views,
       bar(views, 0, max(views) OVER (), 40)                AS "Die Hard pageviews"
FROM (
    SELECT unnest(views_by_month) AS views, generate_subscripts(views_by_month, 1) AS m
    FROM marts.christmas_score WHERE title = 'Die Hard'
);

-- Wikidata tags 1,300+ films as "Christmas film". Which famous ones are impostors?
SELECT title, year, printf('%.0f%%', 100 * december_share) AS dec_share, christmas_score AS score, verdict
FROM marts.christmas_score
WHERE is_wikidata_christmas AND has_pageviews AND verdict = 'Not a Christmas movie'
ORDER BY votes DESC
LIMIT 8;

-- When were Christmas movies made? (score 60+)
SELECT (year // 10 * 10)::VARCHAR || 's'                   AS decade,
       count(*)                                             AS movies,
       bar(count(*), 0, max(count(*)) OVER (), 30)          AS chart
FROM marts.christmas_score
WHERE christmas_score >= 60 AND year IS NOT NULL
GROUP BY decade ORDER BY decade;
