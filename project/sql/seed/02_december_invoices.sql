-- Add up to five missing rental invoices for December 2026.
-- Run after 2026-12-01, after schema objects and seed/01_data4000.sql are installed.
-- Then post up to five matching rent receipts for invoices that still have a balance.
-- Safe to rerun: existing invoices are left unchanged and reference codes prevent duplicate receipts.
USE reims_db;

INSERT INTO rental_invoice
    (lease_id, period_start, period_end, issue_date, due_date, amount_due)
SELECT l.lease_id,
       GREATEST(l.start_date, DATE '2026-12-01') AS period_start,
       LEAST(COALESCE(l.terminated_at, l.end_date), LAST_DAY(DATE '2026-12-01')) AS period_end,
       GREATEST(l.start_date, DATE '2026-12-01') AS issue_date,
       LEAST(
           LEAST(COALESCE(l.terminated_at, l.end_date), LAST_DAY(DATE '2026-12-01')),
           GREATEST(
               GREATEST(l.start_date, DATE '2026-12-01'),
               DATE_ADD(
                   DATE '2026-12-01',
                   INTERVAL (LEAST(l.payment_day, DAY(LAST_DAY(DATE '2026-12-01'))) - 1) DAY
               )
           )
       ) AS due_date,
       ROUND(
           l.monthly_rent * (
               DATEDIFF(
                   LEAST(COALESCE(l.terminated_at, l.end_date), LAST_DAY(DATE '2026-12-01')),
                   GREATEST(l.start_date, DATE '2026-12-01')
               ) + 1
           ) / DAY(LAST_DAY(DATE '2026-12-01')),
           2
       ) AS amount_due
FROM lease l
WHERE l.status = 'ACTIVE'
  AND l.start_date <= LAST_DAY(DATE '2026-12-01')
  AND l.end_date >= DATE '2026-12-01'
  AND NOT EXISTS (
      SELECT 1
      FROM rental_invoice existing_invoice
      WHERE existing_invoice.lease_id = l.lease_id
        AND existing_invoice.period_start = GREATEST(l.start_date, DATE '2026-12-01')
        AND existing_invoice.status = 'ISSUED'
  )
ORDER BY l.lease_id
LIMIT 5
ON DUPLICATE KEY UPDATE invoice_id = invoice_id;

-- Materialize candidates first. Payment triggers lock/update lease and invoice;
-- selecting directly from either table in INSERT ... SELECT can raise MySQL 1442.
DROP TEMPORARY TABLE IF EXISTS tmp_december_payment_seed;
CREATE TEMPORARY TABLE tmp_december_payment_seed (
    lease_id BIGINT UNSIGNED NOT NULL,
    invoice_id BIGINT UNSIGNED NOT NULL,
    payment_date DATE NOT NULL,
    amount DECIMAL(15,2) NOT NULL,
    reference_code VARCHAR(80) NOT NULL,
    idempotency_key CHAR(36) NOT NULL
);

INSERT INTO tmp_december_payment_seed
    (lease_id, invoice_id, payment_date, amount, reference_code, idempotency_key)
SELECT i.lease_id, i.invoice_id, CURRENT_DATE, i.amount_due - i.amount_paid,
       CONCAT('REIMS-DEC2026-INVOICE-', i.invoice_id), UUID()
FROM rental_invoice i
JOIN lease l ON l.lease_id = i.lease_id
WHERE i.period_start >= DATE '2026-12-01'
  AND i.period_start < DATE '2027-01-01'
  AND i.status = 'ISSUED'
  AND i.amount_paid < i.amount_due
  AND l.status IN ('ACTIVE', 'EXPIRED', 'TERMINATED')
  AND i.issue_date <= CURRENT_DATE
  AND CURRENT_DATE <= DATE '2026-12-31'
  AND NOT EXISTS (
      SELECT 1 FROM payment existing_payment
      WHERE existing_payment.reference_code = CONCAT('REIMS-DEC2026-INVOICE-', i.invoice_id)
  )
ORDER BY i.invoice_id
LIMIT 5;

INSERT INTO payment
    (lease_id, invoice_id, payment_date, amount, payment_type, payment_method,
     reference_code, idempotency_key, status)
SELECT lease_id, invoice_id, payment_date, amount, 'RENT', 'BANK_TRANSFER',
       reference_code, idempotency_key, 'POSTED'
FROM tmp_december_payment_seed
ON DUPLICATE KEY UPDATE payment_id = payment_id;

DROP TEMPORARY TABLE IF EXISTS tmp_december_payment_seed;

-- Review the December invoices and the demo receipts posted by this file.
SELECT i.invoice_id, i.lease_id, i.period_start, i.period_end, i.issue_date,
       i.due_date, i.amount_due, i.amount_paid, i.status AS invoice_status,
       p.payment_id, p.payment_date, p.amount AS payment_amount, p.reference_code
FROM rental_invoice i
LEFT JOIN payment p ON p.invoice_id = i.invoice_id
   AND p.reference_code = CONCAT('REIMS-DEC2026-INVOICE-', i.invoice_id)
WHERE i.period_start >= DATE '2026-12-01'
  AND i.period_start < DATE '2027-01-01'
ORDER BY i.lease_id, i.invoice_id;
