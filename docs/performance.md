# Performance

Canonical source:
- `docs/18-performance.md`

Use this topic when you need:
- Snowflake-specific performance guidance
- clustering decisions
- materialization tradeoffs
- incremental performance patterns

## Summary

This repo optimizes for Snowflake using:
- appropriate incremental strategies
- clustering where query pruning matters
- table materialization for consumer-facing marts
- ephemeral intermediate logic where persistence adds little value

Performance decisions should stay aligned with:
- model grain
- query access patterns
- warehouse cost
- correctness under late-arriving or mutable data

## Read next

- `docs/18-performance.md`
- `docs/09-incremental-models.md`
