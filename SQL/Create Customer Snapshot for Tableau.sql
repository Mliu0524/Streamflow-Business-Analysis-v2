/*====================================================================
create monthly snapshot table, so we have each customer in 1 row per month.
Preparing for visual analysis in tableau.
Start by joinning customer table with fact subscription history table for pulling all periods
to handle customer leaves then reinstated, as well as predicting true churns and retention analysis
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

/*====================================================================
calculate monthly new subscribers
======================================================================*/
drop table if exists #NewSubs
create table #newsubs
(customer_id         varchar(10)      not null
, monthstart         date             not null
, FirstDate          date             not null

)

insert into #newsubs
(customer_id        
, monthstart        
, FirstDate 
)

SELECT
    customer_id
	, monthstart
    , MIN(start_date) AS FirstSubscriptionDate

from Sandbox.[corporate\k65284v].[FactSubscriptions] fs
join #Months m on m.MonthStart = start_date
group by customer_id, monthstart


select monthstart, count(customer_id) as newSubscribers
from #newsubs
group by monthstart
order by monthstart

