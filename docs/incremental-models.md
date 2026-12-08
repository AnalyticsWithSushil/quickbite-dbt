# Incremental Models

Canonical source:
- `docs/09-incremental-models.md`

Use this topic when you need:
- guidance on incremental strategies
- grain-sensitive materialization choices
- when to choose `merge`, `delete+insert`, `microbatch`, `append`, or `insert_overwrite`

## Summary

This repo intentionally uses multiple incremental strategies, each matched to the right grain and update pattern.

Key principle:
- the incremental strategy must fit both the model grain and the change pattern of the source data

Examples in this project include:
- `fct_revenue` -> `microbatch`
- `fct_customer_orders` -> `merge`
- `fct_refunds` -> `delete+insert`
- `fct_delivery_sla_hourly` -> `insert_overwrite`
- `fct_delivery_event_log` -> `append`

## Read next

- `docs/09-incremental-models.md`
- `docs/18-performance.md`
- `docs/learning.md`
