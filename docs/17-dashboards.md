# Deliverable 17: Dashboard Layer

Four dashboards covering executive, operations, restaurant, and customer analytics, plus one operational support application that relies on dbt exposures for lineage.

---

## Dashboard 1: Executive Dashboard

**Refresh:** Daily at 8:00 AM IST  
**Audience:** CEO, CFO, Founders, Investors  
**Source models:** `fct_revenue`, `fct_customer_orders`, `fct_deliveries`, `fct_payments_history`


### Layout

```
┌─────────────────────────────────────────────────────────────────────┐
│  QUICKBITE ANALYTICS - EXECUTIVE DASHBOARD          [Date: Today]      │
├──────────┬──────────┬──────────┬──────────┬──────────┬─────────────┤
│  GMV     │  Net Rev │  Orders  │   MAU    │  On-Time │  Avg Rating │
│ ₹4.2 Cr  │ ₹68 Lakh │  1.1 Lakh│  5.2 Lakh│  87.3%   │    4.3 ★   │
│  +12% WoW│  +9% WoW │ +8% WoW  │ +3% MoM  │ -1.2pp   │  +0.1 MoM  │
├──────────┴──────────┴──────────┴──────────┴──────────┴─────────────┤
│  REVENUE TREND (Last 90 Days)              │  CITY BREAKDOWN        │
│  [Line chart: GMV + Net Revenue over time] │  [Bar chart: top 10    │
│   ↗ Growing with weekly seasonality        │   cities by GMV]       │
│   Dip on Mondays, peaks Friday-Sunday     │                        │
├────────────────────────────────────────────┤  CITY          GMV     │
│  COHORT RETENTION (D30, D60, D90)          │  Mumbai     ₹1.2 Cr   │
│  [Heatmap: cohort month × retention week]  │  Bengaluru  ₹0.9 Cr   │
│  Jan'24 cohort: D30=42%, D60=28%, D90=19%  │  Delhi      ₹0.8 Cr   │
│  Trend: improving D30 (+3pp vs 6mo ago)    │  Hyderabad  ₹0.4 Cr   │
├────────────────────────────────────────────┤  Chennai    ₹0.3 Cr   │
│  QUARTERLY PROGRESS vs TARGET              │  ...                   │
│  Q1 Target: ₹350 Cr GMV                   │                        │
│  Q1 Actual: ₹287 Cr (82% of target)       ├────────────────────────┤
│  Forecast: ₹342 Cr (97% of target)        │  GMV MIX BY CUISINE    │
│  [Progress bar with forecast line]         │  [Donut chart]         │
│                                            │  North Indian  31%     │
│                                            │  Fast Food     24%     │
│                                            │  South Indian  18%     │
│                                            │  Chinese       12%     │
│                                            │  Other         15%     │
└────────────────────────────────────────────┴────────────────────────┘
```

### KPIs Tracked

| KPI | Source Column | Calculation |
|---|---|---|
| GMV | `fct_revenue.gross_revenue` | `sum(gross_revenue)` for the period |
| Net Revenue | `fct_revenue.net_revenue` | `sum(net_revenue)` |
| Orders | `fct_revenue.order_id` | `count(distinct order_id)` |
| MAU | `fct_customer_orders.customer_id` | `count(distinct customer_id)` where last_order_date >= month start |
| On-Time Rate | `fct_deliveries.is_on_time_delivery` | `sum(is_on_time_delivery) / count(*)` |
| Avg Rating | `fct_restaurant_revenue.daily_avg_rating` | `avg(daily_avg_rating)` |


### Dimensions / Filters

- Date range (default: last 30 days, presets: 7d, 30d, 90d, YTD)
- City (multi-select)
- Cuisine type (multi-select)
- Customer segment

### Business Questions Answered

1. "What is today's GMV and how does it compare to last week?"
2. "Which cities are driving growth?"
3. "Are we on track for quarterly GMV target?"
4. "How is D30 retention trending for recent cohorts?"
5. "What percentage of our GMV comes from each cuisine category?"

