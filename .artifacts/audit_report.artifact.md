# StockMaster Pro – Comprehensive Project Audit Report

This report presents a thorough audit of the **StockMaster Pro** Flutter offline-first Inventory Management System codebase, architecture, database schema, product module, integrations, code quality, and alignment with enterprise product requirements.

---

## 1. Existing Project Architecture

- **Project Type**: Cross-Platform Flutter Application (Android, iOS, Windows, macOS, Linux, Web).
- **SDK & Flutter Version**: Dart SDK `>=3.0.0 <4.0.0`, Flutter SDK with Material Design 3.
- **State Management**: `Provider` package (`ChangeNotifier` / `MultiProvider` at root in `main.dart`).
- **Database & Storage**: SQLite (`sqflite`, `sqflite_common_ffi`, `sqflite_common_ffi_web`) for local offline-first persistence; `path_provider` for document storage; `shared_preferences` for key-value settings.
- **Routing & Navigation**: Named routes (`AppRoutes` defined in `app_routes.dart` and registered in `main.dart`).
- **Layout & Responsive Architecture**: Custom `Responsive` utility (`isMobile`, `isTablet`, `isDesktop`) and `AppLayout` component providing persistent desktop navigation sidebars and mobile sliding drawers.

---

## 2. Existing Database Structure

- **Database Name & Version**: Defined in `AppConstants` (`dbName`, `dbVersion`).
- **Core Tables**:
  - `roles`, `user_permissions`, `users` (Authentication & RBAC).
  - `categories` (Supports hierarchical categories via `parent_id`, unique names, `image_path`, soft delete `is_deleted`).
  - `products` (Comprehensive schema: `id`, `name`, `sku`, `barcode`, `hsn_sac`, `category_id`, `subcategory_id`, `parent_product_id`, `variant_name`, `purchase_price`, `selling_price`, `wholesale_price`, `gst_rate`, `brand`, `current_stock`, `min_stock`, `unit`, `description`, `image_path`, `status`, `is_deleted`, timestamps).
  - `suppliers`, `customers`, `customer_ledger`, `supplier_ledger`.
  - `purchases`, `purchase_items`, `sales`, `sale_items`, `product_batches`, `stock_transactions`.
  - `expenses`, `expense_categories`, `discounts`, `cash_book`, `app_settings`.
- **Foreign Key Constraints & Indexes**: Foreign keys enabled (`PRAGMA foreign_keys = ON`), indexes on `sku`, `barcode`, `category_id`, `stock_transactions(entry_date)`.
- **Migration Strategy**: Version-based incremental upgrades in `DatabaseHelper._onUpgrade` (versions 1 through 4+).

---

## 3. Existing Product Features

- **Product List**: Supports pagination/loading, grid view, list view, search by name/SKU/barcode, filters (category, brand, stock level, status), and multi-select bulk actions.
- **Add / Edit Product Form (`ProductFormDialog`)**: Full form with basic info, categories/subcategories, pricing, GST, stock limits, units, image picker, and online barcode lookup integration.
- **Barcode Scanner & Lookup**: Powered by `mobile_scanner` supporting camera scanning, manual entry, local SQLite lookup, and multi-database online fallback (**Open Food Facts**, **Open Beauty Facts**, **Open Products Facts**).
- **Product Details & Batches**: Modal bottom sheet / view displaying pricing, margins, stock status, description, and batch-wise inventory tracking.
- **Product Duplication**: One-tap product cloning with auto-generated SKU and reset stock.
- **Import / Export**: CSV export and CSV import with validation reporting.

---

## 4. Working and Incomplete Functionality

- **Working**:
  - Offline SQLite persistence & multi-provider state management.
  - Barcode scanning, EAN-13 generation, and online product lookup.
  - Category management (Add, Edit, Delete, Search).
  - POS cart integration, sales checkout, purchases, stock adjustments, and supplier/customer ledgers.
- **Incomplete / Partial**:
  - Three-level category hierarchy (currently supports 2 levels: parent and subcategory).
  - Advanced custom fields per product category.
  - Recycle bin / soft-delete restore UI.
  - Push notifications or advanced alert center (expiry alerts exist in summary, but full notification center is partial).

---

## 5. Bugs and Technical Problems

- **Deprecated Widget Bindings**: Minor deprecation warnings for `initialValue` vs `value` in form fields across various dialogs.
- **BuildContext Across Async Gaps**: Lints regarding `BuildContext` usage across asynchronous gaps in several provider actions.
- **Unnecessary Imports**: Minor lint warnings for unused or redundant package imports.

---

## 6. Missing Functionality (vs Target Requirements)

- Third-level subcategories (deep hierarchical tree).
- Advanced custom dynamic attributes/fields per product category.
- Dedicated Recycle Bin / Soft-Delete Restore management screen.
- Advanced Barcode Label Designer (custom printable tag templates).
- Smart Product Merging & Duplicate Detection engine.

---

## 7. Files That Will Need Modification (For Future Phases)
- `lib/models/product_model.dart`
- `lib/services/product_service.dart`
- `lib/providers/product_provider.dart`
- `lib/screens/products/products_screen.dart`
- `lib/core/database/database_helper.dart`

---

## 8. New Files That May Be Required
- `lib/models/custom_field_model.dart`
- `lib/screens/products/recycle_bin_screen.dart`
- `lib/screens/products/barcode_label_designer_screen.dart`

---

## 9. Database Migration Requirements
- Future enhancements (e.g. 3-level categories or custom fields) will require incremental schema upgrades in `DatabaseHelper._onUpgrade` (e.g. adding `level` or `custom_attributes` JSON columns) without resetting or destroying existing user data.

---

## 10. Recommended Implementation Sequence
1. Audit sign-off and user approval (Current Step).
2. Advanced Category Hierarchy & Custom Attributes.
3. Recycle Bin & Soft-Delete Restore mechanism.
4. Barcode Label Designer & Custom Template Printing.
5. Smart Duplicate Detection & Product Merging.

---

## 11. Risks and Precautions
- **Zero Data Loss**: All database operations must strictly preserve existing user products, transactions, and ledgers.
- **Backward Compatibility**: Schema migrations must be additive and wrapped in try-catch blocks to prevent crashes on existing installations.
