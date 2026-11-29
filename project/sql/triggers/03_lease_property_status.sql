-- Leases must be submitted pending, approved by an active Admin, then ended.
USE reims_db;
DELIMITER $$

DROP TRIGGER IF EXISTS trg_lease_guard_insert$$
CREATE TRIGGER trg_lease_guard_insert
BEFORE INSERT ON lease
FOR EACH ROW
BEGIN
    DECLARE v_property_status VARCHAR(30);
    DECLARE v_listing_type VARCHAR(20);
    DECLARE v_assigned_agent BIGINT UNSIGNED;
    DECLARE v_property_type VARCHAR(20);

    IF NEW.status <> 'PENDING' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A lease must be submitted as PENDING and approved before activation';
    END IF;
    IF NEW.reviewed_by_account_id IS NOT NULL OR NEW.reviewed_at IS NOT NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A new lease cannot contain review details';
    END IF;
    IF NEW.deposit_paid <> 0 OR NEW.terminated_at IS NOT NULL OR NEW.terminated_by_account_id IS NOT NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A new lease cannot contain a paid deposit or termination date';
    END IF;

    SELECT status, listing_type, agent_id, property_type INTO v_property_status, v_listing_type, v_assigned_agent, v_property_type
    FROM property WHERE property_id = NEW.property_id FOR UPDATE;
    IF v_property_status IS NULL OR v_property_status <> 'AVAILABLE' OR v_listing_type <> 'FOR_RENT' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'A pending lease requires an AVAILABLE rental property';
    ELSEIF NEW.agent_id <> v_assigned_agent THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Lease agent must match the property assignment';
    ELSEIF (v_property_type='RESIDENTIAL' AND NOT EXISTS (SELECT 1 FROM residential_property WHERE property_id=NEW.property_id))
       OR (v_property_type='COMMERCIAL' AND NOT EXISTS (SELECT 1 FROM commercial_property WHERE property_id=NEW.property_id)) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Property details subtype must be created before leasing';
    END IF;
END$$

