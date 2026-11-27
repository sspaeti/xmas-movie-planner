-- Daily Wikipedia pageviews per movie article, one full year.
select
    tconst,
    day,
    views
from read_parquet('{{ var("export_dir") }}/pageviews.parquet')
