-- Database-level role/profile consistency for login accounts.
USE reims_db;
DELIMITER $$

DROP TRIGGER IF EXISTS trg_account_role_insert$$
CREATE TRIGGER trg_account_role_insert
BEFORE INSERT ON user_account
FOR EACH ROW
BEGIN
    IF (NEW.actor_role = 'ADMIN' AND NEW.person_id IS NOT NULL)
       OR (NEW.actor_role <> 'ADMIN' AND NEW.person_id IS NULL) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Admin accounts must not link a person; other accounts must link one';
    ELSEIF NEW.actor_role = 'AGENT' AND (
        NOT EXISTS (SELECT 1 FROM agent WHERE person_id = NEW.person_id)
        OR EXISTS (SELECT 1 FROM owner WHERE person_id = NEW.person_id)
        OR EXISTS (SELECT 1 FROM tenant WHERE person_id = NEW.person_id)
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Agent accounts require an Agent-only profile';
    ELSEIF NEW.actor_role = 'OWNER' AND (
        NOT EXISTS (SELECT 1 FROM owner WHERE person_id = NEW.person_id)
        OR EXISTS (SELECT 1 FROM agent WHERE person_id = NEW.person_id)
        OR EXISTS (SELECT 1 FROM tenant WHERE person_id = NEW.person_id)
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Owner accounts require an Owner-only profile';
    ELSEIF NEW.actor_role = 'TENANT_BUYER' AND (
        NOT EXISTS (SELECT 1 FROM tenant WHERE person_id = NEW.person_id)
        OR EXISTS (SELECT 1 FROM owner WHERE person_id = NEW.person_id)
        OR EXISTS (SELECT 1 FROM agent WHERE person_id = NEW.person_id)
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Tenant/Buyer accounts require a Tenant-only profile';
    END IF;
END$$

DROP TRIGGER IF EXISTS trg_account_role_update$$
CREATE TRIGGER trg_account_role_update
BEFORE UPDATE ON user_account
FOR EACH ROW
BEGIN
    IF NEW.actor_role <> OLD.actor_role OR NOT (NEW.person_id <=> OLD.person_id) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Account role and linked person are immutable; create a replacement account instead';
    END IF;
    IF OLD.actor_role = 'ADMIN' AND OLD.is_active = TRUE
       AND (NEW.is_active = FALSE OR NEW.actor_role <> 'ADMIN')
       AND (SELECT COUNT(*) FROM user_account WHERE actor_role='ADMIN' AND is_active=TRUE) <= 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The last active Admin account cannot be disabled';
    END IF;
    IF (NEW.actor_role = 'ADMIN' AND NEW.person_id IS NOT NULL)
       OR (NEW.actor_role <> 'ADMIN' AND NEW.person_id IS NULL) THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Admin accounts must not link a person; other accounts must link one';
    ELSEIF NEW.actor_role = 'AGENT' AND (
        NOT EXISTS (SELECT 1 FROM agent WHERE person_id = NEW.person_id)
        OR EXISTS (SELECT 1 FROM owner WHERE person_id = NEW.person_id)
        OR EXISTS (SELECT 1 FROM tenant WHERE person_id = NEW.person_id)
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Agent accounts require an Agent-only profile';
    ELSEIF NEW.actor_role = 'OWNER' AND (
        NOT EXISTS (SELECT 1 FROM owner WHERE person_id = NEW.person_id)
        OR EXISTS (SELECT 1 FROM agent WHERE person_id = NEW.person_id)
        OR EXISTS (SELECT 1 FROM tenant WHERE person_id = NEW.person_id)
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Owner accounts require an Owner-only profile';
    ELSEIF NEW.actor_role = 'TENANT_BUYER' AND (
        NOT EXISTS (SELECT 1 FROM tenant WHERE person_id = NEW.person_id)
        OR EXISTS (SELECT 1 FROM owner WHERE person_id = NEW.person_id)
        OR EXISTS (SELECT 1 FROM agent WHERE person_id = NEW.person_id)
    ) THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Tenant/Buyer accounts require a Tenant-only profile';
    END IF;
END$$

DROP TRIGGER IF EXISTS trg_account_admin_no_delete$$
CREATE TRIGGER trg_account_admin_no_delete
BEFORE DELETE ON user_account
FOR EACH ROW
BEGIN
    IF OLD.actor_role='ADMIN' AND OLD.is_active=TRUE
       AND (SELECT COUNT(*) FROM user_account WHERE actor_role='ADMIN' AND is_active=TRUE) <= 1 THEN
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'The last active Admin account cannot be deleted';
    END IF;
END$$
DELIMITER ;
