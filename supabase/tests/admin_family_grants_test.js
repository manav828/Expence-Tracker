import { PGlite } from "npm:@electric-sql/pglite@0.3.15";
import assert from "node:assert/strict";

Deno.test("admin grants Family to a head; only the invited user can accept", async () => {
 const db = new PGlite();
 await db.exec(`create role anon;create role authenticated;create role service_role;
 create schema auth;
 create table auth.users(id uuid primary key,email text,email_confirmed_at timestamptz,created_at timestamptz default now(),raw_user_meta_data jsonb default '{}');
 create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('qa.uid',true),'')::uuid$$;
 create function public.console_owner() returns boolean language sql stable as $$select auth.uid()='10000000-0000-4000-8000-000000000001'::uuid$$;
 create table public.console_audit(actor uuid,action text,target text,reason text,details jsonb);
 create table public.plan_overrides(user_id uuid,plan text,until_at timestamptz);
 create table public.membership_trials(user_id uuid,ends_at timestamptz);
 create table public.billing_orders(id uuid,user_id uuid,plan_kind text,active boolean);
 create function public.membership_order_usable(uuid,boolean) returns boolean language sql stable as $$select coalesce((select active from public.billing_orders where id=$1),false)$$;
 create table public.family_seats(order_id uuid,member_id uuid,email text);
 create table public.finance_members(id uuid,household uuid,account uuid,participating boolean,manager boolean,shares_income boolean,hide_default boolean,joined_at timestamptz);
 create table public.split_shares(id text,expense_id text,member_id text,share_amount numeric);
 create table public.split_expenses(id text,group_id text,created_at timestamptz,category text);
 create table public.console_audit_extra(dummy int);
 create table public.photo_boost_allocations(user_id uuid,starts_at timestamptz,used int);
 create function public.console_action(text,jsonb) returns void language plpgsql as $$begin return; end$$;
 create table public.finance_entries(id uuid,household uuid,author uuid,member uuid,recipient uuid,version int,kind text,paise bigint,month date,day date,category text,hidden boolean,split_payment text,deleted boolean);
 create function public.finance_owners() returns setof uuid language sql as $$select null::uuid where false$$;
 create function public.membership_family(uuid default null) returns jsonb language plpgsql as $$begin if $1 is not null then raise exception 'unavailable'; end if; return '{"incoming":[],"owned":[]}'::jsonb; end$$;
 create function public.family_finance_core(text,uuid,jsonb) returns jsonb language sql as $$select '{}'::jsonb$$;
 create function public.console_users_filtered(text default '',integer default 0,text default 'All plans') returns table(user_id uuid,email text,plan text,joined_at timestamptz) language sql as $$select null::uuid,null::text,null::text,null::timestamptz where false$$;
 create function public.finance_archives() returns setof uuid language sql as $$select null::uuid where false$$;
 create function public.console_plan(uuid) returns text language sql as $$select 'Free'::text$$;
 insert into auth.users(id,email,email_confirmed_at) values
 ('10000000-0000-4000-8000-000000000001','admin@example.test',now()),
 ('20000000-0000-4000-8000-000000000002','head@example.test',now()),
 ('30000000-0000-4000-8000-000000000003','member@example.test',now()),
 ('40000000-0000-4000-8000-000000000004','other@example.test',now());`);
 await db.exec(await Deno.readTextFile("supabase/migrations/20261206000400_admin_family_grants.sql"));
 const admin='10000000-0000-4000-8000-000000000001', head='20000000-0000-4000-8000-000000000002', member='30000000-0000-4000-8000-000000000003', other='40000000-0000-4000-8000-000000000004';
 await db.exec(`set qa.uid='${other}'`);
 await assert.rejects(db.query("select console_grant_family($1,now()+interval '1 year','Testing')",[head]),/Owner access required/);
 await db.exec(`set qa.uid='${admin}'`);
 await assert.rejects(db.query("select console_grant_family($1,now()-interval '1 day','Testing')",[head]),/future expiry/);
 await db.query("select console_grant_family($1,now()+interval '1 year','Testing')",[head]);
 await db.query("select console_family_invite($1,'member@example.test','Testing')",[head]);
 assert.equal((await db.query("select count(*) n from billing_orders")).rows[0].n,0);
 const invitation=(await db.query("select id from admin_family_invitations")).rows[0].id;
 await db.exec(`set qa.uid='${other}'`);
 await assert.rejects(db.query("select membership_family($1)",[invitation]));
 await db.exec(`set qa.uid='${member}'`);
 assert.equal((await db.query("select console_plan($1) p",[member])).rows[0].p,'Free');
 assert.equal((await db.query("select membership_family() r")).rows[0].r.incoming.length,1);
 await db.query("select membership_family($1)",[invitation]);
 assert.equal((await db.query("select console_plan($1) p",[member])).rows[0].p,'Plus');
 assert.equal((await db.query("select photo_paid_account($1) p",[member])).rows[0].p,true);
 assert.equal((await db.query("select * from finance_owners()")).rows[0].finance_owners,head);
 assert.equal((await db.query("select family_finance_core('discover',null,'{}') r")).rows[0].r[0].id,head);
 await db.exec(`set qa.uid='${admin}'`);
 assert.equal((await db.query("select * from console_users_filtered('',0,'Family')")).rows.length,2);
 await db.query("select console_action('access',$1::jsonb)",[JSON.stringify({id:head,plan:'Free',reason:'Testing'})]);
 await db.exec(`set qa.uid='${member}'`);
 assert.equal((await db.query("select count(*) n from finance_owners()")).rows[0].n,0);
 assert.equal((await db.query("select console_plan($1) p",[member])).rows[0].p,'Free');
 assert.equal((await db.query("select photo_paid_account($1) p",[member])).rows[0].p,false);
 await db.close();
});
