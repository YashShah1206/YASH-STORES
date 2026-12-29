# Deployment status

The Kamlesh Stores 0.4.0 debug build for the iQOO uses the hosted HTTPS API from the previous installation. Local USB builds have a separate database. The backend source includes the store-name migration. The redesign did not deploy a new server or run any database changes against the hosted service.

The launcher, in-app receipts, Android printing and phone shares use Kamlesh Stores. The separate server PDF endpoint reads the business settings row. Verify that row when deploying the backend. Keep the existing Android application ID, package paths and token issuer so that installation and existing sessions stay compatible.

## Before any live deployment

- Complete the phone checklist and the later phases in the [requirements](requirements.md). Keep the existing API independent of Flutter.
- Set up separate staging and production PostgreSQL and API services. Use a migration role for schema updates and a restricted runtime role for business queries. Keep DATABASE_URL and JWT_SECRET in the service's secret settings.
- Build from backend with Node 24, `npm ci` and `npm run build`. Keep the CLI available for the controlled `npm run db:migrate` release step. Start with `npm start` using the hosting service's PORT and an appropriate bind address. Never use local database bootstrap scripts on hosted services.
- Provide a private, audited owner bootstrap route through an operator console. The current local command loads backend/.env. Do not expose public registration.
- Set up HTTPS, trusted proxy handling, shared rate limits if scaling, monitoring with redaction, health checks on /api/v1/health, migration rehearsals, encrypted backups and tested restore procedures.
- Configure Android release builds with an HTTPS API_URL, confirm the package ID and create a private signing process. Remove any development signing configuration. Keep release signing data outside the repository.
- Test concurrent billing, reversals, rounding, reconnects and replay protection before handling money. Confirm product restrictions, tax obligations, invoice modes and retention requirements with qualified local professionals before real use.
