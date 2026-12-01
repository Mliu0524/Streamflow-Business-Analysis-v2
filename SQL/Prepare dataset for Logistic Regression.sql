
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


/*====================================================================
prepare data for logistic regression predicting if a customer will churn next month. one customer each month.
Need to first group support ticket and viewing acvtivities.
so we have 1 row as one customer per month. The grain for each temp table is each person per month
, it's a total when joining.
======================================================================*/
drop table if exists #CustomerHistory
create table #CustomerHistory(
customer_id         varchar(10)    not null
, start_date        date           not null
, end_date          date           not null
, status           varchar(10)    not null
, planid            varchar(10)    not null
)

insert into #CustomerHistory(
customer_id        
, start_date   
, end_date      
, status  
, planid 
)

SELECT dc.customer_id, start_date,end_date, status as latest_status, plan_id
FROM  sandbox.[corporate\k65284v].DimCustomer dc
JOIN sandbox.[corporate\k65284v].[FactSubscriptionHistory] fsh ON dc.customer_id = fsh.customer_id   --join to get end_date
--this is important as we eliminate invalid period when doing each customer by month.	See below


drop table if exists #CustomerSnapshot
create table #CustomerSnapshot(
customer_id         varchar(10)    not null
, start_date        date           not null
, end_date          date           not null
, status            varchar(10)    not null
, monthstart        date           not null
, ActiveBOM         int            not null
, ActiveEOM         int            not null
, planid            varchar(10)    not null
, price             float          not null
)

insert into #CustomerSnapshot(
customer_id        
, start_date   
, end_date      
, status  
, monthstart     
, ActiveBOM     
, ActiveEOM
, planid
, price
)

select  cs.customer_id, cs.start_date, cs.end_date, cs.status,m.monthstart
, CASE WHEN start_date <= m.monthstart and end_date >= m.monthstart then 1 else 0 end as ActiveBOM
, CASE WHEN end_date >= EOMONTH(m.monthstart) and start_date <= EOMONTH(m.monthstart) then 1 else 0 end as ActiveEOM
-- fsh.customer_id, subscription_id, plan_id, start_date, end_date, status
, planid
, monthly_price
from #CustomerHistory cs
JOIN sandbox.[corporate\k65284v].[DimSubscriptionPlan] ds on cs.planid = ds.plan_id
CROSS JOIN #Months m 
order by start_date

--select * from #CustomerSnapshot

drop table if exists #ActiveCustomer
create table #ActiveCustomer(
monthstart         date          not null
, customer_id      varchar(10)   not null
, ActiveCustomer   int         not null)

insert into #ActiveCustomer(
monthstart        
, customer_id      
, ActiveCustomer)
select monthstart, customer_id, sum(ActiveEOM) as ActiveCustomer
from #CustomerSnapshot
group by monthstart, customer_id
order by monthstart, customer_id


select monthstart, sum(ActiveCustomer) as ActiveSubscribersByMonth
from #ActiveCustomer
group by monthstart
order by monthstart

--select * from #ActiveCustomer
--Group viewing activity down to each person each month. Notice this only pulls if a customer watched it that month.

drop table if exists #MonthlyViewingActivities
create table #MonthlyViewingActivities(
customer_id                varchar(10)   not null
, snapshotmonth            date          not null
, MonthlyMins              int           not null
, ActiveDayPerMonth        int           not null      
, ViewingSeshPerMonth      int           not null   
)


insert into #MonthlyViewingActivities(
customer_id               
, snapshotmonth          
, MonthlyMins             
, ActiveDayPerMonth      
, ViewingSeshPerMonth )

SELECT
    customer_id,
    DATEFROMPARTS(YEAR(watch_date),MONTH(watch_date),1) AS SnapshotMonth,
    SUM(minutes_watched) AS MonthlyMinutes,
    COUNT(DISTINCT watch_date) AS ActiveDays,
    COUNT(content_id) AS ViewingSessions
FROM sandbox.[corporate\k65284v].FactViewingActivity 
GROUP BY
    customer_id,
    DATEFROMPARTS(YEAR(watch_date),MONTH(watch_date),1)
order by customer_id, SnapshotMonth

--select * from #MonthlyViewingActivities
--order by customer_id, snapshotmonth

drop table if exists #MonthlySupportTickets
create table  #MonthlySupportTickets(
customer_id                varchar(10)   not null
, Snapshot_month           date          not null
, Ticket_count             int         not null    
, Negative_ticket_count    int           not null    
)

insert into #MonthlySupportTickets(
customer_id                
, Snapshot_month          
, Ticket_count               
, Negative_ticket_count       
)
select customer_id, DATEFROMPARTS(YEAR(ticket_date),MONTH(ticket_date),1) AS Snapshot_month
, count(*) as TicketCount, count(case when Satisfaction_score < 4 then 1 ELSE 0 end ) as Negative_ticket_count 

