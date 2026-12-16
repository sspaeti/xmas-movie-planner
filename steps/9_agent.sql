-- Step 9: AGENT
-- Give an AI agent one tidy table and one SQL function instead of nine data sources.
-- movie_night = Christmas score (dbt, step 7) + live family votes (Quack server, step 4)
--             + listed in US theaters in December (Fandango via Common Crawl, step 1).
ATTACH 'data/marts.duckdb' AS marts (READ_ONLY);
ATTACH getvariable('quack_uri') AS living_room (TOKEN getvariable('quack_token'));

CREATE OR REPLACE TABLE movie_night AS
    SELECT s.tconst, s.title, s.year, s.runtime_minutes, s.genres, s.rating, s.mpa_rating,
           s.christmas_score, s.verdict, s.already_watched,
           coalesce(l.votes, 0) AS family_votes,
           coalesce(l.stars, 0) AS family_stars,
           CASE WHEN t.re_release THEN 're-release' WHEN t.tconst IS NOT NULL THEN 'listed' END AS in_us_theaters
    FROM marts.christmas_score s
    LEFT JOIN living_room.leaderboard l USING (tconst)
    LEFT JOIN in_us_theaters t USING (tconst)
    WHERE s.runtime_minutes IS NOT NULL AND s.votes >= 5000;

COMMENT ON TABLE movie_night IS 'One row per well-known Christmas(-ish) movie: IMDb facts, Christmas score 0-100, family votes, US theaters. Use rudolph_picks() to recommend.';
COMMENT ON COLUMN movie_night.christmas_score IS '0-100. 60+ is a Christmas movie, 35-59 Christmas-adjacent.';
COMMENT ON COLUMN movie_night.mpa_rating IS 'US age rating (G, PG, PG-13, R) from Wikidata. Often NULL.';
COMMENT ON COLUMN movie_night.family_stars IS 'Sum of stars the family gave in the living-room vote.';
COMMENT ON COLUMN movie_night.in_us_theaters IS 'Fandango listed it for US tickets in December 2025: re-release (e.g. an anniversary run) or listed. NULL = not found.';

-- The tool the agent calls. All arguments are optional and named.
CREATE OR REPLACE MACRO rudolph_picks(
    kid_ages    := [7],               -- ages of the kids watching (Mia is 7); [] for a grown-up night
    max_minutes := 100,               -- longest runtime the audience will sit through
    not_again   := ['Home Alone'],    -- titles nobody wants to see again
    min_score   := 60,                -- how Christmassy it has to be (0-100)
    how_many    := 5
) AS TABLE
    SELECT title, year, runtime_minutes AS minutes, array_to_string(genres, ', ') AS genres,
           rating, mpa_rating AS age_rating, christmas_score, family_stars, in_us_theaters
    FROM movie_night
    WHERE NOT already_watched
      AND NOT list_contains(not_again, title)
      AND runtime_minutes <= max_minutes
      AND christmas_score >= min_score
      AND CASE
            WHEN len(kid_ages) = 0 THEN true
            WHEN list_min(kid_ages) < 8 THEN
                 (mpa_rating IN ('G', 'PG') OR (mpa_rating IS NULL AND list_has_any(genres, ['Family', 'Animation'])))
                 AND NOT list_has_any(genres, ['Horror', 'Thriller', 'Crime'])
            WHEN list_min(kid_ages) < 13 THEN
                 mpa_rating IN ('G', 'PG', 'PG-13') OR (mpa_rating IS NULL AND list_has_any(genres, ['Family', 'Animation']))
            ELSE coalesce(mpa_rating, '') <> 'R'
          END
    -- family votes count most; a movie back in US theaters gets a small push (a re-release a bit more)
    ORDER BY family_stars * 3 + christmas_score / 10 + rating * 2
             + CASE in_us_theaters WHEN 're-release' THEN 4 WHEN 'listed' THEN 2 ELSE 0 END DESC
    LIMIT how_many;