---

## Dashboard 2: Operations Dashboard

**Refresh:** Every 15 minutes (real-time operational monitoring)  
**Audience:** VP Operations, City Managers, Ops team  
**Source models:** `fct_deliveries`, `fct_delivery_sla`, `fct_revenue`


### Layout

```
┌─────────────────────────────────────────────────────────────────────┐
│  OPERATIONS - LIVE MONITOR                [Updated: 14:23 IST]      │
├──────────┬──────────┬──────────┬──────────┬──────────┬─────────────┤
│ Active   │ On-Time  │ Avg Del  │ Cancel   │ Pending  │ SLA Breach  │
│ Orders   │  Rate    │  Time    │  Rate    │ Assign   │   Rate      │
│  2,341   │  86.2%   │ 36.4 min │  4.8%   │   142    │   3.1%      │
│  Live    │ ↓ vs 1h  │ ↑ vs 1h  │ = 7d avg│  ALERT   │ ↑ vs 7d    │
├──────────┴──────────┴──────────┴──────────┴──────────┴─────────────┤
│  DELIVERY TIME DISTRIBUTION (Today)       │  CITY PERFORMANCE      │
│  [Histogram: delivery time buckets]        │                        │
│  0-30 min: 38%                            │  City       On-Time   │
│  30-45 min: 41%  (SLA zone)              │  Mumbai     88.1% ✅   │
│  45-60 min: 16%  (Warning zone)          │  Bengaluru  84.3% ⚠️  │
│  60+ min: 5%     (SLA breach)            │  Delhi      79.2% 🔴  │
│                                            │  Hyderabad  91.0% ✅   │
│                                            │  Chennai    87.5% ✅   │
├────────────────────────────────────────────┤                        │
│  HOURLY ORDER VOLUME (Today vs 7d avg)    │  TOP 5 SLOW            │
│  [Dual-line chart]                         │  RESTAURANTS (today)   │
│  Lunch spike: 12-2 PM                     │                        │
│  Dinner spike: 7-9 PM                    │  ID: 1204  Avg: 42min  │
│  Current hour below 7d avg (⚠️ low demand)│  ID: 0891  Avg: 38min  │
│                                            │  ID: 2341  Avg: 37min  │
├────────────────────────────────────────────┤  ID: 1567  Avg: 36min  │
│  PENDING DELIVERY ASSIGNMENTS (Heatmap)    │  ID: 3012  Avg: 35min  │
│  [City zone heatmap: zones with 5+ pending]│                        │
│  Red zones: South Mumbai, Koramangala     └────────────────────────┤
│                                            │  DELIVERY PARTNER      │
│                                            │  UTILIZATION           │
│                                            │  Active:   1,240       │
│                                            │  On order: 892 (72%)   │
│                                            │  Idle:     348 (28%)   │
└────────────────────────────────────────────┴────────────────────────┘
```

### KPIs Tracked

| KPI | Logic | Alert Threshold |
|---|---|---|
| Active Orders | Orders with status = `out_for_delivery` | > 5000 (capacity stress) |
| On-Time Rate | Delivered on-time / total delivered today | < 85% = warning, < 80% = critical |
| Avg Delivery Time | Mean `total_delivery_minutes` today | > 40 min = warning |
| Cancel Rate | Cancelled / total orders today | > 6% = warning |
| Pending Assignment | Orders unassigned > 10 minutes | > 200 = alert |
| SLA Breach Rate | Deliveries > 60 min / total | > 3% = warning |

### Business Questions Answered

1. "What is the current on-time delivery rate and where is it declining?"
2. "Which restaurants are causing preparation delays today?"
3. "Are there unassigned orders that need manual intervention?"
4. "What does today's hourly order volume look like vs. the 7-day average?"
5. "Which delivery zones are understaffed right now?"

---

## Dashboard 3: Restaurant Dashboard