from sandbox.[corporate\k65284v].FactSupportTickets fs 
GROUP BY
    customer_id,
    DATEFROMPARTS(
        YEAR(ticket_date),
        MONTH(ticket_date),
        1
    );



select 
mv.*
, DATEDIFF(
    MONTH,
    start_date,
    mv.SnapshotMonth
) + 1 AS TenureMonths 
, m.MonthStart
, MonthlyMins
, ActiveDayPerMonth
, Ticket_count
, Negative_ticket_count
, start_date
, end_date

from #Months m
left join #CustomerSnapshot  cs on m.MonthStart = cs.monthstart
left join #MonthlyViewingActivities   mv on cs.customer_id = mv.customer_id and cs.monthstart = mv.snapshotmonth             
left join #MonthlySupportTickets   mt on mv.customer_id = mt.customer_id and mv.snapshotmonth = mt.Snapshot_month
WHERE snapshotmonth >= start_date
order by customer_id, cs.monthstart



SELECT
    cs.customer_id,
    cs.monthstart,
    DATEDIFF(MONTH, start_date, cs.monthstart) + 1 AS TenureMonths,

    ISNULL(mv.MonthlyMins,0) AS MonthlyMins,
    ISNULL(mv.ActiveDayPerMonth,0) AS ActiveDayPerMonth,
    ISNULL(mv.ViewingSeshPerMonth,0) AS ViewingSessPerMonth,

    ISNULL(mt.Ticket_count,0) AS Ticket_count,
    ISNULL(mt.Negative_ticket_count,0) AS Negative_ticket_count,

    start_date,
    end_date
	,LEAD(monthstart) OVER          --pull next month to create target variable. Only pulls affective months. if there're gaps meaning true churn happened.
(
    PARTITION BY cs.customer_id
    ORDER BY monthstart
) AS NextMonth
FROM #CustomerSnapshot cs
LEFT JOIN #MonthlyViewingActivities mv
    ON cs.customer_id = mv.customer_id
   AND cs.monthstart = mv.snapshotmonth
LEFT JOIN #MonthlySupportTickets mt
    ON cs.customer_id = mt.customer_id
   AND cs.monthstart = mt.Snapshot_month
WHERE cs.monthstart >= start_date AND cs.monthstart <= end_date
ORDER BY cs.customer_id, cs.monthstart;

--put above into a temp table so we can look at gap between monthstart and nextMonth
--Logics to identify true churn vs change plans. gap > 1 month

;WITH CustomerMonth AS
(
    SELECT cs.customer_id
        ,cs.monthstart
        ,DATEDIFF(
            MONTH,
            start_date,
            cs.monthstart
         ) + 1 AS TenureMonths

        ,ISNULL(mv.MonthlyMins,0) AS MonthlyMins
        ,ISNULL(mv.ActiveDayPerMonth,0) AS ActiveDayPerMonth
        ,ISNULL(mv.ViewingSeshPerMonth,0) AS ViewingSessPerMonth
        ,ISNULL(mt.Ticket_count,0) AS Ticket_count
        ,ISNULL(mt.Negative_ticket_count,0) AS Negative_ticket_count
        ,start_date
        ,end_date

    FROM #CustomerSnapshot cs

    LEFT JOIN #MonthlyViewingActivities mv
        ON cs.customer_id = mv.customer_id
       AND cs.monthstart = mv.snapshotmonth

    LEFT JOIN #MonthlySupportTickets mt
        ON cs.customer_id = mt.customer_id
       AND cs.monthstart = mt.Snapshot_month

    WHERE cs.monthstart >= start_date
      AND cs.monthstart <= end_date

),

ChurnBase AS
(
SELECT *
 ,LEAD(monthstart) OVER
        ( PARTITION BY customer_id
            ORDER BY monthstart
        ) AS NextMonth

        ,LAG(MonthlyMins) OVER
        ( PARTITION BY customer_id
            ORDER BY monthstart
        ) AS PrevMonthMins
    FROM CustomerMonth

),

FinalModelData AS
(SELECT *
        ,CASE
            -- Last observable month in the data
            WHEN NextMonth IS NULL
            THEN NULL
            -- Service gap detected
            WHEN DATEDIFF(
                    MONTH,
                    monthstart,
                    NextMonth
                 ) > 1
            THEN 1
            -- Customer active next month
            ELSE 0
         END AS ChurnFlag
        ,CASE
            WHEN PrevMonthMins IS NULL
                 OR PrevMonthMins = 0
            THEN NULL
            ELSE
                (MonthlyMins - PrevMonthMins) * 1.0
                / PrevMonthMins

         END AS MoMViewingPctChange
    FROM ChurnBase

)

SELECT *
FROM FinalModelData
ORDER BY customer_id, monthstart;
