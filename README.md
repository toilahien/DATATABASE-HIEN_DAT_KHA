# REIMS — Real Estate Property & Rental Ledger System

> Database course project for managing real estate listings, rental contracts, financial transactions, property sales, maintenance requests, and system notifications.

![MySQL](https://img.shields.io/badge/MySQL-8.0-4479A1?logo=mysql&logoColor=white)
![Python](https://img.shields.io/badge/Python-3-3776AB?logo=python&logoColor=white)
![Flask](https://img.shields.io/badge/Flask-3.x-000000?logo=flask&logoColor=white)

## Table of Contents

- [Overview](#overview)
- [Team](#team)
- [Project Scope](#project-scope)
- [System Actors](#system-actors)
- [Database Design](#database-design)
- [Business Rules and Data Integrity](#business-rules-and-data-integrity)
- [Database Programming](#database-programming)
- [Technology Stack](#technology-stack)
- [Repository Structure](#repository-structure)
- [Installation and Setup](#installation-and-setup)
- [Demo Data and Testing](#demo-data-and-testing)
- [Security and Access Control](#security-and-access-control)
- [Current Limitations](#current-limitations)
- [References](#references)

## Overview

REIMS is a centralized relational database system designed for small and medium-sized real estate brokerages and property management agencies. It addresses problems caused by disconnected spreadsheets and manual workflows, including inconsistent property availability, scattered customer records, duplicate transactions, inaccurate rent and commission calculations, and delayed financial follow-up.

The project combines **MySQL 8** for persistent data and business-rule enforcement with a **Flask web application** for role-aware access to operational workflows. Database constraints, triggers, generated columns, views, and stored procedures support consistent transaction processing and financial traceability.

| Component | Implementation |
|---|---|
| Relational tables | 14 |
| Application roles | 4 |
| Trigger script groups | 8 |
| Views | 3 |
| Stored procedures in the schema | 4 |
| Demonstration queries | 19 (Q01–Q19) |
| Demo data | Seed script designed to generate 4,000+ rows |

## Team

**Team:** Hiền, Đạt, Kha  
**Project:** Real Estate Property & Rental Ledger System (REIMS)

| Member | Student ID |
|---|---|
| Lại Thu Hiền | N24DECE069 |
| Lê Tuấn Kha | N24DECE075 |
| Nguyễn Thành Đạt | N24DECE061 |

## Project Scope

### Implemented features

- **Property management:** residential and commercial properties, owners, assigned agents, sale/rental listings, and property availability.
- **Customer and account management:** shared personal information, separate business profiles, login accounts, and four application roles.
- **Lease management:** pending contracts, administrative review, activation, expiration, early termination, and contract history.
- **Rental ledger:** monthly invoices, prorated partial months when generating invoices, deposits, rent receipts, fees, refunds, payment reversal, and outstanding balances.
- **Property sales:** offers recorded by authorized staff, administrative approval, closing or cancellation, and commission calculation from the recorded rate.
- **Maintenance:** requests linked to leases, administrative status updates, repair costs, and property-state synchronization.
- **Notifications:** in-app alerts for invoice deadlines, overdue balances, lease expiration, and sale updates, with deduplication.
- **Reporting:** role-scoped dashboards, SQL views, and demonstration queries for operational and financial analysis.

### Out of scope

- Property photo galleries and viewing-appointment scheduling.
- Legal ownership transfer, electronic signature, and conveyancing.
- Online payment gateway integration and full double-entry accounting.
- Marketing automation and human resource management.

## System Actors

| Role | Responsibilities |
|---|---|
| `ADMIN` | Manage accounts and property inventory; assign agents; review leases and sales; manage invoices, payments, maintenance, and operational reporting. |
| `AGENT` | Manage assigned listings and prepare lease and sale transactions within the permitted property scope. |
| `OWNER` | Monitor owned properties, associated contracts, financial records, and maintenance activity. |
| `TENANT_BUYER` | Access relevant listings and personal transaction records, review rental obligations, and submit maintenance requests for eligible leases. |

Admin is an account role, not a separate business-profile entity. Other roles are linked to their corresponding `person` subtype.

## Database Design

### Entity overview

The schema uses lowercase `snake_case` identifiers and separates shared attributes from subtype-specific attributes.

| # | Table | Primary key | Purpose |
|---:|---|---|---|
| 1 | `person` | `person_id` | Common personal and contact information. |
| 2 | `user_account` | `account_id` | Login credentials, actor role, and account status. |
| 3 | `agent` | `person_id` | Agent profile and commission rate. |
| 4 | `owner` | `person_id` | Property owner and mailing address. |
| 5 | `tenant` | `person_id` | Tenant/buyer profile and identification number. |
| 6 | `property` | `property_id` | Listing, ownership, agent assignment, and current status. |
| 7 | `residential_property` | `property_id` | Residential-specific characteristics. |
| 8 | `commercial_property` | `property_id` | Commercial-specific characteristics. |
| 9 | `lease` | `lease_id` | Rental agreement, terms, deposit balance, and review history. |
| 10 | `rental_invoice` | `invoice_id` | Billing period, amount due, amount paid, and invoice status. |
| 11 | `payment` | `payment_id` | Financial ledger entry and reversal information. |
| 12 | `sale_transaction` | `sale_id` | Property sale, approval history, and commission. |
| 13 | `maintenance_request` | `request_id` | Repair request, workflow, and costs. |
| 14 | `notification` | `notification_id` | Account-specific alerts and resolution status. |

### Relationship overview

The following Mermaid diagram is a simplified relational overview of the implemented schema, not a replacement for a full conceptual EER diagram. It omits attributes and groups repeated administrative audit relationships.

```mermaid
erDiagram
    PERSON ||--o| AGENT : specializes
    PERSON ||--o| OWNER : specializes
    PERSON ||--o| TENANT : specializes
    PERSON o|--o| USER_ACCOUNT : links
    OWNER ||--o{ PROPERTY : owns
    AGENT ||--o{ PROPERTY : manages
    PROPERTY ||--o| RESIDENTIAL_PROPERTY : specializes
    PROPERTY ||--o| COMMERCIAL_PROPERTY : specializes
    PROPERTY ||--o{ LEASE : has
    TENANT ||--o{ LEASE : rents
    AGENT ||--o{ LEASE : handles
    LEASE ||--o{ RENTAL_INVOICE : generates
    LEASE ||--o{ PAYMENT : records
    RENTAL_INVOICE o|--o{ PAYMENT : references
    PROPERTY ||--o{ SALE_TRANSACTION : has
    TENANT ||--o{ SALE_TRANSACTION : buys
    AGENT ||--o{ SALE_TRANSACTION : handles
    LEASE ||--o{ MAINTENANCE_REQUEST : raises
    USER_ACCOUNT o|--o{ LEASE : reviews
    USER_ACCOUNT o|--o{ SALE_TRANSACTION : reviews
    USER_ACCOUNT o|--o{ MAINTENANCE_REQUEST : reviews
    USER_ACCOUNT o|--o{ PAYMENT : reverses
    USER_ACCOUNT ||--o{ NOTIFICATION : receives
    RENTAL_INVOICE o|--o{ NOTIFICATION : relates
    SALE_TRANSACTION o|--o{ NOTIFICATION : relates
```

The specialization of `person` into `agent`, `owner`, and `tenant` is disjoint and may be partial. Property specialization is intended to be disjoint and total; the application creates the parent and corresponding subtype together, and SQL guards restrict incompatible subtype records and transactions involving incomplete property profiles.

### Relational mapping and normalization

The design follows the nine-step EER-to-relational mapping approach of Elmasri and Navathe. The five subtype relations use **Option 8A**, sharing their primary keys with the corresponding parent tables.

The logical schema is designed with normalization through BCNF as a goal. The physical schema deliberately includes generated columns for conditional uniqueness and commission calculation, as well as trigger-maintained balances (`amount_paid`, `deposit_paid`). These controlled derived attributes should be distinguished from the independent attributes considered in logical normalization. Nullable `UNIQUE` columns are not unconditional candidate keys.

## Business Rules and Data Integrity

### Properties and listings

- Each property references one owner and one assigned agent.
- `property_type` is either `RESIDENTIAL` or `COMMERCIAL`; `listing_type` is either `FOR_RENT` or `FOR_SALE`.
- Property status is `AVAILABLE`, `LEASED`, `UNDER_MAINTENANCE`, or `SOLD`.
- Asking prices must be positive. Listing and agent updates follow validated procedures and are restricted once rental or sale history exists.
- Property availability is synchronized with lease, sale, and maintenance workflows.

### Leases

- A lease references a property, tenant, and agent; rent must be positive and the end date must follow the start date.
- New leases start as `PENDING`. Administrative review controls activation or rejection; the SQL workflow also supports importing expired historical contracts.
- A property may have multiple historical contracts but at most one `ACTIVE` lease at a time, enforced by a generated column and a unique constraint.
- Activation requires an eligible rental property and valid dates. Expiration or termination restores the appropriate property status, taking ongoing maintenance into account.

### Invoices and payments

- Invoices are generated by calendar month for eligible leases. Partial billing periods use a day-based prorated amount.
- A generated column and composite unique constraint prevent duplicate issued invoices for the same lease and period.
- Payments use the types `RENT`, `DEPOSIT`, `FEE`, and `REFUND`. Rent receipts reference an issued invoice belonging to the same lease.
- Financial amounts must be valid; payment triggers maintain invoice and deposit balances and reject overcollection or invalid refunds.
- Unique idempotency keys and optional unique reference codes help prevent duplicate submissions. Independent legitimate payments may have the same amount and date.
- Financial history is retained; payment corrections use the supported reversal workflow rather than deleting ledger entries.

### Sales and commissions

- New sales require an available property listed for sale, a buyer profile, and the assigned agent.
- Each property can have at most one open sale (`PENDING` or `APPROVED`).
- The standard workflow is `PENDING → APPROVED → CLOSED`, with rejection or cancellation where permitted. Terminal sales cannot be reopened.
- The commission rate is captured at transaction creation. A stored generated column calculates commission when the sale is closed, and the property becomes `SOLD`.

### Maintenance and notifications

- A new maintenance request must reference an active lease; starting maintenance also requires an active lease.
- Requests move from `PENDING` into authorized processing states. Completion requires actual cost and a resolution timestamp.
- In-progress maintenance sets the property to `UNDER_MAINTENANCE`. Subsequent workflow changes recalculate the property status.
- Notifications are deduplicated by `(account_id, dedupe_key)`. The refresh procedure also processes expired leases and resolves obsolete alerts.

## Database Programming

### Views

| View | Purpose |
|---|---|
| `v_property_dashboard` | Property status, ownership, assigned agent, and active lease count. |
| `v_invoice_balance` | Invoice amounts, outstanding balance, and computed payment status. |
| `v_overdue_invoices` | Overdue issued invoices with outstanding balances. |

### Stored procedures

| Procedure | Purpose |
|---|---|
| `sp_generate_rental_invoices` | Generate calendar-month invoices up to the supplied date without duplicating issued periods. |
| `sp_refresh_notifications` | Process lease expiry and refresh deduplicated alerts. |
| `sp_update_property_listing` | Validate changes to listing purpose and asking price. |
| `sp_reassign_property_agent` | Validate changes to the assigned agent. |

### Triggers and SQL queries

The trigger files cover account roles, actor profile integrity, lease state, invoice and payment consistency, sales, maintenance, property integrity, and subtype validation. Together with primary keys, foreign keys, `CHECK` constraints, unique constraints, and indexes, these objects enforce important data rules independently of the UI.

The repository also includes 19 demonstration queries, organized by properties, people, leases, finance, sales, and notifications. They illustrate filtering, joins, grouping, aggregates, subqueries, and common table expressions (CTEs).

## Technology Stack

| Layer | Technology |
|---|---|
| Database | MySQL 8.0 |
| Backend | Python 3, Flask 3.x |
| Database driver | PyMySQL 1.x |
| Frontend | Flask/Jinja templates and web assets |
| Database modeling | EER and relational modeling |
| Version control | Git and GitHub |

## Repository Structure

```text
DATATABASE-HIEN_DAT_KHA/
├── README.md
├── report/                         # Course report and diagrams
└── project/
    ├── README_VI.md                # Project setup overview
    ├── sql/
    │   ├── README_VI.md            # Detailed SQL setup instructions
    │   ├── 00_init.sql             # Destructive schema reset
    │   ├── run_all.sql             # Schema installation for MySQL CLI
    │   ├── ddl/
    │   │   └── actors/            # Person, account and actor profiles
    │   ├── triggers/              # Business-rule enforcement
    │   ├── views/                 # Reporting views
    │   ├── procedures/            # Reusable database operations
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
        ├── run_ui.sh              # Linux / macOS
        └── run_ui.bat             # Windows
```

## Installation and Setup

### 1. Prerequisites and clone

Install Git, MySQL Server 8.0, the MySQL command-line client (or MySQL Workbench), and Python 3. Ensure the MySQL server is running.

```bash
git clone https://github.com/toilahien/DATATABASE-HIEN_DAT_KHA.git
cd DATATABASE-HIEN_DAT_KHA/project
```

### 2. Initialize the database

> [!WARNING]
> `sql/run_all.sql` calls `sql/00_init.sql`, which removes existing REIMS tables and their data. Use it only for a fresh installation or an intentional reset after backing up your data.

From the `project/` directory, run the following in a terminal (Command Prompt on Windows):

```bash
mysql -u root -p < sql/run_all.sql
```

This creates the `reims_db` schema objects but does not load demonstration data. If using MySQL Workbench, run each SQL file in the documented order: initialization, DDL, triggers, views, then procedures. The MySQL CLI `SOURCE` directive is not a Workbench SQL statement. See the [SQL setup guide](project/sql/README_VI.md) for the exact file sequence.

For an existing database, follow the migration guidance in the SQL setup guide instead of running the reset script.

### 3. Configure and start the web application

From `project/`, enter the `ui/` directory. Set the connection credentials to match your local MySQL installation.

**macOS / Linux**

```bash
cd ui
export REIMS_DB_USER=root
export REIMS_DB_PASSWORD='YOUR_MYSQL_PASSWORD'
bash run_ui.sh
```

**Windows (Command Prompt)**

```bat
cd ui
set "REIMS_DB_USER=root"
set "REIMS_DB_PASSWORD=YOUR_MYSQL_PASSWORD"
run_ui.bat
```

Replace `YOUR_MYSQL_PASSWORD` with your actual local password. The launch scripts handle the Python environment and dependency installation. The application accepts the following environment variables:

| Variable | Purpose |
|---|---|
| `REIMS_DB_HOST` | MySQL hostname; normally `127.0.0.1`. |
| `REIMS_DB_PORT` | MySQL port; normally `3306`. |
| `REIMS_DB_USER` | MySQL connection account. |
| `REIMS_DB_PASSWORD` | MySQL connection password. |
| `REIMS_DB_NAME` | Database name; normally `reims_db`. |
| `REIMS_FLASK_SECRET` | Optional persistent secret for Flask sessions. |
| `REIMS_COOKIE_SECURE` | Set to `1` when serving over HTTPS. |

Open **http://127.0.0.1:5000** in a browser. On the first installation, create the initial Admin account at **http://127.0.0.1:5000/setup**, then sign in. There is no predefined Admin web password in the seed script.

### 4. Load optional demonstration data

After creating the first active Admin account, open another terminal in `project/` and execute:

```bash
mysql -u root -p reims_db < sql/seed/01_data4000.sql
```

Run this seed only once on a fresh installation. Use the Admin **Accounts** page to create login accounts for the demonstration business profiles as needed.

For further instructions, see the [project setup overview](project/README_VI.md) and [UI guide](project/ui/README_UI_VI.md).

## Demo Data and Testing

The seed script uses synthetic records for 1,200 people (40 agents, 100 owners, and 1,060 tenants/buyers), 300 properties, 300 leases, 600 rental receipts, and 10 sales, together with property subtype, invoice, maintenance, and notification records. Invoice and alert totals depend on the run date and database state. The seed targets more than 4,000 total rows; benchmark data and manual additions should be counted separately.

### Run demonstration queries

From `project/`:

```bash
mysql -u root -p reims_db < sql/queries/run_all_queries.sql
```

Individual query files can also be executed in MySQL Workbench.

### Verify installed database objects

```sql
USE reims_db;
SHOW FULL TABLES WHERE Table_type = 'BASE TABLE';
SHOW FULL TABLES WHERE Table_type = 'VIEW';
SHOW TRIGGERS FROM reims_db;
SHOW PROCEDURE STATUS WHERE Db = 'reims_db';
```

### Manual integrity checks

Use [`manual_status_checks.sql`](project/sql/tests/manual_status_checks.sql) to exercise state transitions and expected-error scenarios. Read the script comments and run the expected-error statements individually in a disposable test database. This is a manual test script, not an automated test suite.

Recommended verification covers duplicate active leases and open sales, invalid payment amounts, duplicate idempotency keys, unauthorized workflow changes, preservation of historical records, and synchronization of property status. Record actual test outcomes and performance measurements for the dataset used in the course report.

## Security and Access Control

The Flask application uses role checks, account-scoped SQL queries, hashed passwords, session cookies, CSRF validation for POST requests, and parameterized SQL for user-supplied values. Database triggers additionally validate the supplied administrative reviewer and enforce data consistency.

The current UI connects through a **shared MySQL account**. The four application roles are not four separate authenticated MySQL users. Database triggers alone cannot establish the identity of the person using a shared database credential. For deployment beyond the course demonstration, use a least-privilege service account, a persistent secret, HTTPS, and secure credential management.

## Current Limitations

- Invoice generation and notification refresh are invoked by the application; no independent scheduled MySQL Event is installed by the current schema runner.
- Prorating is supported when invoices are generated, but an invoice already issued before early lease termination is not automatically recalculated by rerunning the generation procedure.
- Listing terms and agent assignment are restricted after transaction history exists. Legal ownership transfer is not implemented.
- Sale offers are created through authorized Admin/Agent workflows rather than direct buyer submission.
- The database guards enforce compatible property subtypes, but the UI transaction is responsible for creating a complete property profile; direct SQL can create an incomplete parent record.
- The web interface is intended for a course demonstration, not a production-ready real estate or payment platform.

## References

- Elmasri, R. and Navathe, S. B., *Fundamentals of Database Systems* — EER modeling, relational mapping, and normalization.
- [MySQL 8.0 Reference Manual](https://dev.mysql.com/doc/refman/8.0/en/)
- [Flask Documentation](https://flask.palletsprojects.com/)
- [PyMySQL Documentation](https://pymysql.readthedocs.io/)
- Project database report and diagrams in [`report/`](report/).

---

**REIMS — Database Course Project | Hiền, Đạt, Kha**
