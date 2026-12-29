-- ===========================================================================================================================
-- Convert unit_price to the NUMERIC type and dates to the ISO 8601 format (with a space instead of “T” before the time)
-- Removing extra spaces in stock_code and description
-- ===========================================================================================================================

ALTER TABLE raw_retail
ALTER COLUMN unit_price TYPE NUMERIC
USING REGEXP_REPLACE(unit_price, ',', '.')::NUMERIC
;

ALTER TABLE raw_retail
ALTER COLUMN invoice_date TYPE TIMESTAMP
USING TO_TIMESTAMP(invoice_date, 'DD.MM.YYYY HH24:MI')::TIMESTAMP
;

UPDATE raw_retail
SET description = TRIM(REGEXP_REPLACE(description, '\s{1,}', ' ', 'g'))
;

UPDATE raw_retail
SET stock_code = TRIM(stock_code)
;

-- ===========================================================================================================================
-- Raw table quality check
-- ===========================================================================================================================

SELECT
    'negative_quantity_without_refund' AS problem,
    COUNT(*) AS violations
FROM raw_retail
WHERE invoice_no NOT LIKE 'C%' AND quantity < 0

UNION ALL

SELECT
    'zero_price',
    COUNT(*)
FROM raw_retail
WHERE unit_price = 0

UNION ALL

SELECT
    'wrong_stock_code',
    COUNT(*)
FROM raw_retail
WHERE stock_code !~* '^[0-9]{5}[A-Z]{0,}$'

UNION ALL

SELECT
    'refund_with_positive_quantity',
    COUNT(*)
FROM raw_retail
WHERE invoice_no LIKE 'C%' AND quantity > 0

UNION ALL

SELECT
    'wrong_invoiceno',
    COUNT(*)
FROM raw_retail
WHERE invoice_no !~ '(C[0-9]{6}|[0-9]{6})'

UNION ALL

SELECT
    'negative_price',
    COUNT(*)
FROM raw_retail
WHERE unit_price < 0

UNION ALL

SELECT
    'refund_without_order',
    COUNT(*)
FROM raw_retail t1
WHERE
    invoice_no LIKE 'C%'
    AND
    t1.customer_id IS NOT NULL
    AND 
    NOT EXISTS (
      SELECT 1
      FROM raw_retail t0
      WHERE t0.invoice_no NOT LIKE 'C%'
        AND t0.customer_id IS NOT NULL
        AND t0.invoice_date <= t1.invoice_date
        AND t0.customer_id = t1.customer_id
        AND t0.stock_code = t1.stock_code
  )

UNION ALL

SELECT
    'negative_running_sum',
    COUNT(*)
FROM(
    SELECT
        customer_id,
        SUM(unit_price*quantity) OVER (PARTITION BY customer_id ORDER BY invoice_date) AS running_sum
    FROM raw_retail
    WHERE customer_id IS NOT NULL
    )
WHERE running_sum < 0

UNION ALL

SELECT
    'stock_code_without_any_price',
    COUNT(*)
FROM(
    SELECT DISTINCT
        stock_code
    FROM raw_retail t1
    WHERE unit_price = 0 AND NOT EXISTS(SELECT 1 FROM raw_retail t0 WHERE t0.stock_code = t1.stock_code AND t0.unit_price != 0)
) 

UNION ALL

SELECT
    'stock_code_without_any_description',
    COUNT(*)
FROM(
    SELECT DISTINCT
        stock_code
    FROM raw_retail t1
    WHERE NOT EXISTS(SELECT 1 FROM raw_retail t0 WHERE t0.stock_code = t1.stock_code AND t0.description IS NOT NULL)
)

UNION ALL

SELECT
    'full_duplicate',
    COALESCE(SUM(cnt-1), 0)
FROM(SELECT
        COUNT(*) AS cnt
    FROM raw_retail
    GROUP BY invoice_no, stock_code, description, quantity, invoice_date, unit_price, customer_id, country
    HAVING COUNT(*) > 1
    )
;

-- ===========================================================================================================================
-- Transfer to a table for cleaning, removing exact duplicates (34_335 rows deleted)
-- ===========================================================================================================================

CREATE TABLE cleaned_retail AS 
SELECT DISTINCT * FROM raw_retail
;

