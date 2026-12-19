create unique index if not exists suppliers_name_ci_uidx
  on public.suppliers (lower(btrim(name)));
create unique index if not exists medicines_name_manufacturer_ci_uidx
  on public.medicines (lower(btrim(name)), lower(coalesce(btrim(manufacturer), '')));

create table if not exists public.purchase_invoices (
  id uuid primary key default gen_random_uuid(),
  supplier_id uuid not null references public.suppliers(id),
  supplier_name text not null,
  invoice_number text not null,
  total_tp numeric(18,2) not null check (total_tp >= 0),
  company_payable numeric(18,2) not null check (company_payable >= 0),
  vat_amount numeric(18,2) not null check (vat_amount >= 0),
  medistock_payable numeric(18,2) not null check (medistock_payable >= 0),
  created_by uuid references public.profiles(id),
  created_at timestamptz not null default now(),
  constraint purchase_invoices_supplier_invoice_unique unique (supplier_id, invoice_number)
);
alter table public.purchase_invoices enable row level security;

create table if not exists public.purchase_invoice_items (
  id uuid primary key default gen_random_uuid(),
  purchase_invoice_id uuid not null references public.purchase_invoices(id) on delete restrict,
  line_number integer not null check (line_number > 0),
  original_product_name text not null,
  medicine_id uuid not null references public.medicines(id),
  batch_id uuid not null references public.medicine_batches(id),
  box_quantity integer not null check (box_quantity > 0),
  pieces_per_box integer not null check (pieces_per_box > 0),
  total_pieces integer not null check (total_pieces = box_quantity * pieces_per_box),
  unit_tp numeric(18,2) not null check (unit_tp >= 0),
  line_total numeric(18,2) not null check (line_total >= 0),
  per_piece_cost numeric(18,6) not null check (per_piece_cost >= 0),
  created_at timestamptz not null default now(),
  constraint purchase_invoice_items_line_unique unique (purchase_invoice_id, line_number)
);
alter table public.purchase_invoice_items enable row level security;

create or replace function public.confirm_supplier_invoice(
  p_supplier_name text, p_invoice_number text, p_company_payable numeric, p_items jsonb
) returns jsonb
language plpgsql security definer set search_path = public, pg_temp
as $$
declare
  v_user uuid := auth.uid(); v_role text; v_supplier_id uuid; v_invoice_id uuid;
  v_total_tp numeric(18,2) := 0; v_vat numeric(18,2); v_medistock_payable numeric(18,2);
  v_item jsonb; v_line integer := 0; v_name text; v_qty integer; v_pack integer;
  v_total_pieces integer; v_unit_tp numeric(18,2); v_line_total numeric(18,2);
  v_per_piece numeric(18,6); v_medicine_id uuid; v_batch_id uuid; v_lot text;
