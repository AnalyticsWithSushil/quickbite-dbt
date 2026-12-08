# QuickBite Data Generator

Generates 5-6 billion rows of synthetic production-scale data directly inside Snowflake
using the native `GENERATOR()` function and `EXECUTE IMMEDIATE` procedural blocks.
No CSV files are written locally - all data lives in `RAW.*` Snowflake schemas.

---

## Why Snowflake-native generation?

| Approach | 5B rows | Storage | Speed |
|---|---|---|---|
| Local CSV files | Impossible (~2 TB each) | Petabytes | Days |
| Python row-by-row insert | Very slow | Minimal | Weeks |
| Snowflake GENERATOR() | Native | None locally | Hours |

---

## Data Volume Summary

| Table | Target Rows | Schema |
|---|---|---|
| CITIES | 20 | QUICKBITE_GEOGRAPHY |
| AREAS | 1,000 | QUICKBITE_GEOGRAPHY |
| PROMOTIONS | 10,000 | QUICKBITE_PROMOTIONS |
| PAYMENT_METHODS | 10 | QUICKBITE_PAYMENTS |
| RESTAURANTS | 500,000 | QUICKBITE_RESTAURANTS |
| MENU_ITEMS | 10,000,000 | QUICKBITE_RESTAURANTS |
| CUSTOMERS | 100,000,000 | QUICKBITE_CUSTOMERS |
| CUSTOMER_ADDRESSES | 200,000,000 | QUICKBITE_CUSTOMERS |
| DELIVERY_PARTNERS | 5,000,000 | QUICKBITE_DELIVERY |
| ORDERS | **5,000,000,000** | QUICKBITE_TRANSACTIONAL |
| ORDER_ITEMS | **15,000,000,000** | QUICKBITE_TRANSACTIONAL |
| DELIVERIES | **4,000,000,000** | QUICKBITE_DELIVERY |
| PAYMENTS | **5,000,000,000** | QUICKBITE_PAYMENTS |
| RATINGS | **3,000,000,000** | QUICKBITE_ENGAGEMENT |
| PROMO_REDEMPTIONS | **1,000,000,000** | QUICKBITE_PROMOTIONS |
| SUPPORT_TICKETS | 100,000,000 | QUICKBITE_SUPPORT |

---

## Prerequisites

### Snowflake
- Account: `YZPXZVX-GX03116` (or configure via env vars)
- Role with `CREATE SCHEMA`, `CREATE TABLE`, and `INSERT` privileges on the `RAW` database
- Warehouse at least **X-LARGE** for bulk inserts (resize in step 0)
- Session timeout set to 24 hours (scripts handle this automatically)

### Python (for orchestrate.py only)
```bash
pip install -r requirements.txt
```

### Environment variables (optional - defaults in config.py)
```bash
export SNOWFLAKE_ACCOUNT="YZPXZVX-GX03116"
export SNOWFLAKE_USER="dbt"
export SNOWFLAKE_PASSWORD="your_password"
export SNOWFLAKE_ROLE="ACCOUNTADMIN"
export SNOWFLAKE_DATABASE="RAW"
export SNOWFLAKE_WAREHOUSE="DBT_WH"
```

---

## Quick Start

### Option A: Run everything via Python (recommended)

```bash
cd /home/insightstack/Food-Delivery-Analytics-Platform/data_generators
pip3 install -r requirements.txt

# Full pipeline (8-12 hours on X-LARGE warehouse)
python3 orchestrate.py --step all

# Or run steps individually
python3 orchestrate.py --step schemas      # create schemas
python3 orchestrate.py --step tables       # create tables
python3 orchestrate.py --step reference    # cities, areas, promotions, payment methods
python3 orchestrate.py --step restaurants  # 500K restaurants + 10M menu items
python3 orchestrate.py --step customers    # 100M customers + 5M delivery partners
python3 orchestrate.py --step orders       # 5B orders (takes ~4-6 hours)
python3 orchestrate.py --step items        # 15B order items (takes ~6-8 hours)
python3 orchestrate.py --step facts        # 4B deliveries + 5B payments + 3B ratings
python3 orchestrate.py --step promo        # 1B promo redemptions + 100M support tickets
python3 orchestrate.py --step verify       # row count verification
```