-- ===========================================================================================================================
-- Remove rows with negative quantities that are not refunds (3_393 rows deleted)
-- All of these are warehouse operations (transfers, write-offs, damage, loss, inventory adjustments)
-- ===========================================================================================================================

DELETE FROM cleaned_retail
WHERE 
    invoice_no NOT LIKE 'C%'
    AND
    quantity < 0
;

-- ===========================================================================================================================
-- We iterate through all the stock_codes until we find them all (5_949 rows deleted)
-- Then we remove the ones that are not suitable for analysis 
-- ===========================================================================================================================

SELECT DISTINCT
    LOWER(TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')))
FROM cleaned_retail
WHERE
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^[0-9]{5}$' -- RIGTH STOCK CODES
    AND
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^[0-9]{5}[A-Z]{1,}$' -- STOCK CODES WITH LETTERS AT THE END (They turned out to be correct; they indicate a variation of the product)
    AND
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^dcgs' -- DCGS STOCK CODES
    AND
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^gift' -- GIFT STOCK CODES
    AND
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^test' -- TEST STOCK CODES
    AND
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^adjust' -- ADJUST STOCK CODES
    AND
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^m$' -- MANUAL STOCK CODES
    AND
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^amazonfee$' -- AMAZONFEE STOCK CODES
    AND
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^post$' -- POST STOCK CODES
    AND
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^pads$' -- PADS STOCK CODES
    AND
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^b$' -- B STOCK CODES   
    AND
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^s$' -- S STOCK CODES   
    AND
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^d$' -- D STOCK CODES       
    AND
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^cruk$' -- CRUK STOCK CODES 
    AND
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^bank charges$' -- BANK CHARGES STOCK CODES
    AND
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^c2$' -- C2 STOCK CODES     
    AND
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^dot$' -- DOT STOCK CODES    
    AND
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) !~* '^sp' -- SP STOCK CODES

;

DELETE FROM cleaned_retail
WHERE
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) ~* '^dcgs' -- DCGS STOCK CODES
    OR
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) ~* '^gift' -- GIFT STOCK CODES
    OR
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) ~* '^test' -- TEST STOCK CODES
    OR
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) ~* '^adjust' -- ADJUST STOCK CODES
    OR
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) ~* '^m$' -- MANUAL STOCK CODES
    OR
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) ~* '^amazonfee$' -- AMAZONFEE STOCK CODES
    OR
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) ~* '^post$' -- POST STOCK CODES
    OR
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) ~* '^pads$' -- PADS STOCK CODES
    OR
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) ~* '^b$' -- B STOCK CODES   
    OR
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) ~* '^s$' -- S STOCK CODES   
    OR
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) ~* '^d$' -- D STOCK CODES       
    OR
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) ~* '^cruk$' -- CRUK STOCK CODES 
    OR
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) ~* '^bank charges$' -- BANK CHARGES STOCK CODES
    OR
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) ~* '^c2$' -- C2 STOCK CODES     
    OR
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) ~* '^dot$' -- DOT STOCK CODES    
    OR
    TRIM(REGEXP_REPLACE(stock_code, ' {2,}', ' ', 'g')) ~* '^sp' -- SP STOCK CODES
;

-- ===========================================================================================================================
-- We search for and delete records in which the description corresponds to incorrect product groups (1 row deleted)
-- ===========================================================================================================================

DELETE FROM cleaned_retail
WHERE description IN 
('KID''S CHALKBOARD/EASEL',
 'DOTCOM POSTAGE', 
 'CARRIAGE', 
 'Bank Charges', 
 'CRUK Commission', 
 'Discount',
 'SAMPLES',
 'Adjust bad debt',
 'PADS TO MATCH ALL CUSHIONS',
 'POSTAGE',
 'AMAZON FEE',
 'Manual',
 'M',
 'This is a test product',
 'This is a test product.'
)
OR description ILIKE 'Adjustment by%'
OR description ILIKE 'Dotcomgiftshop Gift Voucher%'
;

-- ===========================================================================================================================
-- Looking for descriptions that indicate operations that are not subject to analysis (233 rows deleted)
-- Remove rows with these descriptions
-- ===========================================================================================================================

