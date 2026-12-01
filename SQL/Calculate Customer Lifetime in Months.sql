/*====================================================================
prepare for customer lifetime analysis for each customer. customer lifetime by plan analysis
======================================================================*/

DROP TABLE IF EXISTS #CL
CREATE TABLE #CL(
Customerid       varchar(10)    not null
, planid         varchar(10)    not null
,Lifetimemonth   float          not null)


insert into #CL(
Customerid      
, planid        
,Lifetimemonth
)
SELECT
    customer_id,
	Plan_ID,
    ROUND(DATEDIFF(DAY,start_date,end_date)/ 30.44,2)
     AS LifetimeMonths
FROM Sandbox.[corporate\k65284v].[FactSubscriptions] fs

SELECT Customerid      
, planid        
, SUM(Lifetimemonth) AS CustomerLifetime
FROM #CL
GROUP BY Customerid      
, planid      
order by customerid, planid



/*====================================================================
prepare for customer lifetime analysis for each customer. customer lifetime analysis without plan
======================================================================*/


DROP TABLE IF EXISTS #CL
CREATE TABLE #CL1(
Customerid       varchar(10)    not null
,Lifetimemonth   float          not null)

insert into #CL1(
Customerid          
,Lifetimemonth
)
SELECT
    customer_id,
    ROUND(DATEDIFF(DAY,start_date,end_date)/ 30.44,2)
     AS LifetimeMonths
FROM Sandbox.[corporate\k65284v].[FactSubscriptions] fs

SELECT Customerid          
, SUM(Lifetimemonth) AS CustomerLifetime
FROM #CL1
GROUP BY Customerid        
order by customerid

--	AVG CL = SUM(customerlifetime)/ count of subscribers
--CLV = CL * ARPU
