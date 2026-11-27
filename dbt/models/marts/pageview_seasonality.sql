-- How "December" is a movie? Share of the year's Wikipedia pageviews that fall in December.
-- A movie nobody links to Christmas gets about 8.5% (31 of 365 days).
with monthly as (
    select
        tconst,
        month(day) as month_no,
        sum(views) as views
    from {{ ref('stg_pageviews') }}
    group by tconst, month(day)
)

select
    tconst,
    sum(views)                                                        as views_year,
    sum(views) filter (where month_no = 12)                           as views_december,
    round(sum(views) filter (where month_no = 12) / sum(views), 4)    as december_share,
    list(views order by month_no)                                     as views_by_month
from monthly
group by tconst
