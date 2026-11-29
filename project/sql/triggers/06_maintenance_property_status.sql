-- Maintenance requests belong to leases and drive the property's derived state.
USE reims_db;
DELIMITER $$

DROP TRIGGER IF EXISTS trg_maintenance_guard_insert$$
CREATE TRIGGER trg_maintenance_guard_insert
BEFORE INSERT ON maintenance_request
FOR EACH ROW
BEGIN
    DECLARE v_lease_start DATE;
    DECLARE v_lease_end DATE;
    DECLARE v_lease_status VARCHAR(20);

    IF NEW.report_date > CURRENT_DATE THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Maintenance report date cannot be in the future';
    ELSEIF NEW.status <> 'PENDING' OR NEW.resolved_at IS NOT NULL OR NEW.actual_cost IS NOT NULL
       OR NEW.reviewed_by_account_id IS NOT NULL OR NEW.reviewed_at IS NOT NULL
       OR NEW.started_by_account_id IS NOT NULL OR NEW.started_at IS NOT NULL THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'New maintenance requests must start PENDING without review or resolution data';
    END IF;

    SELECT start_date,end_date,status
    INTO v_lease_start,v_lease_end,v_lease_status
    FROM lease WHERE lease_id=NEW.lease_id;
    IF v_lease_status IS NULL OR v_lease_status <> 'ACTIVE' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A maintenance request requires an active lease';
    ELSEIF NEW.report_date < v_lease_start OR NEW.report_date > v_lease_end THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Maintenance report date must fall within the lease term';
    END IF;
END$$

DROP TRIGGER IF EXISTS trg_maintenance_guard_update$$
CREATE TRIGGER trg_maintenance_guard_update
BEFORE UPDATE ON maintenance_request
FOR EACH ROW
BEGIN
    IF NEW.request_id <> OLD.request_id OR NEW.lease_id <> OLD.lease_id
       OR NEW.description <> OLD.description OR NEW.report_date <> OLD.report_date THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Maintenance identity and reported issue are immutable';
    END IF;

    IF NEW.status = OLD.status THEN
        IF NOT (NEW.estimated_cost <=> OLD.estimated_cost)
           OR NOT (NEW.actual_cost <=> OLD.actual_cost)
           OR NOT (NEW.resolved_at <=> OLD.resolved_at)
           OR NOT (NEW.reviewed_by_account_id <=> OLD.reviewed_by_account_id)
           OR NOT (NEW.reviewed_at <=> OLD.reviewed_at)
           OR NOT (NEW.started_by_account_id <=> OLD.started_by_account_id)
           OR NOT (NEW.started_at <=> OLD.started_at) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Maintenance review and cost details change only during a status transition';
        END IF;
    ELSE
        IF NOT ((OLD.status = 'PENDING' AND NEW.status IN ('IN_PROGRESS', 'CANCELLED'))
                OR (OLD.status = 'IN_PROGRESS' AND NEW.status IN ('COMPLETED', 'CANCELLED'))) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Invalid or final maintenance status transition';
        END IF;
        IF NEW.reviewed_by_account_id IS NULL OR NEW.reviewed_at IS NULL
           OR NEW.reviewed_at > CURRENT_TIMESTAMP OR NOT EXISTS (
            SELECT 1 FROM user_account
            WHERE account_id = NEW.reviewed_by_account_id
              AND actor_role = 'ADMIN' AND is_active = TRUE
        ) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Maintenance status changes require an active Admin and valid timestamp';
        END IF;

        IF OLD.status = 'PENDING' AND NEW.status = 'IN_PROGRESS' THEN
            IF NEW.started_by_account_id IS NULL OR NEW.started_by_account_id <> NEW.reviewed_by_account_id
               OR NEW.started_at IS NULL OR NEW.started_at > CURRENT_TIMESTAMP
               OR NEW.resolved_at IS NOT NULL OR NEW.actual_cost IS NOT NULL
               OR NOT EXISTS (SELECT 1 FROM lease WHERE lease_id = NEW.lease_id AND status = 'ACTIVE') THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Starting maintenance requires an active lease and preserved Admin review details';
            END IF;
        ELSEIF OLD.status = 'PENDING' AND NEW.status = 'CANCELLED' THEN
            IF NEW.started_by_account_id IS NOT NULL OR NEW.started_at IS NOT NULL
               OR NEW.resolved_at IS NOT NULL OR NEW.actual_cost IS NOT NULL THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Unstarted maintenance cannot contain start or completion details';
            END IF;
        ELSEIF OLD.status = 'IN_PROGRESS' THEN
            IF NOT (NEW.started_by_account_id <=> OLD.started_by_account_id)
               OR NOT (NEW.started_at <=> OLD.started_at) THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Maintenance start review history cannot be rewritten';
            END IF;
            IF NEW.status = 'COMPLETED' THEN
                IF NEW.resolved_at IS NULL OR NEW.resolved_at > CURRENT_TIMESTAMP
                   OR DATE(NEW.resolved_at) < OLD.report_date OR NEW.actual_cost IS NULL THEN
                    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Completed maintenance requires actual cost and a valid resolution timestamp';
                END IF;
            ELSEIF NEW.resolved_at IS NOT NULL THEN
                SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Cancelled maintenance cannot have a completion timestamp';
            END IF;
        END IF;
    END IF;
END$$

DROP TRIGGER IF EXISTS trg_maintenance_sync_insert$$
DROP TRIGGER IF EXISTS trg_maintenance_sync_update$$
CREATE TRIGGER trg_maintenance_sync_update
AFTER UPDATE ON maintenance_request
FOR EACH ROW
BEGIN
    DECLARE v_property_id BIGINT UNSIGNED;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        SET @reims_property_sync = NULL;
        RESIGNAL;
    END;
    IF OLD.status <> NEW.status THEN
        SELECT property_id INTO v_property_id FROM lease WHERE lease_id = NEW.lease_id;
        IF NEW.status = 'IN_PROGRESS' THEN
            SET @reims_property_sync = 1;
            UPDATE property SET status = 'UNDER_MAINTENANCE' WHERE property_id = v_property_id;
            SET @reims_property_sync = NULL;
        ELSEIF OLD.status = 'IN_PROGRESS' THEN
            SET @reims_property_sync = 1;
            UPDATE property p
            SET p.status = CASE
                WHEN EXISTS (
                    SELECT 1 FROM maintenance_request m
                    JOIN lease ml ON ml.lease_id = m.lease_id
                    WHERE ml.property_id = v_property_id
                      AND m.status = 'IN_PROGRESS' AND m.request_id <> NEW.request_id
                ) THEN 'UNDER_MAINTENANCE'
                WHEN EXISTS (SELECT 1 FROM lease l WHERE l.property_id = v_property_id AND l.status = 'ACTIVE') THEN 'LEASED'
                ELSE 'AVAILABLE'
            END
            WHERE p.property_id = v_property_id;
            SET @reims_property_sync = NULL;
        END IF;
    END IF;
END$$

DROP TRIGGER IF EXISTS trg_maintenance_no_delete$$
CREATE TRIGGER trg_maintenance_no_delete
BEFORE DELETE ON maintenance_request
FOR EACH ROW
BEGIN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Maintenance history cannot be deleted';
END$$
DELIMITER ;
