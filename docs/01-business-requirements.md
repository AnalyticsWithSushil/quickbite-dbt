# Deliverable 1: Business Requirements

---

## Executive Goals

The QuickBite Food Delivery Analytics Platform exists to answer three questions at the executive level:

1. **Are we growing profitably?** - GMV growth vs. margin expansion vs. promotional spend
2. **Are customers staying?** - Retention cohorts, LTV trajectory, churn early warning
3. **Are our operations reliable?** - On-time delivery rate, restaurant acceptance rate, support ticket volume

The platform is the single source of truth. Conflicting numbers from different teams end the moment data is modeled here.

---

## Business KPIs

### Revenue & Growth

| KPI | Definition | Target | Frequency |
|---|---|---|---|
| **Gross Merchandise Value (GMV)** | Total value of all orders placed | ₹X Cr/month (QoQ growth) | Daily |
| **Net Revenue** | GMV minus refunds, platform promos | 15-18% of GMV | Daily |
| **Average Order Value (AOV)** | GMV / total orders | ₹380-420 | Weekly |
| **Revenue per City** | Net revenue by city tier | Tier-1 growing faster than Tier-2 | Monthly |
| **Platform Commission Rate** | Commission earned / GMV | 18-22% | Monthly |

### Customer Metrics

| KPI | Definition | Target | Frequency |
|---|---|---|---|
| **Monthly Active Users (MAU)** | Unique customers placing ≥1 order/month | 5M+ | Monthly |
| **Customer Retention Rate** | % of Month-1 customers ordering in Month-N | D30: 40%, D60: 25% | Monthly |
| **Customer Lifetime Value (LTV)** | Present value of all future orders | ₹8,000 per customer | Quarterly |
| **Churn Rate** | Customers with no order in 60+ days | < 15% monthly | Monthly |
| **New vs. Returning Customer Split** | First-order customers vs. repeat | 30/70 new/returning | Weekly |
| **Average Orders per Customer** | Total orders / unique customers | 3.2 orders/month | Monthly |

### Operations Metrics

| KPI | Definition | Target | Frequency |
|---|---|---|---|
| **On-Time Delivery Rate** | Deliveries within promised window | > 85% | Daily |
| **Average Delivery Time** | Minutes from order placed to delivered | < 38 minutes | Daily |
| **Restaurant Acceptance Rate** | Orders accepted / orders received | > 92% | Daily |
| **Cancellation Rate** | Cancelled orders / total orders | < 5% | Daily |
| **Delivery Partner Utilization** | Active delivery time / total on-shift time | > 70% | Weekly |
| **SLA Breach Rate** | Deliveries > 60 minutes | < 3% | Daily |

### Quality & Experience

| KPI | Definition | Target | Frequency |
|---|---|---|---|
| **Average Order Rating** | Mean rating across all completed orders | > 4.2 / 5.0 | Weekly |
| **Refund Rate** | Refunded orders / total orders | < 2% | Weekly |
| **Support Ticket Rate** | Tickets per 1000 orders | < 12 | Weekly |
| **First Response Time** | Median time to first agent response | < 5 minutes | Daily |
| **Resolution Time** | Median time from ticket open to close | < 4 hours | Weekly |

---

## Stakeholders

| Stakeholder | Role | Data Needs | Dashboard |
|---|---|---|---|
| **CEO / Founders** | Executive | GMV, revenue, MAU, margin | Executive Dashboard |
| **CFO** | Finance | Revenue, refunds, commissions, unit economics | Finance Dashboard |
| **VP Operations** | Operations | Delivery SLA, acceptance rate, cancellations | Operations Dashboard |
| **VP Product** | Product | Feature adoption, order funnel, user retention | Customer Dashboard |
| **City Managers** | Regional Ops | City-level GMV, delivery performance, restaurant health | Operations Dashboard (city filter) |
| **Restaurant Partnerships** | B2B | Restaurant revenue, ratings, menu performance | Restaurant Dashboard |
| **Data Science Team** | Modelers | Raw mart data, feature tables, cohort outputs | Direct mart access |
| **Marketing** | Campaigns | Promo effectiveness, LTV segments, reactivation candidates | Customer Dashboard |
| **Finance Team** | Accounting | Daily revenue reconciliation, refund reconciliation | Finance Dashboard |

---

## Reporting Requirements

### Executive Dashboard (Refresh: Daily 8 AM IST)

**Primary audience:** CEO, co-founders, investors (monthly board pack)

