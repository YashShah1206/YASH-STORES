# MASTER PROJECT PROMPT
# Smart Wholesale Business Management System

## 1. Project Overview

Build a complete, professional, production-ready Smart Wholesale Business Management System for a Gutka, Pan Masala and Tobacco Products Wholesale Business.

The main objective is to manage the entire wholesale business from one Android mobile application.

The application must simplify:
- Product management.
- Inventory management.
- Wholesale billing.
- Product identification.
- Customer and retailer management.
- Supplier management.
- Purchase management.
- Payment and credit management.
- Business expenses.
- Daily, weekly, monthly and yearly reports.

Currently, the shop has approximately 200 different products. The application must support thousands of products in the future.

Multiple family members must be able to use the application from their own Android phones, accessing the same centralized shop database.

A PC application is not required initially. However, design the backend and API architecture so that a PC web dashboard can be developed in the future without changing the existing business logic or database.

The application must be reliable enough for real daily business operations.

---

# 2. Technology Stack

Use the following technology stack.

### Android Frontend
- Flutter
- Dart
- Material 3 Design
- Clean Architecture
- Riverpod for state management
- GoRouter for navigation
- Dio for API communication
- Local database using Drift or SQLite

### Backend
- Node.js
- NestJS
- TypeScript
- REST API architecture
- Prisma ORM
- JWT authentication
- Role-based access control

### Database
- PostgreSQL

### Cloud Deployment
- Railway for backend hosting.
- Railway PostgreSQL for database hosting.
- Cloud object storage for product images and invoice files.

### Additional Technologies
- Google ML Kit for barcode scanning.
- Camera integration.
- AI Vision API for optional product image recognition.
- Speech-to-text for voice billing.
- PDF generation.
- Excel export.
- Push notifications.

Use stable, maintained package versions and avoid unnecessary dependencies.

---

# 3. Application Design and UI/UX

Create a modern, professional and easy-to-use Android application.

The UI should be optimized for daily wholesale shop operations.

### Design Requirements

- Mobile-first design.
- Modern Material 3 interface.
- Professional color combination.
- Clean dashboard.
- Large touch-friendly buttons.
- Simple navigation.
- Fast product search.
- Minimal steps for billing.
- Light and dark mode.
- Loading indicators.
- Proper error messages.
- Empty states.
- Confirmation dialogs.
- Responsive layouts for different Android screen sizes.

### Main Navigation

Create these main sections:

1. Dashboard
2. Billing
3. Products
4. Inventory
5. Customers
6. Purchases
7. Suppliers
8. Reports
9. Expenses
10. Settings

Billing must be easily accessible.

Do not overcrowd the mobile interface. Use a bottom navigation bar for the most frequently used sections and secondary navigation for other modules.

---

# 4. Authentication and Multi-User Management

The application must support multiple family members using separate Android phones.

### Features

- Login and logout.
- Secure password management.
- JWT access and refresh tokens.
- Owner account.
- Admin account.
- Billing staff account.
- Viewer account.
- Role-based permissions.
- User profile.
- Device/session management.
- User activity tracking.

### Important Requirement

All family members must access the same shop data.

Example:

- Father creates a bill using his Android phone.
- Uncle creates another bill using his Android phone.
- Owner checks both transactions from his Android phone.
- Inventory and reports update across devices.

Every transaction must record:
- User ID.
- Date and time.
- Device/session information where appropriate.
- Transaction details.

The owner must be able to see who created or modified each bill.

---

# 5. Product Management

Create a complete product management system.

### Product Information

Each product should contain:

- Unique product ID.
- Product name.
- Product code / SKU.
- Brand.
- Category.
- Subcategory.
- Product description.
- Barcode.
- Product images.
- Purchase price.
- Selling price.
- Wholesale price.
- Current stock.
- Minimum stock.
- Unit of measurement.
- Packaging details.
- Active/inactive status.
- Created date.
- Updated date.

### Product Categories

Allow administrators to create, edit and manage categories and subcategories dynamically.

Do not hardcode product categories.

---

# 6. Most Important Feature: Multiple Product Names

A single product must support multiple alternative names.

This is one of the main requirements of the application.

Different family members may call the same product by different names.

Example:

Main Product:
Product A

Product Code:
PM001

Alternative names:
- Local Name A.
- Local Name B.
- Brand Name.
- Short Name.
- Product Code.

All these names must refer to the same master product ID.

### Requirements

- Create a separate product_aliases table.
- Support multiple aliases per product.
- Search by any registered alias.
- Search by partial name.
- Search by product code.
- Search by barcode.
- Allow authorized users to add new aliases.
- Prevent duplicate products.
- Display the master product when an alias is searched.

