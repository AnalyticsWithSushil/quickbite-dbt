# 30 Business Questions Answered by the Mart Layer

> Each question maps to specific mart models and columns so analysts know exactly where to query.
> Models: fct_revenue, fct_refunds, dim_payment_methods, fct_customer_orders, fct_customer_lifetime_value, dim_customers, fct_deliveries, fct_delivery_sla, dim_delivery_partners, fct_restaurant_revenue, dim_restaurants, dim_dates

---

## Finance Domain

### Q1 - What is the daily GMV trend and net revenue margin for the last 90 days?

**Why it matters:** Top-line health check. Net margin shows how much GMV survives after promotional discounts.

**Models:** `fct_revenue` + `dim_dates`

**Key columns:**
- `fct_revenue.order_date`, `gross_revenue`, `net_revenue`, `promo_discount_amount`
- `dim_dates.is_weekend`, `business_season`

**Sample logic:**
```sql
select order_date, sum(gross_revenue) as gmv,
       sum(net_revenue) as net_rev,
       round(sum(net_revenue)/nullif(sum(gross_revenue),0)*100,2) as net_margin_pct
from fct_revenue
where order_date >= current_date - 90
  and order_status = 'delivered'
group by 1 order by 1
```

---

### Q2 - Which cities generate the most platform commission, and what is the commission rate variance across restaurant tiers?

**Why it matters:** Identifies geography-tier combinations driving the most commission income.

**Models:** `fct_revenue`

**Key columns:**
- `city_name`, `city_tier`, `restaurant_tier`, `platform_commission`, `gross_revenue`

**Sample logic:**
```sql
select city_name, restaurant_tier,
       sum(platform_commission) as total_commission,
       round(avg(platform_commission/nullif(gross_revenue,0))*100,2) as avg_commission_rate
from fct_revenue
where order_date >= current_date - 30
group by 1,2 order by 3 desc
```

---

### Q3 - What is the promo funding split - how much discount is absorbed by QuickBite vs restaurants?

**Why it matters:** Determines the true cost of promotions to the P&L vs. restaurant partners.

**Models:** `fct_revenue`, `fct_restaurant_revenue`

**Key columns:**
- `fct_revenue.promo_discount_amount`, `promo_id`, `promo_funder` (via staging join)
- `fct_restaurant_revenue.promo_discounts_absorbed`, `gross_revenue`

**Note:** Join `fct_revenue` to `stg_promo_redemptions` and `stg_promotions` to split by `promo_funder = 'quickbite'` vs `'restaurant'`.

---

### Q4 - How many delivered orders have a payment reconciliation mismatch, and what is the total rupee variance?

**Why it matters:** Flags payment gateway issues, fraud risk, or settlement gaps before Finance closes the books.

**Models:** `fct_revenue`

**Key columns:**
- `is_reconciled`, `payment_method`, `gross_revenue`, `order_date`, `city_name`

**Sample logic:**
```sql
select order_date, payment_method,
       count(*) as unreconciled_orders,
       sum(gross_revenue) as revenue_at_risk
from fct_revenue
where is_reconciled = false
  and order_status = 'delivered'
group by 1,2 order by 3 desc
```

---

### Q5 - What is the refund rate by city and cuisine type, and how much commission is at risk last month?

**Why it matters:** High refund rates in specific segments indicate operational or quality problems.

**Models:** `fct_refunds`, `fct_revenue`

**Key columns:**
- `fct_refunds.refund_date`, `refunded_amount`, `payment_method`
- `fct_revenue.city_name`, `cuisine_type`, `platform_commission`, `order_id`
- Denominator from `fct_revenue` count of delivered orders

