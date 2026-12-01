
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
Prepare data for retention heatmap. Reuse our customer snapshot table!
======================================================================*/
--calculate cohort size
drop table if exists #CohortStartMonth 
create table #CohortStartMonth(
customer_id     varchar(10)      not null
, StartMonth    date             not null)

insert into #CohortStartMonth
(customer_id  
, StartMonth )

select fs.customer_id, DATEADD(MONTH, DATEDIFF(MONTH, 0, min(fsh.start_date)), 0)  as CohortStartMonth
from sandbox.[corporate\k65284v].[FactSubscriptions] fs  
join sandbox.[corporate\k65284v].[FactSubscriptionHistory]  fsh on fs.customer_id = fsh.customer_id
--and fs.plan_id = fsh.plan_id    --fact susbscription only contains the most recent record so only 1 plan.
group by fs.customer_id


select StartMonth, count(customer_id) as CohortSize
from #CohortStartMonth
group by StartMonth
order by StartMonth

--After getting cohort size, move on to calculating active customers in each cohort.
--reuse customer snapshot table. pull all history

drop table if exists #CustomerHistory
create table #CustomerHistory(
customer_id         varchar(10)    not null
, start_date       date           not null
, end_date          date           not null
, status     varchar(10)    not null
)

insert into #CustomerHistory(
customer_id        
, start_date   
, end_date      
, status  
)

SELECT dc.customer_id, start_date,end_date, status as latest_status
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
)

insert into #CustomerSnapshot(
customer_id        
, start_date   
, end_date      
, status  
, monthstart     
, ActiveBOM     
, ActiveEOM
)

select  cs.customer_id, cs.start_date, cs.end_date, cs.status,m.monthstart
, CASE WHEN start_date <= m.monthstart and end_date >= m.monthstart then 1 else 0 end as ActiveBOM
, CASE WHEN end_date >= EOMONTH(m.monthstart) and start_date <= EOMONTH(m.monthstart) then 1 else 0 end as ActiveEOM

from #CustomerHistory cs
CROSS JOIN #Months m 
WHERE m.MonthStart >= DATEFROMPARTS(
    YEAR(cs.Start_Date),
    MONTH(cs.Start_Date),
    1
)
order by start_date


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

--Active subscribers each month
select monthstart, sum(ActiveCustomer) as ActiveSubscribersByMonth
from #ActiveCustomer
group by monthstart
order by monthstart

--join cohort month to customer snapshot, so we can calculate how many months it has been.
drop table if exists #CohortMonthVSMonthStart
create table #CohortMonthVSMonthStart(
customer_id      varchar(10)     not null
, monthstart     date            not null
, CohortMonth    date            not null
, ActiveEOM      int             not null
, MonthNum       int             not null)


insert into #CohortMonthVSMonthStart(
customer_id    
, monthstart     
, CohortMonth   
, ActiveEOM     
, MonthNum)

SELECT   cs.customer_id,
    cs.monthstart,
    sm.StartMonth AS CohortMonth,
    cs.ActiveEOM
	, DATEDIFF(MONTH, sm.StartMonth, cs.MonthStart) AS MonthNumber
from #CustomerSnapshot cs 
join #CohortStartMonth sm on cs.customer_id = sm.customer_id
order by customer_id, CohortMonth, monthstart


select CohortMonth, monthstart, monthnum, sum(ActiveEOM) as ActiveSubscribers
from #CohortMonthVSMonthStart cvm 
Group by CohortMonth, monthnum, monthstart
order by CohortMonth, monthnum

-- the result shows retention rate :)


--THEN join cohort size to this result
drop table if exists #CohortSize
create table #CohortSize(
startmonth         date       not null
, Cohortsize       int        not null
)
insert into #CohortSize(
startmonth       
, Cohortsize
)
select StartMonth, count(customer_id) as CohortSize
from #CohortStartMonth
group by StartMonth
order by StartMonth


--Join #CohortMonthVSMonthStart with cohort size table to pull cohort size!

select CohortMonth, monthstart, monthnum, sum(ActiveEOM) as ActiveSubscribers, Cohortsize
from #CohortMonthVSMonthStart cvm 
JOIN #CohortSize cs on cs.startmonth = cvm.CohortMonth
Group by CohortMonth, monthnum, monthstart, Cohortsize
order by CohortMonth, monthnum
