-- Christmas movies and "suspects", exported from the planner database as Parquet.
select
    tconst,
    title,
    year,
    runtime_minutes,
    genres,
    rating,
    votes,
    is_wikidata_christmas,
    mpa_rating,
    wiki_title,
    suspect_group,
    suspect_why,
    already_watched
from read_parquet('{{ var("export_dir") }}/movies.parquet')
