/*
===============================================================================
Stored Procedure: Load Silver Layer (Bronze -> Silver)
===============================================================================
Script Purpose:
    This stored procedure performs the ETL (Extract, Transform, Load) process to
    populate the 'silver' schema tables from the 'bronze' schema.
Actions Performed:
    - Truncates Silver tables.
    - Inserts transformed and cleansed data from Bronze into Silver tables.

Parameters:
    None.
    This stored procedure does not accept any parameters or return any values.

Usage Example:
    EXEC Silver.load_silver;
===============================================================================
*/


CREATE OR ALTER PROCEDURE silver.load_silver AS
BEGIN
   DECLARE @start_time DATETIME, @end_time DATETIME, @batch_start_time DATETIME, @batch_end_time DATETIME;
   BEGIN TRY
        SET @batch_start_time = GETDATE();
        PRINT'=======================================';
        PRINT'Loading silver Layer';
        PRINT'=======================================';

        PRINT'---------------------------------------';
        PRINT'Loading CRM Tables';
        PRINT'---------------------------------------';

		-- Loading silver.crm_cust_info
		SET @start_time = GETDATE();
		PRINT'>> Truncating Table: silver.crm_cust_info';
		TRUNCATE TABLE silver.crm_cust_info;
		PRINT'>> Inserting Date Into: silver.crm_cust_info';
		Insert into silver.crm_cust_info(
			cst_id,
			cst_key,
			cst_firstname,
			cst_lastname,
			cst_marital_status,
			cst_gndr,
			cst_create_date)
		select  
			cst_id,
		    cst_key,
		TRIM(cst_firstname)as cst_firstname,
		TRIM(cst_lastname)as cst_lastname,
		case when upper(trim(cst_marital_status)) = 'S' then 'Single'
			when upper(trim(cst_marital_status)) = 'M' then 'Married'
			else 'n/a'
		end cst_marital_status,	
		case when upper(trim(cst_gndr)) = 'F' then 'Female'
			when upper(trim(cst_gndr)) = 'M' then 'Male'
			else 'n/a'
		end cst_gndr,
		cst_create_date
		From (
		select *, ROW_NUMBER() OVER (partition by cst_id order by cst_create_date desc) as 
		flag_last
		from bronze.crm_cust_info where cst_id is not null)t where flag_last=1;
		SET @end_time= GETDATE();
        PRINT'>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) +'seconds';
        PRINT'>> ---------';

		-- Loading silver.crm_prd_info
		SET @start_time = GETDATE();
		PRINT'>> Truncating Table: silver.crm_prd_info';
		TRUNCATE TABLE silver.crm_prd_info;
		PRINT'>> Inserting Date Into: silver.crm_prd_info';
		INSERT INTO silver.crm_prd_info(
			prd_id,
			cat_id,
			prd_key,
			prd_nm ,
			prd_cost, 
			prd_line ,
			prd_start_dt,
			prd_end_dt
		)
		Select
		prd_id,
		REPLACE(SUBSTRING(prd_key, 1, 5 ), '-', '_') AS cat_id,
		SUBSTRING(prd_key, 7, lEN(prd_key)) AS prd_key,
		prd_nm,
		ISNULL(prd_cost,0) AS prd_cost, 
		CASE UPPER(TRIM(prd_line))
			 WHEN 'M' THEN 'Mountain'
			 WHEN 'R' THEN 'Road'
			 WHEN 'S' THEN 'Other Sales'
			 WHEN 'T' THEN 'Touring'
			 ELSE 'n/a'
		END AS prd_line,
		CAST(prd_start_dt AS DATE) AS prd_start_dt,
		CAST(LEAD(prd_start_dt) OVER (PARTITION BY prd_key ORDER BY prd_start_dt)-1 AS DATE)AS prd_end_dt
		FROM bronze.crm_prd_info;
		SET @end_time= GETDATE();
		PRINT'>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) +'seconds';
		PRINT'>> ---------';

		-- Loading silver.crm_sales_details
		SET @start_time = GETDATE();
		PRINT'>> Truncating Table: silver.crm_sales_details';
		TRUNCATE TABLE silver.crm_sales_details;
		PRINT'>> Inserting Date Into: silver.crm_sales_details';
		INSERT INTO silver.crm_sales_details(
			sls_ord_num,
			sls_prd_key,
			sls_cust_id,
			sls_order_dt,
			sls_ship_dt,
			sls_due_dt,
			sls_sales,
			sls_quantity,
			sls_price
			)
		SELECT 
		sls_ord_num,
		sls_prd_key,
		sls_cust_id,
		CASE WHEN sls_order_dt = 0 OR LEN(sls_order_dt) != 8 THEN NULL
			 ELSE CAST(CAST(sls_order_dt AS VARCHAR) AS DATE)
		END AS sls_order_dt,
		CASE WHEN sls_ship_dt = 0 OR LEN(sls_ship_dt) != 8 THEN NULL
			 ELSE CAST(CAST(sls_ship_dt AS VARCHAR) AS DATE)
		END AS sls_ship_dt,
		CASE WHEN sls_due_dt = 0 OR LEN(sls_due_dt) != 8 THEN NULL
			 ELSE CAST(CAST(sls_due_dt AS VARCHAR) AS DATE)
		END AS sls_due_dt,
		CASE WHEN sls_sales is null or sls_sales <= 0 or sls_sales != sls_quantity * ABS(sls_price)
			 THEN sls_quantity * ABS(sls_price)
		     ELSE sls_sales
		END AS sls_sales,
		sls_quantity,
		CASE WHEN sls_price is null or sls_price <=0
			THEN sls_sales / NULLIF(sls_quantity, 0)
		ELSE sls_price
		END AS sls_price
		FROM bronze.crm_sales_details;
		SET @end_time= GETDATE();
		PRINT'>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) +'seconds';
		PRINT'>> ---------';

		-- Loading silver.erp_cust_az12
	    SET @start_time = GETDATE();
		PRINT'>> Truncating Table: silver.erp_cust_az12';
		TRUNCATE TABLE silver.erp_cust_az12;
		PRINT'>> Inserting Date Into: silver.erp_cust_az12';
		INSERT INTO silver.erp_cust_az12(
			cid,
			bdate,
			gen)
		SELECT 
		CASE WHEN cid like 'NAS%' then SUBSTRING(cid,4, len (cid))
			else cid
		end as cid, 
		CASE WHEN bdate > GETDATE() then null 
			 else bdate
		end as bdate, 
		CASE WHEN upper(trim(gen)) in ('F', 'FEMALE') then 'Female'
			 WHEN upper(trim(gen)) in ('M', 'MALE') then 'Male'
			 ELSE 'n/a'
		END as gen 
		FROM bronze.erp_cust_az12;
		SET @end_time= GETDATE();
		PRINT'>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) +'seconds';
        PRINT'>> ---------';

	    -- Loading silver.erp_loc_a101
		SET @start_time = GETDATE();
		PRINT'>> Truncating Table: silver.erp_loc_a101';
		TRUNCATE TABLE silver.erp_loc_a101;
		PRINT'>> Inserting Date Into: silver.erp_loc_a101';
		INSERT INTO silver.erp_loc_a101(cid,cntry)
		SELECT 
		REPLACE(cid, '-','') cid, 
		CASE WHEN TRIM(cntry) = 'DE' THEN 'Germany'
			 WHEN TRIM(cntry) IN ('US','USA') THEN 'United states'
			 WHEN TRIM(cntry) = '' OR cntry is null THEN 'n/a'
			 ELSE TRIM(cntry)
		END AS cntry
		from bronze.erp_loc_a101;
		SET @end_time= GETDATE();
		PRINT'>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) +'seconds';
        PRINT'>> ---------';

		-- Loading silver.erp_px_cat_g1v2
		SET @start_time = GETDATE();
		PRINT'>> Truncating Table: silver.erp_px_cat_g1v2';
		TRUNCATE TABLE silver.erp_px_cat_g1v2;
		PRINT'>> Inserting Date Into: silver.erp_px_cat_g1v2';
		INSERT INTO silver.erp_px_cat_g1v2(
			id,
			cat,
			subcat,
			maintenance)
		select 
			id,
			cat,
			subcat,
			maintenance
		FROM bronze.erp_px_cat_g1v2;
		SET @end_time= GETDATE();
		PRINT'>> Load Duration: ' + CAST(DATEDIFF(second, @start_time, @end_time) AS NVARCHAR) +'seconds';
		PRINT'>> ---------';
			 
        SET @batch_end_time = GETDATE();
        PRINT'========================================='
        PRINT'Loading silver Layer is Completed';
        PRINT'  - Totlal Load Duration:'+ CAST(DATEDIFF(second, @batch_start_time, @batch_end_time) AS NVARCHAR) +'seconds';
        PRINT'========================================='
   END TRY
   BEGIN CATCH
       PRINT'========================================='
       PRINT'Error Occured During Loading Bronze Layer'
       PRINT'Error Message' + ERROR_MESSAGE();
       PRINT'Error Message' + CAST (ERROR_MESSAGE() AS NVARCHAR);
       PRINT'Error Message' + CAST (ERROR_STATE() AS NVARCHAR);
       PRINT'========================================='
   END CATCH
END
GO 
EXEC silver.load_silver
