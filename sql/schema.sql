-- Analytics tables for the helpdesk AI agent (Postgres / Supabase)

create table if not exists ticket_outcomes (
  id bigint generated always as identity primary key,
  ticket_id text not null,
  outcome text not null check (outcome in ('resolved_by_ai', 'escalated_to_human')),
  summary text,
  created_at timestamptz not null default now()
);
create index if not exists ticket_outcomes_ticket_idx on ticket_outcomes (ticket_id);
create index if not exists ticket_outcomes_created_idx on ticket_outcomes (created_at);

create table if not exists workflow_errors (
  id bigint generated always as identity primary key,
  workflow text,
  execution_id text,
  failed_node text,
  message text,
  created_at timestamptz not null default now()
);

-- Share of tickets the agent resolved on its own, per day
create or replace view daily_resolution_rate as
select date_trunc('day', created_at)::date as day,
       count(*) filter (where outcome = 'resolved_by_ai') as resolved_by_ai,
       count(*) filter (where outcome = 'escalated_to_human') as escalated,
       round(100.0 * count(*) filter (where outcome = 'resolved_by_ai') / nullif(count(*), 0), 1) as resolved_pct
from ticket_outcomes
group by 1
order by 1 desc;
