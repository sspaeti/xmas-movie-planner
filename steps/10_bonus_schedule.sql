-- BONUS: the whole holiday break, planned in one query.
-- Dec 24 to Jan 6, no repeats, a mix of genres, short movies on school nights,
-- and the family's top vote on Christmas Eve.
-- The kids' ages and attention spans come from the encrypted family database (step 6):
-- the planner only works if you hold the key.
ATTACH 'data/family_private.duckdb' AS private (ENCRYPTION_KEY getvariable('xmas_key'), READ_ONLY);

SET VARIABLE kid_ages    = (SELECT list(age) FROM private.profiles WHERE role = 'kid');
SET VARIABLE kid_minutes = (SELECT min(max_minutes) FROM private.profiles WHERE role = 'kid');
SET VARIABLE first_night = make_date(getvariable('xmas_year'), 12, 24);
-- School starts on the first Monday after New Year's Day; the night before is a school night.
SET VARIABLE school_starts = (
    SELECT min(d)::DATE FROM generate_series(make_date(getvariable('xmas_year') + 1, 1, 2),
                                             make_date(getvariable('xmas_year') + 1, 1, 9), INTERVAL 1 DAY) t(d)
    WHERE dayofweek(d) = 1);

CREATE OR REPLACE TABLE schedule AS
WITH nights AS (
    SELECT d::DATE AS night,
           CASE WHEN d::DATE = getvariable('first_night') THEN 'Christmas Eve'
                WHEN d::DATE >= getvariable('school_starts') - 1 THEN 'school night'
                ELSE 'holiday' END AS kind
    FROM generate_series(getvariable('first_night'), getvariable('first_night') + 13, INTERVAL 1 DAY) t(d)
),
pool AS (  -- feature films the kids may watch; holiday bedtime allows 30 extra minutes
    SELECT *, split_part(genres, ',', 1) AS main_genre
    FROM rudolph_picks(kid_ages := getvariable('kid_ages'), max_minutes := getvariable('kid_minutes') + 30,
                       not_again := [], how_many := 200)
    WHERE minutes >= 70 AND rating >= 6.3
    QUALIFY row_number() OVER (PARTITION BY title ORDER BY rating DESC) = 1   -- one "A Christmas Carol" is enough
),
winner AS (  -- Christmas Eve: the family's favourite that the kids can watch
    SELECT title FROM pool ORDER BY family_stars DESC, christmas_score DESC, rating DESC LIMIT 1
),
ranked AS (  -- round-robin over genres: best Comedy, best Animation, best Drama, second-best Comedy...
    SELECT *, row_number() OVER (PARTITION BY main_genre ORDER BY family_stars DESC, christmas_score DESC, rating DESC) AS genre_rank
    FROM pool WHERE title NOT IN (FROM winner)
),
holiday_picks AS (  -- the best ones go on the free nights
    SELECT *, row_number() OVER (ORDER BY genre_rank, christmas_score DESC, rating DESC) AS slot
    FROM ranked
    QUALIFY slot <= (SELECT count(*) FROM nights WHERE kind = 'holiday')
),
school_picks AS (  -- school nights get the best of the rest that fits the kids' attention span
    SELECT *, row_number() OVER (ORDER BY genre_rank, christmas_score DESC, rating DESC) AS slot
    FROM ranked
    WHERE minutes <= getvariable('kid_minutes') AND title NOT IN (SELECT title FROM holiday_picks)
),
slots AS (
    SELECT *, row_number() OVER (PARTITION BY kind ORDER BY night) AS slot FROM nights
)
SELECT s.night, dayname(s.night) AS weekday, s.kind,
       coalesce(w.title, sp.title, hp.title)          AS movie,
       coalesce(w.minutes, sp.minutes, hp.minutes)    AS minutes,
       coalesce(w.genres, sp.genres, hp.genres)       AS genres,
       coalesce(w.christmas_score, sp.christmas_score, hp.christmas_score) AS christmas_score,
       coalesce(w.family_stars, sp.family_stars, hp.family_stars)          AS family_stars
FROM slots s
LEFT JOIN (FROM pool WHERE title IN (FROM winner)) w ON s.kind = 'Christmas Eve'
LEFT JOIN school_picks  sp ON s.kind = 'school night' AND sp.slot = s.slot
LEFT JOIN holiday_picks hp ON s.kind = 'holiday'      AND hp.slot = s.slot
ORDER BY s.night;

SELECT strftime(night, '%a %b %d') AS night, kind, movie, minutes AS min, genres, christmas_score AS score
FROM schedule ORDER BY schedule.night;

-- Sanity checks a planner should pass.
SELECT count(*) AS nights, count(DISTINCT movie) AS different_movies,
       max(minutes) FILTER (kind = 'school night') AS longest_on_school_night,
       count(DISTINCT split_part(genres, ',', 1)) AS main_genres
FROM schedule;

-- And for the fridge door:
COPY (SELECT strftime(night, '%a %b %d') AS night, kind, movie, minutes, genres FROM schedule ORDER BY schedule.night)
    TO 'out/schedule.csv' (HEADER);
