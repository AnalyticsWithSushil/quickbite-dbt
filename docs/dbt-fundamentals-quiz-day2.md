# dbt Fundamentals Quiz — Day 2 (Mechanics)

**Level:** Intermediate
**Topics:** `ref()` / `source()`, YAML configuration, dbt CLI commands, built-in data tests, documentation, dimensional modeling.
**Instructions:** Choose the **one best answer** for each question. Recommended: 10–13 minutes, no answers visible.

---

### 1. What does `{{ ref('customers') }}` do in a dbt model?

A. Creates a new customer table manually
B. References another dbt model and establishes a dependency
C. Loads a CSV file
D. Runs a dbt test

**Answer: B**

The `ref()` mechanism allows dbt to build modular, interconnected models and understand dependencies.

---

### 2. Which function is normally used to reference a defined source table?

A. `ref()`
B. `source()`
C. `model()`
D. `table()`

**Answer: B**

For example:

`{{ source('source_name', 'table_name') }}`

---

### 3. What is one important benefit of `ref()`?

A. It removes the need for SQL
B. It allows dbt to understand dependencies between models
C. It automatically creates source systems
D. It converts SQL into Python

**Answer: B**

---

### 4. What is YAML commonly used for in a dbt project?

A. Storing only raw transactional data
B. Defining properties, configuration, tests, sources, and documentation metadata
C. Executing SQL joins
D. Replacing Git

**Answer: B**

YAML is used for configuration and properties such as descriptions, tests, and sources.

---

### 5. Which file is commonly used for project-level dbt configuration?

A. `dbt_project.yml`
B. `main.sql`
C. `project.sql`
D. `config.db`

**Answer: A**

---

### 6. Which dbt command is primarily used to execute model transformations?

A. `dbt test`
B. `dbt run`
C. `dbt docs`
D. `dbt debug`

**Answer: B**

`dbt run` executes the transformations defined in dbt models according to their dependencies.

---

### 7. Which dbt command is used to execute data tests?

A. `dbt run`
B. `dbt seed`
C. `dbt test`
D. `dbt docs`

**Answer: C**

`dbt test` is the command, but note the YAML syntax around it has shifted: dbt Core 1.8+ recommends `data_tests:` instead of the older `tests:` key when defining tests in schema YAML. The command name doesn't change — only how you declare tests in your project files.

---

### 8. Which combination represents common built-in dbt data tests discussed in the material?

A. `unique`, `not_null`, `accepted_values`, `relationships`
B. `join`, `group_by`, `order_by`, `limit`
C. `insert`, `update`, `delete`, `merge`
D. `view`, `table`, `database`, `schema`

**Answer: A**

These are identified as out-of-the-box dbt tests for validating data quality and relationships.

---

### 9. What does a `unique` test check?

A. A column contains no NULL values
B. Values in a column are unique
C. A column contains only numeric values
D. A table has a primary key constraint enforced by the warehouse

**Answer: B**

The `unique` test runs a validation query that flags duplicate values — it does not create or enforce an actual primary key constraint in the warehouse. This trips up people coming from traditional RDBMS backgrounds who expect `unique` to mean a real schema-level constraint; in dbt it's a check, not an enforcement mechanism.

---

### 10. What is the purpose of a `relationships` test?

A. To check whether values in one column relate correctly to another table/column
B. To check SQL formatting
C. To generate documentation
D. To create a source table

**Answer: A**

---

### 11. Which command generates dbt documentation?

A. `dbt docs generate`
B. `dbt generate docs`
C. `dbt documentation`
D. `dbt docs build`

**Answer: A**

The documentation includes information such as model descriptions, columns, dependencies, and source information.

---

### 12. In dimensional modeling, what is the primary purpose of a fact table?

A. Store descriptive attributes for filtering
B. Store measurements associated with business-process events
C. Store YAML configuration
D. Store SQL macros

**Answer: B**

A fact table contains measurements produced by business-process events and is defined around a declared grain.

---

### 13. Which statement correctly describes dimensions in a dimensional model?

A. Dimensions primarily contain descriptive context used for filtering and grouping facts
B. Dimensions only contain numeric measurements
C. Dimensions replace fact tables
D. Dimensions are used only for storing raw source data

**Answer: A**

Dimension tables contain descriptive attributes that provide context for analyzing and grouping facts.

---

## Answer Key — Day 2

| Q  | Answer | Topic                                |
| -- | ------ | ------------------------------------- |
| 1  | B      | `ref()`                                |
| 2  | B      | `source()`                             |
| 3  | B      | Model dependencies                     |
| 4  | B      | YAML                                   |
| 5  | A      | Project structure                      |
| 6  | B      | `dbt run`                              |
| 7  | C      | `dbt test` / `data_tests:` syntax      |
| 8  | A      | Built-in tests                         |
| 9  | B      | `unique` (not a warehouse constraint)  |
| 10 | A      | `relationships`                        |
| 11 | A      | Documentation                          |
| 12 | B      | Fact tables                            |
| 13 | A      | Dimension tables                       |

## Suggested scoring (Day 2)

* **12–13:** Excellent — strong understanding
* **10–11:** Good — minor revision needed
* **8–9:** Fair — revisit core concepts
* **Below 8:** Review Day 2 dbt fundamentals material, especially `ref()`/`source()` and built-in tests

**Recommended classroom approach:** Give students all 13 questions without answers first, allow 10–13 minutes, then review interactively. Strongest discussion points: **`ref()` vs. `source()`**, **what `dbt test` actually validates (and doesn't enforce)**, and **fact vs. dimension responsibilities**. Q7 and Q9 are good places to pause live — Q7 touches syntax that's evolved (`tests:` → `data_tests:`), and Q9 surfaces a common misconception (dbt tests as warehouse constraints) for anyone coming from a traditional RDBMS background.

See `docs/dbt-fundamentals-quiz-day1.md` for the Day 1 set (architecture: ETL vs. ELT, dbt's role, modularity, staging layer).