DROP TRIGGER IF EXISTS trg_lease_guard_update$$
CREATE TRIGGER trg_lease_guard_update
BEFORE UPDATE ON lease
FOR EACH ROW
BEGIN
    DECLARE v_property_status VARCHAR(30);
    DECLARE v_listing_type VARCHAR(20);
    DECLARE v_assigned_agent BIGINT UNSIGNED;
    DECLARE v_property_type VARCHAR(20);

    IF NEW.start_date <> OLD.start_date OR NEW.end_date <> OLD.end_date
       OR NEW.monthly_rent <> OLD.monthly_rent OR NEW.deposit_amount <> OLD.deposit_amount
       OR NEW.payment_day <> OLD.payment_day OR NEW.property_id <> OLD.property_id
       OR NEW.tenant_id <> OLD.tenant_id OR NEW.agent_id <> OLD.agent_id THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Lease terms and parties are immutable after submission';
    END IF;
    IF NEW.deposit_paid <> OLD.deposit_paid
       AND COALESCE(@reims_payment_balance_sync, 0) <> 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Deposit balance is maintained by payment records';
    END IF;

    IF (NOT (NEW.terminated_at <=> OLD.terminated_at)
        OR NOT (NEW.terminated_by_account_id <=> OLD.terminated_by_account_id))
       AND NOT (OLD.status = 'ACTIVE' AND NEW.status = 'TERMINATED') THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Termination date can only be set when ending an active lease';
    END IF;

    IF NEW.status = OLD.status THEN
        IF NOT (NEW.reviewed_by_account_id <=> OLD.reviewed_by_account_id)
           OR NOT (NEW.reviewed_at <=> OLD.reviewed_at) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Review details change only during Admin review';
        END IF;
    ELSEIF OLD.status = 'PENDING' AND NEW.status IN ('ACTIVE', 'REJECTED', 'EXPIRED') THEN
        IF NEW.reviewed_by_account_id IS NULL OR NEW.reviewed_at IS NULL OR NOT EXISTS (
            SELECT 1 FROM user_account
            WHERE account_id = NEW.reviewed_by_account_id
              AND actor_role = 'ADMIN' AND is_active = TRUE
        ) THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Lease review requires an active Admin account and timestamp';
        END IF;

        IF NEW.status = 'ACTIVE' THEN
            SELECT status, listing_type, agent_id, property_type INTO v_property_status, v_listing_type, v_assigned_agent, v_property_type
            FROM property WHERE property_id = NEW.property_id FOR UPDATE;
            IF v_property_status IS NULL OR v_property_status <> 'AVAILABLE' OR v_listing_type <> 'FOR_RENT' THEN
                SIGNAL SQLSTATE '45000'
                    SET MESSAGE_TEXT = 'An active lease requires an AVAILABLE rental property';
            ELSEIF NEW.end_date < CURRENT_DATE THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'An expired lease cannot be activated';
            ELSEIF NEW.start_date > CURRENT_DATE THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A lease cannot become active before its start date';
            ELSEIF NEW.agent_id <> v_assigned_agent THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Lease agent must match the property assignment';
            ELSEIF (v_property_type='RESIDENTIAL' AND NOT EXISTS (SELECT 1 FROM residential_property WHERE property_id=NEW.property_id))
               OR (v_property_type='COMMERCIAL' AND NOT EXISTS (SELECT 1 FROM commercial_property WHERE property_id=NEW.property_id)) THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Property details subtype must be created before activating the lease';
            ELSEIF EXISTS (SELECT 1 FROM lease other_lease
                           WHERE other_lease.property_id=NEW.property_id
                             AND other_lease.status='PENDING' AND other_lease.lease_id<>NEW.lease_id) THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Resolve other pending lease requests for this property first';
            END IF;
        ELSEIF NEW.status = 'EXPIRED' THEN
            IF NEW.end_date >= CURRENT_DATE OR NEW.terminated_at IS NOT NULL
               OR NEW.terminated_by_account_id IS NOT NULL THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A pending lease can be marked expired only after its end date';
            END IF;
        ELSEIF NEW.terminated_at IS NOT NULL OR NEW.terminated_by_account_id IS NOT NULL THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Rejected leases cannot have a termination date';
        END IF;
    ELSEIF OLD.status = 'ACTIVE' AND NEW.status IN ('EXPIRED', 'TERMINATED') THEN
        IF NOT (NEW.reviewed_by_account_id <=> OLD.reviewed_by_account_id)
           OR NOT (NEW.reviewed_at <=> OLD.reviewed_at) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Lease review details cannot be rewritten';
        END IF;
        IF NEW.status = 'EXPIRED' THEN
            IF NEW.end_date >= CURRENT_DATE OR NEW.terminated_at IS NOT NULL THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A lease can expire only after its end date';
            END IF;
        ELSEIF NEW.terminated_at IS NULL OR NEW.terminated_at < NEW.start_date
               OR NEW.terminated_at > CURRENT_DATE OR NEW.terminated_by_account_id IS NULL
               OR NOT EXISTS (SELECT 1 FROM user_account WHERE account_id=NEW.terminated_by_account_id
                              AND actor_role='ADMIN' AND is_active=TRUE) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A terminated lease requires a valid date and active Admin';
        END IF;
    ELSE
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid lease status transition';
    END IF;
END$$

DROP TRIGGER IF EXISTS trg_lease_sync_insert$$

DROP TRIGGER IF EXISTS trg_lease_sync_update$$
CREATE TRIGGER trg_lease_sync_update
AFTER UPDATE ON lease
FOR EACH ROW
BEGIN
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET @reims_property_sync = NULL;
        RESIGNAL;
    END;
    IF OLD.status <> NEW.status THEN
        IF NEW.status = 'ACTIVE' THEN
            SET @reims_property_sync = 1;
            UPDATE property SET status = 'LEASED' WHERE property_id = NEW.property_id;
            SET @reims_property_sync = NULL;
        ELSEIF OLD.status = 'ACTIVE' THEN
            SET @reims_property_sync = 1;
            UPDATE property p
            SET p.status = CASE
                WHEN EXISTS (
                    SELECT 1 FROM maintenance_request m
                    JOIN lease ml ON ml.lease_id = m.lease_id
                    WHERE ml.property_id = NEW.property_id AND m.status = 'IN_PROGRESS'
                ) THEN 'UNDER_MAINTENANCE'
                ELSE 'AVAILABLE'
            END
            WHERE p.property_id = NEW.property_id;
            SET @reims_property_sync = NULL;
        END IF;
    END IF;
END$$

DROP TRIGGER IF EXISTS trg_lease_no_delete$$
CREATE TRIGGER trg_lease_no_delete
BEFORE DELETE ON lease
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Lease history cannot be deleted';
END$$
DELIMITER ;