**Sample logic:**
```sql
select r.city_name, r.cuisine_type,
       count(*) as refunds,
       sum(f.refunded_amount) as total_refunded,
       sum(r.platform_commission) as commission_at_risk
from fct_revenue r
join fct_refunds f on r.order_id = f.order_id
where f.refund_date >= date_trunc('month', current_date - 1)
group by 1,2 order by 4 desc

---

---

### Q6 - Which payment methods have the highest failure or refund rates, and what is the GMV exposure?

**Why it matters:** Allows the payments team to prioritize gateway improvements and negotiate better fee structures.

**Models:** `fct_revenue`, `fct_refunds`, `dim_payment_methods`

**Key columns:**
- `fct_revenue.payment_method`, `order_status`, `gross_revenue`
- `dim_payment_methods.payment_method_group`
- `fct_refunds.payment_method`, `refunded_amount`


---

### Q7 - How does revenue split across weekdays vs weekends, and which business season drives the highest average order value?

**Why it matters:** Informs campaign planning - when to run promotions and how aggressively.

**Models:** `fct_revenue` + `dim_dates`

**Key columns:**
- `fct_revenue.is_weekend_order`, `order_date`, `gross_revenue`, `total_items`
- `dim_dates.business_season`, `day_of_week_name`

**Sample logic:**
```sql
select d.business_season, d.day_of_week_name,
       count(*) as orders,
       round(avg(r.gross_revenue),2) as avg_order_value,
       sum(r.gross_revenue) as total_gmv
from fct_revenue r
join dim_dates d on r.order_date = d.date_day
where r.order_status = 'delivered'
group by 1,2 order by 4 desc
```


---

### Q8 - What is the delivery fee revenue as a share of gross revenue, and how has it trended over the last 6 months?

**Why it matters:** Delivery fee revenue is a direct P&L line; tracking its share shows monetisation efficiency.

**Models:** `fct_revenue`

**Key columns:**
- `order_month`, `delivery_fee_revenue`, `gross_revenue`, `city_tier`

---

## Customer Domain

### Q9 - How many customers are at high churn risk, and what is their collective predicted LTV at stake?

**Why it matters:** Quantifies the retention budget - how much revenue is worth fighting for with win-back campaigns.

**Models:** `dim_customers`, `fct_customer_lifetime_value`

**Key columns:**
- `dim_customers.churn_risk_tier`, `customer_segment`, `city_name`, `is_active_30d`
- `fct_customer_lifetime_value.total_predicted_ltv`, `ltv_tier`

**Sample logic:**
```sql
select dc.churn_risk_tier, dc.customer_segment,
       count(*) as customers,
       sum(ltv.total_predicted_ltv) as ltv_at_stake
from dim_customers dc
join fct_customer_lifetime_value ltv on dc.customer_id = ltv.customer_id
where dc.churn_risk_tier in ('high','medium')
group by 1,2 order by 4 desc
```

---

### Q10 - What is the 30/60/90-day cohort retention rate for customers acquired in each quarter?

**Why it matters:** Retention curves show product-market fit and the effectiveness of early lifecycle campaigns.

**Models:** `fct_customer_orders`

**Key columns:**
- `customer_id`, `first_order_date`, `first_order_month`, `customer_order_number`
- `ordered_at`, `order_date`, `days_since_first_order`

**Sample logic:**
```sql
select date_trunc('quarter', first_order_date) as acquisition_cohort,
       count(distinct customer_id) as cohort_size,
       count(distinct case when days_since_first_order between 1 and 30
             then customer_id end) as retained_30d,
       count(distinct case when days_since_first_order between 1 and 90
             then customer_id end) as retained_90d
from fct_customer_orders
group by 1 order by 1
```

---

### Q11 - Which acquisition channels produce the highest-LTV customers, and what is the average payback period?

**Why it matters:** Guides marketing budget allocation - double down on channels with the best lifetime return.

**Models:** `fct_customer_lifetime_value`, `dim_customers`

**Key columns:**
- `fct_customer_lifetime_value.acquisition_channel`, `realized_ltv`, `total_predicted_ltv`, `monthly_order_rate`
- `dim_customers.acquisition_channel`, `first_order_date`

**Sample logic:**
```sql
select acquisition_channel,
       count(*) as customers,
       round(avg(total_predicted_ltv),0) as avg_ltv,
       round(avg(realized_ltv),0) as avg_realized_ltv,
       round(avg(monthly_order_rate),2) as avg_monthly_orders
