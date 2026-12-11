begin;

-- Apply the narrow validation change to the unified ledger implementation.
-- The enrollment migration may already have wrapped that implementation.
do $migration$
declare
  implementation regprocedure := coalesce(
    to_regprocedure('public.family_finance_unified(text,uuid,jsonb)'),
    to_regprocedure('public.family_finance(text,uuid,jsonb)')
  );
  body text;
  amount_guard text := $old$coalesce((updated->>'amount')::numeric, 0) <= 0$old$;
  expense_amount text := $old$round((bill.payload->>'amount')::numeric * 100)$old$;
  actual_amount text := $new$coalesce(nullif((bill.payload->>'amount')::numeric, 0), (p->>'paid_amount')::numeric, 0)$new$;
begin
  body := pg_get_functiondef(implementation);
  if strpos(body, actual_amount) > 0 then return; end if;
  if strpos(body, amount_guard) = 0 or strpos(body, expense_amount) = 0 then
    raise exception 'Apply the unified Family ledger migration before enabling optional bill amounts';
  end if;
  body := replace(body, amount_guard, $new$coalesce((updated->>'amount')::numeric, -1) < 0$new$);
  body := replace(body, expense_amount,
    'round((' || actual_amount || ') * 100)');
  body := replace(body, $old$      perform public.family_finance_core('save', h, jsonb_build_object(
        'household_only', true,$old$,
    '      if ' || actual_amount || ' < 0.01 or ' || actual_amount || ' > 9999999999.99 then
        raise exception ''Enter a valid payment amount'';
      end if;
      perform public.family_finance_core(''save'', h, jsonb_build_object(
        ''household_only'', true,');
  if strpos(body, 'Enter a valid payment amount') = 0 then
    raise exception 'Family bill payment validation could not be updated';
  end if;
  execute body;
end $migration$;

notify pgrst, 'reload schema';
commit;