If an unknown product name is entered, show possible matches and allow authorized users to register it as an alias.

Never create a new product automatically just because someone uses a different name.

---

# 7. Packaging and Unit Conversion

Wholesale products may be sold in different packaging sizes.

Support:
- Cartons.
- Boxes.
- Packets.
- Individual units.
- Custom packaging units.

Example:

1 Carton = 20 Boxes.
1 Box = 50 Packets.
1 Carton = 1,000 Packets.

The conversion must be configurable for each product.

### Requirements

- Sell by carton.
- Sell by box.
- Sell by packet.
- Sell by individual unit.
- Display available quantity in different units.
- Automatically convert quantities into the base inventory unit.
- Deduct the correct stock.
- Prevent invalid stock calculations.

Example:

Available stock: 5 cartons.

Customer buys:
- 2 cartons.
- 3 boxes.
- 10 packets.

The system should calculate the remaining stock automatically.

Support different packaging structures for different products.

---

# 8. Wholesale Pricing Management

Support multiple selling prices.

### Pricing Options

- Purchase price.
- Standard selling price.
- Wholesale price.
- Retailer-specific price.
- Quantity-based price.
- Custom negotiated price.

Example:

| Quantity | Price per box |
|---|---:|
| 1–5 boxes | ₹500 |
| 6–20 boxes | ₹480 |
| 21+ boxes | ₹460 |

Automatically suggest the applicable price based on quantity.

Allow authorized users to override the price.

Maintain purchase and selling price history.

---

# 9. Smart Billing / POS

Create a fast and professional billing interface.

The user must have four ways to add products.

### Method 1: Search-Based Billing

Search products using:
- Main product name.
- Alternative product name.
- Product code.
- Barcode.
- Brand.
- Partial product name.

Search results should appear quickly.

### Method 2: Category-Based Billing

Display product categories.

Allow users to open a category and select products manually.

Display:
- Product image.
- Product name.
- Product code.
- Selling price.
- Available stock.

### Method 3: Camera-Based Billing

Allow users to open the mobile camera.

Product identification workflow:

1. Open the camera.
2. Scan barcode when available.
3. Otherwise capture the product image.
4. Compare against registered product images.
5. Display possible product matches.
6. Show matching confidence.
7. Allow the user to confirm.
8. Add the selected product to the bill.

Do not automatically bill uncertain matches.

Allow multiple product images for one product.

### Method 4: Voice-Based Billing

Add a microphone button to the billing screen.

Example command:

"Add five boxes of Product A and two cartons of Product B."

The application should:
- Convert voice into text.
- Identify product names using product aliases.
- Extract quantities.
- Identify packaging units.
- Find matching products.
- Display results.
- Ask for confirmation.
- Add confirmed products to the cart.

Support Indian English and relevant regional languages where possible.

---

# 10. Billing Cart and Invoice Generation

The billing screen should support:

- Add products.
- Remove products.
- Increase/decrease quantities.
- Change packaging units.
- Edit prices with permission.
- Apply discounts.
- Calculate subtotal.
- Calculate applicable taxes.
- Calculate final amount.
- Select customer.
- Select payment method.
- Save invoice.
- Print invoice.
- Share invoice.
- View previous invoices.

### Payment Methods

- Cash.
- UPI.
- Bank transfer.
- Credit.
- Partial payment.

Support full payment and partial payment.

For credit bills, automatically update the customer's outstanding balance.

---

# 11. Optional GST Billing

Most bills will be normal non-GST bills, but GST billing must be available whenever required.

Provide two invoice modes.

### Mode A: Normal Invoice

- No GST calculation.
- Product details.
- Quantity.
- Rate.
- Discount.
- Total amount.
- Payment details.

### Mode B: GST Invoice

Support:
- GSTIN.
- HSN codes.
- Taxable amount.
- Product-wise tax classification.
- CGST.
- SGST.
- IGST.
- Tax-inclusive prices.
- Tax-exclusive prices.
- Tax summary.
- GST invoice format.

Allow users to select the appropriate invoice type.

Use product-specific configurable tax rates.

Do not hardcode GST rates. Ensure applicable HSN classification and tax rules are verified by a qualified tax professional before production use.

Maintain accurate tax records.

---

# 12. Customer and Retailer Management

Create a complete customer management module for wholesale retailers.

### Customer Details

- Customer ID.
- Shop name.
- Owner name.
- Mobile number.
- Address.
- GSTIN, if applicable.
- Credit limit.
- Opening balance.
- Current outstanding balance.
- Customer status.