from fct_customer_lifetime_value
group by 1 order by 3 desc
```

---

### Q12 - What percentage of QuickBite Pro subscribers placed repeat orders within 14 days vs non-Pro customers?

**Why it matters:** Measures the frequency-lift effect of the Pro subscription.

**Models:** `fct_customer_orders`

**Key columns:**
- `is_pro_subscriber`, `customer_order_number`, `ordered_at`, `days_since_first_order`

---

### Q13 - Which customers have upgraded from bronze to platinum LTV tier, and in which city/segment do upgrades happen most?

**Why it matters:** Identifies hero customers to engage with loyalty rewards before competitors do.

**Models:** `fct_customer_lifetime_value`

**Key columns:**
- `ltv_tier`, `customer_segment`, `city_name`, `realized_ltv`, `total_predicted_ltv`, `churn_risk_tier`

---

### Q14 - What is the average number of distinct cuisines and restaurants ordered from per customer segment?

**Why it matters:** Breadth of exploration indicates engagement depth and cross-sell opportunity.

**Models:** `dim_customers`

**Key columns:**
- `customer_segment`, `distinct_cuisines_ordered`, `distinct_restaurants_ordered`, `distinct_cities_ordered`

**Sample logic:**
```sql
select customer_segment,
       round(avg(distinct_cuisines_ordered),1) as avg_cuisines,
       round(avg(distinct_restaurants_ordered),1) as avg_restaurants,
       count(*) as customer_count
from dim_customers
where is_active = true
group by 1 order by 2 desc
```

---

### Q15 - What is the total promo discount consumed per customer segment, and which segment has the highest discount dependency?

**Why it matters:** High discount dependency in a segment signals weak organic retention - the segment may leave when promos stop.

**Models:** `fct_customer_orders`

**Key columns:**
- `fct_customer_orders.customer_segment`, `promo_discount_amount`, `total_amount`


---

## Operations Domain

### Q16 - Which cities are currently below the 80% on-time delivery SLA target for the last 7 days?

**Why it matters:** Triggers city-level operational interventions - fleet deployment, partner incentives, restaurant SLA enforcement.

**Models:** `fct_delivery_sla`

**Key columns:**
- `delivery_date`, `city_name`, `city_tier`, `on_time_delivery_rate`, `total_deliveries`, `sla_breach_rate`

**Sample logic:**
```sql
select city_name, city_tier,
       round(avg(on_time_delivery_rate)*100,1) as avg_on_time_pct,
       sum(total_deliveries) as total_deliveries,
       sum(sla_breach_deliveries) as sla_breaches
from fct_delivery_sla
where delivery_date >= current_date - 7
group by 1,2
having avg(on_time_delivery_rate) < 0.80
order by 3 asc
```

---

### Q17 - What are the p50, p75, and p95 delivery times per city, and how do they compare week-over-week?

**Why it matters:** Percentile distribution reveals outlier experiences hurting ratings; p95 is the "worst-case" customer sees.

**Models:** `fct_delivery_sla`

**Key columns:**
- `city_name`, `p50_delivery_minutes`, `p75_delivery_minutes`, `p95_delivery_minutes`, `avg_delivery_minutes`, `delivery_date`

---

### Q18 - Which delivery partners have an on-time rate below 70% in the last 30 days, and should their accounts be reviewed?

**Why it matters:** Low-performing partners drag down city SLA and customer satisfaction scores.

**Models:** `dim_delivery_partners`

**Key columns:**
- `delivery_partner_id`, `partner_name`, `vehicle_type`, `home_city_id`, `home_city_name`
- `on_time_rate_last_30d`, `deliveries_last_30d`, `avg_delivery_minutes_last_30d`, `lifetime_avg_rating`

**Sample logic:**
```sql
select delivery_partner_id, vehicle_type, home_city_name,
       deliveries_last_30d,
       round(on_time_rate_last_30d*100,1) as on_time_pct,
       round(avg_delivery_minutes_last_30d,1) as avg_mins
