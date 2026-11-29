USE reims_db;

-- Q6. Tenant profiles with no effective lease (pending/rejected applications do not count).
SELECT t.person_id,p.full_name
FROM tenant t JOIN person p ON p.person_id=t.person_id
WHERE NOT EXISTS (SELECT 1 FROM lease l WHERE l.tenant_id=t.person_id
                  AND l.status IN ('ACTIVE','EXPIRED','TERMINATED'))
ORDER BY p.full_name;
