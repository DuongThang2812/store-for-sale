-- Explicitly mark an unpaid balance for a receipt. Older receipts are not assumed unpaid.
create table public.supplier_entries(
 store_id uuid not null,
 receipt_id uuid not null,
 request_id uuid not null,
 actor uuid not null references auth.users(id),
 kind text not null check(kind in ('credit','payment')),
 amount bigint not null check(amount>0),
 created_at timestamptz not null default now(),
 primary key(store_id,request_id),
 foreign key(store_id,receipt_id) references public.stock_receipts(store_id,id)
);
create unique index one_supplier_credit on public.supplier_entries(store_id,receipt_id) where kind='credit';
create index supplier_entries_receipt on public.supplier_entries(store_id,receipt_id);
alter table public.supplier_entries enable row level security;
revoke all on public.supplier_entries from public,anon,authenticated;
grant select on public.supplier_entries to authenticated;
create policy supplier_owner_read on public.supplier_entries for select to authenticated
 using(public.is_store_owner(store_id));

create function public.supplier_entry(p_store_id uuid,p_request_id uuid,p_receipt_id uuid,p_kind text,p_amount bigint)
returns bigint language plpgsql security definer set search_path='' as $$
declare total bigint; debt bigint; prior public.supplier_entries;
begin
 perform public.require_store_operation(p_store_id,'manage_shop');
 if not public.is_store_owner(p_store_id) then raise insufficient_privilege; end if;
 select total_cost into total from public.stock_receipts
   where store_id=p_store_id and id=p_receipt_id and supplier_id is not null for update;
 if not found then raise exception 'Phiếu nhập cần có nhà cung cấp'; end if;
 select coalesce(sum(case kind when 'credit' then amount else -amount end),0) into debt
   from public.supplier_entries where store_id=p_store_id and receipt_id=p_receipt_id;
 select * into prior from public.supplier_entries where store_id=p_store_id and request_id=p_request_id;
 if found then
   if (prior.receipt_id,prior.actor,prior.kind,prior.amount) is distinct from
      (p_receipt_id,auth.uid(),p_kind,p_amount) then raise exception 'Mã giao dịch đã sử dụng'; end if;
   return debt;
 end if;
 if p_kind='credit' and p_amount>total or p_kind='payment' and p_amount>debt then
   raise exception 'Vượt quá số tiền trên phiếu hoặc dư nợ';
 end if;
 insert into public.supplier_entries(store_id,request_id,receipt_id,actor,kind,amount)
   values(p_store_id,p_request_id,p_receipt_id,auth.uid(),p_kind,p_amount);
 return debt+case p_kind when 'credit' then p_amount else -p_amount end;
end $$;

create view public.supplier_balances with(security_invoker=true) as
 select e.store_id,r.supplier_id,e.receipt_id,sum(case kind when 'credit' then amount else -amount end)::bigint outstanding
 from public.supplier_entries e join public.stock_receipts r on r.id=e.receipt_id and r.store_id=e.store_id
 group by e.store_id,r.supplier_id,e.receipt_id;

create view public.stock_alerts with(security_invoker=true) as
 select store_id,id product_id,name,stock_base,base_unit,low_stock_threshold
 from public.products where is_active and stock_base<=low_stock_threshold;

-- Profit is provisional when not all operating costs have been entered.
create function public.operating_report(p_store_id uuid,p_day date)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare start_at timestamptz:=p_day::timestamp at time zone 'Asia/Ho_Chi_Minh';
  end_at timestamptz:=start_at+interval '24 hours';
  revenue bigint; costs bigint; missing bigint; expenses bigint; extra bigint;
begin
 if auth.uid() is null or not public.is_store_owner(p_store_id) then raise insufficient_privilege; end if;
 if p_day is null then raise exception 'Cần chọn ngày'; end if;
 select coalesce(sum(i.line_total),0),coalesce(sum(i.cost_total),0),count(*) filter(where i.cost_total is null)
   into revenue,costs,missing from public.sales s join public.sale_items i
    on i.store_id=s.store_id and i.sale_id=s.id
   where s.store_id=p_store_id and s.status='completed' and s.created_at>=start_at and s.created_at<end_at;
 select coalesce(sum(amount) filter(where kind='expense'),0),coalesce(sum(amount) filter(where kind='income'),0)
   into expenses,extra from public.drawer_events where store_id=p_store_id and occurred_at>=start_at and occurred_at<end_at;
 return jsonb_build_object('revenue',revenue,'missing_cost_lines',missing,'known_cost',costs,
   'operating_expenses',expenses,'other_income',extra,
   'estimated_profit',case when missing=0 then revenue-costs-expenses+extra end);
end $$;

create table public.unit_barcodes(
 store_id uuid not null, product_id uuid not null, unit_key text not null,
 barcode text not null check(barcode ~ '^[0-9]{8,18}$'),
 primary key(store_id,barcode),
 foreign key(store_id,product_id,unit_key) references public.product_units(store_id,product_id,unit_key) on delete cascade
);
alter table public.unit_barcodes enable row level security;
revoke all on public.unit_barcodes from public,anon,authenticated;
create policy barcode_read on public.unit_barcodes for select to authenticated using(public.is_store_member(store_id));
create function public.assign_barcode(p_store_id uuid,p_product_id uuid,p_unit_key text,p_barcode text)
returns void language plpgsql security definer set search_path='' as $$
begin
 perform public.require_store_operation(p_store_id,'manage_shop');
 if not public.is_store_owner(p_store_id) then raise insufficient_privilege; end if;
 insert into public.unit_barcodes values(p_store_id,p_product_id,p_unit_key,p_barcode)
   on conflict do nothing;
 if not exists(select from public.unit_barcodes where store_id=p_store_id and barcode=p_barcode
      and product_id=p_product_id and unit_key=p_unit_key) then raise exception 'Mã vạch đã dùng'; end if;
end $$;
grant select on public.unit_barcodes,public.stock_alerts,public.supplier_balances to authenticated;
revoke all on function public.supplier_entry(uuid,uuid,uuid,text,bigint),
 public.operating_report(uuid,date),public.assign_barcode(uuid,uuid,text,text) from public,anon;
grant execute on function public.supplier_entry(uuid,uuid,uuid,text,bigint),
 public.operating_report(uuid,date),public.assign_barcode(uuid,uuid,text,text) to authenticated;
