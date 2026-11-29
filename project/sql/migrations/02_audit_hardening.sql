-- One-time upgrade for databases created before the audit hardening changes.
-- Back up reims_db first. Requires an active ADMIN account for legacy audit backfills.
-- Run once, then recreate triggers/views/procedures from sql/run_all.sql's object section.
-- Fresh installations should use sql/run_all.sql instead of this migration.
USE reims_db;

SET @reims_migration_admin_id := (
    SELECT MIN(account_id) FROM user_account WHERE actor_role='ADMIN' AND is_active=TRUE
);

DELIMITER $$
DROP PROCEDURE IF EXISTS sp_reims_audit_migration_preflight$$
CREATE PROCEDURE sp_reims_audit_migration_preflight()
BEGIN
    IF @reims_migration_admin_id IS NULL AND (
        EXISTS (SELECT 1 FROM lease WHERE status='TERMINATED')
        OR EXISTS (SELECT 1 FROM payment WHERE status='REVERSED')
        OR EXISTS (SELECT 1 FROM sale_transaction WHERE status IN ('APPROVED','CLOSED'))
        OR EXISTS (SELECT 1 FROM maintenance_request WHERE status IN ('IN_PROGRESS','COMPLETED'))
    ) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT='Create an active Admin account before migrating legacy workflow audit data';
    END IF;
END$$
CALL sp_reims_audit_migration_preflight()$$
DROP PROCEDURE sp_reims_audit_migration_preflight$$
DELIMITER ;

-- Temporarily remove guards so legacy rows can receive truthful-compatible defaults.
DROP TRIGGER IF EXISTS trg_lease_guard_update;
DROP TRIGGER IF EXISTS trg_maintenance_guard_update;
DROP TRIGGER IF EXISTS trg_sale_guard_update;
DROP TRIGGER IF EXISTS trg_payment_guard_update;
DROP TRIGGER IF EXISTS trg_payment_balance_update;

ALTER TABLE lease
    ADD COLUMN terminated_at DATE NULL AFTER status,
    ADD COLUMN terminated_by_account_id BIGINT UNSIGNED NULL AFTER terminated_at;
UPDATE lease
SET terminated_at=end_date,terminated_by_account_id=@reims_migration_admin_id
WHERE status='TERMINATED';
ALTER TABLE lease
    ADD CONSTRAINT chk_lease_terminated_at CHECK (
        (status='TERMINATED' AND terminated_at IS NOT NULL)
        OR (status<>'TERMINATED' AND terminated_at IS NULL)
    ),
    ADD CONSTRAINT fk_lease_terminated_by FOREIGN KEY (terminated_by_account_id)
        REFERENCES user_account(account_id) ON DELETE RESTRICT ON UPDATE RESTRICT;

ALTER TABLE rental_invoice
    ADD COLUMN active_period_start DATE GENERATED ALWAYS AS
        (CASE WHEN status='ISSUED' THEN period_start ELSE NULL END) STORED;
ALTER TABLE rental_invoice DROP INDEX uq_invoice_lease_period;
ALTER TABLE rental_invoice ADD CONSTRAINT uq_invoice_lease_period UNIQUE (lease_id,active_period_start);

ALTER TABLE payment
    ADD COLUMN reversed_at DATETIME NULL,
    ADD COLUMN reversed_by_account_id BIGINT UNSIGNED NULL,
    ADD COLUMN reversal_reason VARCHAR(255) NULL,
    ADD CONSTRAINT fk_payment_reversed_by FOREIGN KEY (reversed_by_account_id)
        REFERENCES user_account(account_id) ON DELETE RESTRICT ON UPDATE RESTRICT;
UPDATE payment
SET reversed_at=COALESCE(reversed_at,CURRENT_TIMESTAMP),
    reversed_by_account_id=@reims_migration_admin_id,
    reversal_reason=COALESCE(reversal_reason,'Legacy reversal; original reason was not recorded')
WHERE status='REVERSED';

ALTER TABLE sale_transaction
    ADD COLUMN approved_by_account_id BIGINT UNSIGNED NULL,
    ADD COLUMN approved_at DATETIME NULL,
    ADD CONSTRAINT fk_sale_approver FOREIGN KEY (approved_by_account_id)
        REFERENCES user_account(account_id) ON DELETE RESTRICT ON UPDATE RESTRICT;
UPDATE sale_transaction
SET approved_by_account_id=COALESCE(reviewed_by_account_id,@reims_migration_admin_id),
    approved_at=COALESCE(reviewed_at,TIMESTAMP(contract_date))
WHERE status IN ('APPROVED','CLOSED');

ALTER TABLE maintenance_request
    ADD COLUMN started_by_account_id BIGINT UNSIGNED NULL,
    ADD COLUMN started_at DATETIME NULL,
    ADD CONSTRAINT fk_maintenance_started_by FOREIGN KEY (started_by_account_id)
        REFERENCES user_account(account_id) ON DELETE RESTRICT ON UPDATE RESTRICT;
UPDATE maintenance_request
SET started_by_account_id=COALESCE(reviewed_by_account_id,@reims_migration_admin_id),
    started_at=COALESCE(reviewed_at,TIMESTAMP(report_date))
WHERE status IN ('IN_PROGRESS','COMPLETED');
UPDATE maintenance_request
SET actual_cost=COALESCE(actual_cost,estimated_cost,0),
    resolved_at=COALESCE(resolved_at,TIMESTAMP(report_date))
WHERE status='COMPLETED';
UPDATE maintenance_request SET resolved_at=NULL WHERE status<>'COMPLETED';
ALTER TABLE maintenance_request
    ADD CONSTRAINT chk_maintenance_completion CHECK (
        (status='COMPLETED' AND resolved_at IS NOT NULL AND actual_cost IS NOT NULL)
        OR (status<>'COMPLETED' AND resolved_at IS NULL)
    );

ALTER TABLE notification
    ADD COLUMN is_resolved BOOLEAN NOT NULL DEFAULT FALSE AFTER is_read;

-- Recreate all objects after migration using the numbered files in run_all.sql:
-- triggers/01..08, views/01..03, procedures/01..03.
