# MediStock — Smart Pharmacy Management System

A fresh, independent pharmacy-management application for Android and Web, built with Flutter.

## Project boundaries
- This repository is exclusively for MediStock.
- Green Paper / Paper House is a separate project and must never be modified from here.
- Supabase credentials and service-role keys must never be committed.

## Planned modules
1. Medicine catalogue and configurable categories
2. Inventory, batch/expiry tracking, and stock movements
3. Purchases, suppliers, and reorder lists
4. Sales, invoices, returns, and unit conversion (piece/strip/box/bottle)
5. Reports: daily sales, profit, stock valuation, and salesperson performance
6. User roles, permissions, persistent sessions, and admin-managed settings
7. Audit log and backup/restore

## Architecture
- Flutter app: Android + Web
- Supabase: Auth, PostgreSQL, Storage, and server-side functions
- Separate Admin and Staff themes and navigation
- All configurable features are managed through the Admin Panel

## Development status
- [x] Fresh private repository created
- [x] Flutter application shell started
- [ ] Supabase project and schema
- [ ] Authentication and role permissions
- [ ] Medicine, inventory, purchase, and sales modules
- [ ] Reports, audit log, and backups

## Run locally
Install Flutter SDK, then:
```bash
flutter pub get
flutter run -d chrome
```

Do not place Supabase service-role credentials in client code. Use public anon/publishable credentials only in the client and enforce authorization with database policies and server-side functions.
