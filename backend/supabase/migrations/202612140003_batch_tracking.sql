-- Track new receipts only. Legacy stock has no inferred expiry.
alter table public.product_batches add column receipt_item_id uuid unique references public.stock_receipt_items(id);
create index batches_fefo on public.product_batches(store_id,product_id,expiry_date,received_at,id)
  where quantity_remaining>0;
create table public.batch_consumption(
 movement_id uuid not null references public.stock_movements(id),
 batch_id uuid not null references public.product_batches(id),
 quantity bigint not null check(quantity>0),
 primary key(movement_id,batch_id)
);
alter table public.batch_consumption enable row level security;
revoke all on public.batch_consumption from public,authenticated,anon;

create function public.bin_track_receipt() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 insert into public.product_batches(store_id,product_id,receipt_id,receipt_item_id,quantity_received,
   quantity_remaining,purchase_price,purchase_unit)
 values(new.store_id,new.product_id,new.receipt_id,new.id,new.base_quantity,new.base_quantity,new.unit_cost,new.unit_name);
 return new;
end $$;
create trigger track_receipt after insert on public.stock_receipt_items
 for each row execute function public.bin_track_receipt();

create function public.bin_consume_batches() returns trigger
language plpgsql security definer set search_path='' as $$
declare batch record; remaining bigint; taken bigint;
begin
 if new.quantity_base<0 then
   remaining:=-new.quantity_base;
   for batch in select id,quantity_remaining from public.product_batches
     where store_id=new.store_id and product_id=new.product_id and quantity_remaining>0
     order by expiry_date nulls last,received_at,id for update
   loop
     taken:=least(remaining,batch.quantity_remaining);
     update public.product_batches set quantity_remaining=quantity_remaining-taken where id=batch.id;
     insert into public.batch_consumption values(new.id,batch.id,taken);
     remaining:=remaining-taken;
     exit when remaining=0;
   end loop;
 end if;
 return new;
end $$;
create trigger consume_batches after insert on public.stock_movements
 for each row when (new.quantity_base<0) execute function public.bin_consume_batches();

-- One reversal per sale, including sales with multiple units of one product.
create function public.bin_restore_batches() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 update public.product_batches b set quantity_remaining=b.quantity_remaining+x.qty
 from (select c.batch_id,sum(c.quantity)::bigint qty from public.batch_consumption c
    join public.stock_movements m on m.id=c.movement_id
    where m.store_id=new.store_id and m.sale_id=new.id and m.movement_type='sale'
    group by c.batch_id) x
 where b.id=x.batch_id and b.store_id=new.store_id;
 return new;
end $$;
create trigger restore_batches after update of status on public.sales
 for each row when (old.status='completed' and new.status='cancelled') execute function public.bin_restore_batches();

create function public.set_batch_expiry(p_store_id uuid,p_batch_id uuid,p_expiry date)
returns void language plpgsql security definer set search_path='' as $$
begin
 perform public.require_store_operation(p_store_id,'receive_stock');
 update public.product_batches set expiry_date=p_expiry where id=p_batch_id and store_id=p_store_id;
 if not found then raise exception 'Không tìm thấy lô'; end if;
 insert into public.audit_logs(store_id,actor_id,action,entity_type,entity_id,details)
 values(p_store_id,auth.uid(),'batch.expiry','product_batch',p_batch_id,jsonb_build_object('expiry',p_expiry));
end $$;

create view public.expiry_alerts with(security_invoker=true) as
 select id,store_id,product_id,quantity_remaining,expiry_date,
   expiry_date-(now() at time zone 'Asia/Ho_Chi_Minh')::date as days_left
 from public.product_batches where quantity_remaining>0
 and expiry_date<=(now() at time zone 'Asia/Ho_Chi_Minh')::date+30;
grant select on public.expiry_alerts to authenticated;
revoke all on function public.bin_track_receipt(),public.bin_consume_batches(),public.bin_restore_batches(),
 public.set_batch_expiry(uuid,uuid,date) from public,anon,authenticated;
grant execute on function public.set_batch_expiry(uuid,uuid,date) to authenticated;
