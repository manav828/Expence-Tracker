import { PGlite } from "npm:@electric-sql/pglite@0.3.15";
import assert from "node:assert/strict";

Deno.test(
  "owner authorization, access overrides, captured sales and refunds",
  async () => {
    const db = new PGlite(),
      a = "10000000-0000-4000-8000-000000000001",
      b = "20000000-0000-4000-8000-000000000002";
    await db.exec(`create role anon; create role authenticated;create role service_role bypassrls; create schema auth;
create table auth.users(id uuid primary key,email text,created_at timestamptz default now(),is_anonymous boolean default false);
create function auth.uid() returns uuid language sql stable as $$select nullif(current_setting('qa.uid',true),'')::uuid$$;
create function auth.jwt() returns jsonb language sql stable as $$select jsonb_build_object('aal',current_setting('qa.aal',true))$$;
grant usage on schema auth to authenticated,anon;
insert into auth.users(id,email) values ('${a}','a@example.com'),('${b}','b@example.com');`);
    let schema = await Deno.readTextFile("supabase_schema.sql");
    await db.exec(
      schema.slice(
        schema.indexOf("CREATE TABLE IF NOT EXISTS public.app_notifications"),
      ),
    );
    await db.exec(
      await Deno.readTextFile(
        "supabase/migrations/20261128000200_admin_console.sql",
      ),
    );
    await db.exec(await Deno.readTextFile("supabase/migrations/20261206000200_admin_password_signin.sql"));
    await db.exec(
      `insert into admin_owners values('${a}'); set role authenticated;set qa.uid='${b}';set qa.aal='aal2';`,
    );
    await assert.rejects(db.query("select * from console_users()"));
    await assert.rejects(db.exec(`insert into admin_owners values('${b}')`));
    await db.exec(
      "insert into support_tickets(description) values('My billing issue')",
    );
    assert.equal(
      (await db.query("select * from support_tickets")).rows.length,
      1,
    );
    await db.exec(`set qa.uid='${a}';set qa.aal='aal1'`);
    assert.equal(
      (await db.query("select * from console_users()")).rows.length,
      2,
    );
    await db.query("select console_action('access',$1::jsonb)", [
      JSON.stringify({
        id: b,
        plan: "Plus",
        until: "2099-01-01",
        reason: "Support credit",
      }),
    ]);
    assert.equal(
      (await db.query("select console_plan($1) p", [b])).rows[0].p,
      "Plus",
    );
    await db.query("select console_action('restore',$1::jsonb)", [
      JSON.stringify({ id: b, reason: "Expired credit" }),
    ]);
    await db.exec("reset role");
    const id = (
      await db.query(
        "insert into billing_orders(user_id,term,provider,amount_paise) values($1,'monthly','cashfree',5900) returning id",
        [b],
      )
    ).rows[0].id;
    await db.query("select billing_capture($1,'qa',5900)", [id]);
    await db.query("select billing_capture($1,'qa',5900)", [id]);
    await db.exec("set role authenticated");
    assert.equal(
      (await db.query("select console_sales(30) s")).rows[0].s.paid_users,
      1,
    );
    const rid = (
      await db.query(
        "select console_reserve_refund($1,5900,'Refund test') id",
        [id],
      )
    ).rows[0].id;
    await assert.rejects(
      db.query("select console_reserve_refund($1,5900,'Duplicate test')", [id]),
    );
    await db.exec("reset role");
    await db.query(
      "update billing_refunds set status='processed' where id=$1",
      [rid],
    );
    await db.exec("set role authenticated");
    const sales = (await db.query("select console_sales(30) s")).rows[0].s;
    assert.equal(sales.refunded, 5900);
    assert.equal(sales.paid_users, 0);

    // PGlite lacks the hosted Vault extension. Stub its SQL interface here.
    await db.exec(`reset role; create schema vault;
      create table vault.secrets(id uuid primary key default gen_random_uuid(), value text, name text unique);
      create view vault.decrypted_secrets as select id, value as decrypted_secret from vault.secrets;
      create function vault.create_secret(value text, name text) returns uuid language sql as
        $$insert into vault.secrets(value,name) values($1,$2) returning id$$;
      create function vault.update_secret(secret_id uuid, value text) returns void language sql as
        $$update vault.secrets set value=$2 where id=$1$$;`);
    const gatewayMigration = await Deno.readTextFile(
      "supabase/migrations/20261128000300_gateway_credentials.sql",
    );
    await db.exec(gatewayMigration.replace(/^create extension .*;$/m, ""));
    await db.exec(await Deno.readTextFile(
      "supabase/migrations/20261209000200_payment_gateway_switch.sql",
    ));
    assert.equal((await db.query("select billing_gateway_config() result")).rows[0].result, null);
    const saveGateway =
      "select console_save_gateway('cashfree','sandbox','fixture-id',$1,null)";
    await db.exec(`set role authenticated; set qa.uid='${b}';`);
    await assert.rejects(
      db.query(saveGateway, ["fixture-secret"]),
      /Owner access required/,
    );
    await assert.rejects(
      db.query("select console_gateway_status()"),
      /Owner access required/,
    );
    await assert.rejects(
      db.query("select console_set_gateway_active('cashfree',true)"),
      /Owner access required/,
    );
    await db.exec(`set qa.uid='${a}'; set qa.aal='aal1';`);
    await db.query(saveGateway, ["fixture-secret"]);
    await assert.rejects(db.query("select billing_gateway_config('cashfree')"));
    await db.query("select console_activate_gateway('cashfree')");
    await db.query(saveGateway, ["replacement-secret"]);
    await db.query(
      "select console_save_gateway('razorpay','sandbox','rzp_test_fixture','fixture-key','fixture-webhook')",
    );
    await db.query("select console_set_gateway_active('razorpay',true)");
    // Turning off the inactive provider must leave Razorpay active.
    await db.query("select console_set_gateway_active('cashfree',false)");
    const status = (await db.query("select console_gateway_status() result"))
      .rows[0].result;
    assert.deepEqual(status.filter((gateway) => gateway.active).map((gateway) => gateway.provider), ["razorpay"]);
    assert.equal(status.length, 2);
    assert.doesNotMatch(JSON.stringify(status), /secret|fixture/);
    assert.doesNotMatch(
      JSON.stringify((await db.query("select * from console_audit")).rows),
      /fixture-secret|replacement-secret|fixture-webhook/,
    );
    await assert.rejects(
      db.query(
        "select console_save_gateway('cashfree','live','fixture-id','fixture-secret',null)",
      ),
      /separate Supabase project/,
    );
    await db.exec("reset role; set role service_role");
    const chosen = (await db.query("select billing_gateway_config() result"))
      .rows[0].result;
    assert.equal(chosen.webhookSecret, "fixture-webhook");
    const old = (
      await db.query("select billing_gateway_config('cashfree') result")
    ).rows[0].result;
    assert.equal(old.apiSecret, "replacement-secret");
    await db.exec("reset role; set role authenticated");
    await db.query("select console_set_gateway_active('razorpay',false)");
    await db.exec("reset role; set role service_role");
    assert.deepEqual((await db.query("select billing_gateway_config() result")).rows[0].result, {paused: true});
    assert.equal(
      (await db.query("select billing_gateway_config('razorpay') result")).rows[0].result.webhookSecret,
      "fixture-webhook",
    );
    await db.exec("reset role; set role authenticated");
    await db.query("select console_set_gateway_active('cashfree',true)");
    await db.exec("reset role; set role service_role");
    assert.equal((await db.query("select billing_gateway_config() result")).rows[0].result.provider, "cashfree");
    await db.exec("reset role");
    await db.exec(
      await Deno.readTextFile(
        "supabase/migrations/20261129000000_admin_reports.sql",
      ),
    );
    await db.exec(
      `set role authenticated; set qa.uid='${b}'; set qa.aal='aal2';`,
    );
    await assert.rejects(
      db.query("select console_report(current_date,current_date)"),
      /Owner access required/,
    );
    await db.query("select reporting_location('IN','Gujarat',true)");
    await db.exec("reset role");
    const known = (
      await db.query(
        "insert into billing_orders(user_id,term,provider,amount_paise,gateway_order) values ($1,'yearly','razorpay',39900,'qa_geo') returning id",
        [b],
      )
    ).rows[0].id;
    await db.query("select billing_capture($1,'qa_geo',39900)", [known]);
    const previous = (
      await db.query(
        "insert into billing_orders(user_id,term,provider,amount_paise,status,created_at,paid_at) values ($1,'monthly','cashfree',5900,'paid',now()-interval '3 days',now()-interval '3 days') returning id",
        [a],
      )
    ).rows[0].id;
    await db.query(
      "update billing_orders set paid_at=now()-interval '2 days' where id=$1",
      [previous],
    );
    await db.exec("set role authenticated");
    await db.query("select reporting_location(null,null,true)");
    await db.exec(`set qa.uid='${a}'; set qa.aal='aal1';`);
    const report = (
      await db.query(`select console_report(
        (now() at time zone 'Asia/Kolkata')::date - 1,
        (now() at time zone 'Asia/Kolkata')::date) as result`)
    ).rows[0].result;
    assert.equal(report.daily.length, 2);
    assert.equal(report.daily[0].gross, 0);
    assert.equal(report.daily[1].gross, 45800);
    assert.equal(report.daily[1].refunded, 5900);
    assert.equal(report.previous.gross, 5900);
    assert.deepEqual(report.checkout, { started: 1, converted: 1 });
    assert.equal(
      report.geography.find((g) => g.country === "IN").region,
      "Gujarat",
    );
    assert.equal(report.geography.find((g) => g.country === "IN").gross, 39900);
    assert.equal(report.geography.find((g) => g.country === null).gross, 5900);

    await db.exec("reset role");
    await db.exec(`
      alter table auth.users add column email_confirmed_at timestamptz default now();
      create table public.split_groups (id text primary key, user_id text);
      create table public.split_members (group_id text, user_id text);
      create table public.split_group_photos (group_id text, file_size_bytes bigint, created_at timestamptz, expires_at timestamptz);
    `);
    for (const name of ["membership_launch", "group_photo_boosts"]) {
      const stamp = name === "membership_launch" ? "000100" : "000200";
      await db.exec(
        await Deno.readTextFile(
          `supabase/migrations/20261129${stamp}_${name}.sql`,
        ),
      );
    }
    await db.exec(await Deno.readTextFile("supabase/migrations/20261129000300_first_month_offer.sql"));
    const c = "30000000-0000-4000-8000-000000000003";
    const d = "40000000-0000-4000-8000-000000000004";
    const e = "50000000-0000-4000-8000-000000000005";
    await db.exec(`insert into auth.users(id,email) values
      ('${c}','c@example.com'),('${d}','d@example.com'),('${e}','e@example.com');
      update public.billing_settings set enabled=true;
      set role authenticated; set qa.uid='${c}';`);
    const launch = async (action) =>
      (await db.query("select membership_launch($1) as result", [action]))
        .rows[0].result;
    assert.equal((await launch("start")).plan, "Plus");
    assert.equal((await launch("welcome")).claimed, true);
    assert.equal((await launch("welcome")).claimed, false);
    assert.equal((await launch("reveal")).rewardUntil, null);
    await db.exec(`reset role; update membership_trials set starts_at=now()-interval '32 days', ends_at=now()-interval '1 day' where user_id='${c}';
      set role authenticated;`);
    assert.equal((await launch("status")).rewardAvailable, true);
    assert.equal((await launch("prompt")).claimed, true);
    assert.equal((await launch("prompt")).claimed, false);
    assert.ok((await launch("reveal")).rewardUntil);
    const order =
      "select (membership_begin_order($1,'cashfree',$2,$3,$4::text[],$5,$6)).id as id";
    const reward = [c, "monthly", "personal", [], true, 5310];
    await assert.rejects(db.query(order, reward), /permission denied/);
    await db.exec("reset role; set role service_role");
    await assert.rejects(
      db.query(order, [c, "monthly", "personal", [], true, 5290]),
      /price changed/,
    );
    const discounted = (await db.query(order, reward)).rows[0].id;
    assert.equal((await db.query(order, reward)).rows[0].id, discounted);
    await db.query("select billing_capture($1,'discounted',5310)", [
      discounted,
    ]);
    await assert.rejects(db.query(order, reward), /already used/);
    await db.exec(`reset role; set role authenticated; set qa.uid='${e}'`);
    assert.equal((await launch("status")).firstMonthOffer, true);
    await db.exec("reset role; set role service_role");
    const family = (
      await db.query(order, [
        e,
        "yearly",
        "family",
        ["d@example.com"],
        false,
        74800,
      ])
    ).rows[0].id;
    await db.query("select billing_capture($1,'family',74800)", [family]);
    await assert.rejects(db.query(order, [e, "monthly", "personal", [], true, 5310]), /already used/);
    await db.exec(`reset role; set role authenticated; set qa.uid='${e}'`);
    assert.equal((await launch("status")).firstMonthOffer, false);
    await db.exec(`reset role; set role authenticated; set qa.uid='${c}';`);
    await assert.rejects(
      db.query("select membership_family($1)", [family]),
      /unavailable/,
    );
    await db.exec(`set qa.uid='${d}';`);
    assert.equal(
      (await db.query("select membership_family() result")).rows[0].result
        .incoming.length,
      1,
    );
    await db.query("select membership_family($1)", [family]);
    assert.equal((await launch("status")).plan, "Plus");

    await db.exec(`reset role; insert into split_groups values ('free-album','${a}');
      insert into split_members values ('free-album','${d}'),('free-album','${e}');
      set role authenticated; set qa.uid='${d}';`);
    const boost = async (apply) =>
      (
        await db.query(
          "select membership_photo_boost('free-album',$1) result",
          [apply],
        )
      ).rows[0].result;
    assert.equal((await boost(false)).remaining, 5);
    assert.equal((await boost(true)).capacityBytes, 6 * 1073741824);
    assert.equal((await boost(false)).remaining, 4);
    await assert.rejects(boost(true), /already has an active boost/);
    assert.equal((await boost(false)).remaining, 4);
    await db.exec(`set qa.uid='${e}'`);
    assert.equal((await boost(false)).remaining, 5);
    await db.exec(
      "reset role; insert into split_group_photos(group_id,file_size_bytes) values ('free-album',1073741824)",
    );
    await assert.rejects(
      db.exec(
        "insert into split_group_photos(group_id,file_size_bytes) values ('free-album',6442450944)",
      ),
      /out of space/,
    );

    // Recurring subscriptions across Personal monthly (discounted cycle 1), Personal yearly, and Family yearly renewals.
    await db.exec("reset role");
    await db.exec(
      await Deno.readTextFile(
        "supabase/migrations/20261129000400_recurring_subscriptions.sql",
      ),
    );
    const f = "60000000-0000-4000-8000-000000000006";
    const g = "70000000-0000-4000-8000-000000000007";
    await db.exec(`insert into auth.users(id,email) values
      ('${f}','f@example.com'),('${g}','g@example.com');`);

    const beginSub =
      "select membership_begin_subscription($1,'razorpay','sandbox',$2,$3,$4::text[],$5,$6,$7) as result";
    await db.exec(`set role authenticated; set qa.uid='${f}';`);
    await assert.rejects(
      db.query(beginSub, [f, "monthly", "personal", [], true, 5310, 5900]),
      /permission denied/,
    );

    await db.exec("reset role; set role service_role");
    await assert.rejects(
      db.query(beginSub, [f, "monthly", "personal", [], true, 5200, 5900]),
      /price changed/,
    );
    const monthlyBegun = (
      await db.query(beginSub, [f, "monthly", "personal", [], true, 5310, 5900])
    ).rows[0].result;
    const monthlySubId = monthlyBegun.subscription.id;
    await db.query(
      "update public.billing_subscriptions set gateway_plan_id='plan_m1', gateway_subscription_id='sub_m1', gateway_session_id='url_m1' where id=$1",
      [monthlySubId],
    );
    await db.query(
      "select billing_record_subscription_payment($1, 'pay_m_c1', 5310, now(), now() + interval '1 month', now() + interval '1 month', 'inv_m1', 'active')",
      [monthlySubId],
    );

    await db.exec(`reset role; set role authenticated; set qa.uid='${f}';`);
    const fStatus = await launch("status");
    assert.equal(fStatus.plan, "Plus");
    assert.equal(fStatus.firstMonthOffer, false);
    assert.equal(fStatus.activeSubscription.status, "active");
    assert.equal(fStatus.activeSubscription.paidCycles, 1);

    await db.exec("reset role; set role service_role");
    await assert.rejects(
      db.query(beginSub, [f, "yearly", "personal", [], false, 39900, 39900]),
      /already have an active auto-renewing subscription/,
    );

    // Renewal cycle 2 charges regular 5900 paise and is idempotent on replay.
    await db.query(
      "select billing_record_subscription_payment($1, 'pay_m_c2', 5900, now() + interval '1 month', now() + interval '2 months', now() + interval '2 months', 'inv_m2', 'active')",
      [monthlySubId],
    );
    await db.query(
      "select billing_record_subscription_payment($1, 'pay_m_c2', 5900, now() + interval '1 month', now() + interval '2 months', now() + interval '2 months', 'inv_m2', 'active')",
      [monthlySubId],
    );
    const fOrders = await db.query(
      "select cycle_number, amount_paise, status from billing_orders where subscription_id=$1 order by cycle_number",
      [monthlySubId],
    );
    assert.equal(fOrders.rows.length, 2);
    assert.equal(fOrders.rows[0].amount_paise, 5310);
    assert.equal(fOrders.rows[1].cycle_number, 2);
    assert.equal(fOrders.rows[1].amount_paise, 5900);

    // Cancel auto-renew keeps active access through period end while clearing next_charge_at.
    await db.query(
      "select billing_update_subscription_state($1, 'cancelled', null, null, true)",
      [monthlySubId],
    );
    await db.exec(`reset role; set role authenticated; set qa.uid='${f}';`);
    const afterCancel = await launch("status");
    assert.equal(afterCancel.plan, "Plus");
    assert.equal(afterCancel.activeSubscription.cancelAtPeriodEnd, true);
    assert.equal(afterCancel.activeSubscription.nextChargeAt, null);

    // Family yearly subscription carries seat acceptance seamlessly across renewal cycles.
    await db.exec("reset role; set role service_role");
    const famBegun = (
      await db.query(beginSub, [
        e,
        "yearly",
        "family",
        ["g@example.com"],
        false,
        74800,
        74800,
      ])
    ).rows[0].result;
    const famSubId = famBegun.subscription.id;
    await db.query(
      "update public.billing_subscriptions set gateway_plan_id='plan_f1', gateway_subscription_id='sub_f1', gateway_session_id='sess_f1' where id=$1",
      [famSubId],
    );
    await db.query(
      "select billing_record_subscription_payment($1, 'cf_fam_c1', 74800, now() - interval '364 days', now() + interval '1 day', now() + interval '1 day', null, 'active')",
      [famSubId],
    );

    await db.exec(`reset role; set role authenticated; set qa.uid='${g}';`);
    assert.equal((await db.query("select membership_family() result")).rows[0].result.incoming.length, 1);
    await db.query("select membership_family($1)", [famBegun.order.id]);
    assert.equal((await launch("status")).plan, "Plus");

    // Cycle 2 Family renewal updates seats automatically without requiring re-acceptance.
    await db.exec("reset role; set role service_role");
    await db.query(
      "select billing_record_subscription_payment($1, 'cf_fam_c2', 74800, now() + interval '1 day', now() + interval '366 days', now() + interval '366 days', null, 'active')",
      [famSubId],
    );
    await db.exec("reset role");
    const seatRows = await db.query(
      "select order_id, member_id from family_seats where subscription_id=$1 and email='g@example.com'",
      [famSubId],
    );
    assert.equal(seatRows.rows.length, 2);
    assert.ok(seatRows.rows.every((r) => r.member_id === g));

    await db.close();
  },
);
