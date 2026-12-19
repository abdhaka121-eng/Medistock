revoke all on function public.confirm_supplier_invoice(text,text,numeric,jsonb) from anon;
revoke all on function public.admin_stock_overview() from anon;
grant execute on function public.confirm_supplier_invoice(text,text,numeric,jsonb) to authenticated;
grant execute on function public.admin_stock_overview() to authenticated;