from dim_delivery_partners
where on_time_rate_last_30d < 0.70
  and deliveries_last_30d >= 10     -- filter out low-volume outliers
order by on_time_rate_last_30d asc
```

---

### Q19 - How does delivery performance vary by vehicle type, and which vehicle type has the best city-adjusted SLA score?

**Why it matters:** Informs partner recruitment strategy - whether to incentivise motorcycles vs bicycles vs cars per city tier.

**Models:** `fct_deliveries`, `dim_delivery_partners`

**Key columns:**
- `fct_deliveries.delivery_id`, `is_on_time_delivery`, `total_delivery_minutes`, `city_tier`
- `dim_delivery_partners.vehicle_type`

**Note:** Delivery-partner attributes are now snapshot-backed. `fct_deliveries` uses a point-in-time join to `snp_delivery_partners` based on `assigned_at`, so historical delivery analysis uses the partner profile valid at assignment time rather than the latest profile.

---

### Q20 - Which hour of the day has the highest SLA breach rate, and does it differ between metro and non-metro cities?

**Why it matters:** Reveals peak-hour capacity gaps - when to surge pricing, pre-position partners, and increase restaurant prep SLA enforcement.

**Models:** `fct_deliveries`, `fct_revenue`

**Key columns:**
- `fct_revenue.order_hour`, `is_sla_breach`, `city_tier`, `is_metro`
- `fct_deliveries.is_sla_breach`, `total_delivery_minutes`

---

### Q21 - What is the week-over-week change in failed deliveries per city, and what are the top failure reasons?

**Why it matters:** Rising failure rates signal partner-side issues (no-shows) or restaurant-side issues (order not ready).

**Models:** `fct_deliveries`

**Key columns:**
- `order_date`, `city_name`, `delivery_status`, `failure_reason`, `order_week`

**Sample logic:**
```sql
select city_name, date_trunc('week', order_date) as order_week,
       count(case when delivery_status = 'failed' then 1 end) as failed,
       count(*) as total,
       round(count(case when delivery_status='failed' then 1 end)/count(*)*100,2) as failure_rate
from fct_deliveries
group by 1,2 order by 1,2
```

---

### Q22 - What is the average time (minutes) from order placement to restaurant acceptance for cancelled orders vs delivered orders?

**Why it matters:** Long acceptance times for cancelled orders indicate restaurants are ignoring orders - a quality and partner management issue.

**Models:** `fct_revenue` (via `int_orders_enriched` columns), `fct_deliveries`

**Key columns:**
- `fct_revenue.order_status`, `total_delivery_minutes`, `cancellation_reason`
- `minutes_to_accept` (available in `int_orders_enriched`, included in `fct_customer_orders`)

---

## Restaurant Domain

### Q23 - Which restaurants have the highest gross revenue in the last 30 days, and are they maintaining a rating above 4.0?

**Why it matters:** High-revenue restaurants are key partners - proactive engagement if rating drops prevents churn.

**Models:** `fct_restaurant_revenue`, `dim_restaurants`

**Key columns:**
- `fct_restaurant_revenue.gross_revenue`, `restaurant_id`, `daily_avg_rating`, `total_orders`
- `dim_restaurants.restaurant_name`, `restaurant_tier`, `is_high_rated`, `city_name`

**Sample logic:**
```sql
select r.restaurant_name, r.restaurant_tier, r.city_name,
       sum(rv.gross_revenue) as total_revenue,
       round(avg(rv.daily_avg_rating),2) as avg_rating,
       r.is_high_rated
