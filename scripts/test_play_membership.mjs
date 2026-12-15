import { PGlite } from "@electric-sql/pglite";
import fs from "node:fs";
import assert from "node:assert/strict";
const db = new PGlite();
const owner = "00000000-0000-0000-0000-000000000001";
const member = "00000000-0000-0000-0000-000000000002";
await db.exec(
  "create role anon;create role authenticated;create role service_role;create schema auth;create table auth.users(id uuid primary key); insert into auth.users values ('" +
    owner + "'),('" + member +
    "');create table billing_orders(id uuid primary key default gen_random_uuid(),user_id uuid,provider text,term text,amount_paise integer,gateway_order text,payment_id text,status text,paid_at timestamptz,access_from timestamptz,access_until timestamptz,plan_kind text, unique(provider,payment_id)); create table family_seats(order_id uuid, email text, member_id uuid, primary key(order_id,email));",
);
const migration = fs.readFileSync(
  "supabase/migrations/20261213000100_play_membership.sql",
  "utf8",
);
await db.exec(migration);
await db.exec(migration);
const apply = async (order = "one", state = "ACTIVE", uid = owner) =>
  (await db.query(
    "select apply_play_receipt('token',$1,'family_yearly_2',$2,109700,now()-interval '1 day',now()+interval '1 year',$3,clock_timestamp(),true) ok",
    [uid, order, "SUBSCRIPTION_STATE_" + state],
  )).rows[0].ok;
assert(await apply());
await db.query(
  "update family_seats set member_id=$1 where email like '%-1@%'",
  [member],
);
assert(await apply());
assert.equal(
  (await db.query("select count(*)::int n from family_seats")).rows[0].n,
  2,
);
await assert.rejects(apply("one", "ACTIVE", member));
assert(await apply("two"));
assert.equal(
  (await db.query(
    "select member_id from family_seats join billing_orders on order_id=id where payment_id='two' and member_id is not null",
  )).rows[0].member_id,
  member,
);
assert.equal(await apply("two", "ON_HOLD"), false);
assert.equal(
  (await db.query(
    "select count(*)::int n from billing_orders where access_until>now()",
  )).rows[0].n,
  0,
);
assert(await apply("two", "CANCELED"));
assert.equal(await apply("two", "EXPIRED"), false);
console.log("Postgres fixture passed");
await db.close();