**Refresh:** Daily at 8:00 AM IST  
**Audience:** Restaurant Partnerships team, (future) restaurant owner self-serve  
**Source models:** `fct_restaurant_revenue`, `dim_restaurants`, `stg_ratings`


### Layout

```
┌─────────────────────────────────────────────────────────────────────┐
│  RESTAURANT PERFORMANCE                [Filter: All | Top 100]      │
├──────────┬──────────┬──────────┬──────────┬──────────┬─────────────┤
│  Total   │ Avg Rev  │ Avg     │ Accept   │  Avg    │  Active     │
│ Rest.    │ per Rest │ Rating  │ Rate     │ Del Time│  Restaurants│
│  8,420   │ ₹48,200  │  4.21★  │  91.3%  │ 36.1min │   6,840    │
├──────────┴──────────┴──────────┴──────────┴──────────┴─────────────┤
│  RESTAURANT TIER BREAKDOWN              │  REVENUE BY CUISINE       │
│  [Treemap: restaurants by tier+revenue] │  [Horizontal bar chart]   │
│  Platinum: 210 restaurants              │                           │
│  Gold:     890 restaurants              │  North Indian    28%      │
│  Silver:  2,340 restaurants             │  Fast Food       23%      │
│  Bronze:  5,000 restaurants             │  South Indian    19%      │
│                                         │  Chinese         11%      │
│  Platinum drives 42% of GMV            │  Desserts         8%      │
├─────────────────────────────────────────┤  Other           11%      │
│  RATING TREND (Last 12 Weeks)          │                           │
│  [Line chart: avg rating by week]       ├───────────────────────────┤
│  Trend: stable at 4.2 ★               │  LOW ACCEPTANCE RATE      │
│  Spike: post-Holi week (-0.3)          │  (< 80% last 7 days)      │
│                                         │                           │
│                                         │  Res #1204   73% ⚠️      │
│                                         │  Res #0891   74% ⚠️      │
│                                         │  Res #3341   75% ⚠️      │
├─────────────────────────────────────────┴───────────────────────────┤
│  INDIVIDUAL RESTAURANT DEEP DIVE       [Search: restaurant name/ID] │
│  Restaurant: Haldiram's Connaught Place                             │
│  GMV This Month: ₹4.2 Lakh | Rating: 4.5★ | Accept Rate: 96%      │
│  [Revenue trend 90d] [Rating trend 12w] [Top items: Aloo Tikki...]  │
└─────────────────────────────────────────────────────────────────────┘
```

### Business Questions Answered

1. "Which restaurant tier drives the most GMV?"
2. "Which restaurants have the lowest acceptance rate and need account management?"
3. "What is the rating trend over the last 12 weeks - any systemic decline?"
4. "Which cuisines are growing / declining in order volume?"
5. "What are the top menu items at our platinum restaurants?"

---

## Dashboard 4: Customer Dashboard

**Refresh:** Weekly (Monday 8:00 AM IST) + on-demand  
**Audience:** Product, Marketing, CRM, Growth teams  
**Source models:** `fct_customer_orders`, `fct_customer_lifetime_value`, `dim_customers`

### Layout

