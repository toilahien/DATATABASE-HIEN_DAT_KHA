USE reims_db;

-- Q18. Set @account_id to the account whose recent notifications you want to inspect.
SET @account_id = 1;
SELECT notification_id,notification_type,title,message,is_read,created_at
FROM notification
WHERE account_id=@account_id
ORDER BY created_at DESC,notification_id DESC
LIMIT 100;
