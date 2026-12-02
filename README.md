# Roottoo People360 — Production Foundation

**Brand:** Roottoo People360  
**Tagline:** People. Process. Performance.  
**Endorsement:** Powered by Roottoo Innovation

This repository contains the first production-development milestone: Supabase schema, multi-tenant security policies, company registration approval flow, paid-subscription activation controls, authentication and a React/Vite application foundation.

## Included

- `supabase/migrations/202612020001_people360_core.sql` — PostgreSQL schema, RLS, tenant membership checks, company registration RPC, private Storage bucket and paid plan seed data.
- `supabase/migrations/202612020002_company_approval_roles.sql` — atomic company approval + first-owner activation, secure privileged-role assignment RPCs and audit entries.
- `src/` — React application, Supabase client, public landing page, authentication, company registration, Super Admin company approval/subscription activation and company HR dashboard/employee directory.
- `public/logo.svg`, `public/favicon.svg` — product brand assets.
- `.env.example` — frontend Supabase configuration placeholders.
- `netlify.toml` — SPA deployment configuration.

## Important status

This is a production-oriented foundation, **not yet a fully launched or fully audited HRMS**. The Supabase project has not been connected because no project URL or public key was provided in the available project context. The payment gateway, employee invitation/provisioning, complete attendance workflows, leave approval UI, payroll processing/payslip generation, statutory calculation engine, audit-event automation, email delivery and full security testing remain subsequent implementation tasks.

Payroll fields are storage/workflow fields only. The application does not calculate PF, ESI, professional tax or TDS. India statutory rates, thresholds, eligibility and filing rules must be configured and validated by qualified payroll/tax professionals before production use.

## 1. Create/configure Supabase project

1. Open your Supabase project dashboard.
2. Go to **SQL Editor** and run the migration file `supabase/migrations/202612020001_people360_core.sql`.
3. In **Project Settings → API**, copy the Project URL and publishable key (or legacy anon key).
4. In the project root, copy `.env.example` to `.env` and set:

   ```env
   VITE_SUPABASE_URL=https://YOUR-PROJECT-REF.supabase.co
   VITE_SUPABASE_ANON_KEY=YOUR_PUBLIC_PUBLISHABLE_OR_ANON_KEY
   ```

5. In **Authentication → URL Configuration**, set your local Site URL to `http://localhost:5173` during development and add the production Netlify URL to Redirect URLs.
6. Configure email confirmation and password recovery email templates before onboarding real users.

**Never put the Supabase service-role key in the React app, `.env` variables prefixed with `VITE_`, Git, or Netlify frontend environment variables.** The browser uses only the publishable/anon key; RLS is the security boundary.

## 2. Bootstrap the first Roottoo Super Admin

1. Create the Roottoo administrator account using Supabase Auth or the application sign-up.
2. Run this one-time SQL in the Supabase SQL Editor to bootstrap the Roottoo admin account (the account must already exist in Authentication → Users):

   ```sql
   insert into public.platform_admins(user_id)
   select id from auth.users
   where lower(email) = lower('roottoo.innovation@gmail.com')
   on conflict (user_id) do nothing;
   ```

4. Sign out and sign back in. The account will see the Platform Admin controls.

Only Roottoo platform administrators should be inserted into `platform_admins`. Do not expose this table to client-side writes. After bootstrapping, sign out and sign back in; the Platform Admin navigation appears only for this account.

## 3. Local development

Requires Node.js 20+ and npm.

```bash
npm install
cp .env.example .env
# edit .env with your Supabase project URL and public key
npm run dev
```

Build:

```bash
npm run build
```

## 4. Netlify deployment

`netlify.toml` configures the Vite build and SPA fallback. Connect the repository to Netlify and set these environment variables in **Site configuration → Environment variables**:

- `VITE_SUPABASE_URL`
- `VITE_SUPABASE_ANON_KEY`

Build command: `npm run build`  
Publish directory: `dist`

Add the deployed Netlify domain to Supabase Auth Redirect URLs. Add your final custom domain after DNS is configured.

## 5. Company approval and paid access workflow

1. A user creates an account and verifies email if email confirmation is enabled.
2. The signed-in user submits a company registration. The `register_company` RPC creates a company and pending owner membership; it does not grant HR data access.
3. Roottoo Super Admin reviews and approves the company using the secure `approve_company_registration` RPC. This atomically approves the company and activates the registering user as its first Company Owner.
5. Roottoo verifies payment externally and activates the selected paid subscription. The included admin UI requires a confirmation prompt, but it is not connected to a payment gateway.
6. Only then does `has_company_role()` allow tenant HR access.

Paid subscription prices seeded in SQL are placeholders and must be approved before commercial launch. Enterprise is custom priced.

## 6. Tenant isolation and storage

- Tenant tables carry `company_id` and RLS policies call `has_company_role()`.
- `has_company_role()` checks an active membership, approved company and active non-expired subscription.
- Composite foreign keys are used for employee, attendance, leave and payroll relationships to prevent cross-company record references.
- The `people360-private` Storage bucket is private. Store objects under `<company_uuid>/<folder>/<filename>`.
- Do not make the bucket public. Generate signed URLs only after server-side authorization or rely on authenticated Storage policies.
- Do not trust a company ID sent by the browser; RLS must remain enabled on every tenant table.

## 7. Security and launch checklist

- [ ] Run the migration on a non-production Supabase project first and resolve any project-specific SQL/version issues.
- [ ] Test two unrelated companies with separate users and verify cross-tenant SELECT/INSERT/UPDATE/DELETE denial.
- [ ] Test pending, rejected, suspended, unpaid, expired and active subscription states.
- [ ] Restrict platform admin account creation to a controlled operational process and enable MFA.
- [ ] Add invitation workflow and securely link employee Auth accounts to employee records and company memberships.
- [ ] Add immutable audit triggers for sensitive HR/payroll actions.
- [ ] Add payment gateway webhooks with signature verification; never activate subscriptions from an unverified browser callback.
- [ ] Configure backups, PITR, monitoring, rate limits, email delivery and incident response.
- [ ] Perform independent security review and privacy/legal review before real employee data is uploaded.
- [ ] Validate India payroll rules (PF, ESI, PT, TDS, wage rules, state-specific rules) with a qualified professional.

## Brand tokens

- People Blue: `#1769B5`
- Deep Navy: `#102B50`
- Innovation Teal: `#13A6A0`
- Cloud White: `#F5F8FC`
- Slate Grey: `#64748B`
- Typeface: Inter (fallback: system sans-serif)