SELECT DISTINCT description FROM cleaned_retail
;
DELETE FROM cleaned_retail
WHERE LOWER(description) IN
	(
    'sold as a/b',
    'tk maxx mix up with pink',
    'website fixed',
    'wrong invc',
    'wrongly coded 20713',
    'wrongly coded 23343',
    'wrongly marked',
    'wrongly marked 23343',
    'wrongly sold (22719) barcode',
    'rcvd be air temp fix for dotcom sit',
    'rust fixed',
    'sale error',
    'mailout',
    'mailout addition',
    'marked as 23343',
    'michel oops',
    'on cargo order',
    'fba',
    'for online retail orders',
    'found',
    'found again',
    'found box',
    'found in w/hse',
    'had been put aside.',
    'had been put aside',
    'incorrectly credited c550456 see 47',
    'john lewis',
    'dotcom email',
    'dotcomstock',
    'eurobargain invc/credit',
    'debenhams',
    'did a credit and did not tick ret',
    'came coded as 20713',
    'check?',
    '?sold individually?',
    '22719',
    'add stock to allocate online orders',
    'alan hodge cant mamage this section',
    'allocate stock for dotcom orders ta',
    'returned',
    'test',
    'amendment',
    'temp',
    'check',
    'checked',
    'damaged',
    '?',
    'did a credit and did not tick ret',
	'dotcomgiftshop gift voucher £100.00',
	'lighthouse trading zero invc incorr',
	'next day carriage',
	'had been put aside.'
	)
;

-- ===========================================================================================================================
-- Removing rows that contain a product code for which it is impossible to set a price (66 rows)
-- ===========================================================================================================================

DELETE FROM cleaned_retail t1
WHERE 
    unit_price = 0
    AND
    NOT EXISTS(
        SELECT 1 FROM cleaned_retail t0
        WHERE t1.stock_code = t0.stock_code AND t0.unit_price != 0
    )
;

-- ===========================================================================================================================
-- Сhanging the description of each product to the one that appears most frequently for that item
-- ===========================================================================================================================

WITH moda AS(
    SELECT
        stock_code,
        MODE() WITHIN GROUP(ORDER BY description) AS mode_desc
    FROM cleaned_retail
    GROUP BY stock_code
)

UPDATE cleaned_retail r
SET description = mode_desc
FROM moda m
WHERE r.stock_code = m.stock_code
;

-- ===========================================================================================================================
-- Restoring prices for lines that lack them
-- ===========================================================================================================================

WITH median AS(
    SELECT
        stock_code,
        PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY unit_price) AS median_price
    FROM cleaned_retail
    WHERE unit_price != 0
    GROUP BY stock_code
)
UPDATE cleaned_retail r
SET unit_price = median_price
FROM median m
WHERE r.unit_price = 0 AND r.stock_code = m.stock_code

;

-- ===========================================================================================================================
-- We remove outliers from the IQR based on prices that fall outside the range of seasonality or discounts  (492 rows deleted)
-- (prices that differ by three or more times from the median and fall outside the IQR range with a coefficient of 3)
-- ===========================================================================================================================

WITH IQR AS(
    SELECT
        stock_code,
        PERCENTILE_CONT(0.25) WITHIN GROUP(ORDER BY unit_price) AS Q1,
        PERCENTILE_CONT(0.75) WITHIN GROUP(ORDER BY unit_price) AS Q3
    FROM cleaned_retail
    WHERE unit_price != 0
    GROUP BY stock_code
    HAVING PERCENTILE_CONT(0.25) WITHIN GROUP(ORDER BY unit_price) != PERCENTILE_CONT(0.75) WITHIN GROUP(ORDER BY unit_price)
),

outliners AS(
SELECT
    invoice_no,
    invoice_date,
    t1.stock_code,
    quantity,
    unit_price,
    Q1,
    Q3,
    customer_id,
    CASE
        WHEN unit_price > (Q3 + 3 * (Q3-Q1))
            THEN unit_price / Q3
        WHEN unit_price < (Q1 - 3 * (Q3-Q1))
            THEN Q1 / unit_price
    END AS differenc
FROM cleaned_retail t1
JOIN IQR
    ON t1.stock_code = IQR.stock_code
WHERE
    unit_price != 0
    AND
    (unit_price > (Q3 + 3 * (Q3-Q1)) OR unit_price < (Q1 - 3 * (Q3-Q1)))
    AND
    (CASE
        WHEN unit_price > (Q3 + 3 * (Q3-Q1))
            THEN unit_price / Q3
        WHEN unit_price < (Q1 - 3 * (Q3-Q1))
            THEN Q1 / unit_price
    END > 3)
)

