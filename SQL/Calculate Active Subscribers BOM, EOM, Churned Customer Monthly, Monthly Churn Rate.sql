
/*=====================================================================
Create date table
=====================================================================*/
DROP TABLE IF EXISTS #Months
CREATE TABLE #Months
(
    MonthStart DATE
);
DECLARE @MonthStart DATE = '2023-01-01';
WHILE @MonthStart < '2026-10-01'
BEGIN

    INSERT INTO #Months
    VALUES (@MonthStart);

    SET @MonthStart = DATEADD(MONTH, 1, @MonthStart);
END

select * from #months

/*=====================================================================
Calculate active customers by start of month
=====================================================================*/

SELECT
    m.MonthStart,
    COUNT(DISTINCT fs.Customer_id) AS ActiveAtStart
FROM #Months m
JOIN Sandbox.[corporate\k65284v].[FactSubscriptions] fs
    ON fs.start_date < = m.MonthStart
   AND (
        fs.end_date IS NULL
        OR fs.end_date >= m.MonthStart
       )
GROUP BY m.MonthStart
ORDER BY m.MonthStart;

/*=====================================================================
Calculate active customers by end of month
=====================================================================*/

SELECT
    m.MonthStart,
    COUNT(DISTINCT fs.Customer_id) AS ActiveAtEnd
FROM #Months m
JOIN Sandbox.[corporate\k65284v].[FactSubscriptions] fs
    ON fs.start_date <= EOMONTH(m.MonthStart)
   AND (
        fs.end_date IS NULL
        OR fs.end_date >= EOMONTH(m.MonthStart)
       )
GROUP BY m.MonthStart
ORDER BY m.MonthStart;


/*=======================================================================
calculate churned customer each month
=====================================================================*/

SELECT
    m.MonthStart,
    COUNT(DISTINCT fs.Customer_ID) AS ChurnedCustomers
FROM #Months m
JOIN Sandbox.[corporate\k65284v].[FactSubscriptions] fs
    ON fs.End_Date > m.MonthStart
   AND fs.End_Date < DATEADD(MONTH,1,m.MonthStart)
GROUP BY m.MonthStart
ORDER BY m.MonthStart;

/*========================================================================
calculate monthly churn rate
========================================================================*/
SELECT
    m.MonthStart,

    COUNT(DISTINCT CASE
        WHEN fs.start_date < m.MonthStart
         AND (
                fs.End_Date IS NULL
                OR fs.End_Date >= m.MonthStart
             )
        THEN fs.Customer_ID
    END) AS ActiveAtStart,

    COUNT(DISTINCT CASE
        WHEN fs.End_Date >= m.MonthStart
         AND fs.End_Date < DATEADD(MONTH,1,m.MonthStart)
        THEN fs.Customer_ID
    END) AS ChurnedCustomers,

    CAST(
        COUNT(DISTINCT CASE
            WHEN fs.End_Date >= m.MonthStart
             AND fs.End_Date < DATEADD(MONTH,1,m.MonthStart)
            THEN fs.Customer_ID
        END)
        AS FLOAT
    )
    /
    NULLIF(
        COUNT(DISTINCT CASE
            WHEN fs.start_date < m.MonthStart
             AND (
                    fs.end_date IS NULL
                    OR fs.End_Date >= m.MonthStart
                 )
            THEN fs.Customer_ID
        END),
        0
    ) AS ChurnRate

FROM #Months m
CROSS JOIN Sandbox.[corporate\k65284v].[FactSubscriptions] fs
GROUP BY m.MonthStart
ORDER BY m.MonthStart;