from fct_restaurant_revenue rv
join dim_restaurants r on rv.restaurant_id = r.restaurant_id
where rv.order_date >= current_date - 30
group by 1,2,3,6
order by 4 desc
limit 20
```

---

### Q24 - Which restaurants are in the platinum or gold commission tier but consistently deliver orders late (on-time rate below 75%)?

**Why it matters:** High-volume restaurants with poor delivery performance damage the platform's brand - targeted prep-time SLA conversations needed.

**Models:** `dim_restaurants`, `fct_restaurant_revenue`

**Key columns:**
- `dim_restaurants.restaurant_tier`, `commission_rate`, `avg_rating_last_30d`, `orders_last_30d`
- `fct_restaurant_revenue.on_time_rate`, `avg_prep_minutes`, `avg_delivery_minutes`

---

### Q25 - How much commission revenue have we lost due to restaurants reducing their average order value below the minimum threshold over the last quarter?

**Why it matters:** Tracks revenue leakage from restaurants gaming minimum order value thresholds.

**Models:** `fct_restaurant_revenue`

**Key columns:**
- `restaurant_id`, `avg_order_value`, `gross_revenue`, `platform_commission_earned`, `order_date`

---

### Q26 - For restaurants that changed tier (via SCD2 snapshot), how did their daily revenue and rating change before vs after the tier change?

**Why it matters:** Validates whether tier changes (up or down) actually drive the expected behaviour change.

**Models:** `fct_restaurant_revenue` + `snp_restaurants` (direct snapshot query)

**Key columns:**
- `snp_restaurants.restaurant_tier`, `dbt_valid_from`, `dbt_valid_to`
- `fct_restaurant_revenue.gross_revenue`, `daily_avg_rating`, `order_date`

**Note:** Current payment backfill-style history is exposed through `fct_payments_history`, while restaurant tier change analysis still queries `snp_restaurants` directly.

---

### Q27 - What is the average daily rating and prep time for purely vegetarian restaurants vs mixed-menu restaurants?

**Why it matters:** Vegetarian-only restaurants may serve a different customer segment - understanding their performance helps tailor onboarding and support.

**Models:** `fct_restaurant_revenue`, `dim_restaurants`

**Key columns:**
- `dim_restaurants.is_purely_vegetarian`, `restaurant_tier`, `city_tier`
- `fct_restaurant_revenue.daily_avg_rating`, `avg_prep_minutes`, `avg_order_value`

---

## Cross-Domain Questions

### Q28 - On Indian national holidays (Republic Day, Diwali, Independence Day), does GMV spike correlate with a higher SLA breach rate and lower customer satisfaction?

**Why it matters:** Tells operations whether to pre-position more partners and alert restaurants before every major holiday.

**Models:** `fct_revenue`, `fct_delivery_sla`, `dim_dates`

**Key columns:**
- `dim_dates.business_season`, `day_of_week_name`
- `fct_revenue.gross_revenue`, `order_date`
- `fct_delivery_sla.sla_breach_rate`, `on_time_delivery_rate`, `delivery_date`

**Sample logic:**
```sql
select d.business_season,
       d.day_of_week_name,
       sum(r.gross_revenue) as gmv,
       round(avg(s.sla_breach_rate)*100,1) as avg_sla_breach_pct
from dim_dates d
join fct_revenue r on d.date_day = r.order_date
join fct_delivery_sla s on d.date_day = s.delivery_date
group by 1,2 order by 3 desc
```


---

### Q29 - Which acquisition channels produce customers with the best delivery experience (highest on-time rate on their orders)?

**Why it matters:** Customers from high-quality channels may land in cities or order patterns where operations perform better - or the opposite, a red flag.

**Models:** `fct_customer_orders`, `fct_deliveries`

**Key columns:**
- `fct_customer_orders.acquisition_channel`, `customer_id`, `order_id`
- `fct_deliveries.is_on_time_delivery`, `total_delivery_minutes`

**Sample logic:**
```sql
select co.acquisition_channel,
       count(d.delivery_id) as deliveries,
       round(avg(case when d.is_on_time_delivery then 1.0 else 0 end)*100,1) as on_time_pct,
       round(avg(d.total_delivery_minutes),1) as avg_delivery_mins