DELETE FROM cleaned_retail t1
WHERE EXISTS(
    SELECT 1 FROM outliners t0
    WHERE
        t1.invoice_no = t0.invoice_no
        AND
        t1.invoice_date = t0.invoice_date
        AND 
        t1.quantity = t0.quantity
        AND
        t1.unit_price = t0.unit_price
        AND
        t1.customer_id = t0.customer_id
        AND
        t1.stock_code = t0.stock_code
)
;

-- ===========================================================================================================================
--  Remove lines with an unusual quantity for this order that were later returned in full (2_231 rows deleted)
-- ===========================================================================================================================

WITH IQR AS(
    SELECT
        stock_code,
        PERCENTILE_CONT(0.25) WITHIN GROUP(ORDER BY quantity) AS Q1,
        PERCENTILE_CONT(0.50) WITHIN GROUP(ORDER BY quantity) AS Q2,
        PERCENTILE_CONT(0.75) WITHIN GROUP(ORDER BY quantity) AS Q3
    FROM cleaned_retail
    GROUP BY stock_code
),

outliners AS(
SELECT
    invoice_no,
    t1.stock_code,
    description,
    quantity,
    invoice_date,
    Q1,
    Q3,
    customer_id,
    ABS(quantity / Q2) AS diffrenc
FROM cleaned_retail t1
JOIN IQR
    ON t1.stock_code = IQR.stock_code
WHERE 
    (quantity > (Q3 + 3 * (Q3-Q1)) OR quantity < (Q1 - 3 * (Q3-Q1)))
),

refund_after_outliner AS(
    SELECT
    invoice_no,
    stock_code,
    quantity,
    customer_id,
    invoice_date
FROM outliners t1
WHERE
    customer_id IS NOT NULL
    AND
    EXISTS(
        SELECT 1 
        FROM outliners t0 
        WHERE
            t0.customer_id IS NOT NULL
            AND
            t1.stock_code = t0.stock_code 
            AND 
            t1.customer_id = t0.customer_id
            AND
            t1.quantity = -t0.quantity
            AND
            CASE
                WHEN t0.invoice_no LIKE 'C%'
                    THEN t0.invoice_date > t1.invoice_date
                ELSE
                    t0.invoice_date < t1.invoice_date
            END
        )
)



DELETE FROM cleaned_retail t1
WHERE EXISTS(
    SELECT 1 FROM refund_after_outliner t0
    WHERE
        t1.customer_id IS NOT NULL
        AND
        t1.invoice_no = t0.invoice_no
        AND
        t1.stock_code = t0.stock_code
        AND
        t1.quantity = t0.quantity
        AND
        t1.customer_id = t0.customer_id
        AND
        t1.invoice_date = t0.invoice_date
);

-- ===========================================================================================================================
-- Remove rows that contain returns of items that this user did not purchase (1_553 rows deleted)
-- ===========================================================================================================================


DELETE FROM cleaned_retail t1
WHERE
    invoice_no LIKE 'C%'
    AND
    t1.customer_id IS NOT NULL
    AND
    NOT EXISTS(
    SELECT 1
    FROM cleaned_retail t0
    WHERE
        t0.customer_id IS NOT NULL
        AND
        t0.invoice_no NOT LIKE 'C%'
        AND
        t0.invoice_date <= t1.invoice_date
        AND
        t0.customer_id = t1.customer_id
        AND
        t0.stock_code = t1.stock_code
    )
;


-- ===========================================================================================================================
--  Removing complete duplicates again (8 rows deleted)
-- ===========================================================================================================================

WITH rwn AS(
SELECT
    ctid,
    ROW_NUMBER() OVER(PARTITION BY t ORDER BY ctid) AS rn
FROM cleaned_retail t
)

DELETE FROM cleaned_retail c
USING rwn r
WHERE r.ctid = c.ctid AND r.rn > 1
;

-- ===========================================================================================================================
--  Checking Data Quality
-- ===========================================================================================================================

SELECT
    'negative_quantity_without_refund' AS problem,
    COUNT(*) AS violations
FROM cleaned_retail
WHERE invoice_no NOT LIKE 'C%' AND quantity < 0

UNION ALL

SELECT
    'zero_price',
    COUNT(*)
