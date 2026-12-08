# dbt Fundamentals Quiz — Day 1 (Architecture)

**Level:** Intermediate
**Topics:** ETL vs. ELT, dbt's role in the modern data stack, modularity, staging-layer concepts.
**Instructions:** Choose the **one best answer** for each question. Recommended: 10–12 minutes, no answers visible.

---

### 1. What is the primary role of dbt?

A. Extract data from APIs
B. Store raw data in a warehouse
C. Manage and execute the transformation layer
D. Replace the cloud data warehouse

**Answer: C**

---

### 2. In which architecture does dbt primarily fit?

A. ETL
B. ELT
C. OLTP
D. CDC

**Answer: B**

---

### 3. What is the key difference between ETL and ELT?

A. ETL uses SQL while ELT does not
B. ETL transforms before loading, while ELT loads before transforming
C. ELT does not require a data warehouse
D. ETL can only work with cloud platforms

**Answer: B**

---

### 4. Why did ELT become increasingly attractive with modern cloud data warehouses?

A. Cloud warehouses eliminated SQL
B. Cloud warehouses provide scalable storage and compute
C. Cloud warehouses cannot store raw data
D. Cloud warehouses require traditional ETL tools

**Answer: B**

---

### 5. Which statement best describes dbt?

A. A complete end-to-end data ingestion platform
B. A database management system
C. A transformation development framework built around SQL and software engineering practices
D. A visualization tool

**Answer: C**

dbt is fundamentally a transformation tool and does not itself handle data movement outside the connected data store.

---

### 6. Where does the actual SQL transformation computation happen when dbt is used?

A. Inside the dbt IDE
B. Inside Git
C. In the target data platform/warehouse
D. Inside YAML

**Answer: C**

---

### 7. What problem does modular SQL primarily solve?

A. It eliminates the need for SQL
B. It breaks large transformation logic into smaller, reusable components
C. It removes the need for a database
D. It automatically creates dashboards

**Answer: B**

---

### 8. Consider a large stored procedure containing customer cleaning, order cleaning, revenue calculation, refund calculation, and customer status logic. What is a major advantage of breaking it into dbt models?

A. All logic must remain in one file
B. The transformations become modular and easier to maintain and debug
C. SQL is no longer required
D. The warehouse is no longer required

**Answer: B**

The class specifically contrasted large stored procedures with separate dbt models for staging, intermediate transformations, and final outputs.

---

### 9. Which layer generally connects most directly to raw/source data?

A. Mart
B. Presentation
C. Staging
D. Dashboard

**Answer: C**

---

### 10. What is a common characteristic of a staging model?

A. It should contain extensive business aggregation
B. It normally corresponds closely to a source table
C. It should contain every downstream business metric
D. It should always contain multiple joins

**Answer: B**

Staging models are generally kept simple, often with transformations such as renaming, type conversion, and basic calculations.

---

### 11. Which transformation would generally be appropriate in a staging model?

A. Complex multi-table business aggregation
B. Building the final executive KPI dashboard
C. Renaming a source column
D. Combining every source in the warehouse

**Answer: C**

---

### 12. Why are joins and aggregations generally avoided in the staging layer?

A. SQL does not support joins in dbt
B. They can introduce unnecessary/redundant computation and reduce access to source-level detail
C. dbt cannot create views
D. YAML does not support joins

**Answer: B**

---

## Answer Key — Day 1

| Q  | Answer | Topic                   |
| -- | ------ | ----------------------- |
| 1  | C      | What is dbt             |
| 2  | B      | ELT                     |
| 3  | B      | ETL vs ELT              |
| 4  | B      | Cloud warehouses        |
| 5  | C      | dbt purpose             |
| 6  | C      | Execution platform      |
| 7  | B      | Modular SQL             |
| 8  | B      | Modular models          |
| 9  | C      | Staging                 |
| 10 | B      | Staging models          |
| 11 | C      | Staging transformations |
| 12 | B      | Staging best practices  |

## Suggested scoring (Day 1)

* **11–12:** Excellent — strong understanding
* **9–10:** Good — minor revision needed
* **7–8:** Fair — revisit core concepts
* **Below 7:** Review Day 1 architecture material before moving to Day 2

**Recommended classroom approach:** Give students all 12 questions without answers first, allow 10–12 minutes, then review interactively. Strongest discussion points: **ETL vs. ELT**, **what dbt actually does**, and **why staging models stay close to source and avoid joins/aggregation**.

See `docs/dbt-fundamentals-quiz-day2.md` for the Day 2 set (dbt mechanics: `ref()`/`source()`, YAML, CLI commands, tests, documentation, and dimensional modeling).