### Customer Features

- Customer purchase history.
- Total purchase amount.
- Total payments.
- Outstanding balance.
- Credit sales.
- Payment collection.
- Customer ledger.
- Customer-wise reports.

### Example

Customer purchases products worth ₹10,000.

Customer pays ₹6,000.

Remaining balance: ₹4,000.

The system must automatically update the ledger and outstanding amount.

---

# 13. Supplier and Purchase Management

Create a supplier management module.

### Supplier Information

- Supplier name.
- Company name.
- Contact details.
- Address.
- GSTIN, if applicable.
- Opening balance.
- Outstanding amount.

### Purchase Management

- Create purchase entries.
- Add products.
- Select packaging units.
- Enter purchase quantities.
- Enter purchase prices.
- Save purchase invoices.
- Record supplier payments.
- Update stock automatically.
- Maintain purchase history.

---

# 14. Inventory Management

Inventory must update automatically from actual business transactions.

### Stock Operations

- Purchase stock.
- Sales stock.
- Sales returns.
- Purchase returns.
- Damaged stock.
- Manual stock adjustments.
- Stock transfers if multiple locations are introduced later.

### Features

- Current stock.
- Low-stock products.
- Out-of-stock products.
- Stock valuation.
- Stock movement history.
- Product-wise stock reports.
- Category-wise stock reports.

Create a separate stock_movements table.

Do not rely only on a current stock field.

Every stock change must have a recorded reason and transaction reference.

Use database transactions and concurrency protection to prevent incorrect stock deductions.

---

# 15. Customer Payment and Credit Management

Support:
- Full payment.
- Partial payment.
- Credit transactions.
- Previous balance collection.
- Multiple payments against one invoice.
- Customer-wise outstanding balances.
- Payment receipts.
- Payment history.

Create a customer ledger with complete debit and credit records.

Make sure payment records and outstanding balances remain consistent.

---

# 16. Expense Management

Allow the owner to record daily shop expenses.

Examples:
- Transport.
- Delivery.
- Staff expenses.
- Shop maintenance.
- Electricity.
- Other expenses.

Features:
- Expense category.
- Amount.
- Date.
- Description.
- Payment method.
- Receipt attachment.
- Expense reports.

---

# 17. Dashboard and Business Analytics

Create a professional dashboard.

### Main Dashboard Cards

- Today's sales.
- Today's purchases.
- Today's gross profit.
- Net profit.
- Today's expenses.
- Total inventory value.
- Total products.
- Low-stock products.
- Out-of-stock products.
- Total customer outstanding.
- Supplier outstanding.
- Recent bills.

### Date Filters

- Today.
- Yesterday.
- This week.
- This month.
- This year.
- Custom date range.

### Charts

- Daily sales.
- Weekly sales.
- Monthly sales.
- Yearly sales.
- Profit trends.
- Expense trends.
- Product-wise sales.
- Category-wise sales.

Allow users to click dashboard figures and open detailed records.

Calculate gross profit and net profit separately.

Reports must use real transaction data.

Do not use hardcoded dashboard numbers.

---

# 18. Reports and Export

Generate:

- Daily sales report.
- Weekly sales report.
- Monthly sales report.
- Yearly sales report.
- Product-wise sales report.
- Customer-wise sales report.
- Purchase report.
- Expense report.
- Profit report.
- Stock report.
- Stock movement report.
- Payment report.
- Outstanding balance report.
- User-wise billing report.

Support:
- PDF export.
- Excel export.
- Date filters.
- Product filters.
- Customer filters.
- User filters.

---

# 19. Offline Functionality

The Android application should support essential operations without an internet connection.

Requirements:

- Locally cached products.
- Local product search.
- Offline billing.
- Local transaction storage.
- Pending synchronization queue.
- Automatic synchronization when internet returns.
- Duplicate invoice prevention.
- Synchronization status.
- Conflict handling.

For multiple devices, protect stock from concurrent sales.

Use unique transaction IDs and server-side validation.

Clearly show users whether transactions are synced or pending.

Never silently discard an offline bill.

---

# 20. Camera, Barcode and Product Image Management

Support:

- Product image capture.
- Multiple images per product.
- Barcode scanning.
- Saved product image matching.
- Image-based product suggestions.
- Manual match confirmation.

Start with barcode scanning and saved image matching.

Introduce AI Vision only after the core billing and inventory features are reliable.

Do not make every product scan dependent on an expensive external AI request.

---

# 21. Notifications

Provide notifications for:

