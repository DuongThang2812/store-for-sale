-- All callers, including direct Data API calls, share the store creation quota.
create index stores_creator_time on public.stores(created_by, created_at);
create function public.bin_limit_stores() returns trigger
language plpgsql security definer set search_path='' as $$
begin
  perform pg_advisory_xact_lock(hashtextextended('new-shop:'||new.created_by::text,0));
  if (select count(*) from public.stores where created_by=new.created_by
      and created_at > now()-interval '1 hour') >= 10 then
    raise sqlstate 'PT429' using message='Vui lòng thử tạo cửa hàng sau.';
  end if;
  return new;
end $$;
revoke all on function public.bin_limit_stores() from public,anon,authenticated;
create trigger bin_limit_stores before insert on public.stores
for each row execute function public.bin_limit_stores();

-- A negative lookup is not proof of failure: an uncommitted transaction is invisible.
create function public.transaction_status(p_store_id uuid,p_request_id uuid)
returns table(operation text,record_id uuid,state text)
language plpgsql stable security definer set search_path='' as $$
declare actor uuid:=auth.uid();
begin
  if actor is null or not public.is_store_member(p_store_id) then
    raise insufficient_privilege;
  end if;
  return query
  select 'sale'::text,id,status::text from public.sales
    where store_id=p_store_id and client_request_id=p_request_id and created_by=actor
    and public.can_store_operation(p_store_id,'sell')
  union all
  select 'payment'::text,id,'completed'::text from public.debt_payments
    where store_id=p_store_id and client_request_id=p_request_id and created_by=actor
    and public.can_store_operation(p_store_id,'manage_debt')
  union all
  select 'receipt'::text,id,'completed'::text from public.stock_receipts
    where store_id=p_store_id and client_request_id=p_request_id and created_by=actor
    and public.can_store_operation(p_store_id,'receive_stock')
  union all
  select 'adjust'::text,id,'completed'::text from public.stock_movements
    where store_id=p_store_id and client_request_id=p_request_id and created_by=actor
    and public.can_store_operation(p_store_id,'manage_shop')
  union all
  select 'count'::text,id,'completed'::text from public.inventory_counts
    where store_id=p_store_id and client_request_id=p_request_id and created_by=actor
    and public.can_store_operation(p_store_id,'manage_shop');
end $$;

-- Owner-only cash drawer. One open shift per shop. All amounts are VND.
create table public.drawer_events(
  id uuid primary key default extensions.gen_random_uuid(),
  store_id uuid not null references public.stores(id),
  shift_id uuid not null,
  actor uuid not null references auth.users(id),
  request_id uuid not null,
  kind text not null check(kind in ('open','close','expense','income')),
  amount bigint not null check(amount between 0 and 999999999999),
  note text not null check(length(note)<=300),
  occurred_at timestamptz not null default clock_timestamp(),
  unique(store_id,request_id)
);
create index drawer_by_shift on public.drawer_events(store_id,shift_id,kind);
create unique index drawer_boundaries on public.drawer_events(store_id,shift_id,kind)
  where kind in ('open','close');
alter table public.drawer_events enable row level security;
revoke all on public.drawer_events from public,anon,authenticated;
grant select on public.drawer_events to authenticated;
create policy owner_read on public.drawer_events for select to authenticated
using(public.is_store_owner(store_id));

create function public.drawer_entry(p_store_id uuid,p_request_id uuid,p_kind text,p_amount bigint,
 p_shift_id uuid default null,p_note text default '')
returns uuid language plpgsql security definer set search_path='' as $$
declare prev public.drawer_events; active_shift uuid; note_text text:=btrim(coalesce(p_note,''));
begin
  perform public.require_store_operation(p_store_id,'manage_shop');
  if not public.is_store_owner(p_store_id) then raise insufficient_privilege; end if;
  perform pg_advisory_xact_lock(hashtextextended('drawer:'||p_store_id::text,0));
  select * into prev from public.drawer_events where store_id=p_store_id and request_id=p_request_id;
  if found then
    if (prev.kind,prev.amount,prev.note,prev.shift_id,prev.actor) is distinct from
       (p_kind,p_amount,note_text,case when p_kind='open' then p_request_id else p_shift_id end,auth.uid())
       then raise exception 'Mã giao dịch đã dùng'; end if;
    return prev.shift_id;
  end if;
  select e.shift_id into active_shift from public.drawer_events e
    where e.store_id=p_store_id and e.kind='open' and not exists (
      select from public.drawer_events c where c.store_id=e.store_id and c.shift_id=e.shift_id and c.kind='close');
  if p_kind='open' then
    if active_shift is not null or p_shift_id is not null then raise exception 'Kiểm tra ca đang mở'; end if;
    active_shift:=p_request_id;
  elsif active_shift is null or active_shift is distinct from p_shift_id then
    raise exception 'Ca không còn mở';
  end if;
  if p_kind in ('expense','income') and (p_amount=0 or note_text='') then
    raise exception 'Cần số tiền và lý do';
  end if;
  insert into public.drawer_events(store_id,shift_id,actor,request_id,kind,amount,note)
    values(p_store_id,active_shift,auth.uid(),p_request_id,p_kind,p_amount,note_text);
  return active_shift;
end $$;

-- Cash sales, cash debt collections and cancellations are counted once.
-- Cancellation RPC does not capture refund method. Expose refunds separately.
create function public.drawer_report(p_store_id uuid,p_shift_id uuid)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare start_at timestamptz; end_at timestamptz; manual bigint; counted bigint;
  sold bigint; collected bigint; refunds bigint;
begin
  if auth.uid() is null or not public.is_store_owner(p_store_id) then raise insufficient_privilege; end if;
  select min(occurred_at) filter(where kind='open'),max(occurred_at) filter(where kind='close'),
    sum(case kind when 'close' then 0 when 'expense' then -amount else amount end),
    max(amount) filter(where kind='close') into start_at,end_at,manual,counted
    from public.drawer_events where store_id=p_store_id and shift_id=p_shift_id;
  if start_at is null then raise exception 'Không tìm thấy ca'; end if;
  end_at:=coalesce(end_at,clock_timestamp());
  select coalesce(sum(total_amount),0) into sold from public.sales where store_id=p_store_id
    and payment_type='cash' and created_at>=start_at and created_at<end_at;
  select coalesce(sum(amount),0) into collected from public.debt_payments where store_id=p_store_id
    and payment_method='cash' and created_at>=start_at and created_at<end_at;
  select coalesce(sum(refund_amount),0) into refunds from public.sales where store_id=p_store_id
    and cancelled_at>=start_at and cancelled_at<end_at;
  return jsonb_build_object('cash_sales',sold,'cash_collections',collected,'refunds_all_methods',refunds,
    'expected_before_refunds',manual+sold+collected,'counted',counted,
    'difference',case when refunds=0 then counted-manual-sold-collected end);
end $$;

revoke all on function public.transaction_status(uuid,uuid),public.drawer_entry(uuid,uuid,text,bigint,uuid,text),
 public.drawer_report(uuid,uuid) from public,anon;
grant execute on function public.transaction_status(uuid,uuid),public.drawer_entry(uuid,uuid,text,bigint,uuid,text),
 public.drawer_report(uuid,uuid) to authenticated;
