
===============================================================================
Data Warehouse Analytics
Project: Sales & Customer Analytics
Database: DataWarehouseAnalytics
Author: ANUBHAV CHAUHAN
===============================================================================

Contents
1. Database Selection
2. Time-Based Analysis
3. Cumulative Analysis
4. Performance Analysis
5. Part-to-Whole Analysis
6. Data Segmentation
7. Customer Segmentation
8. Customer Report View
9. Product Report View
===============================================================================
*/

USE DataWarehouseAnalytics;


/*
===============================================================================
1. TIME-BASED ANALYSIS
===============================================================================
Purpose:
Analyze sales trends over different time periods.

Metrics:
- Total Sales
- Total Customers
- Total Quantity Sold
===============================================================================
*/

-- Monthly Sales Summary

SELECT
    DATETRUNC(MONTH, order_date) AS order_month,
    SUM(sales_amount) AS total_sales,
    COUNT(DISTINCT customer_key) AS total_customers,
    SUM(quantity) AS total_quantity
FROM gold.fact_sales
WHERE order_date IS NOT NULL
GROUP BY DATETRUNC(MONTH, order_date)
ORDER BY order_month;

-- Daily Sales Summary

SELECT
    FORMAT(order_date, 'yyyy-MMM-ddd') AS order_date,
    SUM(sales_amount) AS total_sales,
    COUNT(DISTINCT customer_key) AS total_customers,
    SUM(quantity) AS total_quantity
FROM gold.fact_sales
WHERE order_date IS NOT NULL
GROUP BY FORMAT(order_date, 'yyyy-MMM-ddd')
ORDER BY order_date;



/*
===============================================================================
2. CUMULATIVE ANALYSIS
===============================================================================
Purpose:
Calculate cumulative sales and moving average over time.

Metrics:
- Running Total
- Moving Average
===============================================================================
*/

SELECT
    order_date,
    total_sales,

    SUM(total_sales)
        OVER(ORDER BY order_date) AS running_total,

    AVG(avg_price)
        OVER(ORDER BY order_date) AS moving_average

FROM
(
    SELECT
        DATETRUNC(YEAR, order_date) AS order_date,
        SUM(sales_amount) AS total_sales,
        AVG(price) AS avg_price
    FROM gold.fact_sales
    WHERE order_date IS NOT NULL
    GROUP BY DATETRUNC(YEAR, order_date)
) t;



/*
===============================================================================
3. PERFORMANCE ANALYSIS
===============================================================================
Purpose:
Compare yearly product sales against:

• Product Average Sales
• Previous Year Sales

Metrics:
- Difference from Average
- Difference from Previous Year
===============================================================================
*/

WITH yearly_product_sales AS
(
    SELECT
        YEAR(f.order_date) AS order_year,
        p.product_name,
        SUM(f.sales_amount) AS current_sales

    FROM gold.fact_sales f

    LEFT JOIN gold.dim_products p
        ON f.product_key = p.product_key

    WHERE order_date IS NOT NULL

    GROUP BY
        YEAR(f.order_date),
        p.product_name
)

select 
orderyear,
product_name,
currentsales,
AVG(currentsales)over(partition by product_name)average,
currentsales-AVG(currentsales)over (partition by product_name)as diffavg ,
case when currentsales-AVG(currentsales)over (partition by product_name)>0 then 'above avg'
     when currentsales-AVG(currentsales)over (partition by product_name)<0then 'below_avg'
     else 'avg'
end as avgchange,
LAG(currentsales)over(partition by product_name order by orderyear desc )prevyearsales ,
currentsales-LAG(currentsales)over(partition by product_name order by orderyear desc )as diffprevyear,
case when currentsales-LAG(currentsales)over(partition by product_name order by orderyear desc )>0 then 'increase'
     when currentsales-LAG(currentsales)over(partition by product_name order by orderyear desc )<0then 'decrease'
     else 'nochange'
     end as py_change

from yearly_product_sales
order by product_name,orderyear



/*
===============================================================================
4. PART-TO-WHOLE ANALYSIS
===============================================================================
Purpose:
Determine the contribution of each product category
to total company sales.

Metric:
Percentage Contribution
===============================================================================
*/

    
with category_sales as(
select
category,
sum(sales_amount)as total_sales
from gold.fact_sales as f
left join gold.dim_products as p
on p.product_key=f.product_key
group by category
)


select 
category,
total_sales,
SUM(total_sales) over() overall_sales,
concat(round((cast(total_sales as float) / SUM(total_sales) over())*100,2),'%') percentage_of_total
from category_sales 
order by total_sales desc 


/*
===============================================================================
5. DATA SEGMENTATION
===============================================================================
Purpose:
Segment products based on cost.

Segments

• Below 100
• 100 - 500
• 501 - 1000
• Above 1000
===============================================================================
*/


WITH product_segments AS
(
    SELECT
        product_key,
        CASE
            WHEN cost < 100 THEN 'Below 100'
            WHEN cost BETWEEN 100 AND 500 THEN '100-500'
            WHEN cost BETWEEN 501 AND 1000 THEN '501-1000'
            ELSE 'Above 1000'
        END AS cost_range
    FROM gold.dim_products
)

SELECT
    cost_range,
    COUNT(*) AS total_products
FROM product_segments
GROUP BY cost_range
ORDER BY total_products DESC;
/*
===============================================================================
6. CUSTOMER SEGMENTATION
===============================================================================
Purpose:
Segment customers according to their spending behavior.

Rules

VIP
- Purchase history >= 12 months
- Spending > €5000

Regular
- Purchase history >= 12 months
- Spending <= €5000

New
- Purchase history < 12 months
===============================================================================
*/