### Dev Quick-Load (>= 5k rows per table, ~3-5 min on XS warehouse)

Use this for local dbt development when you want realistic row volume without relying on the lightweight CSV seed fallback. The dev quick-load is the recommended path for validating the project locally because it is:

- fast enough for iterative development
- FK-consistent across orders, order_items, deliveries, payments, ratings, and supporting dimensions
- much more representative than the small `dbt/seeds/raw_*.csv` fixtures
- compatible with running dbt against `RAW.*` with `use_seed_data: false`

```bash
cd /home/insightstack/Food-Delivery-Analytics-Platform/data_generators
python3 orchestrate.py --step schemas
python3 orchestrate.py --step tables
python3 orchestrate.py --step dev
```

After the dev quick-load completes, run dbt against generated RAW data:

```bash
cd ../dbt
dbt build
```


### Option B: Run SQL files directly in Snowflake Worksheets

1. Open Snowflake Web UI - Worksheets
2. Run files in order: `00_create_schemas.sql` through `09_verify_row_counts.sql`
3. For `05_generate_orders.sql` and larger files: use a dedicated X-LARGE warehouse
4. Monitor via `SHOW TASKS` and `QUERY_HISTORY`

---

## File Structure

```
data_generators/
- README.md                                     this file
- config.py                                     connection settings + row count targets
- requirements.txt                              Python deps
- orchestrate.py                                Python orchestration
- sql/
    - 00_create_schemas.sql                     create RAW.QUICKBITE_* schemas
    - 01_create_tables.sql                      DDL for all 16 raw tables
    - 02_generate_reference_data.sql            cities, areas, payment methods, promotions
    - 03_generate_restaurants.sql               500K restaurants + 10M menu items
    - 04_generate_customers.sql                 100M customers + 5M delivery partners
    - 05_generate_orders.sql                    5B orders (largest single job)
    - 06_generate_order_items.sql               15B order items (derived from orders)
    - 07_generate_deliveries_payments_ratings.sql  4B + 5B + 3B fact tables
    - 08_generate_promo_redemptions_support.sql 1B redemptions + 100M tickets
    - 09_verify_row_counts.sql                  count checks + data quality assertions
    - 10_quickload_dev_5k.sql                   dev load: 5k+ rows per table, truncates first
```

---

## Data Realism

### Order status distribution
| Status | Share |
|---|---|
| delivered | 72% |
| out_for_delivery | 8% |
| cancelled | 10% |
| refunded | 5% |
| preparing | 3% |
| accepted | 2% |

### Payment method distribution
UPI (30%), Credit/Debit card (25%), Net banking (10%), Wallet (15%), COD (10%), EMI/Pay later (10%)

### Realistic distributions used
- Order value: UNIFORM(50, 2000 INR) with skew towards 200-800 INR range
- Delivery distance: UNIFORM(1, 25 km)
- Restaurant ratings: NORMAL(4.0, 0.6) capped 1-5
- Promo usage: 20% of orders use a promo
- Support tickets: 2% of orders generate a ticket
- Pro subscribers: 25% of customers

---

## After Generation - Connect to dbt

Once all data is in Snowflake, switch to real source data in dbt:

```yaml
# dbt_project.yml - disable seed data mode
vars:
  use_seed_data: false
```

Then run:
```bash
cd dbt
dbt build  # now runs against the full 5B+ row dataset in RAW.*
```

---

## Expected Warehouse Costs (approximate)

| Step | Warehouse Size | Est. Duration | Credits |
|---|---|---|---|
| Reference data | S | 5 min | ~0.1 |
| Restaurants + Customers | L | 30 min | ~1 |
| Orders (5B) | XL | 5-6 hours | ~40 |
| Order items (15B) | XL | 7-9 hours | ~60 |
| Deliveries + Payments + Ratings | XL | 6-8 hours | ~55 |
| Promo + Support | L | 1-2 hours | ~5 |
| **Total** | | **~20-26 hours** | **~160 credits** |

Suspend warehouse between steps to save credits: `ALTER WAREHOUSE DBT_WH SUSPEND;`