from fct_customer_orders co
join fct_deliveries d on co.order_id = d.order_id
group by 1 order by 3 desc
```

---

### Q30 - What is the end-to-end revenue impact of a 5-minute reduction in average delivery time - factoring in improved ratings, reduced refunds, and higher repeat order rate?

**Why it matters:** Quantifies the business case for operational investment (more partners, better routing) in financial terms.

**Models:** `fct_delivery_sla`, `fct_restaurant_revenue`, `fct_refunds`, `fct_customer_lifetime_value`

**Key columns:**
- `fct_delivery_sla.avg_delivery_minutes`, `on_time_delivery_rate`, `city_name`
- `fct_restaurant_revenue.daily_avg_rating`, `gross_revenue`
- `fct_refunds.refunded_amount`
- `fct_customer_lifetime_value.monthly_order_rate`, `total_predicted_ltv`

**Approach:** Regression analysis - correlate `avg_delivery_minutes` with `daily_avg_rating`, refund rate, and `monthly_order_rate` at the city level. A 5-minute reduction in p50 delivery time has historically correlated with X% improvement in rating, Y% drop in refunds, Z% increase in repeat order rate, translating to ₹N in incremental LTV per city per month.

---

## Quick Reference - Question to Model Mapping

| # | Question Topic | Primary Model | Supporting Models |
|---|---|---|---|
| 1 | Daily GMV and net revenue trend | `fct_revenue` | `dim_dates` |
| 2 | Commission by city and restaurant tier | `fct_revenue` | - |
| 3 | Promo funding split (QuickBite vs restaurant) | `fct_revenue` | `fct_restaurant_revenue` |
| 4 | Payment reconciliation mismatches | `fct_revenue` | - |
| 5 | Refund rate and lost commission | `fct_refunds` | `fct_revenue` |
| 6 | Payment method failure and refund rates | `fct_revenue` | `fct_refunds`, `dim_payment_methods` |
| 7 | Weekday vs weekend revenue; seasonal AOV | `fct_revenue` | `dim_dates` |
| 8 | Delivery fee revenue share trend | `fct_revenue` | - |
| 9 | Churn risk customers and LTV at stake | `dim_customers` | `fct_customer_lifetime_value` |
| 10 | 30/60/90-day cohort retention | `fct_customer_orders` | - |
| 11 | LTV by acquisition channel | `fct_customer_lifetime_value` | `dim_customers` |
| 12 | Pro subscriber repeat order frequency | `fct_customer_orders` | - |
| 13 | LTV tier upgrades (bronze to platinum) | `fct_customer_lifetime_value` | - |
| 14 | Cuisine and restaurant breadth by segment | `dim_customers` | - |
| 15 | Promo discount dependency by segment | `fct_customer_orders` | `fct_customer_lifetime_value` |
| 16 | Cities below 80% on-time SLA | `fct_delivery_sla` | - |
| 17 | Delivery time percentiles week-over-week | `fct_delivery_sla` | - |
| 18 | Low on-time partners (below 70%) | `dim_delivery_partners` | - |
| 19 | Delivery performance by vehicle type | `fct_deliveries` | `dim_delivery_partners` |
| 20 | SLA breach by hour and city tier | `fct_deliveries` | `fct_revenue` |
| 21 | Failed delivery trends and reasons | `fct_deliveries` | - |
| 22 | Acceptance time: cancelled vs delivered | `fct_customer_orders` | `fct_deliveries` |
| 23 | Top revenue restaurants - rating check | `fct_restaurant_revenue` | `dim_restaurants` |
| 24 | High-tier restaurants with poor on-time rate | `dim_restaurants` | `fct_restaurant_revenue` |
| 25 | Commission lost from low AOV restaurants | `fct_restaurant_revenue` | - |
| 26 | Revenue impact of restaurant tier changes | `fct_restaurant_revenue` | `snp_restaurants` |
| 27 | Vegetarian vs mixed-menu restaurant performance | `fct_restaurant_revenue` | `dim_restaurants` |
| 28 | Holiday GMV spike vs SLA breach correlation | `fct_revenue` | `fct_delivery_sla`, `dim_dates` |
| 29 | Acquisition channel vs delivery experience | `fct_customer_orders` | `fct_deliveries` |
| 30 | ROI of 5-minute delivery time reduction | `fct_delivery_sla` | `fct_restaurant_revenue`, `fct_refunds`, `fct_customer_lifetime_value` |
