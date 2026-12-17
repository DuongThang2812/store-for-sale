-- Require a verified second factor for financial journal writes when enrolled.
create function public.bin_finance_step_up() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if exists(select from auth.mfa_factors where user_id=auth.uid() and status='verified')
    and (nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'aal') is distinct from 'aal2' then
   raise insufficient_privilege using message='Cần xác thực hai bước để ghi sổ.';
 end if;
 return new;
end $$;
revoke all on function public.bin_finance_step_up() from public,anon,authenticated;
create trigger drawer_step_up before insert on public.drawer_events
 for each row execute function public.bin_finance_step_up();
create trigger supplier_step_up before insert on public.supplier_entries
 for each row execute function public.bin_finance_step_up();
