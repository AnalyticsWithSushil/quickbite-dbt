with sample as (

    select 'A' as col1, 'X' as col2
    union all
    select 'A' as col1, 'X' as col2
    union all
    select 'A' as col1, null as col2
    union all
    select 'A' as col1, '' as col2
    union all
    select null as col1, 'X' as col2

)

select
    col1,
    col2,
    {{ generate_surrogate_key(['col1', 'col2']) }} as sk
from sample
