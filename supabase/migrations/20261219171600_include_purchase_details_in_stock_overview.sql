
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
      m.id as medicine_id,m.name as product_name,m.generic_name,m.manufacturer,m.strength,m.dosage_form,
      pi.supplier_name,pi.invoice_number,pi.total_tp,pi.vat_amount,pi.company_payable,pi.medistock_payable,
      pii.box_quantity,pii.pieces_per_box,pii.total_pieces,pii.unit_tp,pii.line_total,pii.vat_amount as item_vat_amount,pii.per_piece_cost
    from public.medicine_batches mb join public.medicines m on m.id=mb.medicine_id
      left join public.purchase_invoice_items pii on pii.batch_id=mb.id
      left join public.purchase_invoices pi on pi.id=pii.purchase_invoice_id where m.is_active=true
  ) x;
  return v_result;
end;
$$;
revoke all on function public.admin_stock_overview() from public;
grant execute on function public.admin_stock_overview() to authenticated;