```
┌─────────────────────────────────────────────────────────────────────┐
│  CUSTOMER ANALYTICS                    [Cohort: All | By Channel]   │
├──────────┬──────────┬──────────┬──────────┬──────────┬─────────────┤
│   Total  │  Active  │ Avg LTV  │  D30     │  Churn   │  New This   │
│ Customers│  (30d)   │          │ Retention│  Risk %  │  Month      │
│ 18.4 Lakh│ 5.2 Lakh │ ₹7,840  │  41.2%  │  14.3%  │ 320K        │
├──────────┴──────────┴──────────┴──────────┴──────────┴─────────────┤
│  RETENTION COHORT HEATMAP               │  LTV BY SEGMENT           │
│  (by acquisition month × order month)  │                           │
│                                         │  Segment    Avg LTV  Size │
│      M+1  M+2  M+3  M+6  M+12          │  Premium   ₹24,000   8%  │
│ Jan24  41%  27%  19%  12%   8%          │  Regular   ₹8,500   35%  │
│ Feb24  43%  29%  21%  -    -            │  Occasional₹2,200   42%  │
│ Mar24  39%  26%  -    -    -            │  New        ₹0       15%  │
│  ↑ Improving trend in recent cohorts   │                           │
│                                         ├───────────────────────────┤
├─────────────────────────────────────────┤  CHURN RISK CUSTOMERS     │
│  ACQUISITION CHANNEL MIX               │  (no order in 45+ days)   │
│  [Area chart: new customers by channel] │                           │
│  Organic:     38%                       │  High risk: 420K customers│
│  Paid social: 29%                       │  Top cities: Mumbai, Delhi│

│  Referral:    18%                       │  Top segment: Occasional  │
│  Promo:       15%                       │                           │
│                                         │  [Reactivation campaign   │
│  Paid social D30 retention: 34% (low)  │  button → Salesforce]     │
│  Referral D30 retention:   48% (best)  │                           │
├─────────────────────────────────────────┴───────────────────────────┤
│  PROMO DISCOUNT ABSORPTION BY SEGMENT                               │
│  [Stacked bar: promo_discount_amount by customer_segment]           │
│  Key insight: Premium customers use fewer promos (self-sustaining)  │
│  Occasional customers absorb 68% of promo spend (low ROI)          │
└─────────────────────────────────────────────────────────────────────┘
```

### KPIs Tracked

| KPI | Source | Alert |
|---|---|---|
| MAU | `fct_customer_orders` - distinct customers with order in 30d | < 4.5M = alert |
| D30 Retention | Cohort retention calculation in `fct_customer_lifetime_value` | < 35% = warning |
| Avg LTV | `fct_customer_lifetime_value.predicted_ltv` | Trending down 3+ weeks = alert |
| Churn Risk % | `dim_customers.churn_risk_tier = 'high'` / total active | > 20% = warning |

### Business Questions Answered

1. "Which acquisition cohort has the best long-term retention?"
2. "What is the LTV difference between premium and occasional customers?"
3. "How many customers are at churn risk and in which cities?"
4. "Which channel acquires the most retained (not just acquired) customers?"
5. "How much promo spend are we allocating to low-LTV customers?"

---

## Application 5: Support Operations Console

**Refresh:** Near real-time as support workflows update  
**Audience:** CX Operations leads, support managers, escalation responders  
**Source models:** `stg_support_tickets`, `snp_support_tickets`

### Primary Use Cases

- Monitor open backlog by `ticket_status`, `priority`, and assigned agent
- Track first-response and resolution SLA performance
- Investigate the ticket state that was true at the time of an escalation
- Compare current ticket attributes with historical point-in-time values during RCA

### Why this is modeled as an application exposure

This workflow is not just a passive dashboard. Support leads use it to inspect live ticket queues,
triage operational issues, and answer historical-state questions that require the snapshot rather than
only the current row in staging.

### Business Questions Answered

1. "How many high-priority tickets are currently unresolved, and who owns them?"
2. "Which queues are missing first-response SLA most often this week?"
3. "What was the ticket status and assignee when the escalation was raised?"
4. "Are resolution times improving after the latest support process change?"
5. "Which ticket categories are driving the most backlog right now?"

---


## Dashboard Data Flow

```
Snowflake Marts ──→ Semantic Layer (MetricFlow) ──→ BI Tools

OR (direct connection, for non-metric queries):

Snowflake Marts ──→ BI Tools (via JDBC/Snowflake connector)
```

| Dashboard | Refresh | BI Tool | Primary Source |
|---|---|---|---|
| Executive | Daily | Tableau | Semantic Layer |
| Operations | 15 min | Metabase | Direct (real-time) |
| Restaurant | Daily | Metabase | Direct |
| Customer | Weekly | Lightdash | Semantic Layer |
| Support Operations Console | Near real-time | Metabase | `stg_support_tickets` + `snp_support_tickets` |