WITH customer_spending AS
(
    SELECT
        c.customer_key,
        SUM(f.sales_amount) AS total_spending,
        MIN(order_date) AS first_order,
        MAX(order_date) AS last_order,
        DATEDIFF(MONTH, MIN(order_date), MAX(order_date)) AS lifespan
    FROM gold.fact_sales f
    LEFT JOIN gold.dim_customers c
        ON f.customer_key = c.customer_key
    GROUP BY c.customer_key
)

SELECT
    customer_segment,
    COUNT(customer_key) AS total_customers
FROM
(
    SELECT
        customer_key,
        CASE
            WHEN lifespan >= 12 AND total_spending > 5000 THEN 'VIP'
            WHEN lifespan >= 12 AND total_spending <= 5000 THEN 'Regular'
            ELSE 'New'
        END AS customer_segment
    FROM customer_spending
) t
GROUP BY customer_segment
ORDER BY total_customers DESC;

/*
===============================================================================
7. CUSTOMER REPORT
===============================================================================
Purpose

This report consolidates customer metrics and KPIs.

Highlights

1. Customer Information
2. Customer Segmentation
3. Customer Aggregations
4. Customer KPIs

KPIs

• Recency
• Average Order Value
• Average Monthly Spend
===============================================================================
*/

CREATE VIEW gold.customer_report
AS

WITH base_query AS
(
    SELECT
        f.order_number,
        f.product_key,
        f.order_date,
        f.sales_amount,
        f.quantity,

        c.customer_key,
        c.customer_number,
        CONCAT(c.first_name,' ',c.last_name) AS customer_name,
        DATEDIFF(YEAR,c.birthdate,GETDATE()) AS age

    FROM gold.fact_sales f

    LEFT JOIN gold.dim_customers c
        ON c.customer_key=f.customer_key

    WHERE f.order_date IS NOT NULL
),

aggregation AS
(
    SELECT

        customer_key,
        customer_number,
        customer_name,
        age,

        COUNT(DISTINCT order_number) AS total_orders,
        SUM(sales_amount) AS total_sales,
        SUM(quantity) AS total_quantity,
        COUNT(DISTINCT product_key) AS total_products,

        MAX(order_date) AS last_order_date,

        DATEDIFF
        (
            MONTH,
            MIN(order_date),
            MAX(order_date)
        ) AS lifespan

    FROM base_query

    GROUP BY

        customer_key,
        customer_number,
        customer_name,
        age
)

SELECT

    customer_key,
    customer_number,
    customer_name,
    age,

    CASE
        WHEN age<20 THEN 'Teen'
        WHEN age BETWEEN 20 AND 29 THEN 'Young Adult'
        WHEN age BETWEEN 30 AND 49 THEN 'Adult'
        ELSE 'Senior'
    END AS age_group,

    CASE
        WHEN total_sales>5000 THEN 'VIP'
        WHEN total_sales>=1000 THEN 'Regular'
        ELSE 'New'
    END AS customer_segment,

    total_orders,
    total_sales,
    total_quantity,
    total_products,
    last_order_date,
    lifespan,

    DATEDIFF(MONTH,last_order_date,GETDATE()) AS recency,

    CAST(total_sales AS DECIMAL(18,2))
        /NULLIF(total_orders,0)
        AS average_order_value,

    CAST(total_sales AS DECIMAL(18,2))
        /NULLIF(lifespan,0)
        AS average_monthly_spend

FROM aggregation;
-----

/*
===============================================================================
8. PRODUCT REPORT
===============================================================================
Purpose

This report consolidates product metrics and KPIs.

Highlights

1. Product Information
2. Product Segmentation
3. Product Aggregations
4. Product KPIs

KPIs

• Recency
• Average Order Revenue
• Average Monthly Revenue
===============================================================================
*/
CREATE VIEW gold.product_report
AS

WITH base_query AS
(
    SELECT

        f.order_number,
        f.customer_key,
        f.order_date,
        f.sales_amount,
        f.quantity,

        p.product_key,
        p.product_number,
        p.product_name,
        p.category,
        p.subcategory,
        p.product_line,
        p.maintenance,
        p.cost

    FROM gold.fact_sales f

    LEFT JOIN gold.dim_products p
        ON p.product_key=f.product_key

    WHERE f.order_date IS NOT NULL
),

aggregation AS
(
    SELECT

        product_key,
        product_number,
        product_name,
        category,
        subcategory,
        product_line,
        maintenance,
        cost,

        COUNT(DISTINCT order_number) AS total_orders,
        SUM(sales_amount) AS total_sales,
        SUM(quantity) AS total_quantity,
        COUNT(DISTINCT customer_key) AS total_customers,

        MAX(order_date) AS last_order_date,

        DATEDIFF
        (
            MONTH,
            MIN(order_date),
            MAX(order_date)
        ) AS lifespan

    FROM base_query

    GROUP BY

        product_key,
        product_number,
        product_name,
        category,
        subcategory,
        product_line,
        maintenance,
        cost
)

SELECT

    product_key,
    product_number,
    product_name,
    category,
    subcategory,
    product_line,
    maintenance,
    cost,

    CASE
        WHEN total_sales>50000 THEN 'High Performer'
        WHEN total_sales>=10000 THEN 'Mid Range'
        ELSE 'Low Performer'
    END AS product_segment,

    total_orders,
    total_sales,
    total_quantity,
    total_customers,
    last_order_date,
    lifespan,

    DATEDIFF(MONTH,last_order_date,GETDATE()) AS recency,

    CAST(total_sales AS DECIMAL(18,2))
        /NULLIF(total_orders,0)
        AS average_order_revenue,

    CAST(total_sales AS DECIMAL(18,2))
        /NULLIF(lifespan,0)
        AS average_monthly_revenue

FROM aggregation;
