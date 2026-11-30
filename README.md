# REIMS — Real Estate Property & Rental Ledger System

A database course project for real estate listings, lease contracts, rental billing and payments, property sales, broker commissions, maintenance, and notifications.

![MySQL 8.0](https://img.shields.io/badge/MySQL-8.0-4479A1?logo=mysql&logoColor=white)
![Python 3](https://img.shields.io/badge/Python-3-3776AB?logo=python&logoColor=white)
![Flask 3.x](https://img.shields.io/badge/Flask-3.x-000000?logo=flask&logoColor=white)

## Contents

- [Overview](#overview)
- [Team](#team)
- [Features and roles](#features-and-roles)
- [Database design](#database-design)
- [Business rules](#business-rules)
- [Database programming](#database-programming)
- [Repository structure](#repository-structure)
- [Getting started](#getting-started)
- [Demo data and verification](#demo-data-and-verification)
- [Security and limitations](#security-and-limitations)
- [References](#references)

## Overview

REIMS centralizes property inventory, customer information, rental contracts and financial records for small and medium-sized real estate agencies. It addresses inconsistent property availability, conflicting transactions, manual billing errors and fragmented transaction history.

The system uses **MySQL 8.0** to enforce relational integrity and business rules, and a **Python/Flask** web interface to demonstrate role-based workflows. Jinja templates provide the frontend and PyMySQL connects the application to the database.

| Database tables | Foreign keys | Application roles | Views | Stored procedures | SQL queries |
|:---:|:---:|:---:|:---:|:---:|:---:|
| 14 | 28 | 4 | 3 | 4 | 19 |

## Team

| Member | Student ID |
|---|---|
| Lại Thu Hiền | N24DECE069 |
| Lê Tuấn Kha | N24DECE075 |
| Nguyễn Thành Đạt | N24DECE061 |

## Features and roles

| Module | Implemented scope |
|---|---|
| Property inventory | Residential and commercial properties, sale/rental listings, ownership and agent assignment |
| Accounts and profiles | Personal records, business profiles, login accounts and role-aware access |
| Lease management | Contract requests, review, activation, rejection, expiration and early termination |
| Rental ledger | Monthly invoices, partial-month proration at generation, deposits, rent, fees, refunds, payment reversal and outstanding balances |
| Property sales | Staff-created offers, administrative approval, closing, rejection/cancellation and broker commission |
| Maintenance | Lease-linked repair requests, status updates, actual costs and property-state synchronization |
| Notifications | In-app invoice, lease and sale alerts with deduplication |
| Reporting | Role-scoped dashboards, SQL views and sample analytical queries |

| Application role | Responsibilities |
|---|---|
| `ADMIN` | Manage accounts, property inventory, agent assignments, contract reviews, financial records and maintenance |
| `AGENT` | Manage assigned listings within permitted limits and prepare lease/sale transactions |
| `OWNER` | Monitor owned properties, contracts, financial records and maintenance |
| `TENANT_BUYER` | Browse relevant listings, view personal transactions and rental obligations, and submit eligible maintenance requests |

Admin is represented by `user_account.actor_role = 'ADMIN'`, not a separate business-profile table.

Property photo galleries, viewing appointments, electronic signatures, legal title transfer, payment gateway integration and full double-entry accounting are outside the implemented scope.

## Database design

### Entity catalog

The schema uses lowercase `snake_case` identifiers. Subtype relations share their primary key with their parent relation.

| # | Table | Primary key | Purpose |
|---:|---|---|---|
| 1 | `person` | `person_id` | Shared identity and contact information |
| 2 | `user_account` | `account_id` | Credentials, role and account status |
| 3 | `agent` | `person_id` (FK) | Broker profile and commission rate |
| 4 | `owner` | `person_id` (FK) | Owner profile and mailing address |
| 5 | `tenant` | `person_id` (FK) | Tenant/buyer profile and identification number |
| 6 | `property` | `property_id` | Listing, owner, assigned agent and status |
| 7 | `residential_property` | `property_id` (FK) | Residential-specific details |
| 8 | `commercial_property` | `property_id` (FK) | Commercial-specific details |
| 9 | `lease` | `lease_id` | Rental terms, deposit and contract lifecycle |
| 10 | `rental_invoice` | `invoice_id` | Billing period, amounts and invoice status |
| 11 | `payment` | `payment_id` | Financial ledger and reversal information |
| 12 | `sale_transaction` | `sale_id` | Property sale, approval and commission |
| 13 | `maintenance_request` | `request_id` | Repair workflow and costs |
| 14 | `notification` | `notification_id` | Account-specific alerts and resolution |

### EER and relationship diagrams

The following four focused diagrams describe the same 14-table model without placing all relationships in one oversized graph. Entities repeated between diagrams represent the same tables, not additional entities. The diagrams show cardinalities rather than every attribute; the DDL files are the authoritative physical schema.

**Crow's-foot notation:** `||` = exactly one; `o|` = zero or one; `o{` = zero or many. Solid lines denote shared-key identifying relationships; dashed lines denote non-identifying relationships.

#### A. People, accounts and property specialization

```mermaid
erDiagram
    PERSON ||--o| OWNER : "ISA"
    PERSON ||--o| AGENT : "ISA"
    PERSON ||--o| TENANT : "ISA"
    PERSON o|..o| USER_ACCOUNT : "links"
    OWNER ||..o{ PROPERTY : "owns"
    AGENT ||..o{ PROPERTY : "manages"
    PROPERTY ||--o| RESIDENTIAL_PROPERTY : "ISA"
    PROPERTY ||--o| COMMERCIAL_PROPERTY : "ISA"
```

- **PERSON specialization:** disjoint and partial. A person may have no business profile or one of the three profiles. A non-Admin account must match its business profile; Admin has no linked person.
- **PROPERTY specialization:** disjoint and intended to be total. Each property should have exactly one matching residential or commercial subtype. The UI creates the parent and subtype together; SQL guards prevent incompatible subtypes and transactions with incomplete property profiles. A direct SQL insert can still create an incomplete parent.

#### B. Lease and sale transactions

```mermaid
erDiagram
    PROPERTY ||..o{ LEASE : "has"
    TENANT ||..o{ LEASE : "rents"
    AGENT ||..o{ LEASE : "handles"
    PROPERTY ||..o{ SALE_TRANSACTION : "has"
    TENANT ||..o{ SALE_TRANSACTION : "buys"
    AGENT ||..o{ SALE_TRANSACTION : "handles"
```

Each lease or sale references exactly one property, one tenant/buyer and one agent. The one-to-many relationships include historical transactions. Separate conditional unique constraints limit each property to at most one active lease and at most one open sale.

#### C. Rental ledger and maintenance

```mermaid
erDiagram
    LEASE ||..o{ RENTAL_INVOICE : "generates"
    LEASE ||..o{ PAYMENT : "records"
    RENTAL_INVOICE o|..o{ PAYMENT : "linked to"
    LEASE ||..o{ MAINTENANCE_REQUEST : "has"
```

Every payment belongs to a lease. A rent payment must reference an issued invoice from that lease; an invoice reference is optional for a refund and not applicable to deposit or fee entries.

#### D. Notifications

```mermaid
erDiagram
    USER_ACCOUNT ||..o{ NOTIFICATION : "receives"
    RENTAL_INVOICE o|..o{ NOTIFICATION : "relates to"
    SALE_TRANSACTION o|..o{ NOTIFICATION : "relates to"
```

Every notification belongs to one account. Invoice and sale references are optional; lease alerts are represented by the notification type and deduplication key rather than a direct lease foreign key.

#### Administrative audit relationships

These seven additional foreign keys are shown separately to keep the diagrams readable. Each references `user_account(account_id)`; a record has zero or one account per audit field, and an account can appear in zero or many records per field. Workflow triggers validate the required active Admin account at the relevant transition.

| Table | Audit foreign keys |
|---|---|
| `lease` | `reviewed_by_account_id`, `terminated_by_account_id` |
| `payment` | `reversed_by_account_id` |
| `sale_transaction` | `reviewed_by_account_id`, `approved_by_account_id` |
| `maintenance_request` | `reviewed_by_account_id`, `started_by_account_id` |

Together, diagrams A–D (21 relationships) and the audit table (7 relationships) cover all 28 foreign keys in the physical schema. These are relational views of the EER model; the disjoint and participation constraints are specified explicitly above.

### Relational mapping and normalization

The design follows the nine-step EER-to-relational mapping method of Elmasri and Navathe. The five subtype relations use **Option 8A**: a parent table plus one table per subtype, with shared primary/foreign keys.

The independent attributes of the logical schema are designed with normalization through BCNF as a goal. Physical implementation deliberately adds stored generated columns and trigger-maintained balances for conditional uniqueness, commission calculation and financial consistency. These derived attributes are not independent logical attributes; the physical schema should not be described as unconditionally BCNF. A nullable `UNIQUE` column is not an unconditional candidate key.

## Business rules

| Area | Key rules |
|---|---|
| Properties | Exactly one owner and assigned agent per property; positive asking price; listing purpose is `FOR_SALE` or `FOR_RENT`; status is `AVAILABLE`, `LEASED`, `UNDER_MAINTENANCE` or `SOLD`. Listing and agent changes are restricted after transaction history exists. |
| Leases | Positive monthly rent and valid dates; new leases start `PENDING`; Admin review controls activation/rejection; at most one `ACTIVE` lease per property. Expiration/termination recalculates property status, respecting ongoing maintenance. |
| Invoices | One issued invoice per lease and billing period; partial calendar months are prorated when invoices are generated. Voided invoices do not occupy the conditional unique key. |
| Payments | Positive amounts; unique idempotency key; optional unique reference code; valid lease/invoice linkage; invoice and deposit balances maintained by triggers; historical entries are retained and corrections use reversal. |
| Sales | An available sale listing, buyer and assigned agent are required; at most one open sale (`PENDING` or `APPROVED`) per property; closing an approved sale marks the property `SOLD` and calculates commission from the captured rate. |
| Maintenance | New requests and the transition to `IN_PROGRESS` require an active lease; completion requires actual cost and resolution time; ongoing work affects property availability. |
| Notifications | Unique `(account_id, dedupe_key)`; refresh processes expired leases and obsolete alerts; sale triggers produce status updates. |

Conditional uniqueness is enforced by stored generated columns: `lease.active_property_id`, `sale_transaction.active_property_id`, and `rental_invoice.active_period_start` (combined with `lease_id`). MySQL permits multiple NULL values in a unique index, allowing historical or inactive records to coexist.

## Database programming

### Views

| View | Purpose |
|---|---|
| `v_property_dashboard` | Property inventory and active lease information |
| `v_invoice_balance` | Invoice amounts, outstanding balances and computed payment status |
| `v_overdue_invoices` | Overdue issued invoices with outstanding balances |

### Stored procedures

| Procedure | Purpose |
|---|---|
| `sp_generate_rental_invoices` | Generate eligible monthly invoices through a supplied date without duplicating issued periods |
| `sp_refresh_notifications` | Process lease expiry and refresh deduplicated alerts |
| `sp_update_property_listing` | Validate changes to listing purpose and asking price |
| `sp_reassign_property_agent` | Validate changes to an assigned agent |

Eight trigger script groups enforce account roles, profile integrity, lease states, invoices/payments, sale workflows, maintenance, property integrity and subtype compatibility. Primary keys, foreign keys, CHECK constraints, unique constraints and indexes complement these rules.

The repository includes 19 demonstration queries (Q01–Q19) covering property inventory, people, leases, finance, sales and notifications. Queries illustrate joins, aggregation, subqueries and common table expressions.

## Repository structure

```text
DATATABASE-HIEN_DAT_KHA/
├── README.md
├── report/                         # Course report and diagrams
└── project/
    ├── README_VI.md
    ├── sql/
    │   ├── README_VI.md
    │   ├── 00_init.sql              # Destructive schema reset
    │   ├── run_all.sql              # MySQL CLI schema runner
    │   ├── ddl/
    │   │   └── actors/
    │   ├── triggers/
    │   ├── views/
    │   ├── procedures/
    │   ├── seed/
    │   │   └── 01_data4000.sql
    │   ├── queries/
    │   │   └── run_all_queries.sql
    │   └── tests/
    │       └── manual_status_checks.sql
    └── ui/
        ├── app.py
        ├── requirements.txt
        ├── README_UI_VI.md
        ├── run_ui.sh               # macOS/Linux
        └── run_ui.bat              # Windows
```

## Getting started

### 1. Prerequisites

Install Git, MySQL Server 8.0, the MySQL command-line client (or MySQL Workbench), and Python 3 with virtual environment support. Start MySQL Server. The UI uses Flask 3.x and PyMySQL 1.x; its launch scripts install the dependencies when needed.

Clone the repository and enter the project directory:

```bash
git clone https://github.com/toilahien/DATATABASE-HIEN_DAT_KHA.git
cd DATATABASE-HIEN_DAT_KHA/project
```

All SQL paths in the commands below are relative to this `project/` directory, not the repository root or the `sql/` directory.

### 2. Initialize the database (fresh installation only)

> [!WARNING]
> The schema runner executes `sql/00_init.sql`, which drops existing REIMS tables and their data. Use it only on a fresh database or for an intentional reset after a backup. For an existing database, follow the migration instructions in the [SQL setup guide](project/sql/README_VI.md).

Choose one of these methods.

**Option A — MySQL command-line client (macOS, Linux, Windows Command Prompt or PowerShell)**

From `project/`, start the MySQL client:

```bash
mysql -u root -p
```

Enter your local MySQL password when prompted. At the `mysql>` prompt, execute:

```sql
SOURCE sql/run_all.sql;
```

Check that the installation succeeded before proceeding:

```sql
USE reims_db;
SHOW FULL TABLES WHERE Table_type = 'BASE TABLE';
```

The result should contain 14 base tables. Exit the client with `exit`. The schema runner creates database objects only; demo data is loaded separately after the first Admin is created.

**Option B — MySQL Workbench**

Open each script individually and run the entire file, including any `DELIMITER` blocks, in this order:

1. `sql/00_init.sql`
2. `sql/ddl/actors/` — files 01 through 05
3. `sql/ddl/` — files 06 through 14
4. `sql/triggers/` — files 01 through 08
5. `sql/views/` — files 01 through 03
6. `sql/procedures/` — files 01 through 03

Do not run `run_all.sql` in a Workbench SQL tab: it contains the MySQL client's `SOURCE` directive. See the [complete ordered SQL file list](project/sql/README_VI.md).

### 3. Configure and launch the web application

From `project/`, enter the UI directory. Replace `YOUR_MYSQL_PASSWORD` with your local database password.

**macOS / Linux**

```bash
cd ui
export REIMS_DB_USER=root
export REIMS_DB_PASSWORD='YOUR_MYSQL_PASSWORD'
bash run_ui.sh
```

**Windows — Command Prompt**

```bat
cd ui
set "REIMS_DB_USER=root"
set "REIMS_DB_PASSWORD=YOUR_MYSQL_PASSWORD"
run_ui.bat
```

**Windows — PowerShell**

```powershell
cd ui
$env:REIMS_DB_USER = 'root'
$env:REIMS_DB_PASSWORD = 'YOUR_MYSQL_PASSWORD'
.\run_ui.bat
```

| Environment variable | Description |
|---|---|
| `REIMS_DB_HOST` | MySQL host; default `127.0.0.1` |
| `REIMS_DB_PORT` | MySQL port; default `3306` |
| `REIMS_DB_USER` | MySQL connection account; default `root` |
| `REIMS_DB_PASSWORD` | Local MySQL password; set explicitly rather than relying on launcher defaults |
| `REIMS_DB_NAME` | Database name; default `reims_db` |
| `REIMS_FLASK_SECRET` | Optional persistent Flask session secret |
| `REIMS_COOKIE_SECURE` | Set to `1` when serving over HTTPS |

Open <http://127.0.0.1:5000>. For a fresh installation, create the first Admin at <http://127.0.0.1:5000/setup> and sign in. This is a web application account, distinct from the MySQL login. There is no predefined Admin password in the demo seed.

### 4. Load optional demo data

After creating the first active Admin, open another terminal in `project/` and start `mysql -u root -p`. At the MySQL prompt run:

```sql
USE reims_db;
SOURCE sql/seed/01_data4000.sql;
```

Run the seed only once per fresh installation. In Workbench, execute the seed file directly instead. The seed uses the active Admin for simulated review actions; it does not create login passwords for the demo business profiles.

Use the Admin **Accounts** page to create login accounts for existing Agent, Owner and Tenant/Buyer profiles.

See also: [project guide](project/README_VI.md) · [SQL setup guide](project/sql/README_VI.md) · [UI guide](project/ui/README_UI_VI.md).

## Demo data and verification

The seed is designed to generate more than 4,000 rows in total: 1,200 people (40 agents, 100 owners and 1,060 tenants/buyers), 300 properties, 300 leases, 600 rental receipts and 10 sales, together with subtype, invoice, maintenance and notification records. Generated invoice and notification counts depend on the run date and database state. These are seed targets, not independently verified execution totals.

### Verify the schema

Run the following SQL in MySQL or Workbench:

```sql
USE reims_db;

SELECT TABLE_TYPE, COUNT(*) AS object_count
FROM information_schema.TABLES
WHERE TABLE_SCHEMA = 'reims_db'
GROUP BY TABLE_TYPE;

SELECT COUNT(*) AS foreign_key_count
FROM information_schema.REFERENTIAL_CONSTRAINTS
WHERE CONSTRAINT_SCHEMA = 'reims_db';

SHOW TRIGGERS FROM reims_db;
SHOW PROCEDURE STATUS WHERE Db = 'reims_db';
```

Expected schema counts: 14 base tables, 3 views, 28 foreign keys and 4 application stored procedures (before optional seed helper routines, if any). Inspect the actual output rather than assuming installation success.

### Run the sample queries

From `project/`, start the MySQL client and execute:

```sql
USE reims_db;
SOURCE sql/queries/run_all_queries.sql;
```

Workbench users can open and execute individual query files in [sql/queries](project/sql/queries/).

### Test data integrity

Use [manual_status_checks.sql](project/sql/tests/manual_status_checks.sql) in a disposable test database. Read its comments and run expected-error statements individually. It is not an automated test suite.

Recommended checks include duplicate active leases, duplicate open sales, invalid financial values, duplicate payment keys, unauthorized state changes, property-status synchronization and preservation of historical records. Use actual execution results and EXPLAIN ANALYZE measurements for the dataset reported in the course report.

## Security and limitations

- The Flask application uses hashed passwords, role checks, scoped queries, session cookies, CSRF checks and parameterized SQL.
- The web application uses a shared MySQL connection account. The four application roles are not four authenticated MySQL users. Database reviewer checks validate supplied Admin records but do not authenticate the person behind a shared database login.
- Invoice generation and notification refresh are invoked from the application; the schema runner does not install an independent scheduled MySQL Event.
- Partial-month proration is implemented in the invoice generation procedure. An already-issued invoice is not automatically recalculated by rerunning generation after early lease termination.
- Listing and agent changes are restricted after transaction history exists. Sale offers are created by authorized staff, not directly by buyers.
- Complete property subtype creation relies on the application transaction as well as SQL guards.
- This is a course demonstration, not a production payment or real estate platform. Production deployment requires a least-privilege service account, persistent secret, HTTPS, protected credentials and further testing.

## References

- Elmasri, R., and Navathe, S. B. *Fundamentals of Database Systems* — EER modeling, relational mapping and normalization.
- [MySQL 8.0 Reference Manual](https://dev.mysql.com/doc/refman/8.0/en/)
- [Flask documentation](https://flask.palletsprojects.com/)
- [PyMySQL documentation](https://pymysql.readthedocs.io/)
- [Project report and diagrams](report/)

---

**REIMS · Database Course Project · Hiền, Đạt, Kha**
