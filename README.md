# Online Retail II - PostgreSQL Data Cleaning Pipeline

Source of Online Retail II: https://archive.ics.uci.edu/dataset/502/online+retail+ii

## What the pipeline does:

### Type casting and basic normalization of strings:

- Casting `unit_price` to `NUMERIC` by replacing commas with periods

- Casting `invoice_date` to `TIMESTAMP`

- Removing extra spaces in the `description` and `stock_code` columns

- Data audit prior to cleaning

### Deduplication and removal of non-target rows:
- Transfer to a cleaning table and remove rows that are exact duplicates
- Remove rows with negative quantities that are not returns (warehouse operations)
- Remove records with non-product/technical stock_codes
- Removal of records where the description indicates a non-product/technical operation
- Removal of records where the product has no price listed anywhere in the table
### Reconstruction and anomalies:
- Standardizing the `description` field based on the `stock_code` mode
- Records missing a price were assigned the median price for their `stock_code`
- Price outliers were removed (IQR * 3 and three times deviation from Q1/Q3, depending on the direction of the outlier)
- Order pairs were removed where an abnormally large quantity of a product was purchased for a given order, followed by its return
- Returns were removed if no previous record was found showing the same customer purchasing that product
- Second round of deduplication

### Re-audit of data after cleaning and summary of losses


## Important clarifications


- Entries of the type (x rows deleted) indicate the number of rows deleted in a specific iteration; for the final report, use the numbers from the loss summary

- Anonymous orders are excluded from `refund_without_order`, `quantity_IQR`, and `running_sum`: in the first two cases, because it is impossible to determine whether the return was made by that specific anonymous customer; in the latter case, because all NULL values in the `customer_id` column are aggregated into a single cumulative total, which is meaningless.