- Low stock.
- Out of stock.
- Pending customer payments.
- Supplier payment reminders.
- Daily sales summary.
- Failed synchronization.
- Important stock adjustments.

Allow users to configure notification preferences.

---

# 22. Security and Production Readiness

Implement:

- Secure authentication.
- Password hashing.
- Refresh token rotation.
- Role-based authorization.
- API validation.
- Rate limiting.
- Secure environment variables.
- Database constraints.
- Database transactions.
- Audit logging.
- Secure image storage.
- Error monitoring.
- Automated backups.
- Backup restoration testing.

Never expose database credentials in the mobile application.

Never store secret API keys in Flutter source code.

Use HTTPS for all production API communication.

Create proper development, staging and production environments.

---

# 23. Deployment Architecture

Deploy the backend and database on Railway.

### Railway

Deploy:
1. NestJS backend.
2. PostgreSQL database.

Configure:
- Production environment variables.
- Database connection.
- Database migrations.
- HTTPS domain.
- Health check endpoint.
- Logging.
- Backup strategy.
- Monitoring.

### Android

Build:
- Development APK.
- Testing APK.
- Production signed APK.
- Android App Bundle for Google Play when required.

Configure production API URLs through environment-specific build configurations.

### Future PC Support

Keep backend APIs independent of the Flutter application.

Later, develop a Next.js PC dashboard using the existing APIs.

Do not develop the PC application in the initial phase.

---

# 24. Recommended Project Folder Structure

Use a clean monorepo structure.

smart-wholesale-management/
│
├── mobile/
│   └── Flutter Android application
│
├── backend/
│   └── NestJS backend application
│
├── documentation/
│   ├── database-schema.md
│   ├── api-documentation.md
│   ├── deployment-guide.md
│   └── user-guide.md
│
├── infrastructure/
│   └── deployment configuration
│
└── README.md

Keep the frontend and backend independently maintainable.

---

# 25. Development Phases

Do not implement everything in one step.

Develop and test module by module.

### Phase 1: Foundation
- Project setup.
- Database architecture.
- Authentication.
- User management.
- Product categories.
- Product management.

### Phase 2: Product Intelligence
- Multiple aliases.
- Product images.
- Barcode.
- Packaging conversion.
- Wholesale pricing.

### Phase 3: Billing
- Search.
- Category browsing.
- Billing cart.
- Invoice generation.
- Payment management.
- Optional GST.
- Automatic inventory updates.

### Phase 4: Wholesale Business Management
- Customer management.
- Supplier management.
- Purchases.
- Customer credit.
- Payment collection.
- Customer ledger.
- Expenses.

### Phase 5: Dashboard and Reports
- Sales analytics.
- Profit calculations.
- Inventory reports.
- Daily, weekly, monthly and yearly reports.
- PDF and Excel exports.

### Phase 6: Smart Features
- Camera recognition.
- Voice billing.
- AI product matching.
- Barcode scanning.
- Smart product suggestions.

### Phase 7: Multi-Device and Offline
- Multi-user synchronization.
- Offline billing.
- Conflict resolution.
- Device management.
- Push notifications.

### Phase 8: Production
- Railway deployment.
- Production database.
- Automated backups.
- Security testing.
- Performance testing.
- Real-device testing.
- Production APK/AAB.

---

# 26. Mandatory Development Instructions

1. First understand the complete project requirements.
2. Design the database before implementing business modules.
3. Create proper API documentation.
4. Use clean and maintainable code.
5. Keep business logic in the backend.
6. Do not hardcode product names or categories.
7. Do not create duplicate products for alternative names.
8. Make every major operation properly validated.
9. Use real database data in dashboards and reports.
10. Maintain transaction history.
11. Test billing and stock calculations carefully.
12. Test multiple users creating bills simultaneously.
13. Test offline and synchronization scenarios.
14. Never mark incomplete functionality as production-ready.
15. Do not build the PC application in the initial development phase.
16. Do not introduce unnecessary technologies.
17. Do not skip error handling or security.
18. Maintain clear documentation.
19. Complete and test each phase before proceeding to the next.
20. Provide working implementations rather than UI-only mockups.

## FINAL GOAL

Build a reliable, secure, scalable and production-ready Android-based Smart Wholesale Business Management System.

The application must allow the owner and family members to manage the complete wholesale business from their individual Android phones.

Product searching, billing, inventory, customer accounts, payments, purchases and business reports must work together seamlessly.

The system must prioritize fast billing, accurate stock management, reliable financial records and a simple mobile experience.

The application should be ready for real daily business usage, not just a demonstration project.