Questions answered:
- What is today's GMV vs. yesterday vs. same day last week?
- Which cities are growing / declining?
- Is our AOV trending up or down?
- What is the 30/60/90-day customer retention by acquisition cohort?
- Are we on track for the quarterly GMV target?

### Finance Dashboard (Refresh: Daily 8 AM IST)

**Primary audience:** CFO, Finance team, Revenue Operations

Questions answered:
- What is today's net revenue after refunds and promotions?
- What is the commission earned from each restaurant category?
- How much are we spending on promotional discounts?
- What is the reconciled payment amount by payment method?
- Which orders have pending refunds > 48 hours?

### Operations Dashboard (Refresh: Every 15 minutes)

**Primary audience:** VP Operations, City Managers, Ops team (live monitoring)

Questions answered:
- What is the current on-time delivery rate in each city?
- Which restaurants have the highest order preparation delays?
- How many deliveries are currently out for delivery beyond 45 minutes?
- Which delivery partners have the lowest completion rates today?
- What is the cancellation rate spike pattern by hour of day?

### Restaurant Dashboard (Refresh: Daily 8 AM IST)

**Primary audience:** Restaurant Partnerships team, individual restaurant owners (future self-serve)

Questions answered:
- What is a restaurant's total revenue this month vs. last month?
- What is the restaurant's average rating trend over 12 weeks?
- Which menu items are most ordered vs. least ordered?
- What percentage of orders does the restaurant accept vs. reject?
- How does this restaurant's delivery time compare to the city average?

### Customer Dashboard (Refresh: Weekly, Monday 8 AM IST)

**Primary audience:** Product, Marketing, CRM teams

Questions answered:
- What is the D7/D30/D60 retention by acquisition channel?
- Which customer segment has the highest LTV?
- How many customers are at churn risk (no order in 45+ days)?
- What is the promotional discount absorption by customer segment?
- What are the top reasons customers stop ordering?

---

## Data Challenges

### 1. Late-Arriving Data

**Problem:** Order status updates arrive via CDC with up to 2-hour lag. A "delivered" status update may arrive after the nightly build.

**Solution:** 3-hour lookback watermark on all incremental models. Orders with `updated_at` in the last 3 hours from max(`updated_at`) are always re-processed.

### 2. Source System Inconsistency

**Problem:** The Orders API uses `order_id` as a UUID. The legacy Restaurant API uses integer IDs. The Customer service uses a composite key (region + numeric ID).

**Solution:** Surrogate keys generated in staging using `{{ dbt_utils.generate_surrogate_key() }}`. Natural keys preserved as separate columns for debugging.

### 3. PII in Source Data

**Problem:** Raw tables contain phone numbers, email addresses, and delivery addresses in plaintext. All analysts have read access to staging schemas.

**Solution:** PII columns masked at staging layer via `{{ mask_pii() }}` macro. Production unmasked data accessible only via Snowflake RBAC to authorized roles.

### 4. Promo Code Abuse

**Problem:** Customers apply multiple promo codes via account switching. Attribution is unclear in the raw orders table.

**Solution:** `int_promo_effectiveness` intermediate model joins orders → promo redemptions → customer first-order flags. Marks suspected abuse patterns for the fraud team.

### 5. Restaurant Rating Inflation

**Problem:** Restaurants incentivize 5-star ratings by offering free items. This skews average rating KPIs.

**Solution:** `int_restaurant_metrics` aggregates daily rating signals by restaurant and joins them into `fct_restaurant_revenue`, where `daily_avg_rating` can be monitored alongside revenue and operational metrics.


### 6. Multi-City Orders

**Problem:** A small number of orders (cross-city corporate accounts) span multiple delivery zones, causing attribution errors in city-level GMV reporting.

**Solution:** Orders attributed to the restaurant's city (not delivery address) for GMV reporting. Delivery performance measured by the delivery zone.

### 7. Payment Reconciliation

**Problem:** UPI/card payment confirmations arrive in a separate system from the order system. ~0.3% of payments have mismatched amounts due to rounding in gateway fee calculations.

**Solution:** `int_payment_reconciliation` model joins payments to orders, flags mismatches > ₹1. Daily reconciliation report generated for Finance team.

---

## Regulatory Requirements

| Requirement | Data Implication |
|---|---|
| **DPDP Act (India)** | Customer PII must be maskable, right-to-erasure supported |
| **GST Compliance** | Order-level tax components must be reportable per state |
| **RBI Payment Guidelines** | Payment data retention for 5 years minimum |
| **Food Safety Regulations** | Restaurant violation flags must be retained for audit |
