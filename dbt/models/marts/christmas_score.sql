-- The Christmas score (0 to 100): how much of a Christmas movie is this, really?
--   40 points  seasonality   people look it up in December (Wikipedia pageviews)
--   30 points  tagged        Wikidata lists it with the genre "Christmas film"
--   20 points  title         the title says so (Christmas, Santa, Grinch, ...)
--   10 points  family        genre Family or Animation
-- Movies without pageview data get no seasonality points (see has_pageviews).
with scored as (
    select
        m.*,
        s.december_share,
        s.views_december,
        s.views_by_month,
        s.tconst is not null as has_pageviews,
        -- 8.5% December share is "no effect", 40% or more is full points
        round(40 * least(1, greatest(0, (coalesce(s.december_share, 0) - 0.085) / (0.40 - 0.085)))) as points_seasonality,
        case when m.is_wikidata_christmas then 30 else 0 end                                         as points_tagged,
        case when regexp_matches(lower(m.title), 'christmas|santa|grinch|claus|scrooge|noel|\belf\b|holiday|polar express|nutcracker|miracle on 34th|wonderful life')
             then 20 else 0 end                                                                      as points_title,
        case when list_has_any(m.genres, ['Family', 'Animation']) then 10 else 0 end                 as points_family
    from {{ ref('stg_movies') }} m
    left join {{ ref('pageview_seasonality') }} s using (tconst)
)

select
    tconst,
    title,
    year,
    runtime_minutes,
    genres,
    rating,
    votes,
    mpa_rating,
    wiki_title,
    suspect_group,
    suspect_why,
    already_watched,
    is_wikidata_christmas,
    has_pageviews,
    december_share,
    views_december,
    views_by_month,
    points_seasonality,
    points_tagged,
    points_title,
    points_family,
    (points_seasonality + points_tagged + points_title + points_family)::integer as christmas_score,
    case
        when points_seasonality + points_tagged + points_title + points_family >= 60 then 'Christmas movie'
        when points_seasonality + points_tagged + points_title + points_family >= 35 then 'Christmas-adjacent'
        else 'Not a Christmas movie'
    end as verdict
from scored
