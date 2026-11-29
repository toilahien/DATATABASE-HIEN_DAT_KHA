-- Property lifecycle is derived from leases, maintenance, and completed sales.
USE reims_db;
DELIMITER $$

DROP TRIGGER IF EXISTS trg_property_guard_insert$$
CREATE TRIGGER trg_property_guard_insert
BEFORE INSERT ON property
FOR EACH ROW
BEGIN
    IF NEW.status <> 'AVAILABLE' THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'New properties must start as AVAILABLE';
    END IF;
END$$

DROP TRIGGER IF EXISTS trg_property_guard_update$$
CREATE TRIGGER trg_property_guard_update
BEFORE UPDATE ON property
FOR EACH ROW
BEGIN
    IF NEW.property_type <> OLD.property_type THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Property type cannot be changed after creation';
    END IF;

    IF (NEW.listing_type <> OLD.listing_type OR NEW.owner_id <> OLD.owner_id OR NEW.agent_id <> OLD.agent_id)
       AND COALESCE(@reims_property_admin_update, 0) <> 1 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Listing, Owner, and Agent changes must use the validated property procedures';
    END IF;

    IF NEW.owner_id <> OLD.owner_id THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Owner transfer is not supported by this project schema';
    END IF;

    IF (NEW.asking_price <> OLD.asking_price OR NEW.listing_type <> OLD.listing_type
        OR NEW.agent_id <> OLD.agent_id)
       AND (EXISTS (SELECT 1 FROM lease WHERE property_id=OLD.property_id)
            OR EXISTS (SELECT 1 FROM sale_transaction WHERE property_id=OLD.property_id)) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Listing terms and Agent assignment are immutable after transaction history exists';
    END IF;

    IF NEW.status <> OLD.status AND COALESCE(@reims_property_sync, 0) <> 1 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Property status is managed by approved lease, sale, and maintenance workflows';
    END IF;

    IF NEW.status <> OLD.status THEN
        IF NEW.status='SOLD' AND NOT EXISTS (SELECT 1 FROM sale_transaction WHERE property_id=OLD.property_id AND status='CLOSED') THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A property can be SOLD only after a sale is CLOSED';
        ELSEIF NEW.status='LEASED' AND (
            NOT EXISTS (SELECT 1 FROM lease WHERE property_id=OLD.property_id AND status='ACTIVE')
            OR EXISTS (SELECT 1 FROM maintenance_request m JOIN lease l ON l.lease_id=m.lease_id
                       WHERE l.property_id=OLD.property_id AND m.status='IN_PROGRESS')
        ) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'A property can be LEASED only with an active lease and no active maintenance';
        ELSEIF NEW.status='UNDER_MAINTENANCE' AND NOT EXISTS (
            SELECT 1 FROM maintenance_request m JOIN lease l ON l.lease_id=m.lease_id
            WHERE l.property_id=OLD.property_id AND m.status='IN_PROGRESS'
        ) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'UNDER_MAINTENANCE requires an IN_PROGRESS request';
        ELSEIF NEW.status='AVAILABLE' AND (
            EXISTS (SELECT 1 FROM lease WHERE property_id=OLD.property_id AND status='ACTIVE')
            OR EXISTS (SELECT 1 FROM sale_transaction WHERE property_id=OLD.property_id AND status='CLOSED')
            OR EXISTS (SELECT 1 FROM maintenance_request m JOIN lease l ON l.lease_id=m.lease_id
                       WHERE l.property_id=OLD.property_id AND m.status='IN_PROGRESS')
        ) THEN
            SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Property cannot be AVAILABLE while a lease, sale, or maintenance is active';
        END IF;
    END IF;
END$$

DROP TRIGGER IF EXISTS trg_property_no_delete$$
CREATE TRIGGER trg_property_no_delete
BEFORE DELETE ON property
FOR EACH ROW
BEGIN
    IF EXISTS (SELECT 1 FROM lease WHERE property_id=OLD.property_id)
       OR EXISTS (SELECT 1 FROM sale_transaction WHERE property_id=OLD.property_id) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Property with transaction history cannot be deleted';
    END IF;
END$$
DELIMITER ;