FROM cleaned_retail
WHERE unit_price = 0

UNION ALL

SELECT
    'wrong_stock_code',
    COUNT(*)
FROM cleaned_retail
WHERE stock_code !~* '^[0-9]{5}[A-Z]{0,}$'

UNION ALL

SELECT
    'refund_with_positive_quantity',
    COUNT(*)
FROM cleaned_retail
WHERE invoice_no LIKE 'C%' AND quantity > 0

UNION ALL

SELECT
    'wrong_invoiceno',
    COUNT(*)
FROM cleaned_retail
WHERE invoice_no !~ '(C[0-9]{6}|[0-9]{6})'

UNION ALL

SELECT
    'negative_price',
    COUNT(*)
FROM cleaned_retail
WHERE unit_price < 0

UNION ALL

SELECT
    'refund_without_order',
    COUNT(*)
FROM cleaned_retail t1
WHERE 
    invoice_no LIKE 'C%'
    AND
    t1.customer_id IS NOT NULL
    AND 
    NOT EXISTS (
      SELECT 1
      FROM cleaned_retail t0
      WHERE t0.invoice_no NOT LIKE 'C%'
        AND t0.customer_id IS NOT NULL
        AND t0.invoice_date <= t1.invoice_date
        AND t0.customer_id = t1.customer_id
        AND t0.stock_code = t1.stock_code
  )

UNION ALL

SELECT
    'negative_running_sum',
    COUNT(*)
FROM(
    SELECT
        customer_id,
        SUM(unit_price*quantity) OVER (PARTITION BY customer_id ORDER BY invoice_date) AS running_sum
    FROM cleaned_retail
    WHERE customer_id IS NOT NULL
    )
WHERE running_sum < 0

UNION ALL

SELECT
    'stock_code_without_any_price',
    COUNT(*)
FROM(
    SELECT DISTINCT
        stock_code
    FROM cleaned_retail t1
    WHERE unit_price = 0 AND NOT EXISTS(SELECT 1 FROM cleaned_retail t0 WHERE t0.stock_code = t1.stock_code AND t0.unit_price != 0)
) 

UNION ALL

SELECT
    'stock_code_without_any_description',
    COUNT(*)
FROM(
    SELECT DISTINCT
        stock_code
    FROM cleaned_retail t1
    WHERE NOT EXISTS(SELECT 1 FROM cleaned_retail t0 WHERE t0.stock_code = t1.stock_code AND t0.description IS NOT NULL)
)

UNION ALL

SELECT
    'full_duplicate',
    COALESCE(SUM(cnt-1), 0)
FROM(SELECT
        COUNT(*) AS cnt
    FROM cleaned_retail
    GROUP BY invoice_no, stock_code, description, quantity, invoice_date, unit_price, customer_id, country
    HAVING COUNT(*) > 1
    )
;


-- ===========================================================================================================================
--  How much data has been deleted?
-- ===========================================================================================================================

SELECT
    'rows' AS metric,
    (SELECT COUNT(*) FROM raw_retail) AS before,
    (SELECT COUNT(*) FROM cleaned_retail) AS after,
    (SELECT COUNT(*) FROM raw_retail) - (SELECT COUNT(*) FROM cleaned_retail) AS difference

UNION ALL

SELECT
    'unique_stock_code',
    (SELECT COUNT(DISTINCT stock_code) FROM raw_retail),
    (SELECT COUNT(DISTINCT stock_code) FROM cleaned_retail),
    (SELECT COUNT(DISTINCT stock_code) FROM raw_retail) - (SELECT COUNT(DISTINCT stock_code) FROM cleaned_retail)

UNION ALL

SELECT
    'unique_customer_id',
    (SELECT COUNT(DISTINCT customer_id) FROM raw_retail),
    (SELECT COUNT(DISTINCT customer_id) FROM cleaned_retail),
    (SELECT COUNT(DISTINCT customer_id) FROM raw_retail) - (SELECT COUNT(DISTINCT customer_id) FROM cleaned_retail)

UNION ALL

SELECT
    'total_sum',
    (SELECT SUM(unit_price*quantity) FROM raw_retail),
    (SELECT SUM(unit_price*quantity) FROM cleaned_retail),
    (SELECT SUM(unit_price*quantity) FROM raw_retail) - (SELECT SUM(unit_price*quantity) FROM cleaned_retail)