begin
  if v_user is null then raise exception 'AUTH_REQUIRED'; end if;
  select role into v_role from public.profiles where id=v_user and is_active=true;
  if coalesce(v_role,'') not in ('admin','super_admin') then raise exception 'ADMIN_ONLY'; end if;
  if nullif(btrim(p_supplier_name),'') is null then raise exception 'SUPPLIER_REQUIRED'; end if;
  if nullif(btrim(p_invoice_number),'') is null then raise exception 'INVOICE_NUMBER_REQUIRED'; end if;
  if p_company_payable is null or p_company_payable < 0 then raise exception 'INVALID_COMPANY_PAYABLE'; end if;
  if jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items)=0 then raise exception 'ITEMS_REQUIRED'; end if;

  insert into public.suppliers(name) values (btrim(p_supplier_name))
  on conflict (lower(btrim(name))) do update set name=excluded.name returning id into v_supplier_id;
  if exists (select 1 from public.purchase_invoices where supplier_id=v_supplier_id
    and lower(btrim(invoice_number))=lower(btrim(p_invoice_number))) then raise exception 'DUPLICATE_INVOICE'; end if;

  for v_item in select value from jsonb_array_elements(p_items) loop
    v_line:=v_line+1; v_name:=nullif(btrim(v_item->>'product_name'),'');
    v_qty:=nullif(v_item->>'box_quantity','')::integer;
    v_pack:=nullif(v_item->>'pieces_per_box','')::integer;
    v_unit_tp:=nullif(v_item->>'unit_tp','')::numeric;
    if v_name is null or v_qty is null or v_qty<=0 or v_pack is null or v_pack<=0 or v_unit_tp is null or v_unit_tp<0 then
      raise exception 'INVALID_ITEM_AT_LINE_%',v_line;
    end if;
    v_total_pieces:=v_qty*v_pack; v_line_total:=round(v_qty*v_unit_tp,2); v_total_tp:=v_total_tp+v_line_total;
  end loop;

  v_vat:=round(v_total_tp*0.05,2); v_medistock_payable:=round(p_company_payable-v_vat,2);
  if v_medistock_payable<0 then raise exception 'VAT_EXCEEDS_COMPANY_PAYABLE'; end if;
  insert into public.purchase_invoices(supplier_id,supplier_name,invoice_number,total_tp,company_payable,vat_amount,medistock_payable,created_by)
  values(v_supplier_id,btrim(p_supplier_name),btrim(p_invoice_number),v_total_tp,round(p_company_payable,2),v_vat,v_medistock_payable,v_user)
  returning id into v_invoice_id;

  v_line:=0;
  for v_item in select value from jsonb_array_elements(p_items) loop
    v_line:=v_line+1; v_name:=btrim(v_item->>'product_name');
    v_qty:=(v_item->>'box_quantity')::integer; v_pack:=(v_item->>'pieces_per_box')::integer;
    v_total_pieces:=v_qty*v_pack; v_unit_tp:=round((v_item->>'unit_tp')::numeric,2);
    v_line_total:=round(v_qty*v_unit_tp,2); v_per_piece:=round(v_line_total/v_total_pieces,6);
    select id into v_medicine_id from public.medicines
      where lower(btrim(name))=lower(v_name) and lower(coalesce(btrim(manufacturer),''))=''
      order by created_at limit 1;
    if v_medicine_id is null then
      insert into public.medicines(name,unit,is_active) values(v_name,'piece',true) returning id into v_medicine_id;
    end if;
    v_lot:='MS-'||upper(substr(replace(v_invoice_id::text,'-',''),1,8))||'-'||lpad(v_line::text,3,'0');
    insert into public.medicine_batches(medicine_id,batch_number,purchase_price,sale_price,stock_quantity)
      values(v_medicine_id,v_lot,v_per_piece,0,v_total_pieces) returning id into v_batch_id;
    insert into public.stock_movements(batch_id,movement_type,quantity,note,created_by)
      values(v_batch_id,'purchase',v_total_pieces,'Supplier invoice '||btrim(p_invoice_number)||'; internal lot '||v_lot,v_user);
    insert into public.purchase_invoice_items(purchase_invoice_id,line_number,original_product_name,medicine_id,batch_id,box_quantity,pieces_per_box,total_pieces,unit_tp,line_total,per_piece_cost)
      values(v_invoice_id,v_line,v_name,v_medicine_id,v_batch_id,v_qty,v_pack,v_total_pieces,v_unit_tp,v_line_total,v_per_piece);
  end loop;
  insert into public.audit_logs(user_id,action,details)
    values(v_user,'supplier_invoice_stock_added',jsonb_build_object('invoice_id',v_invoice_id,'supplier',btrim(p_supplier_name),
      'invoice_number',btrim(p_invoice_number),'items',v_line,'total_pieces',(select coalesce(sum(total_pieces),0) from public.purchase_invoice_items where purchase_invoice_id=v_invoice_id)));
  return jsonb_build_object('success',true,'invoice_id',v_invoice_id,'items_added',v_line,'total_tp',v_total_tp,
    'vat_amount',v_vat,'company_payable',round(p_company_payable,2),'medistock_payable',v_medistock_payable);
end;
$$;

create or replace function public.admin_stock_overview()
returns jsonb language plpgsql security definer set search_path=public,pg_temp
as $$
declare v_user uuid:=auth.uid(); v_role text; v_result jsonb;
begin
  if v_user is null then raise exception 'AUTH_REQUIRED'; end if;
  select role into v_role from public.profiles where id=v_user and is_active=true;
  if coalesce(v_role,'') not in ('admin','super_admin') then raise exception 'ADMIN_ONLY'; end if;
  select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]'::jsonb) into v_result from (
    select mb.id as batch_id,mb.batch_number,mb.stock_quantity,mb.purchase_price as per_piece_purchase_cost,mb.sale_price,mb.created_at,
      m.id as medicine_id,m.name as product_name,m.generic_name,m.manufacturer,
      pi.supplier_name,pi.invoice_number,pi.total_tp,pi.vat_amount,pi.company_payable,pi.medistock_payable,
      pii.box_quantity,pii.pieces_per_box,pii.total_pieces,pii.unit_tp,pii.line_total,pii.per_piece_cost
    from public.medicine_batches mb join public.medicines m on m.id=mb.medicine_id
      left join public.purchase_invoice_items pii on pii.batch_id=mb.id
      left join public.purchase_invoices pi on pi.id=pii.purchase_invoice_id where m.is_active=true
  ) x;
  return v_result;
end;
$$;

revoke all on function public.confirm_supplier_invoice(text,text,numeric,jsonb) from public;
grant execute on function public.confirm_supplier_invoice(text,text,numeric,jsonb) to authenticated;
revoke all on function public.admin_stock_overview() from public;
grant execute on function public.admin_stock_overview() to authenticated;
